using GiatUi.Api.Data;

namespace GiatUi.Api.Services;

public static class Pricing
{
    public static void Apply(Order o, ShopSettings s) => Apply(o, s.ShippingFee, s.FreeShipFrom);

    public static void Apply(Order o, decimal shippingFee, decimal freeShipFrom)
    {
        o.Subtotal = o.Items.Sum(i => Math.Round(i.UnitPrice * i.Quantity, 0, MidpointRounding.AwayFromZero));
        o.ShippingFee = freeShipFrom > 0 && o.Subtotal >= freeShipFrom ? 0 : shippingFee;
        var discount = Math.Clamp(o.LoyaltyDiscount + o.VoucherDiscount, 0, o.Subtotal + o.ShippingFee);
        o.Total = o.Subtotal + o.ShippingFee - discount;
    }

    /// <summary>Tính số tiền giảm thực tế từ mã giảm giá và kiểm tra điều kiện áp dụng (có phân biệt đơn tại quầy).</summary>
    public static (decimal Discount, string? Error) CalculateVoucher(Voucher v, decimal subtotal, decimal shippingFee, DateTime now, bool isWalkIn = false)
    {
        if (!v.IsActive) return (0, "Mã giảm giá đã ngừng hoạt động.");
        if (v.ExpiresAt is { } exp && exp < now) return (0, "Mã giảm giá đã hết hạn.");
        if (v.MaxUses > 0 && v.UsedCount >= v.MaxUses) return (0, "Mã giảm giá đã hết lượt sử dụng.");
        if (isWalkIn && (!v.AllowWalkIn || v.DiscountType == VoucherType.FreeShip))
            return (0, $"Mã {v.Code} chỉ áp dụng cho đơn đặt online, không dùng tại quầy.");
        if (v.MinOrderSubtotal > 0 && subtotal < v.MinOrderSubtotal)
            return (0, $"Đơn cần tối thiểu {v.MinOrderSubtotal:#,0}đ để áp dụng mã {v.Code}.");

        if (v.DiscountType == VoucherType.FreeShip && shippingFee <= 0)
            return (0, "Đơn này đã được miễn phí giao nhận rồi.");
        return (VoucherAmount(v, subtotal, shippingFee), null);
    }

    /// <summary>Số tiền giảm theo tạm tính hiện tại, 0 nếu chưa đạt mức tối thiểu. Không xét hạn dùng/lượt dùng vì đơn đã giữ mã từ lúc đặt.</summary>
    public static decimal VoucherAmount(Voucher v, decimal subtotal, decimal shippingFee)
    {
        if (subtotal < v.MinOrderSubtotal) return 0;
        var discount = v.DiscountType switch
        {
            VoucherType.FreeShip => shippingFee,
            VoucherType.Percent => Math.Round(subtotal * v.Value / 100m, 0, MidpointRounding.AwayFromZero),
            _ => v.Value,
        };
        if (v.DiscountType == VoucherType.Percent && v.MaxDiscount > 0) discount = Math.Min(discount, v.MaxDiscount);
        return Math.Clamp(discount, 0, subtotal + shippingFee);
    }

    /// <summary>Trả về thông báo lỗi nếu số lượng không hợp lệ, ngược lại null.</summary>
    public static string? CheckQuantity(string unit, decimal qty)
    {
        if (qty <= 0 || qty > 100) return "Số lượng phải lớn hơn 0 và không quá 100.";
        if (unit == "kg") return qty * 10 % 1 != 0 ? "Khối lượng chỉ lấy tối đa 1 chữ số thập phân." : null;
        return qty % 1 != 0 ? $"Số lượng theo '{unit}' phải là số nguyên." : null;
    }
}

/// <summary>Quy tắc giờ lấy/giao đồ, dùng chung cho đặt đơn và đổi lịch.</summary>
public static class Schedule
{
    public const int MinLeadHours = 1, MaxDaysAhead = 30;

    /// <summary>Trong giờ tiệm; đúng giờ đóng cửa (VD 21:00) vẫn hợp lệ.</summary>
    public static bool InHours(DateTime t, int open, int close) =>
        t.Hour >= open && (t.Hour < close || (t.Hour == close && t.Minute == 0 && t.Second == 0));

    /// <summary>Đọc danh sách ngày nghỉ; null nếu có ngày sai định dạng. Chuỗi rỗng = không nghỉ ngày nào.</summary>
    public static HashSet<DateOnly>? ParseClosedDates(string? text)
    {
        var set = new HashSet<DateOnly>();
        foreach (var part in (text ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            if (!DateOnly.TryParseExact(part, "yyyy-MM-dd", out var d)) return null;
            set.Add(d);
        }
        return set;
    }

    /// <summary>Khung giờ lấy đồ: tính theo giờ tròn (9:00–9:59 là một khung).</summary>
    public static DateTime SlotStart(DateTime t) => new(t.Year, t.Month, t.Day, t.Hour, 0, 0);

    public static bool IsClosed(DateTime t, string closedDates) =>
        ParseClosedDates(closedDates)?.Contains(DateOnly.FromDateTime(t)) == true;

    /// <summary>Nhân viên cần thời gian di chuyển; không nhận lịch quá xa.</summary>
    public static string? CheckPickup(DateTime pickup, DateTime now)
    {
        if (pickup < now.AddHours(MinLeadHours)) return $"Giờ thu gom phải sau hiện tại ít nhất {MinLeadHours} giờ.";
        return pickup > now.AddDays(MaxDaysAhead) ? $"Chỉ đặt lịch trước tối đa {MaxDaysAhead} ngày." : null;
    }

    /// <summary>Giờ giao phải đủ thời gian xử lý lâu nhất của các dịch vụ trong đơn.</summary>
    public static string? CheckDelivery(DateTime pickup, DateTime delivery, int processingHours)
    {
        if (delivery < pickup.AddHours(processingHours))
            return $"Các dịch vụ đã chọn cần ít nhất {processingHours} giờ, hãy chọn giờ giao từ {pickup.AddHours(processingHours):HH:mm dd/MM} trở đi.";
        return delivery > pickup.AddDays(MaxDaysAhead) ? $"Giờ giao không quá {MaxDaysAhead} ngày sau giờ thu gom." : null;
    }
}

public static class Loyalty
{
    /// <summary>Mỗi <paramref name="every"/> đơn hoàn thành được 1 lần ưu đãi; ưu đãi đã dùng (đơn chưa hủy) được trừ đi.</summary>
    public static bool Eligible(int completed, int usedRewards, int every) => every > 0 && completed >= (usedRewards + 1) * every;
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

    /// <summary>Đơn đã qua giờ hẹn của bước hiện tại (lấy đồ, trả đồ hoặc giao đồ).</summary>
    public static bool IsOverdue(Order o, DateTime now)
    {
        return o.Status switch
        {
            OrderStatus.Pending => o.PickupAt < now,
            OrderStatus.Returning => (o.ReturnAt ?? o.DeliveryAt) < now,
            OrderStatus.Completed or OrderStatus.Cancelled or OrderStatus.Returned => false,
            _ => o.DeliveryAt < now,
        };
    }

    /// <summary>Chỉ khiếu nại khi đồ đã qua tay tiệm: đơn hủy lúc chờ lấy đồ thì tiệm chưa giữ món nào.</summary>
    public static bool CanComplain(Order o) => o.Status is OrderStatus.Completed or OrderStatus.Returned;

    public static bool CanEditItems(Order o) =>
        o.Status is OrderStatus.Pending or OrderStatus.Received or OrderStatus.Quoted && o.PaymentStatus == PaymentStatus.Unpaid;
}
