using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class HandoverRequest
{
    [StringLength(300)] public string? Note { get; set; }
}

/// <summary>
/// Bàn giao ca: nhân viên xem việc mình đang giữ và tiền đã thu trong ngày, rồi trả các chuyến chưa đi về hàng chờ
/// để ca sau nhận. Đơn đang cầm đồ trên đường (đang giao / đang trả) không trả về được, phải xử lý xong trước.
/// </summary>
[Route("api/shift"), Authorize(Roles = "Staff,Admin")]
public class ShiftController(AppDbContext db, Notifier notifier) : ApiBase
{
    private static readonly OrderStatus[] Releasable = [OrderStatus.Pending, OrderStatus.Done];
    private static readonly OrderStatus[] Closed = [OrderStatus.Completed, OrderStatus.Cancelled, OrderStatus.Returned];

    [HttpGet]
    public async Task<object> Summary()
    {
        var me = User.Id();
        var name = (await db.Users.FindAsync(me))!.FullName;
        var today = DateTime.Today;
        var open = await db.Orders.AsNoTracking().Where(o => o.AssignedStaffId == me && !Closed.Contains(o.Status))
            .OrderBy(o => o.PickupAt).Select(o => new { o.Id, o.Code, o.Status, o.ContactName, o.Address, o.PickupAt, o.DeliveryAt }).ToListAsync();
        var paid = await db.Orders.AsNoTracking()
            .Where(o => o.PaymentStatus == PaymentStatus.Paid
                && (o.PaidByUserId == me || (o.PaidByUserId == null && o.PaidByName == name))
                && o.PaidAt >= today && o.PaidAt < today.AddDays(1))
            .Select(o => new { o.Total, o.PaymentMethod }).ToListAsync();
        return new
        {
            open,
            releasable = open.Count(o => Releasable.Contains(o.Status)),
            onTheRoad = open.Count(o => o.Status is OrderStatus.Delivering or OrderStatus.Returning),
            cashToHandIn = paid.Where(p => p.PaymentMethod == PaymentMethod.Cash).Sum(p => p.Total),
            paidOrders = paid.Count,
        };
    }

    [HttpPost("handover")]
    public async Task<IActionResult> Handover(HandoverRequest r)
    {
        var me = User.Id();
        var name = (await db.Users.FindAsync(me))!.FullName;
        var orders = await db.Orders.Include(o => o.History)
            .Where(o => o.AssignedStaffId == me && Releasable.Contains(o.Status)).ToListAsync();
        if (orders.Count == 0) return Fail("Bạn không giữ chuyến nào cần bàn giao.");
        var note = r.Note?.Trim() ?? "";
        foreach (var o in orders)
        {
            (o.AssignedStaffId, o.AssignedStaffName) = (null, "");
            o.History.Add(new OrderHistory { Status = o.Status, Note = $"Bàn giao ca: trả chuyến về hàng chờ{(note == "" ? "" : $". {note}")}", ChangedBy = name, ChangedByUserId = me });
        }
        // Quản lý biết có chuyến vừa trả về để sắp xếp người nhận.
        foreach (var admin in await notifier.ActiveIds(Role.Admin))
            if (admin != me)
                notifier.Add(admin, "ShiftHandover", $"{name} bàn giao ca: {orders.Count} chuyến chờ người nhận",
                    $"{string.Join(", ", orders.Select(o => o.Code))}{(note == "" ? "" : $". {note}")}", NotificationPriority.Important);
        db.Audit(User, name, "shift.handover", "User", me.ToString(), $"{orders.Count} chuyến: {string.Join(", ", orders.Select(o => o.Code))}");
        await db.SaveChangesAsync();
        return Ok(new { released = orders.Count, codes = orders.Select(o => o.Code) });
    }
}
