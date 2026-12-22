# Tiến độ audit

> Đọc file này trước khi tiếp tục ở phiên sau. Cập nhật: 22/12/2026 (nghiệm thu).

## Checklist nghiệm thu

| # | Nhóm | Trạng thái | Ghi chú |
|---|---|---|---|
| 01 | Inventory và baseline | PASS | `INVENTORY.md` |
| 02 | Backend và database | PASS | 52 unit test, smoke, scenarios |
| 03 | Frontend architecture | IN PROGRESS | `OrderDetail.jsx` 841 dòng cần tách |
| 04 | Flutter architecture | IN PROGRESS | `home_page.dart` 1.636 dòng cần tách |
| 05 | Website UI/UX | PASS | Responsive 6 chiều rộng (E2E) |
| 06 | Mobile UI/UX | IN PROGRESS | Trang chủ còn dày |
| 07 | Business flows | PASS | E2E FLOW-01/02 + 30 kịch bản API |
| 08 | Cross-platform sync | PASS | Đợt 1–2 |
| 09 | Notifications | PASS trên emulator / BLOCKED máy thật | Cần điện thoại thật |
| 10 | Functional testing | IN PROGRESS | 21/26 nhóm qua UI, 5 chỉ qua API |
| 11 | Clean code | PASS | Code chết đã xóa, lint/analyze sạch |
| 12 | Cleanup | PASS | Thư mục cũ ngoài Git không xóa (của chủ dự án) |
| 13 | Regression testing | PASS | Toàn bộ bộ test đạt 22/12 |
| 14 | Documentation | PASS | README, `mobile/README.md`, `ACCEPTANCE_REPORT.md` |
| 15 | Final acceptance | PASS | `ACCEPTANCE_REPORT.md` |

**Việc tiếp theo:** bấm thử trên emulator Enter-đăng nhập và bộ chọn ngày có ngày nghỉ; tách `home_page.dart` / `OrderDetail.jsx`; E2E cho tải ảnh, CSV, hoàn tiền; push trên máy thật.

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

Thêm cho đợt 2:
- SMTP giả: `node tests/smtp-sink.mjs` (cổng 2525, xem thư cuối qua `:2580/last?to=`). Chạy backend với `Smtp__Host=localhost Smtp__Port=2525 Smtp__EnableSsl=false`.
- Smoke test có OTP: `$env:SINK="http://localhost:2580"`.
- DB kiểm thử hiện có khoảng 10.000 đơn sinh để đo hiệu suất. Đơn sinh ra có `IdempotencyKey LIKE 'bench:%'`, xóa được nếu cần.

## Trạng thái sau đợt 3 (22/12/2026)

**Đã làm và đã kiểm thử:** push FCM thật trên emulator (mở / nền / đã đóng / màn khóa / từ chối quyền / đăng xuất); R2-10, R2-11; Đặt đơn 3 bước và Chi tiết đơn mới; tách OrdersController + 51 unit test C#; đối soát tiền theo người thu; ngày nghỉ. Chi tiết: ROUND3_REPORT.md.

**Chạy lại push:** backend cần `Firebase__CredentialsPath=D:\DoAnGiatUi\secrets\firebase-admin.json`; build APK với `--dart-define-from-file=D:/DoAnGiatUi/secrets/firebase-defines.json`.

**Đang bị chặn (cần chủ dự án):** điện thoại thật để thử push; tài khoản SMTP; domain + HTTPS.

**Chưa làm:**
- Danh mục 100% nút bấm và E2E Playwright cho Admin.
- Giới hạn công suất theo khung giờ; bàn giao ca.
- R3-07 (gỡ thông báo cũ khỏi thanh thông báo), R3-08 (Enter để đăng nhập).
- Thiết kế lại Tài khoản / Sổ địa chỉ Mobile.

## Việc tiếp theo đề xuất

1. Cài APK lên điện thoại thật, chạy lại luồng 18 bước (ROUND2_REPORT.md mục 7).
2. Playwright cho trang Admin (thêm/sửa/xóa dịch vụ, tài khoản, cấu hình) để có số bao phủ thật.
3. Giới hạn số đơn mỗi khung giờ lấy đồ.

## Đã kiểm tra (đợt 1)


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
