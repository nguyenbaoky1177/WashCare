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
public class AdminController(AppDbContext db, IPasswordHasher<User> hasher, Notifier notifier) : ApiBase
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
        // Tài khoản đang hoạt động lên trước: tài khoản đã khóa (nhân viên nghỉ) không che người đang làm.
        var list = await query.OrderByDescending(u => u.IsActive).ThenByDescending(u => u.CreatedAt).Take(200).ToListAsync();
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
        db.Audit(User, await MyName(), "user.create", "User", email, $"Quyền {r.Role}");
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    private async Task<string> MyName() => (await db.Users.FindAsync(User.Id()))!.FullName;

    [HttpPut("users/{id:int}")]
    public async Task<IActionResult> Update(int id, UpdateUserRequest r)
    {
        var user = await db.Users.FindAsync(id);
        if (user is null) return NotFound();
        if (id == User.Id()) return Fail("Không thể tự khóa, đổi quyền hay đặt lại mật khẩu của chính mình tại đây.");
        var changes = new List<string>();
        if (user.Role != r.Role) changes.Add($"quyền {user.Role} → {r.Role}");
        if (user.IsActive != r.IsActive) changes.Add(r.IsActive ? "mở khóa" : "khóa tài khoản");
        if (!string.IsNullOrEmpty(r.NewPassword)) changes.Add("đặt lại mật khẩu");
        (user.Role, user.IsActive) = (r.Role, r.IsActive);
        if (!string.IsNullOrEmpty(r.NewPassword))
        {
            user.PasswordHash = hasher.HashPassword(user, r.NewPassword);
            user.TokenVersion++;
        }
        var me = await MyName();
        if (!r.IsActive || r.Role == Role.Customer)
        {
            // Nhân viên nghỉ việc / bị khóa: trả các chuyến đang phụ trách về hàng chờ và báo admin phân công lại.
            var orders = await db.Orders.Include(o => o.History).Where(o => o.AssignedStaffId == id
                && o.Status != OrderStatus.Completed && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned).ToListAsync();
            var admins = await notifier.ActiveIds(Role.Admin);
            foreach (var o in orders)
            {
                (o.AssignedStaffId, o.AssignedStaffName) = (null, "");
                o.History.Add(new OrderHistory { Status = o.Status, Note = $"Bỏ phân công {user.FullName} (tài khoản bị khóa / đổi quyền)", ChangedBy = me, ChangedByUserId = User.Id() });
                foreach (var a in admins.Where(a => a != User.Id()))
                    notifier.Add(a, "order.Unassigned", $"Đơn {o.Code} cần phân công lại", $"{user.FullName} không còn phụ trách đơn này.", NotificationPriority.Action, o);
            }
            if (orders.Count > 0) changes.Add($"bỏ phân công {orders.Count} đơn");
        }
        if (changes.Count > 0) db.Audit(User, me, "user.update", "User", user.Email, string.Join("; ", changes));
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    /// <summary>Nhật ký thao tác quản trị, mới nhất trước.</summary>
    [HttpGet("audit")]
    public async Task<object> AuditLog(string? q, int page = 1)
    {
        const int size = 30;
        var query = db.AuditLogs.AsNoTracking();
        if (!string.IsNullOrWhiteSpace(q))
        {
            q = q.Trim();
            query = query.Where(a => a.UserName.Contains(q) || a.Action.Contains(q) || a.EntityId.Contains(q) || a.Detail.Contains(q));
        }
        var total = await query.CountAsync();
        var items = await query.OrderByDescending(a => a.Id).Skip((Math.Clamp(page, 1, 10_000) - 1) * size).Take(size).ToListAsync();
        return new { total, pageSize = size, items };
    }

    /// <summary>Doanh thu tính theo ngày thu tiền (đơn đã thanh toán).</summary>
    /// <summary>
    /// Sổ quỹ một ngày: tiền đã thu theo người thu và hình thức (đối soát tiền mặt nhân viên nộp lại),
    /// kèm hoàn tiền trong ngày. Tính theo thời điểm xác nhận thu, không theo ngày đặt đơn.
    /// </summary>
    [HttpGet("cashbook")]
    public async Task<object> Cashbook(DateOnly? date)
    {
        var d = date ?? DateOnly.FromDateTime(DateTime.Today);
        var (a, b) = (d.ToDateTime(TimeOnly.MinValue), d.AddDays(1).ToDateTime(TimeOnly.MinValue));
        var paid = await db.Orders.AsNoTracking().Where(o => o.PaymentStatus == PaymentStatus.Paid && o.PaidAt >= a && o.PaidAt < b)
            .OrderBy(o => o.PaidAt).Select(o => new { o.Id, o.Code, o.ContactName, o.Total, o.PaymentMethod, o.PaidAt, o.PaidByUserId, o.PaidByName }).ToListAsync();
        var refunds = await db.Orders.AsNoTracking().Where(o => o.RefundedAt >= a && o.RefundedAt < b)
            .Select(o => new { o.Id, o.Code, o.RefundAmount, o.RefundNote, o.RefundedAt }).ToListAsync();
        var collectorNames = await db.Users.AsNoTracking()
            .Where(u => paid.Select(o => o.PaidByUserId).Contains(u.Id))
            .ToDictionaryAsync(u => u.Id, u => u.FullName);
        return new
        {
            date = d,
            cash = paid.Where(o => o.PaymentMethod == PaymentMethod.Cash).Sum(o => o.Total),
            transfer = paid.Where(o => o.PaymentMethod == PaymentMethod.Transfer).Sum(o => o.Total),
            refund = refunds.Sum(o => o.RefundAmount),
            // Gom theo ID người thu (tránh gộp nhầm khi trùng tên hoặc đổi tên); đơn cũ chưa có ID thì gom theo PaidByName.
            byCollector = paid.GroupBy(o => o.PaidByUserId is { } uid ? $"id:{uid}" : $"name:{(string.IsNullOrEmpty(o.PaidByName) ? "Không ghi người thu" : o.PaidByName)}")
                .Select(g =>
                {
                    var first = g.First();
                    var label = first.PaidByUserId is { } uid && collectorNames.TryGetValue(uid, out var cur) ? cur
                        : (string.IsNullOrEmpty(first.PaidByName) ? "Không ghi người thu" : first.PaidByName);
                    return new
                    {
                        name = label, orders = g.Count(),
                        cash = g.Where(o => o.PaymentMethod == PaymentMethod.Cash).Sum(o => o.Total),
                        transfer = g.Where(o => o.PaymentMethod == PaymentMethod.Transfer).Sum(o => o.Total),
                    };
                }).OrderByDescending(x => x.cash),
            payments = paid,
            refunds,
        };
    }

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
        var overdueCount = openOrders.Count(o => OrderFlow.IsOverdue(o, now));
        var returnedInPeriod = periodOrders.Count(o => o.Status == OrderStatus.Returned);
        var rated = periodOrders.Where(o => o.Rating != null).ToList();
        var refundTotal = paid.Sum(o => o.RefundAmount);
        var validPeriod = periodOrders.Where(o => o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned).ToList();
        var voucherUsed = validPeriod.Where(o => !string.IsNullOrEmpty(o.VoucherCode) && o.VoucherDiscount > 0).ToList();

        return Ok(new
        {
            from = start, to = end,
            revenue = paid.Sum(o => Math.Max(0, o.Total - o.RefundAmount)),
            refundTotal,
            shippingRevenue = paid.Sum(o => o.ShippingFee),
            paidOrders = paid.Count,
            newOrders = created.Sum(c => c.N),
            newCustomers = await db.Users.CountAsync(u => u.Role == Role.Customer && u.CreatedAt >= a && u.CreatedAt < b),
            promotions = new
            {
                voucherDiscountTotal = voucherUsed.Sum(o => o.VoucherDiscount),
                voucherOrders = voucherUsed.Count,
                loyaltyDiscountTotal = validPeriod.Sum(o => o.LoyaltyDiscount),
                loyaltyOrders = validPeriod.Count(o => o.LoyaltyDiscount > 0),
                topVouchers = voucherUsed.GroupBy(o => o.VoucherCode)
                    .Select(g => new { code = g.Key, orders = g.Count(), discount = g.Sum(o => o.VoucherDiscount) })
                    .OrderByDescending(x => x.orders).ThenByDescending(x => x.discount)
                    .Take(5),
            },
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
