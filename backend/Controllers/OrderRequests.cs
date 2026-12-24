using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;

namespace GiatUi.Api.Controllers;

// Dữ liệu request của API đơn hàng (tách khỏi OrdersController cho dễ đọc).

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
    [StringLength(30)] public string? VoucherCode { get; set; }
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
    [StringLength(30)] public string? VoucherCode { get; set; }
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
