namespace GiatUi.Api.Services;

/// <summary>Lưu ảnh tải lên vào thư mục uploads (ngoài wwwroot vì build giao diện sẽ xóa wwwroot).</summary>
public static class Uploads
{
    public const long MaxBytes = 3 * 1024 * 1024;
    public const string Url = "/uploads";
    public const string PrivatePrefix = "private:";

    public static string Folder(string contentRoot) => Path.Combine(contentRoot, "uploads");
    public static string PrivateFolder(string contentRoot) => Path.Combine(contentRoot, "private_uploads");

    /// <summary>Nhận dạng theo nội dung file, không tin tên hay Content-Type do trình duyệt gửi.</summary>
    public static string? Extension(ReadOnlySpan<byte> head) =>
        head.StartsWith<byte>([0xFF, 0xD8, 0xFF]) ? ".jpg"
        : head.StartsWith<byte>([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) ? ".png"
        : head.Length >= 12 && head[..4].SequenceEqual("RIFF"u8) && head[8..12].SequenceEqual("WEBP"u8) ? ".webp"
        : null;

    public static string ContentType(string path) => Path.GetExtension(path).ToLowerInvariant() switch
    {
        ".png" => "image/png",
        ".webp" => "image/webp",
        _ => "image/jpeg",
    };

    public static async Task<(string? Url, string? Error)> SaveImage(IFormFile? file, string contentRoot, bool isPrivate = false)
    {
        if (file is null || file.Length == 0) return (null, "Chưa chọn ảnh.");
        if (file.Length > MaxBytes) return (null, "Ảnh tối đa 3 MB.");
        using var buffer = new MemoryStream();
        await file.CopyToAsync(buffer);
        var bytes = buffer.ToArray();
        if (Extension(bytes) is not { } ext) return (null, "Chỉ nhận ảnh JPG, PNG hoặc WEBP.");
        var name = $"{Guid.NewGuid():N}{ext}";
        var dir = isPrivate ? PrivateFolder(contentRoot) : Folder(contentRoot);
        Directory.CreateDirectory(dir);
        await File.WriteAllBytesAsync(Path.Combine(dir, name), bytes);
        return (isPrivate ? $"{PrivatePrefix}{name}" : $"{Url}/{name}", null);
    }

    /// <summary>Trả về đường dẫn vật lý của ảnh riêng tư (hoặc ảnh cũ trong uploads).</summary>
    public static string? ResolvePath(string? stored, string contentRoot)
    {
        if (string.IsNullOrWhiteSpace(stored)) return null;
        if (stored.StartsWith(PrivatePrefix))
        {
            var file = Path.GetFileName(stored[PrivatePrefix.Length..]);
            return string.IsNullOrEmpty(file) ? null : Path.Combine(PrivateFolder(contentRoot), file);
        }
        if (stored.StartsWith(Url + "/"))
        {
            var file = Path.GetFileName(stored);
            return string.IsNullOrEmpty(file) ? null : Path.Combine(Folder(contentRoot), file);
        }
        return null;
    }

    /// <summary>Xóa file ảnh cũ trong thư mục uploads hoặc private_uploads để tránh tồn rác trên đĩa.</summary>
    public static void DeleteIfUploaded(string? url, string contentRoot)
    {
        var path = ResolvePath(url, contentRoot);
        if (path != null && File.Exists(path)) File.Delete(path);
    }
}
