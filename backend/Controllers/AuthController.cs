using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace GiatUi.Api.Controllers;

public record UserDto(int Id, string FullName, string Email, string Phone, string Address, Role Role, bool IsActive, DateTime CreatedAt)
{
    public static UserDto From(User u) => new(u.Id, u.FullName, u.Email, u.Phone, u.Address, u.Role, u.IsActive, u.CreatedAt);
}

public class LoginRequest
{
    [Required(ErrorMessage = "Nhập email.")] public string Email { get; set; } = "";
    [Required(ErrorMessage = "Nhập mật khẩu.")] public string Password { get; set; } = "";
}

public class ProfileRequest
{
    [Required(ErrorMessage = "Nhập họ tên."), StringLength(100)] public string FullName { get; set; } = "";
    [Required(ErrorMessage = "Nhập số điện thoại."), RegularExpression(Rules.Phone, ErrorMessage = Rules.PhoneError)] public string Phone { get; set; } = "";
    [StringLength(250)] public string? Address { get; set; }
}

public class RegisterRequest : ProfileRequest
{
    [Required(ErrorMessage = "Nhập email."), EmailAddress(ErrorMessage = "Email không hợp lệ."), StringLength(150)] public string Email { get; set; } = "";
    [Required, StringLength(100, MinimumLength = 6, ErrorMessage = Rules.PasswordError)] public string Password { get; set; } = "";
}

public class ChangePasswordRequest
{
    [Required(ErrorMessage = "Nhập mật khẩu hiện tại.")] public string CurrentPassword { get; set; } = "";
    [Required, StringLength(100, MinimumLength = 6, ErrorMessage = Rules.PasswordError)] public string NewPassword { get; set; } = "";
}

public class DeviceTokenRequest
{
    [StringLength(300)] public string Token { get; set; } = "";
}

public class ForgotPasswordRequest
{
    [Required(ErrorMessage = "Nhập email."), EmailAddress(ErrorMessage = "Email không hợp lệ.")] public string Email { get; set; } = "";
}

public class ResetPasswordRequest
{
    [Required(ErrorMessage = "Nhập email."), EmailAddress(ErrorMessage = "Email không hợp lệ.")] public string Email { get; set; } = "";
    [Required(ErrorMessage = "Nhập mã OTP 6 chữ số."), StringLength(10)] public string Code { get; set; } = "";
    [Required, StringLength(100, MinimumLength = 6, ErrorMessage = Rules.PasswordError)] public string NewPassword { get; set; } = "";
}

[Route("api/auth")]
public class AuthController(AppDbContext db, IPasswordHasher<User> hasher, TokenService tokens) : ApiBase
{
    private object Session(User u) => new { token = tokens.Create(u), user = UserDto.From(u) };

    [HttpPost("register"), EnableRateLimiting("auth")]
    public async Task<IActionResult> Register(RegisterRequest r)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        if (await db.Users.AnyAsync(u => u.Email == email)) return Fail("Email này đã được đăng ký.");
        var user = new User { Email = email, FullName = r.FullName.Trim(), Phone = r.Phone, Address = r.Address?.Trim() ?? "", Role = Role.Customer };
        user.PasswordHash = hasher.HashPassword(user, r.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(Session(user));
    }

    [HttpPost("login"), EnableRateLimiting("auth")]
    public async Task<IActionResult> Login(LoginRequest r)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email);
        if (user is null) return Fail("Email hoặc mật khẩu không đúng.");
        if (string.IsNullOrEmpty(user.PasswordHash))
            return Fail("Tài khoản khách tại quầy chưa đặt mật khẩu. Vui lòng dùng Quên mật khẩu hoặc liên hệ tiệm.");
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, r.Password) == PasswordVerificationResult.Failed)
            return Fail("Email hoặc mật khẩu không đúng.");
        if (!user.IsActive) return Fail("Tài khoản đã bị khóa.");
        return Ok(Session(user));
    }

    [HttpGet("me"), Authorize]
    public async Task<UserDto> Me() => UserDto.From((await db.Users.FindAsync(User.Id()))!);

    /// <summary>Tiến độ khách hàng thân thiết (số đơn hoàn thành & quyền hưởng ưu đãi ở đơn kế tiếp).</summary>
    [HttpGet("loyalty"), Authorize(Roles = "Customer")]
    public async Task<object> Loyalty()
    {
        var id = User.Id();
        var s = await db.Settings.AsNoTracking().SingleAsync();
        var completed = await db.Orders.CountAsync(o => o.CustomerId == id && o.Status == OrderStatus.Completed);
        var usedRewards = await db.Orders.CountAsync(o => o.CustomerId == id && o.LoyaltyDiscount > 0 && o.Status != OrderStatus.Cancelled);
        var enabled = s.LoyaltyEveryOrders > 0 && s.LoyaltyDiscountAmount > 0;
        var eligible = enabled && completed >= (usedRewards + 1) * s.LoyaltyEveryOrders;
        var progress = enabled ? completed % s.LoyaltyEveryOrders : 0;
        return new
        {
            completedOrders = completed,
            usedRewards,
            everyOrders = s.LoyaltyEveryOrders,
            discountAmount = s.LoyaltyDiscountAmount,
            eligible,
            progress = eligible ? s.LoyaltyEveryOrders : progress,
            remaining = eligible ? 0 : (enabled ? s.LoyaltyEveryOrders - progress : 0),
        };
    }

    [HttpPut("me"), Authorize]
    public async Task<UserDto> Update(ProfileRequest r)
    {
        var user = (await db.Users.FindAsync(User.Id()))!;
        (user.FullName, user.Phone, user.Address) = (r.FullName.Trim(), r.Phone, r.Address?.Trim() ?? "");
        await db.SaveChangesAsync();
        return UserDto.From(user);
    }

    [HttpPost("change-password"), Authorize, EnableRateLimiting("auth")]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest r)
    {
        var user = (await db.Users.FindAsync(User.Id()))!;
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, r.CurrentPassword) == PasswordVerificationResult.Failed)
            return Fail("Mật khẩu hiện tại không đúng.");
        user.PasswordHash = hasher.HashPassword(user, r.NewPassword);
        user.TokenVersion++;
        await db.SaveChangesAsync();
        return Ok(Session(user));
    }

    /// <summary>Đăng ký hoặc xóa FCM device token cho Push Notification trên App Flutter.</summary>
    [HttpPost("device-token"), Authorize]
    public async Task<IActionResult> SaveDeviceToken(DeviceTokenRequest r)
    {
        var user = (await db.Users.FindAsync(User.Id()))!;
        user.DeviceToken = r.Token?.Trim() ?? "";
        await db.SaveChangesAsync();
        return Ok(new { ok = true });
    }

    /// <summary>Tạo mã OTP 6 chữ số đặt lại mật khẩu (hết hạn sau 15 phút).</summary>
    [HttpPost("forgot-password"), EnableRateLimiting("auth")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest r, [FromServices] IWebHostEnvironment env)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email && u.IsActive);
        if (user is null) return Ok(new { message = "Nếu email tồn tại trong hệ thống, mã OTP đặt lại mật khẩu đã được tạo (hiệu lực 15 phút)." });
        var code = RandomNumberGenerator.GetInt32(100000, 1000000).ToString();
        user.ResetCode = code;
        user.ResetCodeExpiresAt = DateTime.Now.AddMinutes(15);
        await db.SaveChangesAsync();
        return Ok(new
        {
            message = "Đã tạo mã OTP đặt lại mật khẩu (hiệu lực 15 phút).",
            demoCode = env.IsDevelopment() ? code : null,
        });
    }

    /// <summary>Đặt lại mật khẩu bằng mã OTP 6 chữ số.</summary>
    [HttpPost("reset-password"), EnableRateLimiting("auth")]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest r, [FromServices] IMemoryCache cache)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email && u.IsActive);
        if (user is null || string.IsNullOrEmpty(user.ResetCode) || user.ResetCodeExpiresAt is null || user.ResetCodeExpiresAt < DateTime.Now)
            return Fail("Mã OTP không đúng hoặc đã hết hạn.");
        if (user.ResetCode != r.Code.Trim())
        {
            // Mã 6 số: sai quá 5 lần thì hủy mã, chống dò mã bằng nhiều địa chỉ IP.
            var key = $"otp-fail:{user.Id}";
            var fails = cache.GetOrCreate(key, e => { e.AbsoluteExpirationRelativeToNow = TimeSpan.FromMinutes(15); return 0; }) + 1;
            cache.Set(key, fails, TimeSpan.FromMinutes(15));
            if (fails >= 5)
            {
                (user.ResetCode, user.ResetCodeExpiresAt) = ("", null);
                cache.Remove(key);
                await db.SaveChangesAsync();
                return Fail("Nhập sai mã quá 5 lần, mã đã bị hủy. Hãy yêu cầu mã mới.");
            }
            return Fail("Mã OTP không đúng hoặc đã hết hạn.");
        }
        cache.Remove($"otp-fail:{user.Id}");
        user.PasswordHash = hasher.HashPassword(user, r.NewPassword);
        user.ResetCode = "";
        user.ResetCodeExpiresAt = null;
        user.TokenVersion++;
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã đặt lại mật khẩu thành công. Bạn có thể đăng nhập bằng mật khẩu mới." });
    }
}
