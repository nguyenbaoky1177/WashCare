using GiatUi.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Services;

public enum OrderEvent
{
    Placed, PickedUp, PickupFailed, Quoted, QuoteUpdated, QuoteApproved, QuoteRejected, Washing, Done, Delivering,
    DeliveryFailed, Completed, CancelledByCustomer, CancelledByShop, Returning, Returned, TransferReported,
    PaymentConfirmed, TransferRejected, Refunded, ComplaintOpened, ComplaintResolved, Assigned,
    CustomerRescheduled, ShopRescheduled,
}

/// <summary>
/// Ma trận sự kiện → người nhận → nội dung. Chỉ thêm bản ghi vào DbContext; người gọi SaveChanges
/// cùng với thay đổi nghiệp vụ nên thông báo và dữ liệu luôn nhất quán (transactional outbox).
/// Nội dung không chứa địa chỉ / số điện thoại vì có thể hiện trên màn hình khóa.
/// </summary>
public class Notifier(AppDbContext db)
{
    private enum To { Customer, Staff, Admins }

    private static readonly Dictionary<OrderEvent, (To Who, NotificationPriority P, string Title, string Body)> Matrix = new()
    {
        [OrderEvent.Placed] = (To.Staff, NotificationPriority.Action, "Đơn mới {code}", "Hẹn lấy đồ lúc {pickup}. Hãy nhận chuyến."),
        [OrderEvent.PickedUp] = (To.Customer, NotificationPriority.Info, "Tiệm đã lấy đồ đơn {code}", "Đồ đang được mang về tiệm để cân và kiểm tra."),
        [OrderEvent.PickupFailed] = (To.Customer, NotificationPriority.Action, "Tiệm chưa lấy được đồ đơn {code}", "{detail}"),
        [OrderEvent.Quoted] = (To.Customer, NotificationPriority.Action, "Đơn {code} chờ bạn xác nhận giá", "Tổng {total}. Tiệm chỉ giặt sau khi bạn đồng ý."),
        [OrderEvent.QuoteUpdated] = (To.Customer, NotificationPriority.Action, "Tiệm cập nhật báo giá đơn {code}", "Tổng mới {total}. Mời bạn xác nhận lại."),
        [OrderEvent.QuoteApproved] = (To.Staff, NotificationPriority.Important, "Khách đồng ý báo giá {code}", "Tổng {total}. Có thể bắt đầu giặt."),
        [OrderEvent.QuoteRejected] = (To.Staff, NotificationPriority.Action, "Khách từ chối báo giá {code}", "Cần sắp xếp trả lại đồ. {detail}"),
        [OrderEvent.Washing] = (To.Customer, NotificationPriority.Info, "Đơn {code} đang được giặt", "Tổng {total}."),
        [OrderEvent.Done] = (To.Customer, NotificationPriority.Info, "Đồ đơn {code} đã giặt xong", "Tiệm sẽ giao lúc {delivery}."),
        [OrderEvent.Delivering] = (To.Customer, NotificationPriority.Important, "Đơn {code} đang được giao", "Vui lòng để ý điện thoại."),
        [OrderEvent.DeliveryFailed] = (To.Customer, NotificationPriority.Action, "Giao đơn {code} không thành công", "Hãy chọn lại giờ giao hoặc gọi tiệm."),
        [OrderEvent.Completed] = (To.Customer, NotificationPriority.Info, "Đơn {code} đã hoàn thành", "Cảm ơn bạn! Hãy đánh giá dịch vụ."),
        [OrderEvent.CancelledByCustomer] = (To.Staff, NotificationPriority.Important, "Khách hủy đơn {code}", "{detail}"),
        [OrderEvent.CancelledByShop] = (To.Customer, NotificationPriority.Important, "Đơn {code} đã bị hủy", "{detail}"),
        [OrderEvent.Returning] = (To.Customer, NotificationPriority.Important, "Tiệm sẽ trả lại đồ đơn {code}", "{detail}"),
        [OrderEvent.Returned] = (To.Customer, NotificationPriority.Info, "Đã trả lại đồ đơn {code}", "Đơn đã đóng, không thu tiền."),
        [OrderEvent.TransferReported] = (To.Staff, NotificationPriority.Action, "Khách báo đã chuyển khoản {code}", "Kiểm tra tài khoản {total} rồi xác nhận."),
        [OrderEvent.PaymentConfirmed] = (To.Customer, NotificationPriority.Info, "Tiệm đã nhận {total} cho đơn {code}", "Cảm ơn bạn đã thanh toán."),
        [OrderEvent.TransferRejected] = (To.Customer, NotificationPriority.Action, "Tiệm chưa nhận được chuyển khoản đơn {code}", "Vui lòng kiểm tra lại hoặc gọi tiệm."),
        [OrderEvent.Refunded] = (To.Customer, NotificationPriority.Important, "Tiệm đã hoàn tiền đơn {code}", "{detail}"),
        [OrderEvent.ComplaintOpened] = (To.Admins, NotificationPriority.Action, "Khiếu nại mới đơn {code}", "{detail}"),
        [OrderEvent.ComplaintResolved] = (To.Customer, NotificationPriority.Important, "Tiệm đã xử lý khiếu nại đơn {code}", "{detail}"),
        [OrderEvent.Assigned] = (To.Staff, NotificationPriority.Action, "Bạn được phân công đơn {code}", "Lấy đồ {pickup} · Giao {delivery}."),
        [OrderEvent.CustomerRescheduled] = (To.Staff, NotificationPriority.Important, "Khách đổi lịch đơn {code}", "{detail}"),
        [OrderEvent.ShopRescheduled] = (To.Customer, NotificationPriority.Important, "Tiệm đổi lịch đơn {code}", "{detail}"),
    };

    public static string Fmt(DateTime t) => t.ToString("HH:mm dd/MM");

    /// <summary>Thêm thông báo cho sự kiện của đơn (bỏ qua chính người thực hiện).</summary>
    public async Task Order(Order o, OrderEvent e, int? actorId, string? detail = null)
    {
        var (who, priority, title, body) = Matrix[e];
        string Fill(string s) => s.Replace("{code}", o.Code).Replace("{total}", $"{o.Total:#,0}đ")
            .Replace("{pickup}", Fmt(o.PickupAt)).Replace("{delivery}", Fmt(o.DeliveryAt)).Replace("{detail}", detail ?? "").Trim();
        var recipients = who switch
        {
            To.Customer => [o.CustomerId],
            To.Admins => await ActiveIds(Role.Admin),
            // Có người phụ trách thì báo người đó; chưa có thì báo mọi nhân viên để ai đó nhận việc.
            _ => o.AssignedStaffId is { } staffId ? [staffId] : await ActiveIds(Role.Staff, Role.Admin),
        };
        // Đơn đã sang bước mới: các việc "cần xử lý" cũ của đơn này không còn đúng nữa.
        if (o.Id > 0)
        {
            var stale = await db.Notifications
                .Where(n => n.OrderId == o.Id && n.ReadAt == null && n.Priority == NotificationPriority.Action)
                .ToListAsync();
            foreach (var n in stale) n.ReadAt = DateTime.Now;
        }
        foreach (var id in recipients.Where(id => id != actorId))
            Add(id, $"order.{e}", Fill(title), Fill(body), priority, o);
    }

    public async Task<List<int>> ActiveIds(params Role[] roles) =>
        await db.Users.Where(u => u.IsActive && roles.Contains(u.Role)).Select(u => u.Id).ToListAsync();

    public void Add(int userId, string type, string title, string body, NotificationPriority priority, Order? order = null, string? dedupKey = null) =>
        db.Notifications.Add(new Notification
        {
            UserId = userId, Type = type, Title = Trim(title, 120), Body = Trim(body, 300), Priority = priority,
            OrderId = order?.Id is > 0 ? order.Id : null, Order = order?.Id is > 0 ? null : order, DedupKey = dedupKey,
        });

    private static string Trim(string s, int max) => s.Length > max ? s[..(max - 1)] + "…" : s;
}
