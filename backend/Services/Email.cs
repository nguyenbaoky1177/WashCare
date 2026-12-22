using System.Net;
using System.Net.Mail;

namespace GiatUi.Api.Services;

/// <summary>Cấu hình SMTP (mục "Smtp"); mật khẩu đặt qua biến môi trường Smtp__Password, không commit.</summary>
public class SmtpOptions
{
    public string Host { get; set; } = "";
    public int Port { get; set; } = 587;
    public bool EnableSsl { get; set; } = true;
    public string User { get; set; } = "";
    public string Password { get; set; } = "";
    public string From { get; set; } = "";
    public string FromName { get; set; } = "WashCare";
}

public class EmailSender(Microsoft.Extensions.Options.IOptions<SmtpOptions> options)
{
    private readonly SmtpOptions o = options.Value;
    public bool Enabled => !string.IsNullOrWhiteSpace(o.Host) && !string.IsNullOrWhiteSpace(o.From);

    public async Task Send(string to, string subject, string body, CancellationToken ct = default)
    {
        using var client = new SmtpClient(o.Host, o.Port) { EnableSsl = o.EnableSsl, Timeout = 15000 };
        if (!string.IsNullOrEmpty(o.User)) client.Credentials = new NetworkCredential(o.User, o.Password);
        using var msg = new MailMessage(new MailAddress(o.From, o.FromName), new MailAddress(to)) { Subject = subject, Body = body };
        await client.SendMailAsync(msg, ct);
    }
}
