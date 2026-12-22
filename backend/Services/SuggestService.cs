using System.Text.Json;
using Anthropic;
using Anthropic.Models.Beta;
using Anthropic.Models.Beta.Messages;
using GiatUi.Api.Data;

namespace GiatUi.Api.Services;

public record Suggestion(int ServiceId, string Reason);
public record SuggestResult(List<Suggestion> Suggestions, string Tip, string Source);

public class SuggestService(IConfiguration config, ILogger<SuggestService> log)
{
    private static readonly Dictionary<string, string> CareTips = new()
    {
        ["lụa"] = "Lụa dễ xước và phai màu: tránh vắt mạnh, không phơi nắng gắt.",
        ["len"] = "Len dễ co rút: giặt nước lạnh, phơi phẳng, không sấy nóng.",
        ["da"] = "Đồ da không ngâm nước, cần dưỡng sau khi làm sạch.",
        ["jean"] = "Jean nên lộn trái khi giặt để giữ màu.",
        ["cotton"] = "Cotton bền, giặt sấy được; nên tách đồ trắng và đồ màu.",
        ["dạ"] = "Dạ nên giặt khô để giữ form.",
    };

    /// <summary>Gợi ý theo luật: chấm điểm theo từ khóa của từng dịch vụ. Luôn chạy được, không cần mạng.</summary>
    public static SuggestResult ByRules(IEnumerable<Service> services, string itemType, string material, string note, bool urgent)
    {
        var type = itemType.Trim().ToLowerInvariant();
        var mat = material.Trim().ToLowerInvariant();
        var free = " " + string.Join(' ', note.ToLowerInvariant().Split([' ', ',', '.', ';', '!', '?', '\n', '\r'], StringSplitOptions.RemoveEmptyEntries)) + " ";
        var ranked = services.Select(s =>
        {
            var tags = s.Tags.ToLowerInvariant().Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
            var reasons = new List<string>();
            var score = 0;
            // Loại đồ quyết định: chất liệu + cần gấp (tối đa 6) không được đẩy dịch vụ sai loại (vd. giặt sấy cho giày) lên trên.
            if (tags.Contains(type)) { score += 10; reasons.Add($"phù hợp với {type}"); }
            if (tags.Contains(mat)) { score += 3; reasons.Add($"hợp chất liệu {mat}"); }
            var hits = tags.Where(t => t != type && t != mat && free.Contains($" {t} ")).ToList();
            if (hits.Count > 0) { score += 2 * hits.Count; reasons.Add($"khớp mô tả: {string.Join(", ", hits)}"); }
            if (urgent && score > 0 && s.EstimatedHours <= 12) { score += 3; reasons.Add($"trả nhanh trong {s.EstimatedHours} giờ"); }
            return (s, score, reasons);
        })
        .Where(x => x.score > 0)
        .OrderByDescending(x => x.score).ThenBy(x => x.s.Price)
        .Take(3)
        .Select(x => new Suggestion(x.s.Id, "Dịch vụ " + string.Join("; ", x.reasons) + "."))
        .ToList();

        var tip = ranked.Count == 0 ? "Chưa tìm được gói phù hợp, hãy mô tả thêm hoặc liên hệ tiệm."
            : CareTips.GetValueOrDefault(mat, "Kiểm tra túi quần áo và ghi chú vết bẩn khó để tiệm xử lý.");
        return new SuggestResult(ranked, tip, "rules");
    }

    private string? ApiKey => config["Ai:ApiKey"] is { Length: > 0 } k ? k : Environment.GetEnvironmentVariable("ANTHROPIC_API_KEY");

    public async Task<SuggestResult> Suggest(List<Service> services, string itemType, string material, string note, bool urgent, CancellationToken ct)
    {
        var fallback = ByRules(services, itemType, material, note, urgent);
        if (string.IsNullOrWhiteSpace(ApiKey)) return fallback;
        try
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeout.CancelAfter(TimeSpan.FromSeconds(25));
            var catalog = JsonSerializer.Serialize(services.Select(s => new { id = s.Id, name = s.Name, desc = s.Description, price = s.Price, unit = s.Unit, hours = s.EstimatedHours }));
            var schema = JsonSerializer.Deserialize<Dictionary<string, JsonElement>>("""
                {"type":"object","additionalProperties":false,"required":["suggestions","tip"],
                 "properties":{"tip":{"type":"string"},
                  "suggestions":{"type":"array","items":{"type":"object","additionalProperties":false,"required":["serviceId","reason"],
                    "properties":{"serviceId":{"type":"integer"},"reason":{"type":"string"}}}}}}
                """)!;

            AnthropicClient client = new() { ApiKey = ApiKey };
            var response = await client.Beta.Messages.Create(new MessageCreateParams
            {
                Model = config["Ai:Model"] ?? "claude-opus-5-5",
                MaxTokens = 4000,
                Betas = [AnthropicBeta.ServerSideFallback2026_07_01],
                Fallbacks = new Default(),
                OutputConfig = new BetaOutputConfig { Effort = Effort.Low, Format = new BetaJsonOutputFormat { Schema = schema } },
                System = "Bạn là tư vấn viên tiệm giặt ủi. Chọn tối đa 3 dịch vụ trong danh mục phù hợp nhất với đồ của khách, " +
                         "giải thích ngắn bằng tiếng Việt và đưa một lời khuyên bảo quản. Chỉ dùng id có trong danh mục.\nDanh mục: " + catalog,
                Messages = [new BetaUserMessageParam { Content = $"Loại đồ: {itemType}\nChất liệu: {material}\nCần gấp: {(urgent ? "có" : "không")}\nMô tả: {note}" }],
            }, timeout.Token);

            if (response.StopReason != "end_turn") return fallback;
            var text = "";
            foreach (var block in response.Content)
                if (block.TryPickText(out var t)) text += t.Text;
            var ai = JsonSerializer.Deserialize<SuggestResult>(text, JsonSerializerOptions.Web)!;
            var valid = ai.Suggestions.Where(s => services.Any(x => x.Id == s.ServiceId)).Take(3).ToList();
            return valid.Count == 0 ? fallback : new SuggestResult(valid, ai.Tip, "ai");
        }
        catch (Exception ex) when (!ct.IsCancellationRequested)
        {
            log.LogWarning(ex, "AI gợi ý lỗi, dùng gợi ý theo luật");
            return fallback;
        }
    }
}
