using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class VoucherRequest
{
    [Required(ErrorMessage = "Nhập mã giảm giá."), RegularExpression("^[A-Za-z0-9_-]{3,30}$", ErrorMessage = "Mã chỉ gồm chữ, số, gạch ngang/dưới (3–30 ký tự).")]
    public string Code { get; set; } = "";
    [StringLength(200)] public string? Description { get; set; }
    public VoucherType DiscountType { get; set; } = VoucherType.Fixed;
    [Range(0, 10_000_000, ErrorMessage = "Giá trị giảm không hợp lệ.")] public decimal Value { get; set; }
    [Range(0, 50_000_000, ErrorMessage = "Đơn tối thiểu không hợp lệ.")] public decimal MinOrderSubtotal { get; set; }
    [Range(0, 10_000_000, ErrorMessage = "Mức giảm tối đa không hợp lệ.")] public decimal MaxDiscount { get; set; }
    [Range(0, 1_000_000, ErrorMessage = "Số lượt dùng tối đa không hợp lệ.")] public int MaxUses { get; set; }
    public DateTime? ExpiresAt { get; set; }
    public bool AllowWalkIn { get; set; }
    public bool IsActive { get; set; } = true;
}

public class ValidateVoucherRequest
{
    [Required(ErrorMessage = "Nhập mã giảm giá."), StringLength(30)] public string Code { get; set; } = "";
    public decimal Subtotal { get; set; }
    public decimal ShippingFee { get; set; }
    public bool IsWalkIn { get; set; }
}

[Route("api/vouchers")]
public class VouchersController(AppDbContext db) : ApiBase
{
    private async Task<string> MyName() => (await db.Users.Where(u => u.Id == User.Id()).Select(u => u.FullName).FirstOrDefaultAsync()) ?? "";

    /// <summary>Danh sách mã giảm giá đang hoạt động (walkIn=true chỉ trả các mã được phép dùng tại quầy).</summary>
    [HttpGet("active")]
    public Task<List<Voucher>> Active([FromQuery] bool walkIn = false)
    {
        var now = DateTime.Now;
        var q = db.Vouchers.AsNoTracking()
            .Where(v => v.IsActive && (v.ExpiresAt == null || v.ExpiresAt >= now) && (v.MaxUses == 0 || v.UsedCount < v.MaxUses));
        if (walkIn) q = q.Where(v => v.AllowWalkIn && v.DiscountType != VoucherType.FreeShip);
        return q.OrderBy(v => v.MinOrderSubtotal).ThenBy(v => v.Code).ToListAsync();
    }

    /// <summary>Kiểm tra mã giảm giá và tính thử số tiền được giảm theo tạm tính đơn hàng.</summary>
    [HttpPost("validate")]
    public async Task<IActionResult> Validate(ValidateVoucherRequest r)
    {
        var code = r.Code.Trim().ToUpperInvariant();
        var v = await db.Vouchers.AsNoTracking().FirstOrDefaultAsync(x => x.Code == code);
        if (v is null) return Fail("Mã giảm giá không tồn tại.");
        var (discount, error) = Pricing.CalculateVoucher(v, r.Subtotal, r.ShippingFee, DateTime.Now, r.IsWalkIn);
        if (error is not null) return Fail(error);
        return Ok(new { v.Code, v.Description, v.DiscountType, v.Value, v.MinOrderSubtotal, v.MaxDiscount, v.AllowWalkIn, discount });
    }

    [HttpGet, Authorize(Roles = "Admin,Staff")]
    public Task<List<Voucher>> All() =>
        db.Vouchers.AsNoTracking().OrderByDescending(v => v.IsActive).ThenByDescending(v => v.Id).ToListAsync();

    [HttpPost, Authorize(Roles = "Admin")]
    public async Task<IActionResult> Create(VoucherRequest r)
    {
        var err = CheckVoucherValues(r);
        if (err is not null) return Fail(err);
        var code = r.Code.Trim().ToUpperInvariant();
        if (await db.Vouchers.AnyAsync(x => x.Code == code)) return Fail("Mã giảm giá này đã tồn tại.");
        var v = new Voucher();
        CopyTo(r, v, code);
        db.Vouchers.Add(v);
        db.Audit(User, await MyName(), "voucher.create", "Voucher", v.Code, v.Description);
        await db.SaveChangesAsync();
        return Ok(v);
    }

    [HttpPut("{id:int}"), Authorize(Roles = "Admin")]
    public async Task<IActionResult> Update(int id, VoucherRequest r)
    {
        var err = CheckVoucherValues(r);
        if (err is not null) return Fail(err);
        var v = await db.Vouchers.FindAsync(id);
        if (v is null) return NotFound();
        var code = r.Code.Trim().ToUpperInvariant();
        if (await db.Vouchers.AnyAsync(x => x.Code == code && x.Id != id)) return Fail("Mã giảm giá này đã tồn tại.");
        CopyTo(r, v, code);
        db.Audit(User, await MyName(), "voucher.update", "Voucher", v.Code, $"{(v.IsActive ? "Hoạt động" : "Tắt")} · {v.Description}");
        await db.SaveChangesAsync();
        return Ok(v);
    }

    [HttpDelete("{id:int}"), Authorize(Roles = "Admin")]
    public async Task<IActionResult> Delete(int id)
    {
        var v = await db.Vouchers.FindAsync(id);
        if (v is null) return NotFound();
        if (v.UsedCount > 0)
        {
            v.IsActive = false;
            db.Audit(User, await MyName(), "voucher.deactivate", "Voucher", v.Code, $"Đã dùng {v.UsedCount} lượt");
            await db.SaveChangesAsync();
            return Ok(new { message = "Mã đã có người sử dụng nên được chuyển sang ngừng hoạt động." });
        }
        db.Vouchers.Remove(v);
        db.Audit(User, await MyName(), "voucher.delete", "Voucher", v.Code, $"#{id}");
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã xóa mã giảm giá." });
    }

    private static string? CheckVoucherValues(VoucherRequest r)
    {
        if (r.DiscountType == VoucherType.Percent && (r.Value <= 0 || r.Value > 100))
            return "Phần trăm giảm phải từ 1% đến 100%.";
        if (r.DiscountType == VoucherType.Fixed && r.Value < 1000)
            return "Mức giảm cố định tối thiểu là 1.000đ.";
        return null;
    }

    private static void CopyTo(VoucherRequest r, Voucher v, string code)
    {
        v.Code = code;
        v.Description = r.Description?.Trim() ?? "";
        v.DiscountType = r.DiscountType;
        v.Value = r.DiscountType == VoucherType.FreeShip ? 0 : Math.Round(r.Value);
        v.MinOrderSubtotal = Math.Round(r.MinOrderSubtotal);
        v.MaxDiscount = r.DiscountType == VoucherType.Percent ? Math.Round(r.MaxDiscount) : 0;
        v.MaxUses = r.MaxUses;
        v.ExpiresAt = r.ExpiresAt;
        v.AllowWalkIn = r.DiscountType != VoucherType.FreeShip && r.AllowWalkIn;
        v.IsActive = r.IsActive;
    }
}
