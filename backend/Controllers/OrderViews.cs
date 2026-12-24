using GiatUi.Api.Data;
using GiatUi.Api.Services;

namespace GiatUi.Api.Controllers;

/// <summary>Dữ liệu đơn hàng trả về client: Summary cho danh sách, Detail cho trang chi tiết.</summary>
public static class OrderViews
{
    public static object Summary(Order o) => new
    {
        o.Id, o.Code, o.ContactName, o.Phone, o.Address, o.PickupAt, o.DeliveryAt, o.ReturnAt, o.CreatedAt, o.Total,
        o.Status, o.PaymentStatus, o.PaymentMethod, o.Note, o.IsWalkIn, o.PickupFailCount, o.DeliveryFailCount,
        o.AssignedStaffId, o.AssignedStaffName,
        o.Rating, o.ComplaintStatus, o.RefundAmount, IsOverdue = OrderFlow.IsOverdue(o, DateTime.Now),
        Services = string.Join(", ", o.Items.Select(i => i.ServiceName)),
    };

    public static string PhotoUrl(int orderId, string kind, string stored) =>
        string.IsNullOrWhiteSpace(stored) ? ""
        : stored.StartsWith(Uploads.PrivatePrefix) ? $"/api/orders/{orderId}/photo/{kind}?v={Uri.EscapeDataString(stored[Uploads.PrivatePrefix.Length..])}"
        : stored;

    public static object Detail(Order o) => new
    {
        o.Id, o.Code, o.ContactName, o.Phone, o.Address, o.PickupAt, o.DeliveryAt, o.ReturnAt, o.CreatedAt, o.Note,
        o.Subtotal, o.ShippingFee, o.LoyaltyDiscount, o.LoyaltyNote, o.VoucherCode, o.VoucherDiscount, o.Total,
        o.Status, o.PaymentStatus, o.PaymentMethod, o.PaidAt, o.IsWalkIn, o.PickupFailCount, o.DeliveryFailCount,
        o.AssignedStaffId, o.AssignedStaffName,
        o.WeighedAt, o.ItemCount,
        ScalePhotoUrl = PhotoUrl(o.Id, "scale", o.ScalePhotoUrl),
        DeliveryPhotoUrl = PhotoUrl(o.Id, "delivery", o.DeliveryPhotoUrl),
        NeedsWeighing = OrderFlow.NeedsWeighing(o),
        NextStatus = OrderFlow.Next(o.Status),
        CanEditItems = OrderFlow.CanEditItems(o),
        IsOverdue = OrderFlow.IsOverdue(o, DateTime.Now),
        RowVersion = o.RowVersion.Length > 0 ? Convert.ToBase64String(o.RowVersion) : "",
        o.Rating, o.ReviewNote, o.ReviewedAt,
        o.ComplaintType, o.ComplaintNote, o.ComplaintStatus, o.ComplaintResolution, o.CompensationAmount, o.ComplaintAt, o.ComplaintResolvedAt,
        o.RefundAmount, o.RefundNote, o.RefundedAt,
        Items = o.Items.Select(i => new { i.Id, i.ServiceId, i.ServiceName, i.Unit, i.UnitPrice, i.Quantity, i.EstimatedQuantity }),
        History = o.History.OrderBy(h => h.At).ThenBy(h => h.Id).Select(h => new { h.Status, h.Note, h.ChangedBy, h.At }),
    };
}
