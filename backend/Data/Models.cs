using System.ComponentModel.DataAnnotations;

namespace GiatUi.Api.Data;

public enum Role { Customer, Staff, Admin }
// Lưu dạng chuỗi nên thêm giá trị không ảnh hưởng dữ liệu cũ. Quoted: tiệm đã cân/đếm, chờ khách đồng ý giá.
// Returning: khách không đồng ý (hoặc tiệm không nhận giặt), đang trả lại đồ.
public enum OrderStatus { Pending, Received, Quoted, Washing, Done, Delivering, Completed, Cancelled, Returning, Returned }
public enum PaymentMethod { Cash, Transfer }
public enum PaymentStatus { Unpaid, PendingConfirm, Paid }

public class User
{
    public int Id { get; set; }
    [MaxLength(100)] public string FullName { get; set; } = "";
    [MaxLength(150)] public string Email { get; set; } = "";
    [MaxLength(15)] public string Phone { get; set; } = "";
    [MaxLength(250)] public string Address { get; set; } = "";
    public string PasswordHash { get; set; } = "";
    public Role Role { get; set; }
    public bool IsActive { get; set; } = true;
    /// <summary>Tăng lên khi đổi mật khẩu để vô hiệu token cũ.</summary>
    public int TokenVersion { get; set; }
    /// <summary>Mã OTP đặt lại mật khẩu (6 chữ số, hết hạn sau 15 phút).</summary>
    [MaxLength(10)] public string ResetCode { get; set; } = "";
    public DateTime? ResetCodeExpiresAt { get; set; }
    /// <summary>Hash SHA-256 của Refresh Token giúp tự làm mới phiên đăng nhập (không lưu bản gốc).</summary>
    [MaxLength(128)] public string RefreshTokenHash { get; set; } = "";
    public DateTime? RefreshTokenExpiresAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}

public class Service
{
    public int Id { get; set; }
    [MaxLength(100)] public string Name { get; set; } = "";
    [MaxLength(50)] public string Category { get; set; } = "";
    [MaxLength(500)] public string Description { get; set; } = "";
    [MaxLength(20)] public string Unit { get; set; } = "kg";
    public decimal Price { get; set; }
    public int EstimatedHours { get; set; } = 24;
    /// <summary>Từ khóa chất liệu/loại đồ, cách nhau bằng dấu phẩy (dùng cho gợi ý).</summary>
    [MaxLength(300)] public string Tags { get; set; } = "";
    [MaxLength(10)] public string Icon { get; set; } = "🧺";
    [MaxLength(200)] public string ImageUrl { get; set; } = "";
    public bool IsActive { get; set; } = true;
    /// <summary>Thời điểm áp dụng đơn giá hiện tại.</summary>
    public DateTime PriceEffectiveFrom { get; set; } = DateTime.Now;
}

public class Order
{
    public int Id { get; set; }
    public int CustomerId { get; set; }
    public User? Customer { get; set; }
    /// <summary>Nhân viên / shipper đang nhận phụ trách chuyến lấy hoặc giao đơn này.</summary>
    public int? AssignedStaffId { get; set; }
    [MaxLength(100)] public string AssignedStaffName { get; set; } = "";
    [MaxLength(100)] public string ContactName { get; set; } = "";
    [MaxLength(15)] public string Phone { get; set; } = "";
    [MaxLength(250)] public string Address { get; set; } = "";
    /// <summary>Thời điểm thu gom và giao trả theo giờ địa phương của tiệm.</summary>
    public DateTime PickupAt { get; set; }
    public DateTime DeliveryAt { get; set; }
    /// <summary>Thời điểm dự kiến mang trả lại đồ khi khách không đồng ý báo giá hoặc tiệm không nhận giặt.</summary>
    public DateTime? ReturnAt { get; set; }
    /// <summary>Đơn khách mang trực tiếp ra quầy (không thu gom tận nơi, phí ship = 0).</summary>
    public bool IsWalkIn { get; set; }
    /// <summary>Số lần đến lấy đồ nhưng khách vắng nhà / không nghe máy.</summary>
    public int PickupFailCount { get; set; }
    /// <summary>Số lần giao không thành công (khách vắng nhà, không nghe máy...).</summary>
    public int DeliveryFailCount { get; set; }
    [MaxLength(500)] public string Note { get; set; } = "";
    public OrderStatus Status { get; set; }
    public PaymentMethod PaymentMethod { get; set; }
    public PaymentStatus PaymentStatus { get; set; }
    public DateTime? PaidAt { get; set; }
    /// <summary>Người xác nhận đã thu tiền (đối soát cuối ngày theo ID và tên tại thời điểm thu).</summary>
    public int? PaidByUserId { get; set; }
    [MaxLength(100)] public string PaidByName { get; set; } = "";
    public decimal Subtotal { get; set; }
    public decimal ShippingFee { get; set; }
    /// <summary>Phí giao nhận và ngưỡng miễn phí tại thời điểm đặt đơn.</summary>
    public decimal? AppliedShippingFee { get; set; }
    public decimal? AppliedFreeShipFrom { get; set; }
    /// <summary>Ưu đãi giảm giá khách hàng thân thiết đã áp dụng.</summary>
    public decimal LoyaltyDiscount { get; set; }
    [MaxLength(200)] public string LoyaltyNote { get; set; } = "";
    /// <summary>Mã giảm giá (voucher) và số tiền đã giảm cho đơn này.</summary>
    [MaxLength(30)] public string VoucherCode { get; set; } = "";
    public decimal VoucherDiscount { get; set; }
    public decimal Total { get; set; }
    /// <summary>Lúc tiệm cân đồ tính theo kg; trước đó tổng tiền chỉ là tạm tính.</summary>
    public DateTime? WeighedAt { get; set; }
    /// <summary>Tổng số món quần áo đếm được khi kiểm tra tại tiệm (đối chiếu chống thiếu đồ).</summary>
    public int? ItemCount { get; set; }
    [MaxLength(200)] public string ScalePhotoUrl { get; set; } = "";
    /// <summary>Ảnh bằng chứng lúc giao trả đồ cho khách (Proof of Delivery).</summary>
    [MaxLength(200)] public string DeliveryPhotoUrl { get; set; } = "";
    /// <summary>Đánh giá sao và góp ý của khách sau khi hoàn thành.</summary>
    public int? Rating { get; set; }
    [MaxLength(500)] public string ReviewNote { get; set; } = "";
    public DateTime? ReviewedAt { get; set; }
    /// <summary>Khiếu nại / sự cố và xử lý bồi hoàn.</summary>
    [MaxLength(50)] public string ComplaintType { get; set; } = "";
    [MaxLength(500)] public string ComplaintNote { get; set; } = "";
    [MaxLength(30)] public string ComplaintStatus { get; set; } = "";
    [MaxLength(500)] public string ComplaintResolution { get; set; } = "";
    public decimal CompensationAmount { get; set; }
    public DateTime? ComplaintAt { get; set; }
    public DateTime? ComplaintResolvedAt { get; set; }
    /// <summary>Hoàn tiền (nếu khách đã chuyển khoản rồi phát sinh hủy / điều chỉnh).</summary>
    public decimal RefundAmount { get; set; }
    [MaxLength(300)] public string RefundNote { get; set; } = "";
    public DateTime? RefundedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    /// <summary>Khóa chống tạo trùng đơn hàng khi mạng chập chờn (Idempotency-Key).</summary>
    [MaxLength(64)] public string? IdempotencyKey { get; set; }
    [Timestamp] public byte[] RowVersion { get; set; } = [];
    public List<OrderItem> Items { get; set; } = [];
    public List<OrderHistory> History { get; set; } = [];

    public string Code => $"GU{Id:D5}";
}

public class OrderItem
{
    public int Id { get; set; }
    public int OrderId { get; set; }
    public int ServiceId { get; set; }
    public Service? Service { get; set; }
    // Lưu lại tên và giá tại thời điểm đặt: đổi bảng giá không làm đổi đơn cũ.
    [MaxLength(100)] public string ServiceName { get; set; } = "";
    [MaxLength(20)] public string Unit { get; set; } = "";
    public decimal UnitPrice { get; set; }
    public decimal Quantity { get; set; }
    /// <summary>Số lượng khách khai lúc đặt, giữ lại để đối chiếu.</summary>
    public decimal EstimatedQuantity { get; set; }
}

public class OrderHistory
{
    public int Id { get; set; }
    public int OrderId { get; set; }
    public OrderStatus Status { get; set; }
    [MaxLength(300)] public string Note { get; set; } = "";
    [MaxLength(100)] public string ChangedBy { get; set; } = "";
    public int? ChangedByUserId { get; set; }
    public DateTime At { get; set; } = DateTime.Now;
}

public class ShopSettings
{
    public int Id { get; set; }
    [MaxLength(100)] public string ShopName { get; set; } = "";
    [MaxLength(15)] public string ShopPhone { get; set; } = "";
    [MaxLength(250)] public string ShopAddress { get; set; } = "";
    public decimal ShippingFee { get; set; }
    public decimal FreeShipFrom { get; set; }
    [MaxLength(20)] public string BankCode { get; set; } = "";
    [MaxLength(30)] public string BankAccountNo { get; set; } = "";
    [MaxLength(100)] public string BankAccountName { get; set; } = "";
    [MaxLength(15)] public string MomoPhone { get; set; } = "";
    /// <summary>Ưu đãi khách thân thiết: cứ đủ N đơn hoàn thành được giảm tiền ở đơn tiếp theo.</summary>
    public int LoyaltyEveryOrders { get; set; } = 10;
    public decimal LoyaltyDiscountAmount { get; set; } = 15000;
    /// <summary>Giờ nhận và giao đồ (giờ tiệm).</summary>
    public int OpenHour { get; set; } = 7;
    public int CloseHour { get; set; } = 21;
    /// <summary>Ngày tiệm nghỉ (lễ, Tết), dạng "yyyy-MM-dd" cách nhau bởi dấu phẩy: không nhận lịch lấy/giao.</summary>
    [MaxLength(1000)] public string ClosedDates { get; set; } = "";
    /// <summary>Số đơn tối đa cần đi lấy trong cùng 1 giờ (theo số người giao nhận); 0 = không giới hạn.</summary>
    public int MaxPickupsPerHour { get; set; }
    [MaxLength(500)] public string CompensationPolicy { get; set; } = "Tiệm cam kết kiểm đếm kỹ và bồi hoàn đến 100% giá trị đơn hoặc thỏa thuận đền bù khi xảy ra thiếu đồ, hư hại do lỗi quy trình giặt ủi.";
}

/// <summary>Sổ địa chỉ theo tài khoản (đơn hàng chép lại địa chỉ nên sửa sổ không đổi đơn cũ).</summary>
public class Address
{
    public int Id { get; set; }
    public int UserId { get; set; }
    [MaxLength(50)] public string Label { get; set; } = "";
    [MaxLength(100)] public string RecipientName { get; set; } = "";
    [MaxLength(15)] public string Phone { get; set; } = "";
    [MaxLength(250)] public string FullAddress { get; set; } = "";
    public bool IsDefault { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime UpdatedAt { get; set; } = DateTime.Now;
}

public enum NotificationPriority { Info, Important, Action }
public enum PushState { Pending, Sent, Failed, Skipped }

/// <summary>
/// Thông báo trong app, đồng thời là outbox: ghi cùng transaction với thay đổi nghiệp vụ,
/// NotificationDispatcher gửi push/realtime sau đó và thử lại khi lỗi.
/// </summary>
public class Notification
{
    public long Id { get; set; }
    public int UserId { get; set; }
    [MaxLength(40)] public string Type { get; set; } = "";
    [MaxLength(120)] public string Title { get; set; } = "";
    [MaxLength(300)] public string Body { get; set; } = "";
    public int? OrderId { get; set; }
    public Order? Order { get; set; }
    public NotificationPriority Priority { get; set; }
    /// <summary>Chống gửi trùng (nhắc việc định kỳ); null = không cần.</summary>
    [MaxLength(80)] public string? DedupKey { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? ReadAt { get; set; }
    public PushState PushState { get; set; }
    public int PushAttempts { get; set; }
    public DateTime NextAttemptAt { get; set; } = DateTime.Now;
}

/// <summary>Token FCM của từng thiết bị; một token chỉ thuộc một tài khoản tại một thời điểm.</summary>
public class DeviceToken
{
    public int Id { get; set; }
    public int UserId { get; set; }
    [MaxLength(300)] public string Token { get; set; } = "";
    [MaxLength(20)] public string Platform { get; set; } = "";
    public DateTime UpdatedAt { get; set; } = DateTime.Now;
}

/// <summary>Nhật ký thao tác quản trị (không ghi mật khẩu, OTP, token).</summary>
public class AuditLog
{
    public long Id { get; set; }
    public DateTime At { get; set; } = DateTime.Now;
    public int? UserId { get; set; }
    [MaxLength(100)] public string UserName { get; set; } = "";
    [MaxLength(50)] public string Action { get; set; } = "";
    [MaxLength(30)] public string Entity { get; set; } = "";
    // Có thể là email (tối đa 150) hoặc tên dịch vụ (100).
    [MaxLength(150)] public string EntityId { get; set; } = "";
    [MaxLength(500)] public string Detail { get; set; } = "";
}

public enum VoucherType { Fixed, Percent, FreeShip }

/// <summary>Mã giảm giá do Admin tạo, khách áp dụng khi đặt đơn.</summary>
public class Voucher
{
    public int Id { get; set; }
    [MaxLength(30)] public string Code { get; set; } = "";
    [MaxLength(200)] public string Description { get; set; } = "";
    public VoucherType DiscountType { get; set; } = VoucherType.Fixed;
    /// <summary>Số tiền giảm (Fixed), phần trăm 1-100 (Percent), hoặc không dùng (FreeShip).</summary>
    public decimal Value { get; set; }
    public decimal MinOrderSubtotal { get; set; }
    /// <summary>Giảm tối đa cho loại Percent (0 = không giới hạn).</summary>
    public decimal MaxDiscount { get; set; }
    /// <summary>Tổng lượt dùng tối đa (0 = không giới hạn).</summary>
    public int MaxUses { get; set; }
    public int UsedCount { get; set; }
    public DateTime? ExpiresAt { get; set; }
    /// <summary>Chỉ những mã được Admin bật cờ này (và không phải FreeShip) mới được áp dụng cho đơn tạo tại quầy.</summary>
    public bool AllowWalkIn { get; set; }
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}

/// <summary>Tin nhắn trao đổi trực tiếp giữa khách hàng và nhân viên (OrderId = null là chat hỗ trợ chung).</summary>
public class OrderMessage
{
    public long Id { get; set; }
    public int CustomerId { get; set; }
    public int? OrderId { get; set; }
    public Order? Order { get; set; }
    public int SenderId { get; set; }
    [MaxLength(100)] public string SenderName { get; set; } = "";
    public Role SenderRole { get; set; }
    [MaxLength(500)] public string Content { get; set; } = "";
    [MaxLength(200)] public string ImageUrl { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}
