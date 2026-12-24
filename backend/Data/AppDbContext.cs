using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<Service> Services => Set<Service>();
    public DbSet<Order> Orders => Set<Order>();
    public DbSet<OrderItem> OrderItems => Set<OrderItem>();
    public DbSet<OrderHistory> OrderHistories => Set<OrderHistory>();
    public DbSet<ShopSettings> Settings => Set<ShopSettings>();
    public DbSet<Address> Addresses => Set<Address>();
    public DbSet<Notification> Notifications => Set<Notification>();
    public DbSet<DeviceToken> DeviceTokens => Set<DeviceToken>();
    public DbSet<AuditLog> AuditLogs => Set<AuditLog>();
    public DbSet<Voucher> Vouchers => Set<Voucher>();
    public DbSet<OrderMessage> OrderMessages => Set<OrderMessage>();

    protected override void ConfigureConventions(ModelConfigurationBuilder b)
    {
        b.Properties<decimal>().HavePrecision(18, 2);
        b.Properties<Enum>().HaveConversion<string>().HaveMaxLength(20);
    }

    protected override void OnModelCreating(ModelBuilder b)
    {
        b.Entity<User>().HasIndex(u => u.Email).IsUnique();
        b.Entity<Order>().HasOne(o => o.Customer).WithMany().HasForeignKey(o => o.CustomerId).OnDelete(DeleteBehavior.Restrict);
        b.Entity<Order>().HasIndex(o => new { o.Status, o.CreatedAt });
        b.Entity<Order>().HasIndex(o => new { o.PaymentStatus, o.PaidAt });
        b.Entity<Order>().HasIndex(o => o.AssignedStaffId);
        // Danh sách đơn mới nhất (trang 1 của nhân viên / khách): đọc theo index, không phải sắp xếp cả bảng.
        b.Entity<Order>().HasIndex(o => new { o.CreatedAt, o.Id }).IsDescending();
        b.Entity<Order>().HasIndex(o => new { o.CustomerId, o.CreatedAt });
        b.Entity<Order>().HasIndex(o => new { o.CustomerId, o.IdempotencyKey }).IsUnique().HasFilter("[IdempotencyKey] IS NOT NULL");
        b.Entity<OrderItem>().HasOne(i => i.Service).WithMany().HasForeignKey(i => i.ServiceId).OnDelete(DeleteBehavior.Restrict);
        b.Entity<ShopSettings>().Property(s => s.Id).ValueGeneratedNever();
        b.Entity<Address>().HasOne<User>().WithMany().HasForeignKey(a => a.UserId).OnDelete(DeleteBehavior.Cascade);
        b.Entity<Address>().HasIndex(a => a.UserId);
        b.Entity<Notification>().HasOne<User>().WithMany().HasForeignKey(n => n.UserId).OnDelete(DeleteBehavior.Cascade);
        b.Entity<Notification>().HasOne(n => n.Order).WithMany().HasForeignKey(n => n.OrderId).OnDelete(DeleteBehavior.NoAction);
        b.Entity<Notification>().HasIndex(n => new { n.UserId, n.Id });
        b.Entity<Notification>().HasIndex(n => new { n.PushState, n.NextAttemptAt });
        b.Entity<Notification>().HasIndex(n => new { n.UserId, n.DedupKey }).IsUnique().HasFilter("[DedupKey] IS NOT NULL");
        b.Entity<DeviceToken>().HasOne<User>().WithMany().HasForeignKey(d => d.UserId).OnDelete(DeleteBehavior.Cascade);
        b.Entity<DeviceToken>().HasIndex(d => d.Token).IsUnique();
        b.Entity<AuditLog>().HasIndex(a => a.At);
        b.Entity<Voucher>().HasIndex(v => v.Code).IsUnique();
        b.Entity<OrderMessage>().HasOne(m => m.Order).WithMany().HasForeignKey(m => m.OrderId).OnDelete(DeleteBehavior.Cascade);
        b.Entity<OrderMessage>().HasIndex(m => new { m.OrderId, m.Id });
        b.Entity<OrderMessage>().HasIndex(m => new { m.CustomerId, m.OrderId, m.Id });
    }
}

public static class DbErrors
{
    /// <summary>Lỗi do vi phạm đúng unique index này (SQL Server 2601/2627), không phải lỗi database khác.</summary>
    public static bool IsUniqueViolation(this DbUpdateException e, string index) =>
        e.InnerException is SqlException { Number: 2601 or 2627 } sql && sql.Message.Contains(index);
}
