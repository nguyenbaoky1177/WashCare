using System.ComponentModel.DataAnnotations;
using System.Text.RegularExpressions;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class SendMessageRequest
{
    [StringLength(500, ErrorMessage = "Tin nhắn tối đa 500 ký tự.")]
    public string? Content { get; set; }
    [StringLength(200)]
    public string? ImageRef { get; set; }
}

[Route("api"), Authorize]
public partial class OrderChatController(AppDbContext db, IHubContext<NotifyHub> hub) : ApiBase
{
    [GeneratedRegex(@"^private:[a-f0-9]{32}\.(jpg|png|webp)$")]
    private static partial Regex PrivateImageRefRe();

    private static string PhotoUrl(long msgId, string stored) =>
        string.IsNullOrWhiteSpace(stored) ? ""
        : stored.StartsWith(Uploads.PrivatePrefix)
            ? $"/api/chat/photo/{msgId}?v={Uri.EscapeDataString(stored[Uploads.PrivatePrefix.Length..])}"
            : stored;

    private async Task<Order?> LoadOrder(int id)
    {
        var o = await db.Orders.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id);
        if (o is null) return null;
        if (!User.IsStaff() && o.CustomerId != User.Id()) return null;
        return o;
    }

    /// <summary>Tải ảnh đính kèm cho tin nhắn chat (lưu thư mục riêng tư, kiểm tra chữ ký file thật).</summary>
    [HttpPost("chat/upload"), RequestSizeLimit(Uploads.MaxBytes + 65536)]
    public async Task<IActionResult> UploadChatImage(IFormFile? file, [FromServices] IWebHostEnvironment env)
    {
        var (stored, error) = await Uploads.SaveImage(file, env.ContentRootPath, isPrivate: true);
        return stored is null ? Fail(error!) : Ok(new { imageRef = stored });
    }

    /// <summary>Trả ảnh đính kèm tin nhắn (chỉ chủ hội thoại hoặc nhân viên/quản trị được xem).</summary>
    [HttpGet("chat/photo/{id:long}")]
    public async Task<IActionResult> GetChatPhoto(long id, [FromServices] IWebHostEnvironment env)
    {
        var msg = await db.OrderMessages.AsNoTracking().FirstOrDefaultAsync(m => m.Id == id);
        if (msg is null || string.IsNullOrWhiteSpace(msg.ImageUrl)) return NotFound();
        if (!User.IsStaff() && msg.CustomerId != User.Id()) return Forbid();
        var path = Uploads.ResolvePath(msg.ImageUrl, env.ContentRootPath);
        if (path is null || !System.IO.File.Exists(path)) return NotFound();
        Response.Headers.CacheControl = "private, max-age=86400";
        return PhysicalFile(path, Uploads.ContentType(path));
    }

    private async Task<IActionResult> SaveAndBroadcast(int customerId, Order? order, SendMessageRequest r)
    {
        var content = r.Content?.Trim() ?? "";
        var imageRef = r.ImageRef?.Trim() ?? "";
        if (imageRef.Length > 0 && !PrivateImageRefRe().IsMatch(imageRef))
            return Fail("Ảnh đính kèm không hợp lệ, hãy tải lại.");
        if (content.Length == 0 && imageRef.Length == 0)
            return Fail("Nhập nội dung hoặc chọn ảnh để gửi.");

        var senderId = User.Id();
        var sender = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == senderId);
        if (sender is null) return Unauthorized();

        var msg = new OrderMessage
        {
            CustomerId = customerId,
            OrderId = order?.Id,
            SenderId = sender.Id,
            SenderName = sender.FullName,
            SenderRole = sender.Role,
            Content = content,
            ImageUrl = imageRef,
            CreatedAt = DateTime.Now,
        };
        db.OrderMessages.Add(msg);

        var previewRaw = content.Length > 0 ? content : "[Đã gửi hình ảnh]";
        var preview = previewRaw.Length > 120 ? previewRaw[..117] + "..." : previewRaw;
        var label = order is not null ? order.Code : "Hỗ trợ khách hàng";
        if (sender.Role == Role.Customer)
        {
            var staffIds = await db.Users.AsNoTracking()
                .Where(u => u.IsActive && (u.Role == Role.Staff || u.Role == Role.Admin))
                .Select(u => u.Id)
                .ToListAsync();
            foreach (var sid in staffIds)
                db.Notifications.Add(new Notification
                {
                    UserId = sid, OrderId = order?.Id, Type = "chat",
                    Title = $"Tin nhắn mới · {label}",
                    Body = $"{sender.FullName}: {preview}",
                    Priority = NotificationPriority.Info,
                });
        }
        else
        {
            db.Notifications.Add(new Notification
            {
                UserId = customerId, OrderId = order?.Id, Type = "chat",
                Title = order is not null ? $"Tiệm nhắn về đơn {order.Code}" : "Tin nhắn mới từ WashCare",
                Body = $"{sender.FullName}: {preview}",
                Priority = NotificationPriority.Important,
            });
        }

        await db.SaveChangesAsync();

        var dto = new
        {
            msg.Id, msg.CustomerId, msg.OrderId,
            OrderCode = order?.Code,
            msg.SenderId, msg.SenderName, msg.SenderRole, msg.Content,
            ImageUrl = PhotoUrl(msg.Id, msg.ImageUrl),
            msg.CreatedAt,
        };
        try
        {
            await hub.Clients.Group(NotifyHub.Staff).SendAsync("chat", dto);
            await hub.Clients.User(customerId.ToString()).SendAsync("chat", dto);
        }
        catch { /* Realtime là bổ trợ; dữ liệu đã lưu DB thành công. */ }

        return Ok(dto);
    }

    // 1. Chat theo từng đơn hàng
    [HttpGet("orders/{id:int}/messages")]
    public async Task<IActionResult> ListOrder(int id)
    {
        if (await LoadOrder(id) is null) return NotFound(new { message = "Không tìm thấy đơn hàng." });
        var rows = await db.OrderMessages.AsNoTracking()
            .Where(m => m.OrderId == id)
            .OrderBy(m => m.Id)
            .ToListAsync();
        return Ok(rows.Select(m => new
        {
            m.Id, m.CustomerId, m.OrderId, m.SenderId, m.SenderName, m.SenderRole, m.Content,
            ImageUrl = PhotoUrl(m.Id, m.ImageUrl), m.CreatedAt,
        }));
    }

    [HttpPost("orders/{id:int}/messages")]
    public async Task<IActionResult> SendOrder(int id, SendMessageRequest r)
    {
        var order = await LoadOrder(id);
        if (order is null) return NotFound(new { message = "Không tìm thấy đơn hàng." });
        return await SaveAndBroadcast(order.CustomerId, order, r);
    }

    // 2. Chat hỗ trợ chung
    [HttpGet("chat/support")]
    public async Task<IActionResult> ListSupport([FromQuery] int? customerId = null)
    {
        var cid = User.IsStaff() && customerId.HasValue ? customerId.Value : User.Id();
        var rows = await db.OrderMessages.AsNoTracking()
            .Where(m => m.CustomerId == cid && m.OrderId == null)
            .OrderBy(m => m.Id)
            .ToListAsync();
        return Ok(rows.Select(m => new
        {
            m.Id, m.CustomerId, m.OrderId, m.SenderId, m.SenderName, m.SenderRole, m.Content,
            ImageUrl = PhotoUrl(m.Id, m.ImageUrl), m.CreatedAt,
        }));
    }

    [HttpPost("chat/support")]
    public async Task<IActionResult> SendSupport([FromBody] SendMessageRequest r, [FromQuery] int? customerId = null)
    {
        var cid = User.IsStaff() && customerId.HasValue ? customerId.Value : User.Id();
        if (User.IsStaff() && !customerId.HasValue) return Fail("Thiếu mã khách hàng để trả lời.");
        var exists = await db.Users.AnyAsync(u => u.Id == cid);
        if (!exists) return NotFound(new { message = "Không tìm thấy khách hàng." });
        return await SaveAndBroadcast(cid, null, r);
    }

    // 3. Danh sách hội thoại
    [HttpGet("chat/threads")]
    public async Task<IActionResult> Threads()
    {
        if (!User.IsStaff())
        {
            var myId = User.Id();
            var myOrders = await db.Orders.AsNoTracking()
                .Where(o => o.CustomerId == myId)
                .OrderByDescending(o => o.Id)
                .Take(10)
                .Select(o => new { o.Id, Code = $"GU{o.Id:D5}", o.Status })
                .ToListAsync();
            return Ok(new { supportCustomerId = myId, orders = myOrders });
        }

        var all = await db.OrderMessages.AsNoTracking()
            .OrderByDescending(m => m.Id)
            .Take(2000)
            .ToListAsync();

        var groups = all
            .GroupBy(m => new { m.CustomerId, m.OrderId })
            .Select(g =>
            {
                var latest = g.First();
                return new
                {
                    g.Key.CustomerId,
                    g.Key.OrderId,
                    LastMessage = string.IsNullOrEmpty(latest.Content) ? "[Hình ảnh]" : latest.Content,
                    LastSenderName = latest.SenderName,
                    LastSenderRole = latest.SenderRole,
                    LastAt = latest.CreatedAt,
                    LastId = latest.Id,
                    MessageCount = g.Count(),
                };
            })
            .OrderByDescending(x => x.LastId)
            .ToList();

        var cids = groups.Select(x => x.CustomerId).Distinct().ToList();
        var oids = groups.Where(x => x.OrderId.HasValue).Select(x => x.OrderId!.Value).Distinct().ToList();

        var users = await db.Users.AsNoTracking()
            .Where(u => cids.Contains(u.Id))
            .ToDictionaryAsync(u => u.Id, u => new { u.FullName, u.Phone, u.Email });
        var orders = await db.Orders.AsNoTracking()
            .Where(o => oids.Contains(o.Id))
            .ToDictionaryAsync(o => o.Id, o => new { o.Status, o.ContactName, o.Phone });

        var result = groups.Select(g =>
        {
            users.TryGetValue(g.CustomerId, out var u);
            var orderObj = g.OrderId.HasValue && orders.TryGetValue(g.OrderId.Value, out var oo) ? oo : null;
            return new
            {
                key = g.OrderId.HasValue ? $"order:{g.OrderId.Value}" : $"support:{g.CustomerId}",
                customerId = g.CustomerId,
                customerName = u?.FullName ?? orderObj?.ContactName ?? $"Khách #{g.CustomerId}",
                customerPhone = u?.Phone ?? orderObj?.Phone ?? "",
                customerEmail = u?.Email ?? "",
                orderId = g.OrderId,
                orderCode = g.OrderId.HasValue ? $"GU{g.OrderId.Value:D5}" : null,
                orderStatus = orderObj?.Status.ToString(),
                g.LastMessage,
                g.LastSenderName,
                g.LastSenderRole,
                g.LastAt,
                g.MessageCount,
                needsReply = g.LastSenderRole == Role.Customer,
            };
        });

        return Ok(result);
    }
}
