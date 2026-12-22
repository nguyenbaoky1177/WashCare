# WashCare - Hệ thống quản lý và đặt dịch vụ giặt ủi

ReactJS + Bootstrap · ASP.NET Core 9 Web API (JWT) · SQL Server (Entity Framework Core)

## 1. Chạy dự án

Cần: .NET SDK 9 trở lên, SQL Server Express (dịch vụ `SQL Server (SQLEXPRESS)` đang chạy). Cần thêm Node.js nếu sửa giao diện.

**Nhấp đúp `start.bat`** rồi mở http://localhost:5080. Database tự tạo và nạp dữ liệu mẫu ở lần chạy đầu.

| Vai trò | Email | Mật khẩu |
|---|---|---|
| Admin | admin@giatui.vn | Admin@123 |
| Nhân viên | nhanvien@giatui.vn | Staff@123 |
| Khách hàng | khach@giatui.vn | Khach@123 |

Đây là tài khoản demo, phải đổi mật khẩu trước khi đưa lên mạng.

- Làm lại dữ liệu mẫu: tắt web, chạy `reset-database.bat`.
- Tài liệu API (Swagger): http://localhost:5080/swagger
- Xem bảng bằng SSMS: server `.\SQLEXPRESS`, Windows Authentication, tick *Trust server certificate*, database `GiatUiDb`.
- Dùng LocalDB thay Express: sửa `backend/appsettings.json` thành `Server=(localdb)\\MSSQLLocalDB;...`.

### Khi sửa mã

- Backend: `cd backend` rồi `dotnet run`.
- Giao diện: `cd frontend`, `npm install`, `npm run dev` (http://localhost:5173, tự chuyển `/api` sang cổng 5080; backend chạy cổng khác thì đặt biến môi trường `API_TARGET`, VD `http://localhost:5090`).
- Sau khi sửa giao diện: `npm run build` (xuất vào `backend/wwwroot`).
- Đổi cấu trúc database: `cd backend` rồi `dotnet ef migrations add TenThayDoi -o Data/Migrations`.
- Kiểm thử: xem mục 8. Các bài test tạo dữ liệu thật, nên chạy trên database kiểm thử riêng hoặc reset trước khi demo.

### File không có trong Git

| File | Bắt buộc? | Ghi chú |
|---|---|---|
| `backend/jwt.key` | Không | Backend tự sinh ở lần chạy đầu. |
| Khóa Firebase (`firebase-admin.json`, `firebase-defines.json`) | Không | Chỉ cần cho thông báo đẩy; xin chủ dự án qua kênh riêng, đặt ngoài thư mục dự án. Cách dùng: [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md). |
| Tài khoản SMTP | Không | Không cấu hình thì mã OTP quên mật khẩu chỉ hiện ở chế độ Development. |

## 2. Kịch bản demo (khoảng 7 phút)

Mở 2 cửa sổ: một thường (khách), một ẩn danh (nhân viên/admin). Hai bên tự cập nhật ngay, không cần tải lại trang.

1. **Khách**: trang chủ → "Gợi ý cho tôi": chọn *đầm* + *lụa* → chọn dịch vụ.
2. Đăng nhập khách → đặt đơn (chọn cỡ túi ước lượng, giờ lấy và giao, *Chuyển khoản*) → Đặt đơn.
3. **Nhân viên**: Giao nhận → đơn mới ở tab *Đi lấy* → "Đã lấy đồ" → mở đơn, chụp ảnh mặt cân, nhập số kg thực tế → gửi báo giá.
4. **Khách**: nhận thông báo "chờ bạn xác nhận giá" → Đồng ý giặt → quét VietQR → "Tôi đã chuyển khoản".
5. **Nhân viên**: xác nhận đã nhận tiền → Đã giặt xong → Đang giao → Hoàn thành.
6. **Admin**: Thống kê (doanh thu tăng đúng bằng đơn vừa xong, đối soát tiền theo người thu) → Bảng giá (đổi giá, đơn cũ giữ nguyên giá) → Tài khoản (tạo nhân viên, khóa tài khoản) → Nhật ký.

## 3. Chức năng

- **Khách hàng** (web + app Flutter): đăng ký/đăng nhập, quên mật khẩu qua OTP email, xem và tìm dịch vụ, gợi ý gói giặt, đặt đơn nhiều dịch vụ, sổ địa chỉ đồng bộ theo tài khoản, đổi giờ lấy đồ, xác nhận/từ chối báo giá, theo dõi tiến độ, thông báo trong app + thông báo đẩy (FCM), thanh toán tiền mặt/VietQR, đánh giá, khiếu nại.
- **Nhân viên** (web): bảng "cần xử lý", trang Giao nhận (đi lấy, đi giao, gom tuyến, gọi và chỉ đường), cân và kiểm tra đồ (ảnh mặt cân), gửi báo giá, giao thất bại / hẹn lại, xác nhận thu tiền, nhận đơn tại quầy, bàn giao ca.
- **Admin** (web): toàn bộ quyền nhân viên, phân công, dịch vụ và bảng giá, cấu hình tiệm (giờ mở cửa, ngày nghỉ, số đơn lấy tối đa mỗi giờ, phí giao, ưu đãi, tài khoản nhận tiền), tài khoản, thống kê và đối soát tiền cuối ngày theo người thu, hoàn tiền, hoàn tác đơn, nhật ký thao tác.

### Quy trình đơn hàng

```
Chờ lấy đồ → Đã lấy đồ → Chờ xác nhận giá → Đang giặt → Đã giặt xong → Đang giao → Hoàn thành
     │            │              └─ khách từ chối → Đang trả đồ → Đã trả đồ
     └────────────┴─→ Đã hủy                         (giao thất bại → về Đã giặt xong, hẹn lại)
```

Quy tắc (backend kiểm soát, file `backend/Services/OrderRules.cs`): không nhảy bước; khách không cần cân trước (giá tạm tính), tiệm cân/đếm rồi gửi báo giá, khách đồng ý mới giặt; tiền mặt chỉ thu khi giao; phải thu tiền mới hoàn thành; đơn đã thanh toán không hủy được; lịch lấy/giao phải trong giờ mở cửa, không rơi vào ngày nghỉ và khung giờ chưa kín.

## 4. Thiết kế

```mermaid
erDiagram
    User ||--o{ Order : "đặt"
    User ||--o{ Address : "sổ địa chỉ"
    User ||--o{ Notification : "nhận"
    User ||--o{ DeviceToken : "máy nhận push"
    Order ||--|{ OrderItem : "gồm"
    Order ||--|{ OrderHistory : "lịch sử"
    Order ||--o{ Notification : "về đơn"
    Service ||--o{ OrderItem : "được chọn"
    User {
        int Id
        string Email
        string Role
        bool IsActive
    }
    Order {
        int Id
        int CustomerId
        string Status
        string PaymentStatus
        decimal Total
        bytes RowVersion
    }
    OrderItem {
        int OrderId
        int ServiceId
        decimal UnitPrice
        decimal Quantity
    }
    Notification {
        long Id
        int UserId
        string Type
        string PushState
        datetime ReadAt
    }
```

Ngoài ra: `Service` (dịch vụ, bảng giá), `ShopSettings` (giờ mở cửa, ngày nghỉ, phí giao, công suất, tài khoản nhận tiền), `AuditLog` (nhật ký thao tác của nhân viên và admin). Đơn giữ `UnitPrice` tại lúc đặt, nên đổi bảng giá không ảnh hưởng đơn cũ.

```
backend/Controllers   API (HTTP): Auth, Catalog, Orders (+ OrderRequests/OrderViews), Shift, Admin, Notifications, Addresses
backend/Services      Quy tắc nghiệp vụ thuần (OrderRules), thông báo + push FCM + SignalR, nhắc việc, email OTP, JWT, ảnh
backend/Data          Entity, DbContext, migration, dữ liệu mẫu
backend.Tests         Unit test xUnit cho quy tắc nghiệp vụ
frontend/src          Website React + Vite + Bootstrap (pages/ mỗi trang một file, ui.jsx thành phần dùng chung, api.js gọi API)
frontend/e2e          Kiểm thử giao diện Playwright
mobile/lib            App Flutter cho khách hàng (xem mobile/README.md)
tests/                Smoke test, kịch bản nghiệp vụ, đo hiệu suất (gọi API thật)
docs/                 Hướng dẫn triển khai (DEPLOYMENT.md) và hồ sơ kiểm định (audit/)
```

Danh sách API đầy đủ xem ở Swagger (http://localhost:5080/swagger). Tóm tắt theo quyền:

| Nhóm API | Quyền |
|---|---|
| `/api/auth/*` (đăng ký, đăng nhập, quên mật khẩu), `GET /api/services`, `GET /api/settings`, `POST /api/suggest` | Công khai |
| `/api/auth/me`, `/api/notifications`, `/api/devices`, `GET /api/orders`, `GET /api/orders/{id}` | Đã đăng nhập (khách chỉ thấy dữ liệu của mình) |
| `/api/addresses`, `POST /api/orders`, `GET /api/orders/active`, `/api/orders/{id}/` `cancel`, `pickup`, `decision`, `report-transfer`, `review`, `complaint` | Khách hàng |
| `/api/orders/{id}/` `status`, `items`, `scale-photo`, `payment`, `complete-cash`, `assign`, `delivery-failed`…, `GET /api/orders/trips`, `/api/shift` | Nhân viên, Admin |
| `/api/admin/*` (tài khoản, thống kê, nhật ký), `/api/orders/{id}/refund`, `override`, sửa dịch vụ và cấu hình tiệm | Admin |

Cập nhật tức thời qua SignalR (`/hubs/notify`); app nhận thêm thông báo đẩy qua Firebase.

### Bảo mật

- Mật khẩu băm bằng `PasswordHasher` (PBKDF2); JWT hết hạn sau 12 giờ; khóa ký tự sinh vào `backend/jwt.key`.
- Mỗi request kiểm tra lại trong database: khóa tài khoản, đổi quyền, đổi mật khẩu có hiệu lực ngay.
- Phân quyền theo vai trò ở máy chủ; giá tiền luôn tính ở máy chủ.
- Giới hạn số lần đăng nhập và gọi gợi ý mỗi phút; `RowVersion` chặn hai người sửa cùng một đơn.

## 5. Thanh toán

- Tiền mặt: thu khi giao đồ, nhân viên bấm "Đã giao & thu tiền mặt".
- Ảnh tải lên lưu ở `backend/uploads` (JPG/PNG/WEBP, tối đa 3 MB).
- Chuyển khoản: hiện mã VietQR (ảnh từ img.vietqr.io, cần mạng) kèm số tài khoản, số tiền, mã đơn. Khách bấm "Tôi đã chuyển khoản", nhân viên **tự kiểm tra tài khoản** rồi xác nhận. Hệ thống không tự đối soát.
- MoMo (tùy chọn): hiển thị số điện thoại để khách chuyển thủ công. Tích hợp cổng thanh toán là hướng phát triển khi có sandbox.

Vào **Admin → Bảng giá** để nhập ngân hàng, số tài khoản và số MoMo thật. Dữ liệu mẫu dùng số giả `0000000000`.

## 6. Gợi ý gói giặt thông minh

Mặc định chấm điểm theo luật từ khóa và chất liệu của từng dịch vụ (Admin có thể tùy chỉnh từ khóa trực tiếp trong mục Bảng giá), hoạt động nhanh và không phụ thuộc dịch vụ bên thứ ba.

## 7. Chạy ứng dụng di động (Flutter)

```powershell
cd mobile
flutter pub get
flutter run
```

- Thông báo đẩy: thêm `--dart-define-from-file=<thư mục bí mật>/firebase-defines.json` (không có thì app vẫn chạy, chỉ không nhận push).
- Mặc định trên **Android Emulator**, app tự kết nối tới `http://10.0.2.2:5080/api` (cùng máy chủ và database `GiatUiDb` với bản Web).
- Khi chạy trên điện thoại thật cùng mạng Wi-Fi: chạy backend với `dotnet run --urls http://0.0.0.0:5080` rồi chạy `flutter run --dart-define=API_URL=http://<IP_MAY_TINH>:5080/api`.
- Cách trên chỉ dùng cho bản **debug** (`flutter run`). Bản **release** chỉ chấp nhận `API_URL=https://...` (ứng dụng tự chặn HTTP để không lộ mật khẩu). Cách đưa backend lên HTTPS, cấu hình email OTP và thông báo đẩy Firebase: xem [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).

## 8. Kiểm thử

Chạy backend trên database kiểm thử riêng (VD cổng 5090, `ConnectionStrings__Default=...GiatUiDb_Audit...`), rồi:

| Lệnh | Kiểm tra |
|---|---|
| `dotnet test backend.Tests` | Quy tắc giá, trạng thái, thanh toán, lịch hẹn, ngày nghỉ, khung giờ |
| `BASE=http://localhost:5090 node tests/smoke.mjs` | Luồng nghiệp vụ và phân quyền qua API (OTP cần `SINK=` của `tests/smtp-sink.mjs`) |
| `node tests/scenarios.mjs` | 30 kịch bản vận hành |
| `cd frontend && npm run lint && npm run test:e2e` | Giao diện web bằng Playwright (Edge), gồm luồng xuyên vai trò và responsive |
| `cd mobile && flutter analyze && flutter test` | App Flutter |

Hồ sơ kiểm định, danh sách lỗi và danh mục màn hình: [`docs/audit/`](docs/audit/ACCEPTANCE_REPORT.md).

## 9. Hướng phát triển

- Trước khi chạy thật: HTTPS, đổi mật khẩu demo, tắt Swagger, cấu hình SMTP và Firebase (xem `docs/DEPLOYMENT.md`), thử push trên điện thoại thật.
- Đối soát tự động cổng thanh toán VietQR; đa chi nhánh; phân tuyến theo khu vực.
