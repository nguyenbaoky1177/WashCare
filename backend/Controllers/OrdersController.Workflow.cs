using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace GiatUi.Api.Controllers;

/// <summary>Quy trình xử lý của tiệm: chuyển trạng thái, cân/báo giá, khách quyết định báo giá, phân công, ảnh, giao/lấy thất bại.</summary>
public partial class OrdersController
{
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

    /// <summary>
    /// Hủy đơn trả lại lượt dùng mã, khôi phục đơn đã hủy thì tính lại. Cùng khóa với lúc đặt đơn để không đếm sai khi chạy song song.
    /// Nơi gọi phải commit transaction trả về sau khi lưu đơn.
    /// </summary>
    private async Task<IDbContextTransaction?> SyncVoucherUse(Order o, OrderStatus to)
    {
        var delta = (o.Status == OrderStatus.Cancelled ? 1 : 0) - (to == OrderStatus.Cancelled ? 1 : 0);
        if (delta == 0 || string.IsNullOrEmpty(o.VoucherCode)) return null;
        var tx = await db.Database.BeginTransactionAsync();
        if (!await AcquireAppLock($"voucher:{o.VoucherCode}"))
        {
            await tx.DisposeAsync();
            throw new TimeoutException("Không lấy được khóa mã giảm giá.");
        }
        await db.Vouchers.Where(v => v.Code == o.VoucherCode && v.UsedCount + delta >= 0)
            .ExecuteUpdateAsync(u => u.SetProperty(v => v.UsedCount, v => v.UsedCount + delta));
        return tx;
    }

    private async Task<IActionResult> ChangeStatus(Order o, OrderStatus to, string? note)
    {
        if (OrderFlow.CheckTransition(o, to) is { } error) return Fail(error);
        ApplyRowVersion(o);
        await using var tx = await SyncVoucherUse(o, to);
        var from = o.Status;
        o.Status = to;
        var text = string.IsNullOrWhiteSpace(note) ? DefaultNote(to) : note.Trim();
        await AddHistory(o, text);
        if (EventFor(from, to) is { } e) await Notify(o, e, text);
        await db.SaveChangesAsync();
        if (tx is not null) await tx.CommitAsync();
        return Ok(OrderViews.Detail(o));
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
        var (shipFee, freeFrom) = (o.AppliedShippingFee ?? settings.ShippingFee, o.AppliedFreeShipFrom ?? settings.FreeShipFrom);
        Pricing.Apply(o, shipFee, freeFrom);
        // Số lượng đổi thì mức giảm phải tính lại theo tạm tính mới; số lượng giữ nguyên thì giữ đúng giá khách đã đặt.
        var voucherText = "";
        if (changes.Count > 0 && !string.IsNullOrEmpty(o.VoucherCode)
            && await db.Vouchers.AsNoTracking().FirstOrDefaultAsync(v => v.Code == o.VoucherCode) is { } voucher)
        {
            var before = o.VoucherDiscount;
            o.VoucherDiscount = Pricing.VoucherAmount(voucher, o.Subtotal, o.ShippingFee);
            Pricing.Apply(o, shipFee, freeFrom);
            if (o.VoucherDiscount != before)
                voucherText = o.VoucherDiscount > 0 ? $". Mã {o.VoucherCode} giảm {o.VoucherDiscount:#,0}đ" : $". Mã {o.VoucherCode} không còn đủ điều kiện giảm";
        }
        // Không có dịch vụ theo kg và đếm đúng như khách đặt: giá không đổi so với lúc khách đặt nên giặt luôn.
        var sameAsOrdered = o.Status == OrderStatus.Received && o.Items.All(i => i.Unit != "kg" && i.Quantity == i.EstimatedQuantity);
        var wasQuoted = o.Status == OrderStatus.Quoted;
        if (weighing) (o.WeighedAt, o.Status) = (DateTime.Now, sameAsOrdered ? OrderStatus.Washing : OrderStatus.Quoted);
        if (weighing) await Notify(o, sameAsOrdered ? OrderEvent.Washing : wasQuoted ? OrderEvent.QuoteUpdated : OrderEvent.Quoted);
        if (weighing && !string.IsNullOrEmpty(inspection)) await AddHistory(o, $"Kiểm tra đồ: {inspection}");
        var countText = itemCount != null ? $" ({itemCount} món)" : "";
        var note = sameAsOrdered
            ? $"Đã kiểm tra{countText}, đúng số lượng khách đặt. Tổng {o.Total:#,0}đ. Tiệm bắt đầu giặt"
            : $"{(weighing ? "Báo giá sau khi cân/đếm" : "Cập nhật số lượng")}{countText}{(changes.Count > 0 ? ": " + string.Join(", ", changes) : "")}{voucherText}. Tổng {o.Total:#,0}đ{(weighing ? ". Chờ khách xác nhận" : "")}";
        await AddHistory(o, note);
        await db.SaveChangesAsync();
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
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
            return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
    }
}
