using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;

namespace GiatUi.Api.Controllers;

[ApiController]
public abstract class ApiBase : ControllerBase
{
    protected BadRequestObjectResult Fail(string message) => BadRequest(new { message });
}

public static class Rules
{
    public const string Phone = @"^0\d{9}$";
    public const string PhoneError = "Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.";
    public const string PasswordError = "Mật khẩu từ 6 đến 100 ký tự.";
}
