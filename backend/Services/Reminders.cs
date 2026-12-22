using GiatUi.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Services;

/// <summary>Các mốc nhắc việc (phút), cấu hình ở mục "Reminders" trong appsettings.</summary>
public class ReminderOptions
{
    public int ScanMinutes { get; set; } = 5;
    public int QuoteRemindMinutes { get; set; } = 120;
    public int QuoteStalledMinutes { get; set; } = 1440;
    public int UnassignedBeforePickupMinutes { get; set; } = 60;
    public int PickupSoonMinutes { get; set; } = 30;
    public int DeliverySoonMinutes { get; set; } = 60;
    public int ComplaintStalledMinutes { get; set; } = 1440;
}

/// <summary>
/// Quét định kỳ để nhắc việc. Chỉ nhắc, không tự đổi trạng thái / hủy đơn / ghi nhận thanh toán.
/// Mỗi lời nhắc có DedupKey gắn với mốc thời gian hiện tại của đơn, nên chỉ gửi một lần cho mỗi mốc
/// và tự dừng khi đơn đã chuyển bước. Ngoài giờ mở cửa không nhắc để tránh làm phiền.
/// </summary>
public class ReminderService(IServiceScopeFactory scopes, Microsoft.Extensions.Options.IOptions<ReminderOptions> options, ILogger<ReminderService> log) : BackgroundService
{
    private readonly ReminderOptions opt = options.Value;

    protected override async Task ExecuteAsync(CancellationToken stop)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(Math.Max(1, opt.ScanMinutes)));
        do
        {
            try { await RunOnce(DateTime.Now, stop); }
            catch (Exception ex) when (!stop.IsCancellationRequested) { log.LogError(ex, "Reminder scan failed"); }
        } while (await timer.WaitForNextTickAsync(stop));
    }

    public async Task<int> RunOnce(DateTime now, CancellationToken ct = default)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var notifier = scope.ServiceProvider.GetRequiredService<Notifier>();
        var s = await db.Settings.AsNoTracking().SingleAsync(ct);
        if (now.Hour < s.OpenHour || now.Hour >= s.CloseHour || Schedule.IsClosed(now, s.ClosedDates)) return 0;

        var existing = await db.Notifications.Where(n => n.DedupKey != null && n.CreatedAt > now.AddDays(-31))
            .Select(n => new { n.UserId, n.DedupKey }).ToListAsync(ct);
        var sent = existing.Select(x => (x.UserId, x.DedupKey!)).ToHashSet();
        var staffIds = await notifier.ActiveIds(Role.Staff, Role.Admin);
        var adminIds = await notifier.ActiveIds(Role.Admin);
        var added = 0;
        void Remind(IEnumerable<int> users, string key, string title, string body, NotificationPriority p, Order o)
        {
            foreach (var u in users.Where(u => sent.Add((u, key))))
            {
                notifier.Add(u, "reminder", title, body, p, o, key);
                added++;
            }
        }
        IEnumerable<int> Handler(Order o) => o.AssignedStaffId is { } id ? [id] : staffIds;

        var open = await db.Orders.AsNoTracking().Where(o => o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned)
            .ToListAsync(ct);
        foreach (var o in open)
        {
            var due = o.Status switch { OrderStatus.Pending => o.PickupAt, OrderStatus.Returning => o.ReturnAt ?? o.DeliveryAt, _ => o.DeliveryAt };
            switch (o.Status)
            {
                case OrderStatus.Quoted when o.WeighedAt is { } w:
                    if (now - w >= TimeSpan.FromMinutes(opt.QuoteRemindMinutes))
                        Remind([o.CustomerId], $"quote:{o.Id}:{w.Ticks}", $"Đơn {o.Code} vẫn chờ bạn xác nhận giá", $"Tổng {o.Total:#,0}đ. Tiệm chỉ giặt sau khi bạn đồng ý.", NotificationPriority.Action, o);
                    if (now - w >= TimeSpan.FromMinutes(opt.QuoteStalledMinutes))
                        Remind(Handler(o), $"quote-stalled:{o.Id}:{w.Ticks}", $"Đơn {o.Code}: khách chưa phản hồi báo giá", "Hãy gọi điện cho khách để xác nhận.", NotificationPriority.Action, o);
                    break;
                case OrderStatus.Pending when o.AssignedStaffId is null && due - now <= TimeSpan.FromMinutes(opt.UnassignedBeforePickupMinutes):
                    Remind(staffIds, $"unassigned:{o.Id}:{due.Ticks}", $"Đơn {o.Code} chưa có người nhận chuyến", $"Hẹn lấy đồ lúc {Notifier.Fmt(due)}.", NotificationPriority.Action, o);
                    break;
                case OrderStatus.Pending when due > now && due - now <= TimeSpan.FromMinutes(opt.PickupSoonMinutes):
                    Remind(Handler(o), $"pickup-soon:{o.Id}:{due.Ticks}", $"Sắp đến giờ lấy đồ đơn {o.Code}", $"Lúc {Notifier.Fmt(due)}.", NotificationPriority.Important, o);
                    break;
                case OrderStatus.Done when due > now && due - now <= TimeSpan.FromMinutes(opt.DeliverySoonMinutes):
                    Remind(Handler(o), $"delivery-soon:{o.Id}:{due.Ticks}", $"Sắp đến giờ giao đơn {o.Code}", $"Lúc {Notifier.Fmt(due)}.", NotificationPriority.Important, o);
                    break;
            }
            if (due < now)
                Remind(adminIds.Union(Handler(o)), $"overdue:{o.Id}:{o.Status}:{due.Ticks}", $"Đơn {o.Code} đã quá hẹn", $"Hẹn {Notifier.Fmt(due)}, đang ở bước {o.Status}.", NotificationPriority.Action, o);
        }
        // Khiếu nại chỉ mở sau khi đơn đã đóng.
        var complaints = await db.Orders.AsNoTracking().Where(o => o.ComplaintStatus == "Open" && o.ComplaintAt < now.AddMinutes(-opt.ComplaintStalledMinutes)).ToListAsync(ct);
        foreach (var o in complaints)
            Remind(adminIds, $"complaint:{o.Id}:{o.ComplaintAt!.Value.Ticks}", $"Khiếu nại đơn {o.Code} chưa được xử lý", "Đã quá thời hạn phản hồi khách.", NotificationPriority.Action, o);
        if (added > 0) await db.SaveChangesAsync(ct);
        return added;
    }
}
