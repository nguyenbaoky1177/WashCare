using System.Security.Claims;
using GiatUi.Api.Data;

namespace GiatUi.Api.Services;

public static class AuditExtensions
{
    /// <summary>Ghi nhật ký thao tác quản trị (lưu cùng SaveChanges của nghiệp vụ). Không truyền mật khẩu/OTP/token vào detail.</summary>
    public static void Audit(this AppDbContext db, ClaimsPrincipal user, string userName, string action, string entity, object entityId, string detail = "") =>
        db.AuditLogs.Add(new AuditLog
        {
            UserId = user.Id(), UserName = userName, Action = action, Entity = entity, EntityId = entityId.ToString() ?? "",
            Detail = detail.Length > 500 ? detail[..500] : detail,
        });
}
