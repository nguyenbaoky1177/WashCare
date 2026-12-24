using Microsoft.EntityFrameworkCore.Diagnostics;
using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;
using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.FileProviders;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;

var builder = WebApplication.CreateBuilder(args);
var config = builder.Configuration;
var jwtKey = TokenService.LoadKey(config, builder.Environment.ContentRootPath);

builder.Services.AddSingleton<PushSignal>();
builder.Services.AddSingleton<RealtimeInterceptor>();
builder.Services.AddDbContext<AppDbContext>((sp, o) => o.UseSqlServer(config.GetConnectionString("Default"),
    sql => sql.UseQuerySplittingBehavior(QuerySplittingBehavior.SplitQuery)).AddInterceptors(sp.GetRequiredService<RealtimeInterceptor>())
    // EF tự ghi Error cho mọi lần SaveChanges lỗi, kể cả trùng khóa mà code đã xử lý. Lỗi chưa xử lý vẫn được
    // middleware bên dưới ghi kèm request; chỗ nào tự bắt lỗi thì tự ghi log.
    .ConfigureWarnings(w => w.Log((CoreEventId.SaveChangesFailed, LogLevel.Debug), (RelationalEventId.CommandError, LogLevel.Debug))));
builder.Services.AddScoped<Notifier>();
builder.Services.AddSingleton<FcmSender>();
builder.Services.AddSingleton<EmailSender>();
builder.Services.Configure<SmtpOptions>(config.GetSection("Smtp"));
builder.Services.Configure<ReminderOptions>(config.GetSection("Reminders"));
builder.Services.AddHostedService<NotificationDispatcher>();
builder.Services.AddHostedService<ReminderService>();
builder.Services.AddSignalR().AddJsonProtocol(o => o.PayloadSerializerOptions.Converters.Add(new JsonStringEnumConverter()));
builder.Services.AddSingleton<Microsoft.AspNetCore.SignalR.IUserIdProvider, SubUserIdProvider>();
builder.Services.AddSingleton(jwtKey);
builder.Services.AddSingleton<TokenService>();
builder.Services.AddSingleton<GoogleAuthService>();
builder.Services.AddSingleton<SuggestService>();
builder.Services.AddSingleton<IPasswordHasher<User>, PasswordHasher<User>>();
builder.Services.AddMemoryCache();
builder.Services.AddControllers().AddJsonOptions(o =>
{
    o.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter(allowIntegerValues: false));
    o.JsonSerializerOptions.Converters.Add(new LocalDateTimeConverter());
});

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(o =>
{
    o.MapInboundClaims = false;
    o.TokenValidationParameters = new TokenValidationParameters
    {
        ValidIssuer = config["Jwt:Issuer"], ValidAudience = config["Jwt:Issuer"], IssuerSigningKey = jwtKey,
        RoleClaimType = "role", ClockSkew = TimeSpan.FromMinutes(1),
    };
    // Kiểm tra lại trong DB: tài khoản bị khóa / đổi quyền / đổi mật khẩu có hiệu lực ngay.
    o.Events = new JwtBearerEvents
    {
        // WebSocket không gửi được header Authorization: SignalR truyền token qua query string.
        OnMessageReceived = ctx =>
        {
            if (ctx.Request.Path.StartsWithSegments("/hubs") && ctx.Request.Query["access_token"] is { Count: > 0 } t) ctx.Token = t;
            return Task.CompletedTask;
        },
        OnTokenValidated = async ctx =>
        {
            var db = ctx.HttpContext.RequestServices.GetRequiredService<AppDbContext>();
            var id = ctx.Principal!.Id();
            var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == id);
            if (user is null || !user.IsActive || ctx.Principal!.FindFirstValue("ver") != user.TokenVersion.ToString()
                || ctx.Principal!.FindFirstValue("role") != user.Role.ToString())
                ctx.Fail("Phiên đăng nhập không còn hợp lệ.");
        }
    };
});
builder.Services.AddAuthorization();

builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    // Có thể nâng giới hạn trong môi trường kiểm thử tự động qua RateLimit__Auth / RateLimit__Ai.
    foreach (var (name, perMinute) in new[] { ("auth", config.GetValue("RateLimit:Auth", 30)), ("ai", config.GetValue("RateLimit:Ai", 15)) })
        o.AddPolicy(name, ctx => RateLimitPartition.GetFixedWindowLimiter(ctx.Connection.RemoteIpAddress?.ToString() ?? "",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = perMinute, Window = TimeSpan.FromMinutes(1) }));
});

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(o =>
{
    var scheme = new OpenApiSecurityScheme { Type = SecuritySchemeType.Http, Scheme = "bearer", Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "bearer" } };
    o.AddSecurityDefinition("bearer", scheme);
    o.AddSecurityRequirement(new OpenApiSecurityRequirement { [scheme] = [] });
});

var app = builder.Build();

using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    db.Database.Migrate();
    Seed.Run(db, scope.ServiceProvider.GetRequiredService<IPasswordHasher<User>>());
}

app.UseExceptionHandler(e => e.Run(async ctx =>
{
    var ex = ctx.Features.Get<IExceptionHandlerFeature>()?.Error;
    var conflict = ex is DbUpdateConcurrencyException;
    if (!conflict && ex is not null)
        ctx.RequestServices.GetRequiredService<ILogger<Program>>().LogError(ex, "Unhandled exception on {Method} {Path}", ctx.Request.Method, ctx.Request.Path);
    ctx.Response.StatusCode = conflict ? 409 : 500;
    await ctx.Response.WriteAsJsonAsync(new { message = conflict ? "Dữ liệu vừa được người khác cập nhật, hãy tải lại." : "Lỗi máy chủ, vui lòng thử lại." });
}));

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

// Không cho trang khác nhúng web vào iframe (chống clickjacking), trình duyệt không đoán kiểu file.
app.Use((ctx, next) =>
{
    ctx.Response.Headers.XFrameOptions = "DENY";
    ctx.Response.Headers.XContentTypeOptions = "nosniff";
    ctx.Response.Headers["Referrer-Policy"] = "strict-origin-when-cross-origin";
    return next();
});
app.UseDefaultFiles();
app.UseStaticFiles();
Directory.CreateDirectory(Uploads.Folder(app.Environment.ContentRootPath));
app.UseStaticFiles(new StaticFileOptions
{
    FileProvider = new PhysicalFileProvider(Uploads.Folder(app.Environment.ContentRootPath)),
    RequestPath = Uploads.Url,
    OnPrepareResponse = c => c.Context.Response.Headers.XContentTypeOptions = "nosniff",
});
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.MapHub<NotifyHub>("/hubs/notify");
app.Map("/api/{**path}", () => Results.NotFound(new { message = "Không tìm thấy API." }));
app.MapFallbackToFile("index.html");
app.Run();

/// <summary>Mọi thời gian trong hệ thống là giờ địa phương của tiệm; client gửi kèm múi giờ (VD "...Z") thì đổi về giờ tiệm.</summary>
sealed class LocalDateTimeConverter : JsonConverter<DateTime>
{
    public override DateTime Read(ref Utf8JsonReader reader, Type type, JsonSerializerOptions options)
    {
        var d = reader.GetDateTime();
        return d.Kind == DateTimeKind.Unspecified ? d : DateTime.SpecifyKind(d.ToLocalTime(), DateTimeKind.Unspecified);
    }

    public override void Write(Utf8JsonWriter writer, DateTime value, JsonSerializerOptions options) => writer.WriteStringValue(value);
}
