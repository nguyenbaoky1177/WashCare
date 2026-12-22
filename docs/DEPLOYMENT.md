# Hướng dẫn triển khai thật: HTTPS, email OTP, thông báo đẩy

Tài liệu này dành cho người đưa WashCare lên máy chủ thật. Mọi khóa bí mật được truyền bằng **biến môi trường**
(ASP.NET Core đọc `Section__Key`), **không ghi vào `appsettings.json` và không commit**.

## 1. Biến môi trường của backend

| Biến | Bắt buộc | Ý nghĩa |
|---|---|---|
| `ASPNETCORE_ENVIRONMENT` | có | `Production` trên máy thật (tắt Swagger, tắt mã OTP demo) |
| `ConnectionStrings__Default` | có | Chuỗi kết nối SQL Server của tiệm |
| `Jwt__Key` | có | Chuỗi ngẫu nhiên ≥ 32 ký tự (`openssl rand -base64 48`) |
| `Smtp__Host`, `Smtp__Port`, `Smtp__EnableSsl`, `Smtp__User`, `Smtp__Password`, `Smtp__From`, `Smtp__FromName` | có để dùng "Quên mật khẩu" | Xem mục 3 |
| `Firebase__CredentialsPath` | để gửi push | Đường dẫn file service account JSON (đặt **ngoài** thư mục mã nguồn). Xem mục 4 |
| `Firebase__ProjectId` | không | Mặc định lấy trong file JSON |
| `Reminders__ScanMinutes` (5), `Reminders__QuoteRemindMinutes` (120), `Reminders__QuoteStalledMinutes` (1440), `Reminders__UnassignedBeforePickupMinutes` (60), `Reminders__PickupSoonMinutes` (30), `Reminders__DeliverySoonMinutes` (60), `Reminders__ComplaintStalledMinutes` (1440) | không | Chu kỳ quét và các mốc nhắc việc (phút) |
| `RateLimit__Auth` (30/phút), `RateLimit__Ai` | không | Giới hạn đăng nhập / OTP theo IP |

Giờ mở cửa (dùng cho đặt lịch và nhắc việc) do quản trị viên chỉnh trong Web: **Dịch vụ → Cấu hình tiệm**.

## 2. HTTPS

Ứng dụng Mobile bản **release chỉ gọi máy chủ `https://`** (kiểm tra trong `ApiClient`). Lý do: thư viện mạng của Flutter
(`dart:io`) không áp dụng chính sách "cleartext" của Android, nên nếu không tự chặn thì APK release vẫn gửi mật khẩu
qua HTTP. Điều này đã được thử trên emulator.

Cách đơn giản nhất: đặt backend sau một reverse proxy có chứng chỉ Let's Encrypt.

**Ví dụ với Caddy** (tự xin và gia hạn chứng chỉ):

```
api.washcare.vn {
    reverse_proxy localhost:5080
}
```

Chạy backend ở `http://localhost:5080` (chỉ nghe nội bộ). Caddy chuyển tiếp cả WebSocket của SignalR (`/hubs/notify`), không cần cấu hình thêm.
Nếu dùng IIS hoặc Nginx, nhớ bật WebSocket cho đường dẫn `/hubs/`.

**Build Mobile cho máy chủ thật:**

```
flutter build apk --release --dart-define=API_URL=https://api.washcare.vn/api
```

**Chạy thử nội bộ (debug):** chỉ bản debug/profile được phép gọi HTTP, ví dụ
`flutter run --dart-define=API_URL=http://192.168.1.10:5080/api`. Bản release dùng URL `http://` sẽ hiện lỗi
"Ứng dụng chưa được cấu hình máy chủ HTTPS".

**Không làm:** tắt kiểm tra chứng chỉ, hoặc bật `usesCleartextTraffic` cho bản release.

**Trước khi phát hành lên Google Play:** đổi `applicationId` (hiện là `com.example.washcare`) và ký bằng keystore riêng của tiệm.

## 3. Email OTP (quên mật khẩu)

- Có SMTP: mã gửi qua email, API **không bao giờ** trả mã về client.
- Không có SMTP:
  - Ở Development, API trả `demoCode` để chạy demo.
  - Ở các môi trường khác, API trả lỗi 503 "chưa cấu hình gửi email".
- Gửi email thất bại thì mã bị hủy và người dùng nhận thông báo thử lại sau.
- Mỗi email chỉ được xin mã 1 lần / 60 giây. Nhập sai 5 lần thì mã bị hủy. Mã hết hạn sau 15 phút và chỉ dùng được 1 lần.

**Ví dụ với Gmail** (cần bật xác minh 2 bước rồi tạo "Mật khẩu ứng dụng"):

```
Smtp__Host=smtp.gmail.com
Smtp__Port=587
Smtp__EnableSsl=true
Smtp__User=tiem@gmail.com
Smtp__Password=<mật khẩu ứng dụng 16 ký tự>
Smtp__From=tiem@gmail.com
Smtp__FromName=WashCare
```

SendGrid, Mailgun, Amazon SES… dùng tương tự (host/port/user/password do nhà cung cấp cấp).

**Kiểm thử local không cần tài khoản thật:** chạy `node tests/smtp-sink.mjs`. Lệnh này mở một SMTP giả ở cổng 2525 và cho xem
thư cuối qua `http://localhost:2580/last?to=<email>`. Đặt `Smtp__Host=localhost Smtp__Port=2525 Smtp__EnableSsl=false`.
Smoke test (`SINK=http://localhost:2580 node tests/smoke.mjs`) kiểm tra đầy đủ: gửi mã, nhập sai, khóa mã, gửi lại, đổi mật khẩu.

## 4. Thông báo đẩy (Firebase Cloud Messaging)

Firebase Cloud Messaging **miễn phí**. Cần chủ dự án tự tạo (Claude không tạo tài khoản hay dịch vụ thay bạn).

Chỉ dùng Firebase cho push. Gói **Spark (miễn phí)** là đủ; không cần bấm "Upgrade", không cần thẻ thanh toán.

1. Vào <https://console.firebase.google.com>, đăng nhập Google → **Create a project** → đặt tên (ví dụ `WashCare`) → tắt Google Analytics → **Create project**.
2. Trong project: biểu tượng Android (**Add app → Android**):
   - **Android package name:** `com.example.washcare` (đúng `applicationId` trong `mobile/android/app/build.gradle.kts`)
   - App nickname: `WashCare` (tùy ý). **Debug signing certificate SHA-1:** bỏ trống (FCM không cần).
   - **Register app → Download google-services.json.** Các bước "Add Firebase SDK" của Firebase **bỏ qua**: ứng dụng đã tích hợp sẵn.
3. ⚙ **Project settings → Service accounts → Generate new private key → Generate key.** Trình duyệt tải về 1 file JSON. Đây là **khóa bí mật**.
4. Đặt 2 file **ngoài** thư mục mã nguồn, ví dụ:
   - `D:\DoAnGiatUi\secrets\google-services.json`
   - `D:\DoAnGiatUi\secrets\firebase-admin.json`

   **Không commit, không dán nội dung vào chat.** `.gitignore` đã chặn các tên file này phòng khi lỡ chép vào repo.
5. Backend:

   ```
   Firebase__CredentialsPath=D:\DoAnGiatUi\secrets\firebase-admin.json
   ```

6. Mobile: sinh file cấu hình rồi build.

   ```
   node scripts/firebase-defines.mjs D:\DoAnGiatUi\secrets\google-services.json D:\DoAnGiatUi\secrets\firebase-defines.json https://api.washcare.vn/api
   cd mobile
   flutter build apk --release --dart-define-from-file=D:\DoAnGiatUi\secrets\firebase-defines.json
   ```

   Các giá trị trong `google-services.json` là cấu hình công khai của app (không phải khóa bí mật). Chỉ file service account mới là bí mật.

Nếu sau này đổi `applicationId` (bắt buộc trước khi lên Google Play, vì Play không nhận `com.example.*`): thêm một app Android mới trong cùng project rồi tải lại `google-services.json`.

**Kiểm tra sau khi cấu hình:**
1. Đăng nhập app trên điện thoại thật và cho phép thông báo.
2. Trong DB, bảng `DeviceTokens` có 1 dòng cho tài khoản đó.
3. Đưa app ra màn hình chính.
4. Trên Web, nhân viên cân đơn và gửi báo giá.
5. Điện thoại nhận thông báo "Đơn … chờ bạn xác nhận giá". Nhấn vào thì app mở đúng đơn.

Bảng `Notifications` cho biết kết quả gửi: cột `PushState` = `Sent` / `Failed` / `Skipped`.

Khi chưa cấu hình Firebase: thông báo vẫn được lưu và hiện trong app/Web (chuông, realtime), cột `PushState = Skipped`.

## 5. Sao lưu

Sao lưu DB SQL Server hằng ngày (`BACKUP DATABASE GiatUiDb TO DISK = ...`) và lưu ra máy khác. Ảnh cân và ảnh giao hàng
nằm trong `backend/uploads`, cần sao lưu cùng DB.
