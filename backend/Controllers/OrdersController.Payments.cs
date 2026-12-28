using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

/// <summary>Thanh toán, hoàn tiền, chỉnh sửa của admin và việc sau dịch vụ (đánh giá, khiếu nại).</summary>
public partial class OrdersController
{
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
        return Ok(OrderViews.Detail(o));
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
        // Người xác nhận thu tiền: lưu cả ID và tên để đối soát chính xác kể cả khi trùng tên hoặc đổi tên.
        o.PaidByUserId = r.Status == PaymentStatus.Paid ? User.Id() : null;
        o.PaidByName = r.Status == PaymentStatus.Paid ? await MyName() : "";
        await AddHistory(o, r.Status == PaymentStatus.Paid
            ? $"Đã thu {o.Total:#,0}đ ({(r.Method == PaymentMethod.Cash ? "tiền mặt" : "chuyển khoản")})"
            : "Chưa nhận được tiền chuyển khoản");
        await Notify(o, r.Status == PaymentStatus.Paid ? OrderEvent.PaymentConfirmed : OrderEvent.TransferRejected);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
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
        o.PaidByUserId = User.Id();
        o.PaidByName = await MyName();
        if (OrderFlow.CheckTransition(o, OrderStatus.Completed) is { } stErr) return Fail(stErr);
        o.Status = OrderStatus.Completed;
        await AddHistory(o, $"Đã giao đồ & thu {o.Total:#,0}đ (tiền mặt)");
        await Notify(o, OrderEvent.Completed);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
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
        await AddHistory(o, text);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
    }

    /// <summary>Khách báo sự cố / khiếu nại (thiếu đồ, đứt nút, hư hại...).</summary>
    [HttpPost("{id:int}/complaint"), Authorize(Roles = "Customer")]
    public async Task<IActionResult> Complaint(int id, ComplaintRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (!OrderFlow.CanComplain(o))
            return Fail("Chỉ gửi khiếu nại sau khi đã nhận lại đồ.");
        if (o.ComplaintStatus == "Open") return Fail("Đơn này đang có khiếu nại chờ tiệm xử lý.");
        o.ComplaintType = r.Type.Trim();
        o.ComplaintNote = r.Note.Trim();
        o.ComplaintStatus = "Open";
        o.ComplaintAt = DateTime.Now;
        var text = $"Khách khiếu nại ({o.ComplaintType}): {o.ComplaintNote}";
        await AddHistory(o, text);
        await Notify(o, OrderEvent.ComplaintOpened, o.ComplaintType);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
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
        await AddHistory(o, text);
        await Notify(o, OrderEvent.ComplaintResolved, o.ComplaintResolution);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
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
        await using var tx = await SyncVoucherUse(o, targetStatus);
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
            o.PaidByUserId = null;
            o.PaidByName = "";
        }
        if (notes.Count == 0) return Fail("Không có thay đổi nào cần hoàn tác.");
        await AddHistory(o, $"[Admin hoàn tác] {string.Join("; ", notes)}. Lý do: {r.Reason.Trim()}");
        db.Audit(User, o.History[^1].ChangedBy, "order.override", "Order", o.Code, $"{string.Join("; ", notes)}. Lý do: {r.Reason.Trim()}");
        await db.SaveChangesAsync();
        if (tx is not null) await tx.CommitAsync();
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
    }
}
