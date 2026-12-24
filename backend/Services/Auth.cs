using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using GiatUi.Api.Data;
using Google.Apis.Auth;
using Microsoft.IdentityModel.Tokens;

namespace GiatUi.Api.Services;

public record GoogleUserInfo(string Email, string FullName, bool EmailVerified);

/// <summary>Xác thực Google ID Token (OAuth 2.0 / OpenID Connect) bằng khóa công khai chính thức của Google.</summary>
public class GoogleAuthService(IConfiguration config, ILogger<GoogleAuthService> log)
{
    private string[] ClientIds => (config["Google:ClientId"] ?? "")
        .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    /// <summary>Web Client ID đầu tiên (công khai) để Web/App hiển thị nút Đăng nhập bằng Google.</summary>
    public string PrimaryClientId => ClientIds.FirstOrDefault() ?? "";

    public bool Enabled => ClientIds.Length > 0;

    public async Task<GoogleUserInfo?> VerifyAsync(string idToken)
    {
        if (!Enabled || string.IsNullOrWhiteSpace(idToken)) return null;
        try
        {
            var payload = await GoogleJsonWebSignature.ValidateAsync(idToken, new GoogleJsonWebSignature.ValidationSettings
            {
                Audience = ClientIds,
            });
            if (string.IsNullOrWhiteSpace(payload.Email)) return null;
            var name = !string.IsNullOrWhiteSpace(payload.Name)
                ? payload.Name.Trim()
                : payload.Email.Split('@')[0];
            if (name.Length > 100) name = name[..100];
            return new GoogleUserInfo(payload.Email.Trim().ToLowerInvariant(), name, payload.EmailVerified);
        }
        catch (InvalidJwtException ex)
        {
            log.LogWarning(ex, "Google ID token không hợp lệ hoặc đã hết hạn.");
            return null;
        }
    }
}

public class TokenService(IConfiguration config, SymmetricSecurityKey key)
{
    public string Create(User u)
    {
        var jwt = new JwtSecurityToken(
            issuer: config["Jwt:Issuer"], audience: config["Jwt:Issuer"],
            claims: [new Claim("sub", u.Id.ToString()), new Claim("ver", u.TokenVersion.ToString()), new Claim("role", u.Role.ToString())],
            expires: DateTime.UtcNow.AddHours(config.GetValue("Jwt:Hours", 12)),
            signingCredentials: new SigningCredentials(key, SecurityAlgorithms.HmacSha256));
        return new JwtSecurityTokenHandler().WriteToken(jwt);
    }

    public static string CreateRefreshToken() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(48)).Replace('+', '-').Replace('/', '_').TrimEnd('=');

    public static string HashRefreshToken(string raw) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(raw)));

    /// <summary>Lấy khóa từ cấu hình; nếu trống thì sinh ngẫu nhiên một lần và lưu vào jwt.key (không commit).</summary>
    public static SymmetricSecurityKey LoadKey(IConfiguration config, string contentRoot)
    {
        var key = config["Jwt:Key"];
        if (string.IsNullOrWhiteSpace(key))
        {
            var path = Path.Combine(contentRoot, "jwt.key");
            if (!File.Exists(path)) File.WriteAllText(path, Convert.ToBase64String(RandomNumberGenerator.GetBytes(48)));
            key = File.ReadAllText(path).Trim();
        }
        return new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key));
    }
}

public static class ClaimsExtensions
{
    public static int Id(this ClaimsPrincipal p) => int.Parse(p.FindFirstValue("sub")!);
    public static bool IsStaff(this ClaimsPrincipal p) => p.IsInRole(nameof(Role.Staff)) || p.IsInRole(nameof(Role.Admin));
}
