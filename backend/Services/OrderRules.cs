using GiatUi.Api.Data;

namespace GiatUi.Api.Services;

public static class Pricing
{
    public static void Apply(Order o, ShopSettings s) => Apply(o, s.ShippingFee, s.FreeShipFrom);

    public static void Apply(Order o, decimal shippingFee, decimal freeShipFrom)
    {
        o.Subtotal = o.Items.Sum(i => Math.Round(i.UnitPrice * i.Quantity, 0, MidpointRounding.AwayFromZero));
        o.ShippingFee = freeShipFrom > 0 && o.Subtotal >= freeShipFrom ? 0 : shippingFee;
        var discount = Math.Clamp(o.LoyaltyDiscount, 0, o.Subtotal + o.ShippingFee);
        o.Total = o.Subtotal + o.ShippingFee - discount;
    }

    /// <summary>Trả về thông báo lỗi nếu số lượng không hợp lệ, ngược lại null.</summary>
    public static string? CheckQuantity(string unit, decimal qty)
    {
        if (qty <= 0 || qty > 100) return "Số lượng phải lớn hơn 0 và không quá 100.";
        if (unit == "kg") return qty * 10 % 1 != 0 ? "Khối lượng chỉ lấy tối đa 1 chữ số thập phân." : null;
        return qty % 1 != 0 ? $"Số lượng theo '{unit}' phải là số nguyên." : null;
    }
}

public static class OrderFlow
{
    public static OrderStatus? Next(OrderStatus s) => s switch
    {
        >= OrderStatus.Pending and < OrderStatus.Completed => s + 1,
        OrderStatus.Returning => OrderStatus.Returned,
        _ => null,
    };

    /// <summary>Giá còn là tạm tính: đơn có dịch vụ theo kg mà tiệm chưa cân.</summary>
    public static bool NeedsWeighing(Order o) => o.WeighedAt == null && o.Items.Any(i => i.Unit == "kg");

    /// <summary>Đồ đang ở tiệm và chưa giặt: tiệm cân/đếm, báo giá, khách chưa đồng ý.</summary>
    public static bool AtShopBeforeWash(Order o) => o.Status is OrderStatus.Received or OrderStatus.Quoted;

    /// <summary>Tiền mặt chỉ thu khi giao đồ; chuyển khoản được sau khi khách đồng ý báo giá (số tiền đã khóa).</summary>
    public static string? CheckPayment(Order o, PaymentStatus to, PaymentMethod method)
    {
        if (o.PaymentStatus == PaymentStatus.Paid) return "Đơn đã được xác nhận thanh toán.";
        if (to == PaymentStatus.PendingConfirm) return "Trạng thái thanh toán không hợp lệ.";
        if (to == PaymentStatus.Unpaid) return o.PaymentStatus == PaymentStatus.PendingConfirm ? null : "Khách chưa báo chuyển khoản.";
        if (method == PaymentMethod.Cash)
        {
            if (o.PaymentStatus == PaymentStatus.PendingConfirm) return "Khách đã báo chuyển khoản, hãy xác nhận hoặc từ chối chuyển khoản trước.";
            return o.Status == OrderStatus.Delivering ? null : "Tiền mặt chỉ thu khi giao đồ cho khách.";
        }
        return o.Status is OrderStatus.Washing or OrderStatus.Done or OrderStatus.Delivering ? null : "Chỉ thanh toán sau khi khách đã đồng ý báo giá.";
    }

    /// <summary>Kiểm tra chuyển trạng thái. Hủy đơn khi đồ đã ở tiệm thì chuyển sang "Đang trả đồ", không hủy thẳng.</summary>
    public static string? CheckTransition(Order o, OrderStatus to)
    {
        const string stale = "Trạng thái không hợp lệ (đơn có thể vừa được người khác cập nhật). Hãy tải lại.";
        if (o.PaymentStatus != PaymentStatus.Unpaid && to is OrderStatus.Cancelled or OrderStatus.Returning)
            return "Đơn đã có thanh toán, cần xử lý hoàn tiền trước khi hủy.";
        if (to == OrderStatus.Cancelled) return o.Status == OrderStatus.Pending ? null : stale;
        if (to == OrderStatus.Returned) return o.Status == OrderStatus.Returning ? null : stale;
        if (to == OrderStatus.Returning) return AtShopBeforeWash(o) ? null : "Đơn đã bắt đầu giặt, không thể hủy.";
        // Giao không được: đưa đơn về "Đã giặt xong" để hẹn giao lại.
        if (to == OrderStatus.Done && o.Status == OrderStatus.Delivering) return null;
        if (Next(o.Status) != to) return stale;
        if (to == OrderStatus.Washing && NeedsWeighing(o)) return "Cần cân đồ và nhập khối lượng thực tế trước khi giặt.";
        if (to == OrderStatus.Completed && o.PaymentStatus != PaymentStatus.Paid) return "Cần xác nhận đã thu tiền trước khi hoàn thành đơn.";
        return null;
    }

    public static bool CanEditItems(Order o) =>
        o.Status is OrderStatus.Pending or OrderStatus.Received or OrderStatus.Quoted && o.PaymentStatus == PaymentStatus.Unpaid;
}
