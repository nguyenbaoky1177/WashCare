using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

[Route("api/orders"), Authorize]
public partial class OrdersController(AppDbContext db, IWebHostEnvironment env, Notifier notifier, ILogger<OrdersController> log) : ApiBase
{
    private const int PageSize = 15;

    private const string ScalePhotoNote = "Thêm ảnh cân đồ", DeliveryFailedNote = "Giao không thành công";

    /// <summary>Ghi chú mặc định để thông báo cho khách luôn rõ ràng.</summary>
    private static string DefaultNote(OrderStatus to) => to switch
    {
        OrderStatus.Received => "Nhân viên đã lấy đồ, đang mang về tiệm để cân/đếm và kiểm tra",
        OrderStatus.Done => "Đồ đã giặt xong, tiệm sẽ giao theo giờ hẹn",
        OrderStatus.Delivering => "Nhân viên đang đi giao, vui lòng để ý điện thoại",
        OrderStatus.Completed => "Đã giao đồ cho khách",
        OrderStatus.Returned => "Đã trả lại đồ cho khách, đơn đã đóng (không thu tiền)",
        OrderStatus.Cancelled => "Đơn hàng đã hủy",
        _ => "",
    };

    private ShopSettings? shop;

    private async Task<ShopSettings> Shop() => shop ??= await db.Settings.SingleAsync();

    /// <summary>Trả về lỗi nếu thời điểm nằm ngoài giờ nhận/giao đồ của tiệm.</summary>
    private async Task<string?> CheckHours(DateTime t, string what = "Tiệm thu gom và giao đồ")
    {
        var s = await Shop();
        if (Schedule.IsClosed(t, s.ClosedDates)) return $"Tiệm nghỉ ngày {t:dd/MM/yyyy}, hãy chọn ngày khác.";
        return Schedule.InHours(t, s.OpenHour, s.CloseHour) ? null : $"{what} từ {s.OpenHour}:00 đến {s.CloseHour}:00.";
    }

    /// <summary>Giờ xử lý lâu nhất trong các dịch vụ của đơn.</summary>
    private async Task<int> ProcessingHours(Order o)
    {
        var ids = o.Items.Select(i => i.ServiceId).ToList();
        return await db.Services.Where(s => ids.Contains(s.Id)).MaxAsync(s => (int?)s.EstimatedHours) ?? 0;
    }

    private Task Notify(Order o, OrderEvent e, string? detail = null) => notifier.Order(o, e, User.Id(), detail);

    /// <summary>Sự kiện thông báo tương ứng với một bước chuyển trạng thái thông thường.</summary>
    private OrderEvent? EventFor(OrderStatus from, OrderStatus to) => to switch
    {
        OrderStatus.Received => OrderEvent.PickedUp,
        OrderStatus.Washing => OrderEvent.Washing,
        OrderStatus.Done => from == OrderStatus.Delivering ? OrderEvent.DeliveryFailed : OrderEvent.Done,
        OrderStatus.Delivering => OrderEvent.Delivering,
        OrderStatus.Completed => OrderEvent.Completed,
        OrderStatus.Cancelled => User.IsStaff() ? OrderEvent.CancelledByShop : OrderEvent.CancelledByCustomer,
        OrderStatus.Returning => OrderEvent.Returning,
        OrderStatus.Returned => OrderEvent.Returned,
        _ => null,
    };

    /// <summary>Kiểm tra xung đột đồng thời end-to-end từ client qua header If-Match (RowVersion Base64).</summary>
    private void ApplyRowVersion(Order o)
    {
        var raw = Request.Headers.IfMatch.ToString().Trim('"');
        if (string.IsNullOrEmpty(raw)) return;
        try { db.Entry(o).Property(x => x.RowVersion).OriginalValue = Convert.FromBase64String(raw); }
        catch (FormatException) { }
    }

    private IActionResult Missing() => NotFound(new { message = "Không tìm thấy đơn hàng." });

    /// <summary>Khách chỉ truy cập được đơn của mình; nhân viên/admin xem mọi đơn.</summary>
    private Task<Order?> Find(int id)
    {
        var userId = User.Id();
        var staff = User.IsStaff();
        return db.Orders.Include(o => o.Items).Include(o => o.History)
            .FirstOrDefaultAsync(o => o.Id == id && (staff || o.CustomerId == userId));
    }

    private async Task<string> MyName() => (await db.Users.FindAsync(User.Id()))!.FullName;

    private async Task AddHistory(Order o, string note)
    {
        var userId = User.Id();
        var me = (await db.Users.FindAsync(userId))!;
        // Ghi chú ghép từ lý do của người dùng có thể dài hơn cột (300): cắt để thao tác vẫn lưu được.
        if (note.Length > 300) note = note[..299] + "…";
        o.History.Add(new OrderHistory { Status = o.Status, Note = note, ChangedBy = me.FullName, ChangedByUserId = userId });
        // Luôn ghi lại dòng Order để RowVersion chặn hai người sửa cùng lúc.
        if (o.Id != 0) db.Entry(o).Property(x => x.Status).IsModified = true;
    }

    /// <summary>Nhóm "việc cần làm" cho nhân viên / chủ tiệm (dùng cho bộ lọc nhanh và bảng điều khiển).</summary>
    private static IQueryable<Order> Need(IQueryable<Order> q, string need, DateTime now) => need switch
    {
        "unassigned" => q.Where(o => o.AssignedStaffId == null && (o.Status == OrderStatus.Pending || o.Status == OrderStatus.Done || o.Status == OrderStatus.Returning)),
        "overdue" => q.Where(o => (o.Status == OrderStatus.Pending && o.PickupAt < now)
            || (o.Status == OrderStatus.Returning && (o.ReturnAt ?? o.DeliveryAt) < now)
            || (o.Status != OrderStatus.Pending && o.Status != OrderStatus.Returning && o.Status != OrderStatus.Completed
                && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.DeliveryAt < now)),
        "transfer" => q.Where(o => o.PaymentStatus == PaymentStatus.PendingConfirm),
        "quote" => q.Where(o => o.Status == OrderStatus.Quoted),
        "weigh" => q.Where(o => o.Status == OrderStatus.Received),
        "complaint" => q.Where(o => o.ComplaintStatus == "Open"),
        _ => q,
    };

    private static readonly string[] NeedKeys = ["unassigned", "overdue", "weigh", "quote", "transfer", "complaint"];

    /// <summary>Số đơn trong từng nhóm việc cần làm.</summary>
    [HttpGet("attention"), Authorize(Roles = "Staff,Admin")]
    public async Task<Dictionary<string, int>> Attention()
    {
        var now = DateTime.Now;
        var result = new Dictionary<string, int>();
        foreach (var k in NeedKeys) result[k] = await Need(db.Orders.AsNoTracking(), k, now).CountAsync();
        var me = User.Id();
        result["mine"] = await db.Orders.CountAsync(o => o.AssignedStaffId == me && o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned);
        return result;
    }

    [HttpGet]
    public async Task<object> List(OrderStatus? status, PaymentStatus? payment, string? q, string? need, int page = 1)
    {
        var query = db.Orders.AsNoTracking();
        if (!User.IsStaff()) { var id = User.Id(); query = query.Where(o => o.CustomerId == id); }
        else if (need == "mine") { var me = User.Id(); query = query.Where(o => o.AssignedStaffId == me && o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned); }
        else if (!string.IsNullOrEmpty(need)) query = Need(query, need, DateTime.Now);
        var counts = await query.GroupBy(o => o.Status).Select(g => new { g.Key, N = g.Count() }).ToListAsync();
        if (status != null) query = query.Where(o => o.Status == status);
        if (payment != null) query = query.Where(o => o.PaymentStatus == payment);
        if (!string.IsNullOrWhiteSpace(q))
        {
            q = q.Trim();
            var code = q.StartsWith("GU", StringComparison.OrdinalIgnoreCase) && int.TryParse(q[2..], out var n) ? n : -1;
            query = query.Where(o => o.Id == code || o.Phone.Contains(q) || o.ContactName.Contains(q));
        }
        var total = await query.CountAsync();
        var items = await query.Include(o => o.Items).OrderByDescending(o => o.CreatedAt).ThenByDescending(o => o.Id)
            .Skip((Math.Clamp(page, 1, 100_000) - 1) * PageSize).Take(PageSize).ToListAsync();
        return new { total, pageSize = PageSize, counts = counts.ToDictionary(c => c.Key.ToString(), c => c.N), items = items.Select(OrderViews.Summary) };
    }

    /// <summary>Đơn đang xử lý của khách (hiển thị ngay trên trang chủ, ưu tiên đơn đang chờ xác nhận giá).</summary>
    [HttpGet("active"), Authorize(Roles = "Customer")]
    public async Task<object> Active()
    {
        var id = User.Id();
        var active = db.Orders.AsNoTracking().Include(o => o.Items)
            .Where(o => o.CustomerId == id && o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned);
        // Lấy riêng hai nhóm để nhiều đơn chờ duyệt giá không che mất đơn đang chạy trên trang chủ.
        // shortcut: mỗi nhóm tối đa 20 đơn nên số đếm dừng ở 20; khách thật hiếm khi có nhiều vậy, cần thì trả thêm tổng đếm.
        var quoted = await active.Where(o => o.Status == OrderStatus.Quoted).OrderByDescending(o => o.CreatedAt).Take(20).ToListAsync();
        var running = await active.Where(o => o.Status != OrderStatus.Quoted).OrderByDescending(o => o.CreatedAt).Take(20).ToListAsync();
        var orders = quoted.Concat(running);
        return orders.Select(OrderViews.Summary);
    }

    /// <summary>Đơn cần đi lấy, chờ cân tại tiệm và cần đi giao.</summary>
    [HttpGet("trips"), Authorize(Roles = "Staff,Admin")]
    public async Task<object> Trips()
    {
        OrderStatus[] open = [OrderStatus.Pending, OrderStatus.Received, OrderStatus.Quoted, OrderStatus.Done, OrderStatus.Delivering, OrderStatus.Returning];
        var orders = await db.Orders.AsNoTracking().Include(o => o.Items).Where(o => open.Contains(o.Status)).ToListAsync();
        var failed = await db.OrderHistories.Where(h => h.Status == OrderStatus.Done && h.Note.StartsWith(DeliveryFailedNote)
            && db.Orders.Any(o => o.Id == h.OrderId && o.Status == OrderStatus.Done)).Select(h => h.OrderId).ToListAsync();
        return orders.Select(o => new
        {
            o.Id, o.Code, o.ContactName, o.Phone, o.Address, o.PickupAt, o.DeliveryAt, o.ReturnAt, o.Note, o.Total, o.Status, o.PaymentStatus,
            o.IsWalkIn, o.PickupFailCount, o.DeliveryFailCount, o.AssignedStaffId, o.AssignedStaffName,
            NeedsWeighing = OrderFlow.NeedsWeighing(o),
            IsOverdue = OrderFlow.IsOverdue(o, DateTime.Now),
            EstimatedKg = o.Items.Where(i => i.Unit == "kg").Sum(i => i.Quantity),
            EstimatedPieces = o.Items.Where(i => i.Unit != "kg").Sum(i => i.Quantity),
            Services = string.Join(", ", o.Items.Select(i => i.ServiceName)),
            // Lần giao trước không thành công: hiện nhãn "Giao lại" cho người đi giao.
            Redeliver = failed.Contains(o.Id) || (o.Status == OrderStatus.Done && o.DeliveryFailCount > 0),
        });
    }

    /// <summary>Xem ảnh riêng tư của đơn hàng (ảnh cân / ảnh bàn giao), kiểm tra quyền theo chủ đơn hoặc nhân viên.</summary>
    [HttpGet("{id:int}/photo/{kind}")]
    public async Task<IActionResult> GetPhoto(int id, string kind)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        var stored = kind switch
        {
            "scale" => o.ScalePhotoUrl,
            "delivery" => o.DeliveryPhotoUrl,
            _ => "",
        };
        var path = Uploads.ResolvePath(stored, env.ContentRootPath);
        if (path is null || !System.IO.File.Exists(path)) return NotFound(new { message = "Không tìm thấy ảnh." });
        return PhysicalFile(path, Uploads.ContentType(path));
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Get(int id) => await Find(id) is { } o ? Ok(OrderViews.Detail(o)) : Missing();
}
