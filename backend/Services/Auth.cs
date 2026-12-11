using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using GiatUi.Api.Data;
using Microsoft.IdentityModel.Tokens;

namespace GiatUi.Api.Services;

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
