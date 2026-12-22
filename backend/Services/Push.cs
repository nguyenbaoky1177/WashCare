using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using GiatUi.Api.Data;
using Google.Apis.Auth.OAuth2;
using Microsoft.EntityFrameworkCore;

namespace GiatUi.Api.Services;

/// <summary>Đánh thức dispatcher ngay khi có thông báo mới (không phải chờ chu kỳ quét).</summary>
public class PushSignal
{
    private readonly SemaphoreSlim sem = new(0);
    public void Wake() { if (sem.CurrentCount == 0) sem.Release(); }
    public Task WaitAsync(TimeSpan timeout, CancellationToken ct) => sem.WaitAsync(timeout, ct);
}

public enum PushResult { Sent, InvalidToken, Retry }

/// <summary>
/// Gửi qua Firebase Cloud Messaging HTTP v1. Cấu hình Firebase:CredentialsPath trỏ tới file service account
/// (không commit). Thiếu cấu hình thì push tắt, thông báo vẫn có trong app.
/// </summary>
public class FcmSender
{
    private readonly HttpClient http = new() { Timeout = TimeSpan.FromSeconds(15) };
    private readonly GoogleCredential? credential;
    private readonly string projectId = "";

    public FcmSender(IConfiguration config, ILogger<FcmSender> log)
    {
        var path = config["Firebase:CredentialsPath"];
        if (string.IsNullOrWhiteSpace(path)) return;
        if (!File.Exists(path)) { log.LogWarning("Firebase:CredentialsPath không tồn tại: push bị tắt."); return; }
#pragma warning disable CS0618 // file service account do chủ tiệm tự cấp, không nhận từ người dùng
        credential = GoogleCredential.FromFile(path).CreateScoped("https://www.googleapis.com/auth/firebase.messaging");
#pragma warning restore CS0618
        projectId = config["Firebase:ProjectId"] ?? System.Text.Json.JsonDocument.Parse(File.ReadAllText(path)).RootElement.GetProperty("project_id").GetString()!;
    }

    public bool Enabled => credential != null;

    /// <summary>
    /// Mỗi đơn chỉ giữ 1 thông báo trên máy: tin mới của cùng đơn thay tin cũ (VD "đã đồng ý" thay "chờ xác nhận"),
    /// gửi lại khi retry cũng không hiện trùng. App gỡ tag này khi khách mở đơn.
    /// </summary>
    public static string Tag(Notification n) => n.OrderId is { } id ? $"o{id}" : $"n{n.Id}";

    public async Task<PushResult> Send(string token, Notification n, CancellationToken ct)
    {
        var accessToken = await credential!.UnderlyingCredential.GetAccessTokenForRequestAsync(cancellationToken: ct);
        var body = new
        {
            message = new
            {
                token,
                notification = new { title = n.Title, body = n.Body },
                data = new Dictionary<string, string>
                {
                    ["notificationId"] = n.Id.ToString(), ["type"] = n.Type, ["orderId"] = n.OrderId?.ToString() ?? "",
                },
                android = new
                {
                    priority = n.Priority == NotificationPriority.Info ? "normal" : "high",
                    notification = new { tag = Tag(n), channel_id = "orders", visibility = "private" },
                },
            },
        };
        using var req = new HttpRequestMessage(HttpMethod.Post, $"https://fcm.googleapis.com/v1/projects/{projectId}/messages:send")
        {
            Content = JsonContent.Create(body),
        };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        using var res = await http.SendAsync(req, ct);
        if (res.IsSuccessStatusCode) return PushResult.Sent;
        var text = await res.Content.ReadAsStringAsync(ct);
        return res.StatusCode == HttpStatusCode.NotFound || text.Contains("UNREGISTERED") || text.Contains("INVALID_ARGUMENT")
            ? PushResult.InvalidToken : PushResult.Retry;
    }
}

/// <summary>
/// Outbox worker: gửi push cho thông báo Pending, thử lại có giãn cách khi lỗi, tối đa 5 lần.
/// Backend khởi động lại thì bản ghi Pending vẫn còn trong DB và được gửi tiếp.
/// </summary>
public class NotificationDispatcher(IServiceScopeFactory scopes, FcmSender fcm, PushSignal signal, ILogger<NotificationDispatcher> log) : BackgroundService
{
    public const int MaxAttempts = 5;
    public const int BatchSize = 100;
    // Thông báo quá cũ (đơn đã đổi trạng thái từ lâu) chỉ còn trong app, không đẩy lên màn hình khóa nữa.
    public static readonly TimeSpan PushMaxAge = TimeSpan.FromHours(1);

    protected override async Task ExecuteAsync(CancellationToken stop)
    {
        while (!stop.IsCancellationRequested)
        {
            // Lô đầy nghĩa là còn tồn (sau khi backend tắt lâu/FCM lỗi): xử lý tiếp ngay, không chờ 30 giây mỗi 100 bản ghi.
            try { while (await RunOnce(stop) == BatchSize) { } }
            catch (Exception ex) when (!stop.IsCancellationRequested) { log.LogError(ex, "Notification dispatch failed"); }
            try { await signal.WaitAsync(TimeSpan.FromSeconds(30), stop); } catch (OperationCanceledException) { }
        }
    }

    /// <summary>
    /// Thiết bị của đúng người nhận và đã đăng ký trước khi thông báo phát sinh:
    /// máy vừa đăng nhập (kể cả đổi tài khoản trên cùng máy) không bị dồn lịch sử cũ.
    /// </summary>
    public static bool Targets(DeviceToken t, Notification n) => t.UserId == n.UserId && t.UpdatedAt <= n.CreatedAt;

    public async Task<int> RunOnce(CancellationToken ct)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var now = DateTime.Now;
        var batch = await db.Notifications.Where(n => n.PushState == PushState.Pending && n.NextAttemptAt <= now)
            .OrderBy(n => n.Id).Take(BatchSize).ToListAsync(ct);
        if (batch.Count == 0) return 0;
        var userIds = batch.Select(n => n.UserId).Distinct().ToList();
        var tokens = await db.DeviceTokens.Where(d => userIds.Contains(d.UserId)).ToListAsync(ct);
        foreach (var n in batch)
        {
            var mine = tokens.Where(t => Targets(t, n)).ToList();
            // Không có push, không có thiết bị hoặc thông báo đã cũ: chỉ hiện trong app.
            if (!fcm.Enabled || mine.Count == 0 || now - n.CreatedAt > PushMaxAge) { n.PushState = PushState.Skipped; continue; }
            var retry = false;
            foreach (var t in mine)
            {
                var r = PushResult.Retry;
                try { r = await fcm.Send(t.Token, n, ct); }
                catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException) { log.LogWarning(ex, "FCM unreachable"); }
                if (r == PushResult.InvalidToken) { db.DeviceTokens.Remove(t); tokens.Remove(t); }
                retry |= r == PushResult.Retry;
            }
            n.PushAttempts++;
            if (!retry) n.PushState = PushState.Sent;
            else if (n.PushAttempts >= MaxAttempts) n.PushState = PushState.Failed;
            else n.NextAttemptAt = now.AddSeconds(30 * Math.Pow(2, n.PushAttempts));
        }
        await db.SaveChangesAsync(ct);
        return batch.Count;
    }
}
