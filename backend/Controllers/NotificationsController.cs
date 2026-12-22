using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class DeviceRequest
{
    [Required, StringLength(300, MinimumLength = 20)] public string Token { get; set; } = "";
    [StringLength(20)] public string? Platform { get; set; }
}

/// <summary>Trung tâm thông báo (lưu trong DB, đồng bộ trạng thái đọc giữa các thiết bị) và đăng ký thiết bị nhận push.</summary>
[Route("api"), Authorize]
public class NotificationsController(AppDbContext db, IHubContext<NotifyHub> hub) : ApiBase
{
    [HttpGet("notifications")]
    public async Task<object> List(long? before, int limit = 20)
    {
        var me = User.Id();
        var q = db.Notifications.AsNoTracking().Where(n => n.UserId == me);
        var unread = await q.CountAsync(n => n.ReadAt == null);
        if (before != null) q = q.Where(n => n.Id < before);
        var items = await q.OrderByDescending(n => n.Id).Take(Math.Clamp(limit, 1, 50)).ToListAsync();
        return new { unread, items = items.Select(NotificationDto.From), hasMore = items.Count == Math.Clamp(limit, 1, 50) };
    }

    [HttpPost("notifications/{id:long}/read")]
    public Task<object> Read(long id) => MarkRead(id);

    [HttpPost("notifications/read-all")]
    public Task<object> ReadAll() => MarkRead(null);

    private async Task<object> MarkRead(long? id)
    {
        var me = User.Id();
        var now = DateTime.Now;
        await db.Notifications.Where(n => n.UserId == me && n.ReadAt == null && (id == null || n.Id == id))
            .ExecuteUpdateAsync(s => s.SetProperty(n => n.ReadAt, now));
        var unread = await db.Notifications.CountAsync(n => n.UserId == me && n.ReadAt == null);
        // Thiết bị khác của cùng tài khoản cập nhật số chưa đọc.
        try { await hub.Clients.User(me.ToString()).SendAsync("notifications-read", new { id, unread }); } catch { }
        return new { unread };
    }

    /// <summary>Đăng ký token FCM. Token đang thuộc tài khoản khác (đổi tài khoản trên cùng máy) được chuyển sang tài khoản hiện tại.</summary>
    [HttpPost("devices")]
    public async Task<IActionResult> Register(DeviceRequest r)
    {
        var token = r.Token.Trim();
        var d = await db.DeviceTokens.FirstOrDefaultAsync(x => x.Token == token);
        if (d is null) db.DeviceTokens.Add(d = new DeviceToken { Token = token });
        (d.UserId, d.Platform, d.UpdatedAt) = (User.Id(), r.Platform?.Trim() ?? "", DateTime.Now);
        try { await db.SaveChangesAsync(); }
        catch (DbUpdateException e) when (e.IsUniqueViolation("IX_DeviceTokens_Token")) { return Conflict(new { message = "Thiết bị đang được đăng ký, thử lại." }); }
        return Ok(new { ok = true });
    }

    /// <summary>Gọi khi đăng xuất để máy này không nhận thông báo của tài khoản cũ nữa.</summary>
    [HttpPost("devices/remove")]
    public async Task<IActionResult> Remove(DeviceRequest r)
    {
        var me = User.Id();
        await db.DeviceTokens.Where(x => x.Token == r.Token.Trim() && x.UserId == me).ExecuteDeleteAsync();
        return Ok(new { ok = true });
    }
}
