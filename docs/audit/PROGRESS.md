# Tiến độ audit

> Đọc file này trước khi tiếp tục ở phiên sau. Cập nhật: 22/12/2026.

## Cách dựng lại môi trường kiểm thử (không đụng DB thật)

```powershell
cd backend
$env:ASPNETCORE_ENVIRONMENT="Development"; $env:ConnectionStrings__Default="Server=.\SQLEXPRESS;Database=GiatUiDb_Audit;Trusted_Connection=True;TrustServerCertificate=True"; dotnet run --urls http://0.0.0.0:5090
```

```powershell
cd frontend; $env:API_TARGET="http://localhost:5090"; npm run dev
```

```powershell
cd mobile; flutter run --dart-define=API_URL=http://10.0.2.2:5090/api
```

```powershell
$env:BASE="http://localhost:5090"; node tests/smoke.mjs
```

Ghi chú máy này: có 2 bản `adb` (WinGet và `D:\Android\Sdk`) gây emulator "offline" — dùng bản trong SDK và cold boot (`emulator -avd Pixel_4 -no-snapshot`).

## Đã kiểm tra

- Toàn bộ backend (controllers, rules, models, migrations, seed, bảo mật) — đọc code + API.
- Luồng khách Web (đặt đơn) và Mobile (đăng nhập, xem đơn, đồng ý báo giá, đặt đơn) — thao tác thật.
- Luồng nhân viên Web: tiếp nhận, cân, báo giá — thao tác thật; giao, thu tiền — qua API.
- Admin: thống kê, tài khoản, giao nhận — tải trang thật; còn lại qua smoke test.
- Tình huống đồng thời, múi giờ, OTP, phân quyền chéo khách hàng.
- Responsive Web 375px và 1200px.

## Chưa kiểm tra

- iOS; APK release trên máy thật; mất mạng thật trên Mobile; tải lớn; từng nút sửa/xóa trên trang Admin (xem TEST_CASES.md mục D).

## Lỗi: đã sửa B01–B14 · còn mở O01–O14 (xem BUG_REPORT.md)

## Việc tiếp theo đề xuất (theo thứ tự)

1. O03 – API + UI đổi giờ lấy đồ khi đơn đang chờ.
2. O11, O12 – hai lỗi UX nhỏ trên Mobile.
3. O10 – nới cột phải trang chi tiết đơn ở laptop.
4. O05 – bảng AuditLog cho thao tác admin.
5. Đo hiệu suất với ~50.000 đơn trong DB kiểm thử (thống kê, danh sách, tìm kiếm).
6. O01/O02 khi có tài khoản SMTP và domain HTTPS.
