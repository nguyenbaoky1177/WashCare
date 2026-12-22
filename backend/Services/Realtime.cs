using System.Runtime.CompilerServices;
using GiatUi.Api.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace GiatUi.Api.Services;

/// <summary>
/// Kênh realtime: client chỉ nhận "gợi ý có thay đổi" rồi tự tải lại từ API,
/// nên mất sự kiện / đến sai thứ tự không làm sai dữ liệu (DB vẫn là nguồn chính xác).
/// </summary>
[Authorize]
public class NotifyHub : Hub
{
    public const string Staff = "staff";

    public override async Task OnConnectedAsync()
    {
        if (Context.User!.IsStaff()) await Groups.AddToGroupAsync(Context.ConnectionId, Staff);
        await base.OnConnectedAsync();
    }
}

/// <summary>SignalR định danh người dùng theo claim "sub" (JWT không map claim).</summary>
public class SubUserIdProvider : IUserIdProvider
{
    public string? GetUserId(HubConnectionContext c) => c.User?.FindFirst("sub")?.Value;
}

/// <summary>
/// Sau mỗi lần SaveChanges thành công: báo các màn hình liên quan tải lại đơn và đẩy thông báo mới
/// qua SignalR, đồng thời đánh thức NotificationDispatcher gửi push. Lỗi realtime không ảnh hưởng nghiệp vụ.
/// </summary>
public class RealtimeInterceptor(IHubContext<NotifyHub> hub, PushSignal signal, ILogger<RealtimeInterceptor> log) : SaveChangesInterceptor
{
    private sealed record Pending(List<Order> Orders, List<Notification> Notes);
    private readonly ConditionalWeakTable<DbContext, Pending> pending = new();

    public override ValueTask<InterceptionResult<int>> SavingChangesAsync(DbContextEventData e, InterceptionResult<int> result, CancellationToken ct = default)
    {
        if (e.Context is { } ctx)
        {
            var entries = ctx.ChangeTracker.Entries().Where(x => x.State is EntityState.Added or EntityState.Modified).ToList();
            pending.AddOrUpdate(ctx, new Pending(
                entries.Select(x => x.Entity).OfType<Order>().ToList(),
                entries.Where(x => x.State == EntityState.Added).Select(x => x.Entity).OfType<Notification>().ToList()));
        }
        return base.SavingChangesAsync(e, result, ct);
    }

    public override async ValueTask<int> SavedChangesAsync(SaveChangesCompletedEventData e, int result, CancellationToken ct = default)
    {
        if (e.Context is { } ctx && pending.TryGetValue(ctx, out var p))
        {
            pending.Remove(ctx);
            try
            {
                // Giữ tham chiếu entity: đơn / thông báo mới chỉ có Id sau khi lưu.
                foreach (var o in p.Orders)
                {
                    var msg = new { id = o.Id, status = o.Status.ToString() };
                    await hub.Clients.Group(NotifyHub.Staff).SendAsync("order", msg, ct);
                    await hub.Clients.User(o.CustomerId.ToString()).SendAsync("order", msg, ct);
                }
                foreach (var n in p.Notes)
                    await hub.Clients.User(n.UserId.ToString()).SendAsync("notification", NotificationDto.From(n), ct);
            }
            catch (Exception ex) { log.LogWarning(ex, "Realtime publish failed"); }
            if (p.Notes.Count > 0) signal.Wake();
        }
        return await base.SavedChangesAsync(e, result, ct);
    }
}

public record NotificationDto(long Id, string Type, string Title, string Body, int? OrderId, string? Code, NotificationPriority Priority, DateTime CreatedAt, bool Read)
{
    public static NotificationDto From(Notification n) =>
        new(n.Id, n.Type, n.Title, n.Body, n.OrderId, n.OrderId is { } id ? $"GU{id:D5}" : null, n.Priority, n.CreatedAt, n.ReadAt != null);
}
