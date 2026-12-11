using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class CreateUserRequest : RegisterRequest
{
    public Role Role { get; set; }
}

public class UpdateUserRequest
{
    public Role Role { get; set; }
    public bool IsActive { get; set; }
    [StringLength(100, MinimumLength = 6, ErrorMessage = Rules.PasswordError)] public string? NewPassword { get; set; }
}

[Route("api/admin"), Authorize(Roles = "Admin")]
public class AdminController(AppDbContext db, IPasswordHasher<User> hasher) : ApiBase
{
    [HttpGet("users")]
    public async Task<IEnumerable<object>> Users(string? q, Role? role)
    {
        var query = db.Users.AsNoTracking();
        if (role != null) query = query.Where(u => u.Role == role);
        if (!string.IsNullOrWhiteSpace(q))
        {
            q = q.Trim();
            query = query.Where(u => u.FullName.Contains(q) || u.Email.Contains(q) || u.Phone.Contains(q));
        }
        var list = await query.OrderByDescending(u => u.CreatedAt).Take(200).ToListAsync();
        var ids = list.Select(u => u.Id).ToList();
        var orderStats = await db.Orders.AsNoTracking()
            .Where(o => ids.Contains(o.CustomerId))
            .GroupBy(o => o.CustomerId)
            .Select(g => new { CustomerId = g.Key, Total = g.Count(), Completed = g.Count(o => o.Status == OrderStatus.Completed) })
            .ToDictionaryAsync(x => x.CustomerId);
        var settings = await db.Settings.AsNoTracking().SingleAsync();
        return list.Select(u =>
        {
            var st = orderStats.GetValueOrDefault(u.Id);
            var completed = st?.Completed ?? 0;
            return new
            {
                u.Id, u.FullName, u.Email, u.Phone, u.Address, u.Role, u.IsActive, u.CreatedAt,
                totalOrders = st?.Total ?? 0,
                completedOrders = completed,
                isLoyal = u.Role == Role.Customer && settings.LoyaltyEveryOrders > 0 && completed >= settings.LoyaltyEveryOrders,
            };
        });
    }

    [HttpPost("users")]
    public async Task<IActionResult> Create(CreateUserRequest r)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        if (await db.Users.AnyAsync(u => u.Email == email)) return Fail("Email này đã được đăng ký.");
        var user = new User { Email = email, FullName = r.FullName.Trim(), Phone = r.Phone, Address = r.Address?.Trim() ?? "", Role = r.Role };
        user.PasswordHash = hasher.HashPassword(user, r.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    [HttpPut("users/{id:int}")]
    public async Task<IActionResult> Update(int id, UpdateUserRequest r)
    {
        var user = await db.Users.FindAsync(id);
        if (user is null) return NotFound();
        if (id == User.Id()) return Fail("Không thể tự khóa, đổi quyền hay đặt lại mật khẩu của chính mình tại đây.");
        (user.Role, user.IsActive) = (r.Role, r.IsActive);
        if (!string.IsNullOrEmpty(r.NewPassword))
        {
            user.PasswordHash = hasher.HashPassword(user, r.NewPassword);
            user.TokenVersion++;
        }
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    /// <summary>Doanh thu tính theo ngày thu tiền (đơn đã thanh toán).</summary>
    [HttpGet("stats")]
    public async Task<IActionResult> Stats(DateOnly? from, DateOnly? to)
    {
        var end = to ?? DateOnly.FromDateTime(DateTime.Today);
        var start = from ?? end.AddDays(-29);
        if (start > end || end.DayNumber - start.DayNumber > 366) return Fail("Khoảng thời gian không hợp lệ (tối đa 1 năm).");
        var a = start.ToDateTime(TimeOnly.MinValue);
        var b = end.AddDays(1).ToDateTime(TimeOnly.MinValue);

        var paid = await db.Orders.AsNoTracking().Include(o => o.Items)
            .Where(o => o.PaymentStatus == PaymentStatus.Paid && o.PaidAt >= a && o.PaidAt < b).ToListAsync();
        var periodOrders = await db.Orders.AsNoTracking().Where(o => o.CreatedAt >= a && o.CreatedAt < b).ToListAsync();
        var created = periodOrders.GroupBy(o => o.Status).Select(g => new { g.Key, N = g.Count() }).ToList();
        var byDate = paid.ToLookup(o => DateOnly.FromDateTime(o.PaidAt!.Value));
        var now = DateTime.Now;
        var openOrders = await db.Orders.AsNoTracking()
            .Where(o => o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned).ToListAsync();
        var overdueCount = openOrders.Count(o => o.Status switch
        {
            OrderStatus.Pending => o.PickupAt < now,
            OrderStatus.Returning => (o.ReturnAt ?? o.DeliveryAt) < now,
            _ => o.DeliveryAt < now,
        });
        var returnedInPeriod = periodOrders.Count(o => o.Status == OrderStatus.Returned);
        var rated = periodOrders.Where(o => o.Rating != null).ToList();
        var refundTotal = paid.Sum(o => o.RefundAmount);

        return Ok(new
        {
            from = start, to = end,
            revenue = paid.Sum(o => Math.Max(0, o.Total - o.RefundAmount)),
            refundTotal,
            shippingRevenue = paid.Sum(o => o.ShippingFee),
            paidOrders = paid.Count,
            newOrders = created.Sum(c => c.N),
            newCustomers = await db.Users.CountAsync(u => u.Role == Role.Customer && u.CreatedAt >= a && u.CreatedAt < b),
            operations = new
            {
                pendingPickup = openOrders.Count(o => o.Status == OrderStatus.Pending),
                pickedUpInPeriod = periodOrders.Count(o => o.Status != OrderStatus.Pending && o.Status != OrderStatus.Cancelled),
                pendingWeigh = openOrders.Count(o => o.Status == OrderStatus.Received),
                weighedInPeriod = periodOrders.Count(o => o.WeighedAt != null),
                waitingConfirm = openOrders.Count(o => o.Status == OrderStatus.Quoted),
                washing = openOrders.Count(o => o.Status == OrderStatus.Washing),
                readyForDelivery = openOrders.Count(o => o.Status is OrderStatus.Done or OrderStatus.Delivering),
                deliveredInPeriod = periodOrders.Count(o => o.Status == OrderStatus.Completed),
                returningOpen = openOrders.Count(o => o.Status == OrderStatus.Returning),
                returnedInPeriod,
                deliveryFailures = periodOrders.Sum(o => o.DeliveryFailCount),
                overdueCount,
                openComplaints = await db.Orders.CountAsync(o => o.ComplaintStatus == "Open"),
                avgRating = rated.Count > 0 ? Math.Round(rated.Average(o => o.Rating!.Value), 1) : (double?)null,
                reviewCount = rated.Count,
            },
            byDay = Enumerable.Range(0, end.DayNumber - start.DayNumber + 1).Select(i => start.AddDays(i))
                .Select(d => new { date = d, revenue = byDate[d].Sum(o => Math.Max(0, o.Total - o.RefundAmount)), orders = byDate[d].Count() }),
            byService = paid.SelectMany(o => o.Items).GroupBy(i => new { i.ServiceName, i.Unit })
                .Select(g => new { name = g.Key.ServiceName, quantity = g.Sum(i => i.Quantity), unit = g.Key.Unit, revenue = g.Sum(i => Math.Round(i.UnitPrice * i.Quantity, 0, MidpointRounding.AwayFromZero)) })
                .OrderByDescending(x => x.revenue),
            byStatus = created.ToDictionary(c => c.Key.ToString(), c => c.N),
        });
    }
}
