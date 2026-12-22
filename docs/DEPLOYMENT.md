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

1. Vào <https://console.firebase.google.com> → **Add project** (có thể tắt Google Analytics).
2. **Project settings → General → Your apps → Add app → Android**, package name `com.example.washcare`
   (hoặc package mới nếu bạn đã đổi). **Không cần tải `google-services.json`**: ứng dụng đọc cấu hình qua `--dart-define`.
3. Ghi lại 4 giá trị ở mục ứng dụng Android vừa tạo:
   - **API key** (dạng `AIza…`)
   - **App ID** (dạng `1:123…:android:…`)
   - **Project number** (dùng làm Sender ID)
   - **Project ID**
4. **Project settings → Service accounts → Generate new private key.** Tải file JSON về máy chủ backend, đặt ngoài thư mục mã nguồn
   (ví dụ `C:\secrets\washcare-fcm.json`). File này là bí mật: **không commit, không gửi qua chat**.
5. Backend:

   ```
   Firebase__CredentialsPath=C:\secrets\washcare-fcm.json
   ```

6. Build Mobile:

   ```
   flutter build apk --release ^
     --dart-define=API_URL=https://api.washcare.vn/api ^
     --dart-define=FIREBASE_API_KEY=AIza... ^
     --dart-define=FIREBASE_APP_ID=1:123...:android:... ^
     --dart-define=FIREBASE_SENDER_ID=123... ^
     --dart-define=FIREBASE_PROJECT_ID=washcare-xxxx
   ```

   4 giá trị này là cấu hình công khai của ứng dụng (không phải khóa bí mật), nhưng vẫn nên giữ trong script build riêng, không ghi vào mã nguồn.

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
