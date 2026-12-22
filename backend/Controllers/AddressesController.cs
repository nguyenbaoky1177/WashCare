using System.ComponentModel.DataAnnotations;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Controllers;

public class AddressRequest
{
    [StringLength(50)] public string? Label { get; set; }
    [Required(ErrorMessage = "Nhập tên người nhận."), StringLength(100)] public string RecipientName { get; set; } = "";
    [Required(ErrorMessage = "Nhập số điện thoại."), RegularExpression(Rules.Phone, ErrorMessage = Rules.PhoneError)] public string Phone { get; set; } = "";
    [Required(ErrorMessage = "Nhập địa chỉ."), StringLength(250, MinimumLength = 5, ErrorMessage = "Địa chỉ từ 5 đến 250 ký tự.")] public string FullAddress { get; set; } = "";
    public bool IsDefault { get; set; }
}

/// <summary>
/// Sổ địa chỉ theo tài khoản, dùng chung cho Web và Mobile. Đơn hàng chép địa chỉ tại lúc đặt
/// nên sửa / xóa địa chỉ ở đây không làm đổi địa chỉ của đơn cũ.
/// </summary>
[Route("api/addresses"), Authorize(Roles = "Customer")]
public class AddressesController(AppDbContext db) : ApiBase
{
    public const int Max = 20;

    private IQueryable<Address> Mine() { var me = User.Id(); return db.Addresses.Where(a => a.UserId == me); }

    private static object Dto(Address a) => new { a.Id, a.Label, a.RecipientName, a.Phone, a.FullAddress, a.IsDefault, a.UpdatedAt };

    private async Task<List<object>> All() =>
        (await Mine().AsNoTracking().OrderByDescending(a => a.IsDefault).ThenByDescending(a => a.UpdatedAt).ToListAsync()).Select(Dto).ToList();

    private static string Norm(string s) => string.Join(' ', s.Trim().ToLowerInvariant().Split(' ', StringSplitOptions.RemoveEmptyEntries));

    [HttpGet]
    public Task<List<object>> List() => All();

    [HttpPost]
    public async Task<IActionResult> Create(AddressRequest r)
    {
        var list = await Mine().ToListAsync();
        if (list.Count >= Max) return Fail($"Sổ địa chỉ tối đa {Max} địa chỉ.");
        if (list.Any(a => Norm(a.FullAddress) == Norm(r.FullAddress))) return Fail("Địa chỉ này đã có trong sổ.");
        var a = new Address { UserId = User.Id() };
        Copy(r, a, list.Count == 0 || r.IsDefault, list);
        db.Addresses.Add(a);
        await db.SaveChangesAsync();
        return Ok(await All());
    }

    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, AddressRequest r)
    {
        var list = await Mine().ToListAsync();
        var a = list.FirstOrDefault(x => x.Id == id);
        if (a is null) return NotFound(new { message = "Địa chỉ không còn tồn tại, hãy tải lại." });
        if (list.Any(x => x.Id != id && Norm(x.FullAddress) == Norm(r.FullAddress))) return Fail("Địa chỉ này đã có trong sổ.");
        // Không cho bỏ mặc định mà không chọn địa chỉ khác làm mặc định.
        Copy(r, a, r.IsDefault || a.IsDefault, list);
        await db.SaveChangesAsync();
        return Ok(await All());
    }

    [HttpPost("{id:int}/default")]
    public async Task<IActionResult> SetDefault(int id)
    {
        var list = await Mine().ToListAsync();
        if (list.All(x => x.Id != id)) return NotFound(new { message = "Địa chỉ không còn tồn tại, hãy tải lại." });
        foreach (var x in list) x.IsDefault = x.Id == id;
        await db.SaveChangesAsync();
        return Ok(await All());
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var list = await Mine().ToListAsync();
        var a = list.FirstOrDefault(x => x.Id == id);
        if (a is null) return Ok(await All()); // đã xóa ở thiết bị khác
        db.Addresses.Remove(a);
        if (a.IsDefault && list.Where(x => x.Id != id).MaxBy(x => x.UpdatedAt) is { } next) next.IsDefault = true;
        await db.SaveChangesAsync();
        return Ok(await All());
    }

    /// <summary>Chuyển sổ địa chỉ cũ lưu trên máy lên tài khoản; bỏ qua địa chỉ trùng, chỉ thêm đến khi đủ giới hạn.</summary>
    [HttpPost("import")]
    public async Task<IActionResult> Import([MaxLength(Max)] List<AddressRequest> items)
    {
        var list = await Mine().ToListAsync();
        var added = 0;
        foreach (var r in items)
        {
            if (list.Count >= Max || list.Any(a => Norm(a.FullAddress) == Norm(r.FullAddress))) continue;
            var a = new Address { UserId = User.Id() };
            Copy(r, a, list.Count == 0 || (r.IsDefault && list.All(x => !x.IsDefault)), list);
            db.Addresses.Add(a);
            list.Add(a);
            added++;
        }
        await db.SaveChangesAsync();
        return Ok(new { added, items = await All() });
    }

    private static void Copy(AddressRequest r, Address a, bool isDefault, List<Address> list)
    {
        if (isDefault) foreach (var x in list) x.IsDefault = false;
        (a.Label, a.RecipientName, a.Phone, a.FullAddress) = (r.Label?.Trim() ?? "", r.RecipientName.Trim(), r.Phone, r.FullAddress.Trim());
        (a.IsDefault, a.UpdatedAt) = (isDefault, DateTime.Now);
    }
}
