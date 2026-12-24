using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;

namespace GiatUi.Api.Controllers;

/// <summary>Đặt đơn (app và tại quầy), hủy, đổi giờ lấy/giao/trả. Giữ chỗ khung giờ bằng khóa ứng dụng SQL Server.</summary>
public partial class OrdersController
{
    private async Task<bool> AcquireAppLock(string resource)
    {
        var result = new SqlParameter("@r", SqlDbType.Int) { Direction = ParameterDirection.Output };
        await db.Database.ExecuteSqlRawAsync(
            "EXEC @r = sp_getapplock @Resource = @res, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000",
            new SqlParameter("@res", resource), result);
        return (int)result.Value >= 0;
    }

    /// <summary>
    /// Giữ chỗ khung giờ lấy đồ và (khi tạo đơn online) khóa ưu đãi theo khách hàng bằng sp_getapplock theo thứ tự cố định
    /// (loyalty:* → pickup-slot:*) để tránh deadlock, không vượt công suất và không hưởng ưu đãi trùng khi gửi song song.
    /// </summary>
    private async Task<(IDbContextTransaction? Tx, string? Error)> LockSlot(DateTime pickup, int? loyaltyCustomerId = null, string? voucherCode = null)
    {
        var s = await Shop();
        var needLoyalty = loyaltyCustomerId is not null && s.LoyaltyEveryOrders > 0 && s.LoyaltyDiscountAmount > 0;
        var needSlot = s.MaxPickupsPerHour > 0;
        var needVoucher = !string.IsNullOrWhiteSpace(voucherCode);
        if (!needLoyalty && !needSlot && !needVoucher) return (null, null);
        var tx = await db.Database.BeginTransactionAsync();
        if (needLoyalty && !await AcquireAppLock($"loyalty:{loyaltyCustomerId!.Value}"))
        {
            await tx.DisposeAsync();
            return (null, "Hệ thống đang xử lý đơn khác của bạn, vui lòng thử lại sau vài giây.");
        }
        if (needSlot && !await AcquireAppLock($"pickup-slot:{Schedule.SlotStart(pickup):yyyyMMddHH}"))
        {
            await tx.DisposeAsync();
            return (null, "Đang có nhiều khách đặt cùng khung giờ này, vui lòng thử lại sau vài giây.");
        }
        if (needVoucher && !await AcquireAppLock($"voucher:{voucherCode!.Trim().ToUpperInvariant()}"))
        {
            await tx.DisposeAsync();
            return (null, "Mã giảm giá đang được nhiều người áp dụng cùng lúc, vui lòng thử lại.");
        }
        return (tx, null);
    }

    /// <summary>Công suất giao nhận: khung giờ đã đủ số đơn chờ lấy thì từ chối và gợi ý khung trống gần nhất. Gọi sau LockSlot.</summary>
    private async Task<string?> CheckCapacity(DateTime pickup, int exceptOrderId = 0)
    {
        var s = await Shop();
        if (s.MaxPickupsPerHour <= 0) return null;
        async Task<bool> Full(DateTime slot) => await db.Orders.CountAsync(o => o.Id != exceptOrderId && o.Status == OrderStatus.Pending
            && o.PickupAt >= slot && o.PickupAt < slot.AddHours(1)) >= s.MaxPickupsPerHour;
        var start = Schedule.SlotStart(pickup);
        if (!await Full(start)) return null;
        for (var slot = start.AddHours(1); slot < start.AddDays(3); slot = slot.AddHours(1))
            if (await CheckHours(slot) is null && !await Full(slot))
                return $"Khung {start:HH:mm} ngày {start:dd/MM} đã kín lịch lấy đồ. Khung trống gần nhất: {slot:HH:mm dd/MM}.";
        return $"Khung {start:HH:mm} ngày {start:dd/MM} đã kín lịch lấy đồ, hãy chọn ngày khác.";
    }

    private async Task<Order?> FindByIdempotencyKey(int userId, string key) => string.IsNullOrEmpty(key) ? null
        : await db.Orders.AsNoTracking().Include(o => o.Items).Include(o => o.History)
            .FirstOrDefaultAsync(o => o.CustomerId == userId && o.IdempotencyKey == key);

    [HttpPost, Authorize(Roles = "Customer")]
    public async Task<IActionResult> Create(CreateOrderRequest r)
    {
        var userId = User.Id();
        var idemKey = Request.Headers["Idempotency-Key"].ToString().Trim();
        if (idemKey.Length > 64) return Fail("Idempotency-Key quá dài.");
        if (await FindByIdempotencyKey(userId, idemKey) is { } existing) return Ok(OrderViews.Detail(existing));

        if (Schedule.CheckPickup(r.PickupAt, DateTime.Now) is { } pickupError) return Fail(pickupError);
        if ((await CheckHours(r.PickupAt) ?? await CheckHours(r.DeliveryAt)) is { } hourError) return Fail(hourError);
        if (r.Items.Select(i => i.ServiceId).Distinct().Count() != r.Items.Count) return Fail("Dịch vụ bị trùng trong đơn.");

        var ids = r.Items.Select(i => i.ServiceId).ToList();
        var services = await db.Services.Where(s => ids.Contains(s.Id) && s.IsActive).ToDictionaryAsync(s => s.Id);
        if (services.Count != ids.Count) return Fail("Có dịch vụ không còn được cung cấp, hãy chọn lại.");

        if (Schedule.CheckDelivery(r.PickupAt, r.DeliveryAt, services.Values.Max(s => s.EstimatedHours)) is { } deliveryError) return Fail(deliveryError);

        var voucherCode = r.VoucherCode?.Trim().ToUpperInvariant() ?? "";
        var (slotTx, lockError) = await LockSlot(r.PickupAt, userId, voucherCode);
        await using var _ = slotTx;
        if (lockError is not null) return Fail(lockError);
        // Bản gửi lại đã chờ khóa trong lúc bản đầu ghi đơn: trả lại đơn đó thay vì báo khung kín.
        if (slotTx is not null && await FindByIdempotencyKey(userId, idemKey) is { } placed) return Ok(OrderViews.Detail(placed));
        if (await CheckCapacity(r.PickupAt) is { } capacityError) return Fail(capacityError);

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
            if (Loyalty.Eligible(completed, usedRewards, settings.LoyaltyEveryOrders))
            {
                order.LoyaltyDiscount = settings.LoyaltyDiscountAmount;
                order.LoyaltyNote = $"Ưu đãi khách thân thiết (đạt {completed} đơn hoàn thành: giảm {settings.LoyaltyDiscountAmount:#,0}đ)";
            }
        }
        Pricing.Apply(order, settings);
        if (!string.IsNullOrEmpty(voucherCode))
        {
            var voucher = await db.Vouchers.FirstOrDefaultAsync(v => v.Code == voucherCode);
            if (voucher is null) return Fail("Mã giảm giá không tồn tại.");
            var (vDiscount, vError) = Pricing.CalculateVoucher(voucher, order.Subtotal, order.ShippingFee, DateTime.Now);
            if (vError is not null) return Fail(vError);
            order.VoucherCode = voucher.Code;
            order.VoucherDiscount = vDiscount;
            voucher.UsedCount++;
            Pricing.Apply(order, settings);
        }
        await AddHistory(order, string.IsNullOrEmpty(order.VoucherCode) ? "Đặt đơn online" : $"Đặt đơn online (áp dụng mã {order.VoucherCode})");
        db.Orders.Add(order);
        // Khách đăng nhập Google lần đầu chưa có SĐT/địa chỉ: tự lưu lại từ đơn đầu tiên để lần sau không phải nhập lại.
        var customer = await db.Users.FindAsync(userId);
        if (customer is not null)
        {
            if (string.IsNullOrWhiteSpace(customer.Phone)) customer.Phone = order.Phone;
            if (string.IsNullOrWhiteSpace(customer.Address)) customer.Address = order.Address;
        }
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException e) when (order.IdempotencyKey != null && e.IsUniqueViolation("IX_Orders_CustomerId_IdempotencyKey"))
        {
            // Hai request cùng khóa gửi đồng thời: unique index chặn bản thứ hai, trả lại đơn đã tạo. Lỗi DB khác vẫn ném ra.
            log.LogInformation("Duplicate Idempotency-Key from customer {UserId}: returned the existing order", userId);
            if (slotTx is not null) await slotTx.RollbackAsync();
            db.ChangeTracker.Clear();
            return await FindByIdempotencyKey(userId, idemKey) is { } first ? Ok(OrderViews.Detail(first)) : throw new InvalidOperationException("Trùng Idempotency-Key nhưng không tìm thấy đơn.");
        }
        if (slotTx is not null) await slotTx.CommitAsync();
        // Báo tiệm sau khi đơn đã có mã; lỗi ở bước này không làm hỏng đơn đã đặt.
        try { await Notify(order, OrderEvent.Placed); await db.SaveChangesAsync(); }
        catch (DbUpdateException e) { log.LogError(e, "Saving notifications for order {Code} failed", order.Code); db.ChangeTracker.Clear(); }
        return Ok(OrderViews.Detail(order));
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
        return Ok(OrderViews.Detail(o));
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
        return Ok(OrderViews.Detail(o));
    }

    /// <summary>Đổi giờ lấy đồ khi tiệm chưa lấy (khách tự đổi hoặc nhân viên đổi sau khi gọi khách); kiểm tra lại giờ giao.</summary>
    [HttpPut("{id:int}/pickup")]
    public async Task<IActionResult> ReschedulePickup(int id, PickupRequest r)
    {
        var o = await Find(id);
        if (o is null) return Missing();
        if (o.Status != OrderStatus.Pending) return Fail("Tiệm đã lấy đồ, không thể đổi giờ lấy nữa.");
        if (Schedule.CheckPickup(r.PickupAt, DateTime.Now) is { } pickupError) return Fail(pickupError);
        var delivery = r.DeliveryAt ?? o.DeliveryAt.Add(r.PickupAt - o.PickupAt);
        if (await CheckHours(r.PickupAt) is { } e1) return Fail(e1);
        if (Schedule.CheckDelivery(r.PickupAt, delivery, await ProcessingHours(o)) is { } deliveryError) return Fail(deliveryError);
        if (await CheckHours(delivery) is { } e2) return Fail(r.DeliveryAt is null ? $"Giờ giao dời theo sẽ là {delivery:HH:mm dd/MM}, ngoài giờ tiệm. Hãy chọn giờ giao khác." : e2);
        var (slotTx, lockError) = await LockSlot(r.PickupAt);
        await using var _ = slotTx;
        if (lockError is not null) return Fail(lockError);
        if (await CheckCapacity(r.PickupAt, o.Id) is { } capacityError) return Fail(capacityError);
        ApplyRowVersion(o);
        (o.PickupAt, o.DeliveryAt) = (r.PickupAt, delivery);
        var text = $"Đổi lịch: lấy đồ {r.PickupAt:HH:mm dd/MM/yyyy}, giao {delivery:HH:mm dd/MM/yyyy}";
        await AddHistory(o, text);
        await Notify(o, User.IsStaff() ? OrderEvent.ShopRescheduled : OrderEvent.CustomerRescheduled, $"Lấy đồ {Notifier.Fmt(r.PickupAt)}, giao {Notifier.Fmt(delivery)}.");
        await db.SaveChangesAsync();
        if (slotTx is not null) await slotTx.CommitAsync();
        return Ok(OrderViews.Detail(o));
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
        var voucherCode = r.VoucherCode?.Trim().ToUpperInvariant() ?? "";
        await using var vTx = string.IsNullOrEmpty(voucherCode) ? null : await db.Database.BeginTransactionAsync();
        if (!string.IsNullOrEmpty(voucherCode))
        {
            if (!await AcquireAppLock($"voucher:{voucherCode}"))
                return Fail("Mã giảm giá đang được áp dụng cùng lúc, vui lòng thử lại.");
            var voucher = await db.Vouchers.FirstOrDefaultAsync(v => v.Code == voucherCode);
            if (voucher is null) return Fail("Mã giảm giá không tồn tại.");
            var (vDiscount, vError) = Pricing.CalculateVoucher(voucher, order.Subtotal, 0, now, isWalkIn: true);
            if (vError is not null) return Fail(vError);
            order.VoucherCode = voucher.Code;
            order.VoucherDiscount = vDiscount;
            voucher.UsedCount++;
            Pricing.Apply(order, 0, 0);
        }
        if (r.PaidNow)
        {
            order.PaymentStatus = PaymentStatus.Paid;
            order.PaidAt = now;
            order.PaidByUserId = User.Id();
            order.PaidByName = await MyName();
        }
        var vNote = string.IsNullOrEmpty(order.VoucherCode) ? "" : $" · Mã {order.VoucherCode} (-{order.VoucherDiscount:#,0}đ)";
        await AddHistory(order, $"Nhận đơn tại quầy (đã cân/đếm trực tiếp, tổng {order.Total:#,0}đ){vNote}{(r.PaidNow ? " · Đã thanh toán ngay" : "")}");
        db.Orders.Add(order);
        await db.SaveChangesAsync();
        if (vTx is not null) await vTx.CommitAsync();
        return Ok(OrderViews.Detail(order));
    }
}
