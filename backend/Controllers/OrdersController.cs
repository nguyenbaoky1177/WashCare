using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class ItemRequest
{
    public int ServiceId { get; set; }
    public decimal Quantity { get; set; }
}

public class CreateOrderRequest
{
    [Required(ErrorMessage = "Nhập tên người liên hệ."), StringLength(100)] public string ContactName { get; set; } = "";
    [Required(ErrorMessage = "Nhập số điện thoại."), RegularExpression(Rules.Phone, ErrorMessage = Rules.PhoneError)] public string Phone { get; set; } = "";
    [Required(ErrorMessage = "Nhập địa chỉ thu gom."), StringLength(250)] public string Address { get; set; } = "";
    public DateTime PickupAt { get; set; }
    public DateTime DeliveryAt { get; set; }
    [StringLength(500)] public string? Note { get; set; }
    public PaymentMethod PaymentMethod { get; set; }
    [Required, MinLength(1, ErrorMessage = "Chọn ít nhất một dịch vụ."), MaxLength(20)] public List<ItemRequest> Items { get; set; } = [];
}

public class StatusRequest
{
    public OrderStatus Status { get; set; }
    [StringLength(250)] public string? Note { get; set; }
}

public class DecisionRequest
{
    public bool Approve { get; set; }
    [StringLength(200)] public string? Note { get; set; }
    /// <summary>Số tiền báo giá người bấm đang nhìn thấy: tiệm vừa sửa báo giá thì không đồng ý nhầm giá mới.</summary>
    public decimal Amount { get; set; }
    /// <summary>Thời điểm dự kiến mang trả lại đồ nếu khách không đồng ý báo giá.</summary>
    public DateTime? ReturnAt { get; set; }
}

public class ReturnTimeRequest
{
    public DateTime ReturnAt { get; set; }
}

public class ReviewRequest
{
    [Range(1, 5, ErrorMessage = "Đánh giá từ 1 đến 5 sao.")] public int Rating { get; set; }
    [StringLength(500)] public string? Note { get; set; }
}

public class ComplaintRequest
{
    [Required(ErrorMessage = "Chọn loại sự cố."), StringLength(50)] public string Type { get; set; } = "";
    [Required(ErrorMessage = "Mô tả chi tiết sự cố."), StringLength(500)] public string Note { get; set; } = "";
}

public class ResolveComplaintRequest
{
    [Required(ErrorMessage = "Nhập phương án xử lý / bồi hoàn."), StringLength(500)] public string Resolution { get; set; } = "";
    [Range(0, 50_000_000, ErrorMessage = "Số tiền bồi hoàn không hợp lệ.")] public decimal CompensationAmount { get; set; }
}

public class WalkInOrderRequest
{
    [Required(ErrorMessage = "Nhập tên khách hàng."), StringLength(100)] public string ContactName { get; set; } = "";
    [Required(ErrorMessage = "Nhập số điện thoại."), RegularExpression(Rules.Phone, ErrorMessage = Rules.PhoneError)] public string Phone { get; set; } = "";
    [StringLength(250)] public string? Address { get; set; }
    public DateTime DeliveryAt { get; set; }
    [StringLength(500)] public string? Note { get; set; }
    public PaymentMethod PaymentMethod { get; set; }
    public bool PaidNow { get; set; }
    [Required, MinLength(1, ErrorMessage = "Chọn ít nhất một dịch vụ."), MaxLength(20)] public List<ItemRequest> Items { get; set; } = [];
}

public class RescheduleFailRequest
{
    [Required(ErrorMessage = "Nhập lý do."), StringLength(200)] public string Note { get; set; } = "";
    public DateTime? NextAt { get; set; }
}

public class OverrideRequest
{
    public OrderStatus? Status { get; set; }
    public bool ResetPayment { get; set; }
    [Required(ErrorMessage = "Bắt buộc nhập lý do hoàn tác."), StringLength(250)] public string Reason { get; set; } = "";
}

public class RefundRequest
{
    [Range(1000, 50_000_000, ErrorMessage = "Số tiền hoàn từ 1.000đ trở lên.")] public decimal Amount { get; set; }
    [Required(ErrorMessage = "Nhập lý do hoàn tiền."), StringLength(300)] public string Note { get; set; } = "";
}

public class NoteRequest
{
    [Required(ErrorMessage = "Nhập lý do."), StringLength(200)] public string Note { get; set; } = "";
}

public class DeliveryRequest
{
    public DateTime DeliveryAt { get; set; }
}

public class PaymentRequest
{
    public PaymentStatus Status { get; set; }
    public PaymentMethod Method { get; set; }
    /// <summary>Số tiền người xác nhận đang nhìn thấy.</summary>
    public decimal Amount { get; set; }
}

public class CompleteCashRequest
{
    public decimal Amount { get; set; }
}

public class BatchStatusRequest
{
    [Required, MinLength(1, ErrorMessage = "Chọn ít nhất 1 đơn hàng."), MaxLength(50)] public List<int> OrderIds { get; set; } = [];
    public OrderStatus Status { get; set; }
    [StringLength(250)] public string? Note { get; set; }
}

public class PickupRequest
{
    public DateTime PickupAt { get; set; }
    /// <summary>Bỏ trống: giờ giao dời theo cùng khoảng với giờ lấy.</summary>
    public DateTime? DeliveryAt { get; set; }
}

[Route("api/orders"), Authorize]
public class OrdersController(AppDbContext db, IWebHostEnvironment env, Notifier notifier) : ApiBase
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
        var ok = t.Hour >= s.OpenHour && (t.Hour < s.CloseHour || (t.Hour == s.CloseHour && t.Minute == 0 && t.Second == 0));
        return ok ? null : $"{what} từ {s.OpenHour}:00 đến {s.CloseHour}:00.";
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

    private static bool IsOverdue(Order o)
    {
        var now = DateTime.Now;
        return o.Status switch
        {
            OrderStatus.Pending => o.PickupAt < now,
            OrderStatus.Returning => (o.ReturnAt ?? o.DeliveryAt) < now,
            OrderStatus.Completed or OrderStatus.Cancelled or OrderStatus.Returned => false,
            _ => o.DeliveryAt < now,
        };
    }

    private static object Summary(Order o) => new
    {
        o.Id, o.Code, o.ContactName, o.Phone, o.Address, o.PickupAt, o.DeliveryAt, o.ReturnAt, o.CreatedAt, o.Total,
        o.Status, o.PaymentStatus, o.PaymentMethod, o.Note, o.IsWalkIn, o.PickupFailCount, o.DeliveryFailCount,
        o.AssignedStaffId, o.AssignedStaffName,
        o.Rating, o.ComplaintStatus, o.RefundAmount, IsOverdue = IsOverdue(o),
        Services = string.Join(", ", o.Items.Select(i => i.ServiceName)),
    };

    private static string PhotoUrl(int orderId, string kind, string stored) =>
        string.IsNullOrWhiteSpace(stored) ? ""
        : stored.StartsWith(Uploads.PrivatePrefix) ? $"/api/orders/{orderId}/photo/{kind}?v={Uri.EscapeDataString(stored[Uploads.PrivatePrefix.Length..])}"
        : stored;

    private static object Detail(Order o) => new
    {
        o.Id, o.Code, o.ContactName, o.Phone, o.Address, o.PickupAt, o.DeliveryAt, o.ReturnAt, o.CreatedAt, o.Note,
        o.Subtotal, o.ShippingFee, o.LoyaltyDiscount, o.LoyaltyNote, o.Total,
        o.Status, o.PaymentStatus, o.PaymentMethod, o.PaidAt, o.IsWalkIn, o.PickupFailCount, o.DeliveryFailCount,
        o.AssignedStaffId, o.AssignedStaffName,
        o.WeighedAt, o.ItemCount,
        ScalePhotoUrl = PhotoUrl(o.Id, "scale", o.ScalePhotoUrl),
        DeliveryPhotoUrl = PhotoUrl(o.Id, "delivery", o.DeliveryPhotoUrl),
        NeedsWeighing = OrderFlow.NeedsWeighing(o),
        NextStatus = OrderFlow.Next(o.Status),
        CanEditItems = OrderFlow.CanEditItems(o),
        IsOverdue = IsOverdue(o),
        RowVersion = o.RowVersion.Length > 0 ? Convert.ToBase64String(o.RowVersion) : "",
        o.Rating, o.ReviewNote, o.ReviewedAt,
        o.ComplaintType, o.ComplaintNote, o.ComplaintStatus, o.ComplaintResolution, o.CompensationAmount, o.ComplaintAt, o.ComplaintResolvedAt,
        o.RefundAmount, o.RefundNote, o.RefundedAt,
        Items = o.Items.Select(i => new { i.Id, i.ServiceId, i.ServiceName, i.Unit, i.UnitPrice, i.Quantity, i.EstimatedQuantity }),
        History = o.History.OrderBy(h => h.At).ThenBy(h => h.Id).Select(h => new { h.Status, h.Note, h.ChangedBy, h.At }),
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

    private async Task AddHistory(Order o, string note)
    {
        var userId = User.Id();
        var me = (await db.Users.FindAsync(userId))!;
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
        return new { total, pageSize = PageSize, counts = counts.ToDictionary(c => c.Key.ToString(), c => c.N), items = items.Select(Summary) };
    }

    /// <summary>Đơn đang xử lý của khách (hiển thị ngay trên trang chủ, ưu tiên đơn đang chờ xác nhận giá).</summary>
    [HttpGet("active"), Authorize(Roles = "Customer")]
    public async Task<object> Active()
    {
        var id = User.Id();
        var orders = await db.Orders.AsNoTracking().Include(o => o.Items)
            .Where(o => o.CustomerId == id && o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned)
            .OrderByDescending(o => o.Status == OrderStatus.Quoted)
            .ThenByDescending(o => o.CreatedAt)
            .Take(5).ToListAsync();
        return orders.Select(Summary);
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
            IsOverdue = IsOverdue(o),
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
    public async Task<IActionResult> Get(int id) => await Find(id) is { } o ? Ok(Detail(o)) : Missing();

    [HttpPost, Authorize(Roles = "Customer")]
    public async Task<IActionResult> Create(CreateOrderRequest r)
    {
        var userId = User.Id();
        var idemKey = Request.Headers["Idempotency-Key"].ToString().Trim();
        if (idemKey.Length > 64) return Fail("Idempotency-Key quá dài.");
        if (!string.IsNullOrEmpty(idemKey))
        {
            var existing = await db.Orders.Include(o => o.Items).Include(o => o.History)
                .FirstOrDefaultAsync(o => o.CustomerId == userId && o.IdempotencyKey == idemKey);
            if (existing is not null) return Ok(Detail(existing));
        }

        var now = DateTime.Now;
        // Nhân viên cần thời gian di chuyển đến lấy đồ.
        if (r.PickupAt < now.AddHours(1)) return Fail("Giờ thu gom phải sau hiện tại ít nhất 1 giờ.");
        if (r.PickupAt > now.AddDays(30)) return Fail("Chỉ đặt lịch trước tối đa 30 ngày.");
        if ((await CheckHours(r.PickupAt) ?? await CheckHours(r.DeliveryAt)) is { } hourError) return Fail(hourError);
        if (r.Items.Select(i => i.ServiceId).Distinct().Count() != r.Items.Count) return Fail("Dịch vụ bị trùng trong đơn.");

        var ids = r.Items.Select(i => i.ServiceId).ToList();
        var services = await db.Services.Where(s => ids.Contains(s.Id) && s.IsActive).ToDictionaryAsync(s => s.Id);
        if (services.Count != ids.Count) return Fail("Có dịch vụ không còn được cung cấp, hãy chọn lại.");

        var hours = services.Values.Max(s => s.EstimatedHours);
        if (r.DeliveryAt < r.PickupAt.AddHours(hours)) return Fail($"Các dịch vụ đã chọn cần ít nhất {hours} giờ, hãy chọn giờ giao muộn hơn.");
        if (r.DeliveryAt > r.PickupAt.AddDays(30)) return Fail("Giờ giao không quá 30 ngày sau giờ thu gom.");

        var order = new Order
        {
            CustomerId = userId, ContactName = r.ContactName.Trim(), Phone = r.Phone, Address = r.Address.Trim(),
            PickupAt = r.PickupAt, DeliveryAt = r.DeliveryAt, Note = r.Note?.Trim() ?? "", PaymentMethod = r.PaymentMethod,
            IdempotencyKey = string.IsNullOrEmpty(idemKey) ? null : idemKey,
        };
        // Giá luôn lấy từ máy chủ, không tin giá gửi từ trình duyệt.
        foreach (var item in r.Items)
        {
            var s = services[item.ServiceId];
            if (Pricing.CheckQuantity(s.Unit, item.Quantity) is { } error) return Fail($"{s.Name}: {error}");
            order.Items.Add(new OrderItem { ServiceId = s.Id, ServiceName = s.Name, Unit = s.Unit, UnitPrice = s.Price, Quantity = item.Quantity, EstimatedQuantity = item.Quantity });
        }
        var settings = await Shop();
        (order.AppliedShippingFee, order.AppliedFreeShipFrom) = (settings.ShippingFee, settings.FreeShipFrom);
        // Áp dụng ưu đãi khách hàng thân thiết nếu đã đạt mốc đơn hoàn thành.
        if (settings.LoyaltyEveryOrders > 0 && settings.LoyaltyDiscountAmount > 0)
        {
            var completed = await db.Orders.CountAsync(o => o.CustomerId == userId && o.Status == OrderStatus.Completed);
            var usedRewards = await db.Orders.CountAsync(o => o.CustomerId == userId && o.LoyaltyDiscount > 0 && o.Status != OrderStatus.Cancelled);
            if (completed >= (usedRewards + 1) * settings.LoyaltyEveryOrders)
            {
                order.LoyaltyDiscount = settings.LoyaltyDiscountAmount;
                order.LoyaltyNote = $"Ưu đãi khách thân thiết (đạt {completed} đơn hoàn thành: giảm {settings.LoyaltyDiscountAmount:#,0}đ)";
            }
        }
        Pricing.Apply(order, settings);
        await AddHistory(order, "Đặt đơn online");
        db.Orders.Add(order);
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException) when (order.IdempotencyKey != null)
        {
            // Hai request cùng khóa gửi đồng thời: unique index chặn bản thứ hai, trả lại đơn đã tạo.
            db.ChangeTracker.Clear();
            var existing = await db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.History)
                .FirstOrDefaultAsync(o => o.CustomerId == userId && o.IdempotencyKey == order.IdempotencyKey);
            if (existing is null) throw;
            return Ok(Detail(existing));
        }
        // Báo tiệm sau khi đơn đã có mã; lỗi ở bước này không làm hỏng đơn đã đặt.
        try { await Notify(order, OrderEvent.Placed); await db.SaveChangesAsync(); }
        catch (DbUpdateException) { db.ChangeTracker.Clear(); }
        return Ok(Detail(order));
    }

    [HttpPost("{id:int}/status"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> SetStatus(int id, StatusRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        // Các bước này có thao tác riêng: báo giá, khách xác nhận, giao không thành công, hủy.
        if (r.Status == OrderStatus.Quoted) return Fail("Hãy nhập kết quả cân/đếm để gửi báo giá cho khách.");
        if (r.Status == OrderStatus.Washing) return Fail("Chỉ bắt đầu giặt sau khi khách đồng ý báo giá.");
        if (r.Status == OrderStatus.Returning || (r.Status == OrderStatus.Done && o.Status == OrderStatus.Delivering)
            || r.Status == OrderStatus.Cancelled || (r.Status == OrderStatus.Returned && o.Status != OrderStatus.Returning))
            return Fail("Trạng thái không hợp lệ (đơn có thể vừa được người khác cập nhật). Hãy tải lại.");
        return await ChangeStatus(o, r.Status, r.Note);
    }

    /// <summary>Cập nhật trạng thái hàng loạt (gom tuyến lấy/giao) trong một transaction duy nhất.</summary>
    [HttpPost("batch-status"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> BatchStatus(BatchStatusRequest r)
    {
        if (r.Status is not (OrderStatus.Received or OrderStatus.Delivering or OrderStatus.Done or OrderStatus.Returned))
            return Fail("Chỉ hỗ trợ cập nhật hàng loạt cho bước Đã lấy đồ, Đã giặt xong, Đang giao hoặc Đã trả đồ.");
        var ids = r.OrderIds.Distinct().ToList();
        if (ids.Count == 0) return Fail("Chọn ít nhất 1 đơn hàng.");

        await using var tx = await db.Database.BeginTransactionAsync();
        var orders = await db.Orders.Include(o => o.Items).Include(o => o.History)
            .Where(o => ids.Contains(o.Id)).ToListAsync();
        if (orders.Count != ids.Count)
            return Fail("Có đơn hàng không tồn tại, vui lòng tải lại danh sách.");

        foreach (var o in orders)
        {
            // Giao không thành công phải đi qua delivery-failed để ghi lý do và đếm số lần.
            if (r.Status == OrderStatus.Done && o.Status == OrderStatus.Delivering)
                return Fail($"{o.Code}: Đơn đang giao, hãy dùng \"Giao không thành công\" để ghi lý do.");
            if (OrderFlow.CheckTransition(o, r.Status) is { } err)
                return Fail($"{o.Code}: {err}");
            var from = o.Status;
            o.Status = r.Status;
            await AddHistory(o, string.IsNullOrWhiteSpace(r.Note) ? DefaultNote(r.Status) : r.Note.Trim());
            if (EventFor(from, r.Status) is { } e) await Notify(o, e);
        }
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        return Ok(new { updated = orders.Count, orderIds = orders.Select(o => o.Id) });
    }

    /// <summary>Chưa lấy đồ thì hủy luôn; đồ đã ở tiệm (chưa giặt) thì chuyển sang trả lại đồ.</summary>
    [HttpPost("{id:int}/cancel")]
    public async Task<IActionResult> Cancel(int id, [FromQuery] string? reason = null, [FromQuery] DateTime? returnAt = null)
    {
        reason = reason?.Trim();
        if (reason?.Length > 200) return Fail("Lý do tối đa 200 ký tự.");
        var o = await Find(id);
        if (o is null) return Missing();
        var staff = User.IsStaff();
        if (!staff && o.Status != OrderStatus.Pending) return Fail("Tiệm đã lấy đồ, bạn có thể từ chối khi tiệm gửi báo giá hoặc gọi tiệm.");
        var why = string.IsNullOrEmpty(reason) ? "" : $": {reason}";
        if (o.Status == OrderStatus.Pending) return await ChangeStatus(o, OrderStatus.Cancelled, (staff ? "Tiệm hủy đơn" : "Khách hủy đơn") + why);
        var when = returnAt ?? DateTime.Now.AddHours(1);
        o.ReturnAt = when;
        return await ChangeStatus(o, OrderStatus.Returning, $"Tiệm không nhận giặt đơn này{why}. Dự kiến trả lại đồ lúc {when:HH:mm dd/MM/yyyy}");
    }

    /// <summary>Khách đồng ý hoặc từ chối báo giá; nhân viên ghi thay khi khách trả lời qua điện thoại.</summary>
    [HttpPost("{id:int}/decision")]
    public async Task<IActionResult> Decision(int id, DecisionRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Quoted) return Fail("Đơn không ở bước chờ xác nhận báo giá (có thể vừa được cập nhật). Hãy tải lại.");
        if (r.Amount != o.Total) return Fail($"Tiệm vừa cập nhật báo giá thành {o.Total:#,0}đ, vui lòng xem lại trước khi xác nhận.");
        var phone = User.IsStaff() ? " (qua điện thoại)" : "";
        var why = string.IsNullOrWhiteSpace(r.Note) ? "" : $": {r.Note.Trim()}";
        if (r.Approve)
        {
            await Notify(o, OrderEvent.QuoteApproved);
            return await ChangeStatus(o, OrderStatus.Washing, $"Khách đồng ý báo giá {o.Total:#,0}đ{phone}. Tiệm bắt đầu giặt");
        }
        var when = r.ReturnAt ?? DateTime.Now.AddHours(1);
        if (when < DateTime.Now.AddMinutes(15) || when > DateTime.Now.AddDays(14))
            return Fail("Thời gian trả lại đồ phải từ 15 phút tới 14 ngày tới.");
        o.ReturnAt = when;
        await Notify(o, OrderEvent.QuoteRejected, $"Hẹn trả lúc {Notifier.Fmt(when)}{why}");
        return await ChangeStatus(o, OrderStatus.Returning, $"Khách không đồng ý báo giá{phone}{why}. Dự kiến trả lại đồ lúc {when:HH:mm dd/MM/yyyy}");
    }

    /// <summary>Cập nhật thời điểm dự kiến trả lại đồ khi đơn đang ở trạng thái Đang trả đồ.</summary>
    [HttpPut("{id:int}/return-time")]
    public async Task<IActionResult> SetReturnTime(int id, ReturnTimeRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Returning) return Fail("Chỉ hẹn giờ trả đồ khi đơn đang ở bước Đang trả đồ.");
        var now = DateTime.Now;
        if (r.ReturnAt < now.AddMinutes(15) || r.ReturnAt > now.AddDays(14))
            return Fail("Thời gian trả đồ phải từ 15 phút đến 14 ngày tới.");
        ApplyRowVersion(o);
        o.ReturnAt = r.ReturnAt;
        await AddHistory(o, $"Hẹn trả lại đồ lúc {r.ReturnAt:HH:mm dd/MM/yyyy}");
        await Notify(o, User.IsStaff() ? OrderEvent.ShopRescheduled : OrderEvent.CustomerRescheduled, $"Trả lại đồ lúc {Notifier.Fmt(r.ReturnAt)}.");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Không giao được (khách vắng nhà, không nghe máy...): đơn quay về chờ giao lại.</summary>
    [HttpPost("{id:int}/delivery-failed"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> DeliveryFailed(int id, NoteRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Delivering) return Fail("Đơn không ở bước đang giao. Hãy tải lại.");
        o.DeliveryFailCount++;
        return await ChangeStatus(o, OrderStatus.Done, $"{DeliveryFailedNote} (lần {o.DeliveryFailCount}): {r.Note.Trim()}. Vui lòng chọn lại giờ giao hoặc gọi tiệm");
    }

    /// <summary>Đổi giờ giao trả (khách tự đổi hoặc nhân viên đổi sau khi gọi khách).</summary>
    [HttpPut("{id:int}/delivery")]
    public async Task<IActionResult> Reschedule(int id, DeliveryRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status is not (OrderStatus.Quoted or OrderStatus.Washing or OrderStatus.Done)) return Fail("Chỉ đổi giờ giao khi đơn chưa đi giao.");
        var now = DateTime.Now;
        if (r.DeliveryAt <= now.AddHours(1)) return Fail("Giờ giao phải sau hiện tại ít nhất 1 giờ.");
        if (o.Status != OrderStatus.Done)
        {
            // Chưa giặt xong: phải đủ thời gian xử lý kể từ lúc bắt đầu giặt (hoặc từ bây giờ nếu chưa giặt).
            var hours = await ProcessingHours(o);
            var start = o.Status == OrderStatus.Washing ? o.History.Where(h => h.Status == OrderStatus.Washing).Min(h => (DateTime?)h.At) ?? now : now;
            var earliest = start.AddHours(hours);
            if (r.DeliveryAt < earliest) return Fail($"Đồ cần khoảng {hours} giờ để xử lý, hãy chọn giờ giao từ {earliest:HH:mm dd/MM} trở đi.");
        }
        if (r.DeliveryAt > now.AddDays(30)) return Fail("Giờ giao không quá 30 ngày tới.");
        if (await CheckHours(r.DeliveryAt, "Tiệm giao đồ") is { } hourError) return Fail(hourError);
        ApplyRowVersion(o);
        o.DeliveryAt = r.DeliveryAt;
        await AddHistory(o, $"Hẹn giao lúc {r.DeliveryAt:HH:mm dd/MM/yyyy}");
        await Notify(o, User.IsStaff() ? OrderEvent.ShopRescheduled : OrderEvent.CustomerRescheduled, $"Giao đồ lúc {Notifier.Fmt(r.DeliveryAt)}.");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Đổi giờ lấy đồ khi tiệm chưa lấy (khách tự đổi hoặc nhân viên đổi sau khi gọi khách); kiểm tra lại giờ giao.</summary>
    [HttpPut("{id:int}/pickup")]
    public async Task<IActionResult> ReschedulePickup(int id, PickupRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Pending) return Fail("Tiệm đã lấy đồ, không thể đổi giờ lấy nữa.");
        var now = DateTime.Now;
        if (r.PickupAt < now.AddHours(1)) return Fail("Giờ thu gom phải sau hiện tại ít nhất 1 giờ.");
        if (r.PickupAt > now.AddDays(30)) return Fail("Chỉ đặt lịch trước tối đa 30 ngày.");
        var delivery = r.DeliveryAt ?? o.DeliveryAt.Add(r.PickupAt - o.PickupAt);
        if (await CheckHours(r.PickupAt) is { } e1) return Fail(e1);
        var hours = await ProcessingHours(o);
        if (delivery < r.PickupAt.AddHours(hours))
            return Fail($"Các dịch vụ cần ít nhất {hours} giờ, hãy chọn giờ giao từ {r.PickupAt.AddHours(hours):HH:mm dd/MM} trở đi.");
        if (delivery > r.PickupAt.AddDays(30)) return Fail("Giờ giao không quá 30 ngày sau giờ thu gom.");
        if (await CheckHours(delivery) is { } e2) return Fail(r.DeliveryAt is null ? $"Giờ giao dời theo sẽ là {delivery:HH:mm dd/MM}, ngoài giờ tiệm. Hãy chọn giờ giao khác." : e2);
        ApplyRowVersion(o);
        (o.PickupAt, o.DeliveryAt) = (r.PickupAt, delivery);
        var text = $"Đổi lịch: lấy đồ {r.PickupAt:HH:mm dd/MM/yyyy}, giao {delivery:HH:mm dd/MM/yyyy}";
        await AddHistory(o, text);
        await Notify(o, User.IsStaff() ? OrderEvent.ShopRescheduled : OrderEvent.CustomerRescheduled, $"Lấy đồ {Notifier.Fmt(r.PickupAt)}, giao {Notifier.Fmt(delivery)}.");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    private async Task<IActionResult> ChangeStatus(Order o, OrderStatus to, string? note)
    {
        if (OrderFlow.CheckTransition(o, to) is { } error) return Fail(error);
        ApplyRowVersion(o);
        var from = o.Status;
        o.Status = to;
        var text = string.IsNullOrWhiteSpace(note) ? DefaultNote(to) : note.Trim();
        await AddHistory(o, text);
        if (EventFor(from, to) is { } e) await Notify(o, e, text);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Nhân viên cập nhật số lượng. Khi đồ đã ở tiệm đây là bước cân/đếm thực tế và gửi báo giá cho khách.</summary>
    [HttpPut("{id:int}/items"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> UpdateItems(int id, List<ItemRequest> items, [FromQuery] string? inspection = null, [FromQuery] int? itemCount = null)
    {
        inspection = inspection?.Trim();
        if (inspection?.Length > 250) return Fail("Ghi chú kiểm tra tối đa 250 ký tự.");
        if (itemCount is < 1 or > 500) return Fail("Tổng số món từ 1 đến 500.");
        var o = await Find(id);
        if (o is null) return Missing();
        if (!OrderFlow.CanEditItems(o)) return Fail("Chỉ sửa số lượng khi đơn chưa giặt và chưa thanh toán.");
        ApplyRowVersion(o);
        var weighing = OrderFlow.AtShopBeforeWash(o);
        if (weighing && o.Items.Any(i => i.Unit == "kg" && items.All(r => r.ServiceId != i.ServiceId)))
            return Fail("Hãy nhập khối lượng cho tất cả dịch vụ tính theo kg.");
        var changes = new List<string>();
        foreach (var r in items)
        {
            var item = o.Items.FirstOrDefault(i => i.ServiceId == r.ServiceId);
            if (item is null) return Fail("Dịch vụ không thuộc đơn này.");
            if (Pricing.CheckQuantity(item.Unit, r.Quantity) is { } error) return Fail($"{item.ServiceName}: {error}");
            if (item.Quantity != r.Quantity) changes.Add($"{item.ServiceName} {item.Quantity:0.#} → {r.Quantity:0.#} {item.Unit}");
            item.Quantity = r.Quantity;
        }
        if (itemCount != null) o.ItemCount = itemCount;
        var settings = await Shop();
        Pricing.Apply(o, o.AppliedShippingFee ?? settings.ShippingFee, o.AppliedFreeShipFrom ?? settings.FreeShipFrom);
        // Không có dịch vụ theo kg và đếm đúng như khách đặt: giá không đổi so với lúc khách đặt nên giặt luôn.
        var sameAsOrdered = o.Status == OrderStatus.Received && o.Items.All(i => i.Unit != "kg" && i.Quantity == i.EstimatedQuantity);
        var wasQuoted = o.Status == OrderStatus.Quoted;
        if (weighing) (o.WeighedAt, o.Status) = (DateTime.Now, sameAsOrdered ? OrderStatus.Washing : OrderStatus.Quoted);
        if (weighing) await Notify(o, sameAsOrdered ? OrderEvent.Washing : wasQuoted ? OrderEvent.QuoteUpdated : OrderEvent.Quoted);
        if (weighing && !string.IsNullOrEmpty(inspection)) await AddHistory(o, $"Kiểm tra đồ: {inspection}");
        var countText = itemCount != null ? $" ({itemCount} món)" : "";
        var note = sameAsOrdered
            ? $"Đã kiểm tra{countText}, đúng số lượng khách đặt. Tổng {o.Total:#,0}đ. Tiệm bắt đầu giặt"
            : $"{(weighing ? "Báo giá sau khi cân/đếm" : "Cập nhật số lượng")}{countText}{(changes.Count > 0 ? ": " + string.Join(", ", changes) : "")}. Tổng {o.Total:#,0}đ{(weighing ? ". Chờ khách xác nhận" : "")}";
        await AddHistory(o, note.Length > 300 ? note[..300] : note);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Ảnh chụp mặt cân để khách đối chiếu (lưu riêng tư, chỉ chủ đơn và nhân viên xem được).</summary>
    [HttpPost("{id:int}/scale-photo"), Authorize(Roles = "Staff,Admin"), RequestSizeLimit(Uploads.MaxBytes + 65536)]
    public async Task<IActionResult> ScalePhoto(int id, IFormFile? file)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (!OrderFlow.CanEditItems(o) || !OrderFlow.AtShopBeforeWash(o)) return Fail("Chỉ thêm ảnh cân khi đồ đã ở tiệm và chưa giặt.");
        var (url, error) = await Uploads.SaveImage(file, env.ContentRootPath, isPrivate: true);
        if (url is null) return Fail(error!);
        var old = o.ScalePhotoUrl;
        o.ScalePhotoUrl = url;
        await AddHistory(o, ScalePhotoNote);
        await db.SaveChangesAsync();
        Uploads.DeleteIfUploaded(old, env.ContentRootPath);
        return Ok(Detail(o));
    }

    /// <summary>Ảnh bằng chứng lúc giao trả đồ cho khách (Proof of Delivery, lưu riêng tư).</summary>
    [HttpPost("{id:int}/delivery-photo"), Authorize(Roles = "Staff,Admin"), RequestSizeLimit(Uploads.MaxBytes + 65536)]
    public async Task<IActionResult> DeliveryPhoto(int id, IFormFile? file)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status is not (OrderStatus.Delivering or OrderStatus.Returning or OrderStatus.Completed))
            return Fail("Chỉ tải ảnh bàn giao khi đang giao / đang trả hoặc vừa hoàn thành.");
        var (url, error) = await Uploads.SaveImage(file, env.ContentRootPath, isPrivate: true);
        if (url is null) return Fail(error!);
        var old = o.DeliveryPhotoUrl;
        o.DeliveryPhotoUrl = url;
        await AddHistory(o, "Đã chụp ảnh bàn giao đồ cho khách");
        await db.SaveChangesAsync();
        Uploads.DeleteIfUploaded(old, env.ContentRootPath);
        return Ok(Detail(o));
    }

    /// <summary>Nhân viên nhận phụ trách chuyến (hoặc bỏ nhận) để tránh 2 shipper cùng đi 1 đơn.</summary>
    [HttpPost("{id:int}/assign"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> Assign(int id, [FromQuery] bool unassign = false, [FromQuery] int? staffId = null)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status is OrderStatus.Completed or OrderStatus.Cancelled or OrderStatus.Returned) return Fail("Đơn đã đóng, không cần phân công.");
        ApplyRowVersion(o);
        var userId = User.Id();
        var isAdmin = User.IsInRole(nameof(Role.Admin));
        var me = (await db.Users.FindAsync(userId))!;
        if (staffId is { } target && target != userId && !unassign)
        {
            // Admin phân công cho nhân viên khác.
            if (!isAdmin) return Forbid();
            var staff = await db.Users.FirstOrDefaultAsync(u => u.Id == target && u.IsActive && (u.Role == Role.Staff || u.Role == Role.Admin));
            if (staff is null) return Fail("Nhân viên không tồn tại hoặc đã bị khóa.");
            var prev = o.AssignedStaffName;
            (o.AssignedStaffId, o.AssignedStaffName) = (staff.Id, staff.FullName);
            await AddHistory(o, $"{me.FullName} phân công {staff.FullName} phụ trách chuyến{(prev != "" && prev != staff.FullName ? $" (thay {prev})" : "")}");
            await Notify(o, OrderEvent.Assigned);
            db.Audit(User, me.FullName, "order.assign", "Order", o.Code, $"{prev} → {staff.FullName}");
            await db.SaveChangesAsync();
            return Ok(Detail(o));
        }
        if (unassign)
        {
            if (o.AssignedStaffId != userId && !isAdmin)
                return Fail("Chỉ người đang nhận chuyến hoặc Admin mới có thể bỏ nhận.");
            o.AssignedStaffId = null;
            o.AssignedStaffName = "";
            await AddHistory(o, $"{me.FullName} bỏ nhận phụ trách chuyến");
        }
        else
        {
            if (o.AssignedStaffId != null && o.AssignedStaffId != userId && !isAdmin)
                return Conflict(new { message = $"Chuyến này đã được {o.AssignedStaffName} nhận. Chỉ quản trị viên mới có thể điều chuyển." });
            o.AssignedStaffId = userId;
            o.AssignedStaffName = me.FullName;
            await AddHistory(o, $"{me.FullName} nhận phụ trách chuyến");
        }
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Khách báo đã chuyển khoản; nhân viên đối chiếu rồi xác nhận.</summary>
    [HttpPost("{id:int}/report-transfer"), Authorize(Roles = "Customer")]
    public async Task<IActionResult> ReportTransfer(int id)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        // Khách đồng ý báo giá thì số lượng đã khóa nên số tiền chuyển không còn thay đổi.
        if (o.Status is not (OrderStatus.Washing or OrderStatus.Done or OrderStatus.Delivering)) return Fail("Chỉ chuyển khoản sau khi bạn đã đồng ý báo giá và trước khi đơn kết thúc.");
        if (o.PaymentStatus != PaymentStatus.Unpaid) return Fail("Đơn đã được báo thanh toán.");
        (o.PaymentMethod, o.PaymentStatus) = (PaymentMethod.Transfer, PaymentStatus.PendingConfirm);
        await AddHistory(o, "Khách báo đã chuyển khoản");
        await Notify(o, OrderEvent.TransferReported);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    [HttpPost("{id:int}/payment"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> SetPayment(int id, PaymentRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (OrderFlow.CheckPayment(o, r.Status, r.Method) is { } error) return Fail(error);
        if (r.Amount != o.Total) return Fail("Số tiền của đơn đã thay đổi, hãy kiểm tra lại.");
        ApplyRowVersion(o);
        (o.PaymentStatus, o.PaymentMethod) = (r.Status, r.Method);
        o.PaidAt = r.Status == PaymentStatus.Paid ? DateTime.Now : null;
        await AddHistory(o, r.Status == PaymentStatus.Paid
            ? $"Đã thu {o.Total:#,0}đ ({(r.Method == PaymentMethod.Cash ? "tiền mặt" : "chuyển khoản")})"
            : "Chưa nhận được tiền chuyển khoản");
        await Notify(o, r.Status == PaymentStatus.Paid ? OrderEvent.PaymentConfirmed : OrderEvent.TransferRejected);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Gộp thu tiền mặt + hoàn thành đơn trong 1 transaction duy nhất (tránh lệch trạng thái khi mất mạng).</summary>
    [HttpPost("{id:int}/complete-cash"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> CompleteCash(int id, CompleteCashRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Delivering) return Fail("Chỉ xác nhận giao & thu tiền mặt khi đơn đang ở bước Đang giao.");
        if (OrderFlow.CheckPayment(o, PaymentStatus.Paid, PaymentMethod.Cash) is { } payErr) return Fail(payErr);
        if (r.Amount != o.Total) return Fail("Số tiền của đơn đã thay đổi, hãy kiểm tra lại.");
        ApplyRowVersion(o);
        o.PaymentMethod = PaymentMethod.Cash;
        o.PaymentStatus = PaymentStatus.Paid;
        o.PaidAt = DateTime.Now;
        if (OrderFlow.CheckTransition(o, OrderStatus.Completed) is { } stErr) return Fail(stErr);
        o.Status = OrderStatus.Completed;
        await AddHistory(o, $"Đã giao đồ & thu {o.Total:#,0}đ (tiền mặt)");
        await Notify(o, OrderEvent.Completed);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Khách đánh giá sao & góp ý sau khi đơn hoàn thành.</summary>
    [HttpPost("{id:int}/review"), Authorize(Roles = "Customer")]
    public async Task<IActionResult> Review(int id, ReviewRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Completed) return Fail("Chỉ đánh giá sau khi đơn đã hoàn thành.");
        o.Rating = r.Rating;
        o.ReviewNote = r.Note?.Trim() ?? "";
        o.ReviewedAt = DateTime.Now;
        var text = string.IsNullOrEmpty(o.ReviewNote) ? $"Khách đánh giá {r.Rating} sao" : $"Khách đánh giá {r.Rating} sao: {o.ReviewNote}";
        await AddHistory(o, text.Length > 300 ? text[..300] : text);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Khách báo sự cố / khiếu nại (thiếu đồ, đứt nút, hư hại...).</summary>
    [HttpPost("{id:int}/complaint"), Authorize(Roles = "Customer")]
    public async Task<IActionResult> Complaint(int id, ComplaintRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status is not (OrderStatus.Completed or OrderStatus.Returned or OrderStatus.Cancelled))
            return Fail("Chỉ gửi khiếu nại sau khi đã nhận lại đồ.");
        if (o.ComplaintStatus == "Open") return Fail("Đơn này đang có khiếu nại chờ tiệm xử lý.");
        o.ComplaintType = r.Type.Trim();
        o.ComplaintNote = r.Note.Trim();
        o.ComplaintStatus = "Open";
        o.ComplaintAt = DateTime.Now;
        var text = $"Khách khiếu nại ({o.ComplaintType}): {o.ComplaintNote}";
        await AddHistory(o, text.Length > 300 ? text[..300] : text);
        await Notify(o, OrderEvent.ComplaintOpened, o.ComplaintType);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Nhân viên / Admin xử lý khiếu nại và ghi nhận bồi hoàn.</summary>
    [HttpPost("{id:int}/complaint/resolve"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> ResolveComplaint(int id, ResolveComplaintRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.ComplaintStatus != "Open") return Fail("Đơn không có khiếu nại đang mở.");
        o.ComplaintStatus = "Resolved";
        o.ComplaintResolution = r.Resolution.Trim();
        o.CompensationAmount = Math.Round(r.CompensationAmount);
        o.ComplaintResolvedAt = DateTime.Now;
        var comp = o.CompensationAmount > 0 ? $" (bồi hoàn {o.CompensationAmount:#,0}đ)" : "";
        var text = $"Tiệm đã xử lý khiếu nại{comp}: {o.ComplaintResolution}";
        await AddHistory(o, text.Length > 300 ? text[..300] : text);
        await Notify(o, OrderEvent.ComplaintResolved, o.ComplaintResolution);
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Tạo đơn tại quầy (Walk-in / POS) khi khách mang đồ trực tiếp đến tiệm.</summary>
    [HttpPost("walk-in"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> CreateWalkIn(WalkInOrderRequest r)
    {
        var now = DateTime.Now;
        if (r.DeliveryAt < now.AddHours(1)) return Fail("Giờ hẹn trả phải sau hiện tại ít nhất 1 giờ.");
        if (r.DeliveryAt > now.AddDays(30)) return Fail("Giờ hẹn trả không quá 30 ngày tới.");
        if (await CheckHours(r.DeliveryAt, "Tiệm mở cửa") is { } hourError) return Fail(hourError);
        if (r.Items.Select(i => i.ServiceId).Distinct().Count() != r.Items.Count) return Fail("Dịch vụ bị trùng trong đơn.");

        var ids = r.Items.Select(i => i.ServiceId).ToList();
        var services = await db.Services.Where(s => ids.Contains(s.Id) && s.IsActive).ToDictionaryAsync(s => s.Id);
        if (services.Count != ids.Count) return Fail("Có dịch vụ không còn được cung cấp.");

        // Tìm khách theo SĐT; nếu là khách mới mang đồ tới tiệm thì tạo hồ sơ khách vãng lai.
        var customer = await db.Users.FirstOrDefaultAsync(u => u.Phone == r.Phone && u.Role == Role.Customer);
        if (customer is null)
        {
            customer = new User
            {
                FullName = r.ContactName.Trim(),
                Email = $"walkin.{r.Phone}.{DateTimeOffset.UtcNow.ToUnixTimeSeconds()}@washcare.local",
                Phone = r.Phone,
                Address = r.Address?.Trim() ?? "Tại quầy",
                Role = Role.Customer,
                IsActive = true,
            };
            db.Users.Add(customer);
            await db.SaveChangesAsync();
        }

        var order = new Order
        {
            CustomerId = customer.Id,
            ContactName = r.ContactName.Trim(),
            Phone = r.Phone,
            Address = string.IsNullOrWhiteSpace(r.Address) ? "Khách mang trực tiếp tại quầy" : r.Address.Trim(),
            PickupAt = now,
            DeliveryAt = r.DeliveryAt,
            Note = r.Note?.Trim() ?? "",
            PaymentMethod = r.PaymentMethod,
            IsWalkIn = true,
            Status = OrderStatus.Washing,
            WeighedAt = now,
            AppliedShippingFee = 0,
            AppliedFreeShipFrom = 0,
        };
        foreach (var item in r.Items)
        {
            var s = services[item.ServiceId];
            if (Pricing.CheckQuantity(s.Unit, item.Quantity) is { } error) return Fail($"{s.Name}: {error}");
            order.Items.Add(new OrderItem { ServiceId = s.Id, ServiceName = s.Name, Unit = s.Unit, UnitPrice = s.Price, Quantity = item.Quantity, EstimatedQuantity = item.Quantity });
        }
        Pricing.Apply(order, 0, 0);
        if (r.PaidNow)
        {
            order.PaymentStatus = PaymentStatus.Paid;
            order.PaidAt = now;
        }
        await AddHistory(order, $"Nhận đơn tại quầy (đã cân/đếm trực tiếp, tổng {order.Total:#,0}đ){(r.PaidNow ? " · Đã thanh toán ngay" : "")}");
        db.Orders.Add(order);
        await db.SaveChangesAsync();
        return Ok(Detail(order));
    }

    /// <summary>Chưa lấy được đồ (khách vắng nhà, không nghe máy): ghi nhận số lần thất bại và hẹn lấy lại.</summary>
    [HttpPost("{id:int}/pickup-failed"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> PickupFailed(int id, RescheduleFailRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Pending) return Fail("Chỉ ghi nhận chưa lấy được khi đơn đang ở bước Chờ lấy đồ.");
        ApplyRowVersion(o);
        o.PickupFailCount++;
        if (r.NextAt is { } next)
        {
            if (next < DateTime.Now.AddMinutes(30) || next > DateTime.Now.AddDays(30)) return Fail("Giờ lấy lại phải từ 30 phút đến 30 ngày tới.");
            if (await CheckHours(next, "Tiệm thu gom") is { } hourError) return Fail(hourError);
            var diff = next - o.PickupAt;
            o.PickupAt = next;
            if (diff > TimeSpan.Zero && o.DeliveryAt < next.AddHours(6)) o.DeliveryAt = o.DeliveryAt.Add(diff);
        }
        var sched = r.NextAt is { } t ? $" · Hẹn lấy lại lúc {t:HH:mm dd/MM/yyyy}" : "";
        await AddHistory(o, $"Chưa lấy được đồ (lần {o.PickupFailCount}): {r.Note.Trim()}{sched}");
        await Notify(o, OrderEvent.PickupFailed, $"{r.Note.Trim()}{sched}. Vui lòng gọi tiệm nếu cần đổi lịch.");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Chưa trả được đồ không giặt (khách vắng nhà): hẹn lại thời điểm trả đồ.</summary>
    [HttpPost("{id:int}/return-failed"), Authorize(Roles = "Staff,Admin")]
    public async Task<IActionResult> ReturnFailed(int id, RescheduleFailRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Returning) return Fail("Chỉ ghi nhận chưa trả được khi đơn đang ở bước Đang trả đồ.");
        ApplyRowVersion(o);
        if (r.NextAt is { } next)
        {
            if (next < DateTime.Now.AddMinutes(15) || next > DateTime.Now.AddDays(14)) return Fail("Giờ trả lại phải từ 15 phút đến 14 ngày tới.");
            o.ReturnAt = next;
        }
        var sched = r.NextAt is { } t ? $" · Hẹn trả lại lúc {t:HH:mm dd/MM/yyyy}" : "";
        await AddHistory(o, $"Chưa trả được đồ: {r.Note.Trim()}{sched}");
        await Notify(o, OrderEvent.ShopRescheduled, $"Chưa trả được đồ: {r.Note.Trim()}{sched}");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Admin hoàn tác trạng thái hoặc hủy xác nhận thanh toán khi nhân viên bấm nhầm.</summary>
    [HttpPost("{id:int}/override"), Authorize(Roles = "Admin")]
    public async Task<IActionResult> AdminOverride(int id, OverrideRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (r.Status is null && !r.ResetPayment) return Fail("Chọn ít nhất một thao tác hoàn tác.");
        var targetStatus = r.Status ?? o.Status;
        var targetPayment = r.ResetPayment ? PaymentStatus.Unpaid : o.PaymentStatus;
        if (targetStatus == OrderStatus.Completed && targetPayment != PaymentStatus.Paid)
            return Fail("Không thể đặt trạng thái Hoàn thành cho đơn chưa thanh toán.");
        ApplyRowVersion(o);
        var notes = new List<string>();
        if (r.Status is { } to && to != o.Status)
        {
            notes.Add($"đổi trạng thái {o.Status} → {to}");
            o.Status = to;
        }
        if (r.ResetPayment && o.PaymentStatus != PaymentStatus.Unpaid)
        {
            notes.Add("đặt lại thanh toán về Chưa thanh toán");
            o.PaymentStatus = PaymentStatus.Unpaid;
            o.PaidAt = null;
        }
        if (notes.Count == 0) return Fail("Không có thay đổi nào cần hoàn tác.");
        await AddHistory(o, $"[Admin hoàn tác] {string.Join("; ", notes)}. Lý do: {r.Reason.Trim()}");
        db.Audit(User, o.History[^1].ChangedBy, "order.override", "Order", o.Code, $"{string.Join("; ", notes)}. Lý do: {r.Reason.Trim()}");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }

    /// <summary>Admin ghi nhận hoàn tiền cho đơn đã thanh toán (tự động trừ vào doanh thu thực).</summary>
    [HttpPost("{id:int}/refund"), Authorize(Roles = "Admin")]
    public async Task<IActionResult> Refund(int id, RefundRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.PaymentStatus != PaymentStatus.Paid) return Fail("Chỉ hoàn tiền cho đơn đã thanh toán.");
        var amount = Math.Round(r.Amount);
        if (o.RefundAmount + amount > o.Total) return Fail($"Tổng tiền hoàn không vượt quá giá trị đơn ({o.Total:#,0}đ).");
        ApplyRowVersion(o);
        o.RefundAmount += amount;
        o.RefundNote = r.Note.Trim();
        o.RefundedAt = DateTime.Now;
        await AddHistory(o, $"[Hoàn tiền] Hoàn {amount:#,0}đ cho khách. Lý do: {o.RefundNote}");
        await Notify(o, OrderEvent.Refunded, $"Hoàn {amount:#,0}đ. {o.RefundNote}");
        db.Audit(User, o.History[^1].ChangedBy, "order.refund", "Order", o.Code, $"Hoàn {amount:#,0}đ. Lý do: {o.RefundNote}");
        await db.SaveChangesAsync();
        return Ok(Detail(o));
    }
}
