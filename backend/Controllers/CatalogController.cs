using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class ServiceRequest
{
    [Required(ErrorMessage = "Nhập tên dịch vụ."), StringLength(100)] public string Name { get; set; } = "";
    [Required(ErrorMessage = "Nhập danh mục."), StringLength(50)] public string Category { get; set; } = "";
    [StringLength(500)] public string? Description { get; set; }
    [Required, RegularExpression("^(kg|cái|bộ|đôi)$", ErrorMessage = "Đơn vị phải là kg, cái, bộ hoặc đôi.")] public string Unit { get; set; } = "kg";
    [Range(1000, 10_000_000, ErrorMessage = "Giá từ 1.000đ đến 10.000.000đ.")] public decimal Price { get; set; }
    [Range(1, 240, ErrorMessage = "Thời gian xử lý từ 1 đến 240 giờ.")] public int EstimatedHours { get; set; }
    [StringLength(300)] public string? Tags { get; set; }
    [StringLength(10)] public string? Icon { get; set; }
    [RegularExpression(@"^(/uploads/[a-f0-9]{32}\.(jpg|png|webp)|/images/services/[a-z0-9-]+\.svg)$", ErrorMessage = "Ảnh dịch vụ không hợp lệ, hãy tải ảnh lên lại.")] public string? ImageUrl { get; set; }
    public bool IsActive { get; set; } = true;

    public void CopyTo(Service s)
    {
        var newPrice = Math.Round(Price);
        if (s.Id == 0 || s.Price != newPrice) s.PriceEffectiveFrom = DateTime.Now;
        (s.Name, s.Category, s.Description, s.Unit) = (Name.Trim(), Category.Trim(), Description?.Trim() ?? "", Unit);
        (s.Price, s.EstimatedHours, s.Tags, s.IsActive) = (newPrice, EstimatedHours, Tags?.Trim() ?? "", IsActive);
        s.Icon = string.IsNullOrWhiteSpace(Icon) ? "🧺" : Icon.Trim();
        s.ImageUrl = ImageUrl ?? "";
    }
}

public class SettingsRequest
{
    [Required(ErrorMessage = "Nhập tên tiệm."), StringLength(100)] public string ShopName { get; set; } = "";
    [StringLength(15)] public string? ShopPhone { get; set; }
    [StringLength(250)] public string? ShopAddress { get; set; }
    [Range(0, 1_000_000, ErrorMessage = "Phí giao nhận từ 0 đến 1.000.000đ.")] public decimal ShippingFee { get; set; }
    [Range(0, 100_000_000, ErrorMessage = "Mức miễn phí giao nhận không hợp lệ.")] public decimal FreeShipFrom { get; set; }
    [RegularExpression("^[A-Za-z0-9]{0,20}$", ErrorMessage = "Mã ngân hàng chỉ gồm chữ và số (VD: MB, VCB).")] public string? BankCode { get; set; }
    [RegularExpression(@"^\d{0,30}$", ErrorMessage = "Số tài khoản chỉ gồm chữ số.")] public string? BankAccountNo { get; set; }
    [StringLength(100)] public string? BankAccountName { get; set; }
    [RegularExpression(@"^(0\d{9})?$", ErrorMessage = "Số MoMo gồm 10 chữ số, bắt đầu bằng 0.")] public string? MomoPhone { get; set; }
    [Range(0, 100, ErrorMessage = "Số đơn ưu đãi từ 0 đến 100.")] public int LoyaltyEveryOrders { get; set; } = 10;
    [Range(0, 1_000_000, ErrorMessage = "Mức giảm giá từ 0 đến 1.000.000đ.")] public decimal LoyaltyDiscountAmount { get; set; } = 15000;
    [StringLength(500)] public string? CompensationPolicy { get; set; }
    [Range(0, 23, ErrorMessage = "Giờ mở cửa từ 0 đến 23.")] public int OpenHour { get; set; } = 7;
    [Range(1, 24, ErrorMessage = "Giờ đóng cửa từ 1 đến 24.")] public int CloseHour { get; set; } = 21;
    [StringLength(1000)] public string? ClosedDates { get; set; }
    [Range(0, 500, ErrorMessage = "Số đơn lấy mỗi giờ từ 0 đến 500 (0 = không giới hạn).")] public int MaxPickupsPerHour { get; set; }
}

public class SuggestRequest
{
    [StringLength(50)] public string? ItemType { get; set; }
    [StringLength(50)] public string? Material { get; set; }
    [StringLength(300)] public string? Note { get; set; }
    public bool Urgent { get; set; }
}

[Route("api")]
public class CatalogController(AppDbContext db) : ApiBase
{
    // Giặt sấy theo kg là dịch vụ chính của tiệm nên đứng đầu bảng giá.
    private Task<List<Service>> ActiveServices() =>
        db.Services.AsNoTracking().Where(s => s.IsActive).OrderBy(s => s.Unit != "kg").ThenBy(s => s.Category).ThenBy(s => s.Price).ToListAsync();

    [HttpGet("services")]
    public Task<List<Service>> Services() => ActiveServices();

    [HttpGet("services/all"), Authorize(Roles = "Admin")]
    public Task<List<Service>> AllServices() => db.Services.AsNoTracking().OrderBy(s => s.Category).ThenBy(s => s.Name).ToListAsync();

    [HttpPost("services/image"), Authorize(Roles = "Admin"), RequestSizeLimit(Uploads.MaxBytes + 65536)]
    public async Task<IActionResult> UploadImage(IFormFile? file, [FromServices] IWebHostEnvironment env)
    {
        var (url, error) = await Uploads.SaveImage(file, env.ContentRootPath);
        return url is null ? Fail(error!) : Ok(new { url });
    }

    [HttpPost("services"), Authorize(Roles = "Admin")]
    public async Task<Service> Create(ServiceRequest r)
    {
        var s = new Service();
        r.CopyTo(s);
        db.Services.Add(s);
        db.Audit(User, await MyName(), "service.create", "Service", s.Name, $"{s.Price:#,0}đ/{s.Unit}");
        await db.SaveChangesAsync();
        return s;
    }

    [HttpPut("services/{id:int}"), Authorize(Roles = "Admin")]
    public async Task<ActionResult<Service>> Update(int id, ServiceRequest r, [FromServices] IWebHostEnvironment env)
    {
        var s = await db.Services.FindAsync(id);
        if (s is null) return NotFound();
        var oldImg = s.ImageUrl;
        var (oldPrice, oldActive) = (s.Price, s.IsActive);
        r.CopyTo(s);
        db.Audit(User, await MyName(), "service.update", "Service", s.Name, $"{s.Name}: giá {oldPrice:#,0} → {s.Price:#,0}đ{(oldActive != s.IsActive ? (s.IsActive ? "; mở lại" : "; ngừng cung cấp") : "")}");
        await db.SaveChangesAsync();
        if (!string.IsNullOrEmpty(oldImg) && oldImg != s.ImageUrl) Uploads.DeleteIfUploaded(oldImg, env.ContentRootPath);
        return s;
    }

    /// <summary>Xóa nếu chưa có đơn nào dùng; ngược lại chỉ ngừng cung cấp để giữ lịch sử.</summary>
    [HttpDelete("services/{id:int}"), Authorize(Roles = "Admin")]
    public async Task<IActionResult> Delete(int id, [FromServices] IWebHostEnvironment env)
    {
        var s = await db.Services.FindAsync(id);
        if (s is null) return NotFound();
        var oldImg = s.ImageUrl;
        var used = await db.OrderItems.AnyAsync(i => i.ServiceId == id);
        if (used) s.IsActive = false; else db.Services.Remove(s);
        db.Audit(User, await MyName(), used ? "service.deactivate" : "service.delete", "Service", s.Name, $"#{id}");
        await db.SaveChangesAsync();
        if (!used) Uploads.DeleteIfUploaded(oldImg, env.ContentRootPath);
        return Ok(new { message = used ? "Dịch vụ đã có đơn hàng nên được chuyển sang ngừng cung cấp." : "Đã xóa dịch vụ." });
    }

    [HttpGet("settings")]
    public Task<ShopSettings> Settings() => db.Settings.AsNoTracking().SingleAsync();

    [HttpPut("settings"), Authorize(Roles = "Admin")]
    public async Task<ActionResult<ShopSettings>> UpdateSettings(SettingsRequest r)
    {
        if (r.OpenHour >= r.CloseHour) return Fail("Giờ đóng cửa phải sau giờ mở cửa.");
        if (Schedule.ParseClosedDates(r.ClosedDates) is not { } closed)
            return Fail("Ngày nghỉ không hợp lệ: nhập dạng 2027-02-17, cách nhau bởi dấu phẩy.");
        var s = await db.Settings.SingleAsync();
        (s.OpenHour, s.CloseHour, s.MaxPickupsPerHour) = (r.OpenHour, r.CloseHour, r.MaxPickupsPerHour);
        s.ClosedDates = string.Join(",", closed.Order().Select(d => d.ToString("yyyy-MM-dd")));
        (s.ShopName, s.ShopPhone, s.ShopAddress) = (r.ShopName.Trim(), r.ShopPhone?.Trim() ?? "", r.ShopAddress?.Trim() ?? "");
        (s.ShippingFee, s.FreeShipFrom) = (Math.Round(r.ShippingFee), Math.Round(r.FreeShipFrom));
        (s.BankCode, s.BankAccountNo, s.BankAccountName, s.MomoPhone) =
            (r.BankCode ?? "", r.BankAccountNo ?? "", r.BankAccountName?.Trim() ?? "", r.MomoPhone ?? "");
        (s.LoyaltyEveryOrders, s.LoyaltyDiscountAmount, s.CompensationPolicy) =
            (r.LoyaltyEveryOrders, Math.Round(r.LoyaltyDiscountAmount), r.CompensationPolicy?.Trim() ?? "");
        db.Audit(User, await MyName(), "settings.update", "Settings", 1,
            $"Phí giao {s.ShippingFee:#,0}đ, miễn phí từ {s.FreeShipFrom:#,0}đ, giờ {s.OpenHour}h-{s.CloseHour}h");
        await db.SaveChangesAsync();
        return s;
    }

    private async Task<string> MyName() => (await db.Users.FindAsync(User.Id()))!.FullName;

    [HttpPost("suggest"), EnableRateLimiting("ai")]
    public async Task<SuggestResult> Suggest(SuggestRequest r, [FromServices] SuggestService suggest, CancellationToken ct) =>
        await suggest.Suggest(await ActiveServices(), r.ItemType ?? "", r.Material ?? "", r.Note ?? "", r.Urgent, ct);
}
