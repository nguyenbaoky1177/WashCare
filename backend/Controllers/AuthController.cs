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

public class GoogleLoginRequest
{
    [Required(ErrorMessage = "Thiếu mã xác thực từ Google.")] public string IdToken { get; set; } = "";
}

public class RefreshTokenRequest
{
    [Required(ErrorMessage = "Thiếu refresh token.")] public string RefreshToken { get; set; } = "";
}

[Route("api/auth")]
public class AuthController(AppDbContext db, IPasswordHasher<User> hasher, TokenService tokens, GoogleAuthService google) : ApiBase
{
    private async Task<object> IssueSession(User u)
    {
        var rawRefresh = TokenService.CreateRefreshToken();
        u.RefreshTokenHash = TokenService.HashRefreshToken(rawRefresh);
        u.RefreshTokenExpiresAt = DateTime.Now.AddDays(7);
        await db.SaveChangesAsync();
        return new { token = tokens.Create(u), refreshToken = rawRefresh, user = UserDto.From(u) };
    }

    /// <summary>Thông tin cấu hình công khai cho các phương thức đăng nhập (VD: Google Client ID).</summary>
    [HttpGet("providers")]
    public object Providers() => new { googleClientId = google.PrimaryClientId };

    /// <summary>Cấp lại Access Token mới bằng Refresh Token (duy trì phiên đăng nhập mượt mà 7 ngày).</summary>
    [HttpPost("refresh"), EnableRateLimiting("auth")]
    public async Task<IActionResult> Refresh(RefreshTokenRequest r)
    {
        var hash = TokenService.HashRefreshToken(r.RefreshToken.Trim());
        var user = await db.Users.FirstOrDefaultAsync(u => u.RefreshTokenHash == hash);
        if (user is null || !user.IsActive || user.RefreshTokenExpiresAt is null || user.RefreshTokenExpiresAt < DateTime.Now)
            return Unauthorized(new { message = "Phiên làm mới đã hết hạn, vui lòng đăng nhập lại." });
        return Ok(await IssueSession(user));
    }

    /// <summary>Thu hồi Refresh Token khi người dùng đăng xuất chủ động.</summary>
    [HttpPost("logout"), Authorize]
    public async Task<IActionResult> Logout()
    {
        var user = await db.Users.FindAsync(User.Id());
        if (user is not null)
        {
            user.RefreshTokenHash = "";
            user.RefreshTokenExpiresAt = null;
            await db.SaveChangesAsync();
        }
        return Ok(new { message = "Đã đăng xuất." });
    }

    /// <summary>Đăng nhập hoặc tự tạo tài khoản khách hàng bằng Google ID Token (không cần nhập lại email/tên/mật khẩu).</summary>
    [HttpPost("google"), EnableRateLimiting("auth")]
    public async Task<IActionResult> GoogleLogin(GoogleLoginRequest r)
    {
        if (!google.Enabled)
            return Fail("Tiệm chưa cấu hình đăng nhập bằng Google.");
        var info = await google.VerifyAsync(r.IdToken);
        if (info is null || !info.EmailVerified)
            return Fail("Phiên xác thực Google không hợp lệ hoặc đã hết hạn. Vui lòng thử lại.");

        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == info.Email);
        if (user is not null)
        {
            if (!user.IsActive) return Fail("Tài khoản đã bị khóa.");
            if (string.IsNullOrWhiteSpace(user.FullName) && !string.IsNullOrWhiteSpace(info.FullName))
                user.FullName = info.FullName;
            return Ok(await IssueSession(user));
        }

        user = new User
        {
            Email = info.Email,
            FullName = info.FullName,
            Phone = "",
            Address = "",
            PasswordHash = "",
            Role = Role.Customer,
            IsActive = true,
        };
        db.Users.Add(user);
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException)
        {
            // Trường hợp bấm đúp song song tạo trùng email: đọc lại bản ghi vừa tạo.
            db.ChangeTracker.Clear();
            user = await db.Users.FirstOrDefaultAsync(u => u.Email == info.Email);
            if (user is null) throw;
            if (!user.IsActive) return Fail("Tài khoản đã bị khóa.");
        }
        return Ok(await IssueSession(user));
    }

    [HttpPost("register"), EnableRateLimiting("auth")]
    public async Task<IActionResult> Register(RegisterRequest r)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        if (await db.Users.AnyAsync(u => u.Email == email)) return Fail("Email này đã được đăng ký.");
        var user = new User { Email = email, FullName = r.FullName.Trim(), Phone = r.Phone, Address = r.Address?.Trim() ?? "", Role = Role.Customer };
        user.PasswordHash = hasher.HashPassword(user, r.Password);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(await IssueSession(user));
    }

    [HttpPost("login"), EnableRateLimiting("auth")]
    public async Task<IActionResult> Login(LoginRequest r)
    {
        var email = r.Email.Trim().ToLowerInvariant();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email);
        if (user is null) return Fail("Email hoặc mật khẩu không đúng.");
        if (string.IsNullOrEmpty(user.PasswordHash))
            return Fail("Tài khoản này chưa đặt mật khẩu (đăng nhập bằng Google hoặc tạo tại quầy). Hãy chọn Tiếp tục với Google hoặc Quên mật khẩu.");
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, r.Password) == PasswordVerificationResult.Failed)
            return Fail("Email hoặc mật khẩu không đúng.");
        if (!user.IsActive) return Fail("Tài khoản đã bị khóa.");
        return Ok(await IssueSession(user));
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
        if (string.IsNullOrEmpty(user.PasswordHash))
            return Fail("Tài khoản đăng nhập bằng Google chưa có mật khẩu. Hãy dùng Quên mật khẩu để tạo mật khẩu mới.");
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, r.CurrentPassword) == PasswordVerificationResult.Failed)
            return Fail("Mật khẩu hiện tại không đúng.");
        user.PasswordHash = hasher.HashPassword(user, r.NewPassword);
        user.TokenVersion++;
        return Ok(await IssueSession(user));
    }

    /// <summary>
    /// Tạo mã OTP 6 chữ số (hết hạn sau 15 phút) và gửi qua email. Chỉ môi trường Development
    /// chưa cấu hình SMTP mới trả mã về client để demo; production không bao giờ trả mã.
    /// </summary>
    [HttpPost("forgot-password"), EnableRateLimiting("auth")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest r, [FromServices] IWebHostEnvironment env,
        [FromServices] EmailSender mail, [FromServices] ILogger<AuthController> log)
    {
        const string generic = "Nếu email tồn tại trong hệ thống, mã OTP đã được gửi tới email đó (hiệu lực 15 phút).";
        var demo = env.IsDevelopment() && !mail.Enabled;
        if (!mail.Enabled && !demo)
            return StatusCode(503, new { message = "Tiệm chưa cấu hình gửi email. Vui lòng liên hệ tiệm để được cấp lại mật khẩu." });
        var email = r.Email.Trim().ToLowerInvariant();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email && u.IsActive);
        if (user is null) return Ok(new { message = generic });
        // Chống spam: mỗi phút chỉ gửi một mã (trả cùng thông báo để không lộ email có tồn tại).
        if (user.ResetCodeExpiresAt is { } exp && exp > DateTime.Now.AddMinutes(14)) return Ok(new { message = generic });
        var code = RandomNumberGenerator.GetInt32(100000, 1000000).ToString();
        user.ResetCode = code;
        user.ResetCodeExpiresAt = DateTime.Now.AddMinutes(15);
        await db.SaveChangesAsync();
        if (demo) return Ok(new { message = "Đã tạo mã OTP (môi trường demo, chưa cấu hình email).", demoCode = code });
        try
        {
            await mail.Send(user.Email, "Mã đặt lại mật khẩu WashCare",
                $"Mã đặt lại mật khẩu của bạn là: {code}\n\nMã có hiệu lực 15 phút. Nếu bạn không yêu cầu, hãy bỏ qua email này.");
        }
        catch (Exception ex)
        {
            log.LogError(ex, "Gửi email OTP thất bại cho user {UserId}", user.Id);
            (user.ResetCode, user.ResetCodeExpiresAt) = ("", null);
            await db.SaveChangesAsync();
            return StatusCode(503, new { message = "Không gửi được email lúc này, vui lòng thử lại sau ít phút." });
        }
        return Ok(new { message = generic });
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
