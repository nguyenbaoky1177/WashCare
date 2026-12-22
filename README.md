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
- Kiểm thử toàn bộ luồng (web đang chạy): `node tests/smoke.mjs`. Lệnh này tạo dữ liệu thử, nên reset database trước khi demo.

## 2. Kịch bản demo (khoảng 7 phút)

Mở 2 cửa sổ: một thường (khách), một ẩn danh (nhân viên/admin).

1. **Khách**: trang chủ → "Gợi ý gói giặt": chọn *đầm* + *lụa* → Chọn dịch vụ.
2. Đăng nhập khách → đặt đơn, chỉnh giờ thu gom/giao, chọn *Chuyển khoản* → Xác nhận.
3. **Nhân viên**: Xử lý đơn → mở đơn mới → "Đã nhận" → cập nhật số lượng thực tế (tổng tiền và phí giao tự tính lại).
4. **Nhân viên**: chuyển sang "Đang giặt". **Khách**: trang đơn tự làm mới sau 15 giây → quét QR → "Tôi đã chuyển khoản".
5. **Nhân viên**: xác nhận đã nhận chuyển khoản → Đã xong → Đang giao → Hoàn thành.
6. **Admin**: Thống kê (doanh thu tăng đúng bằng đơn vừa xong) → Bảng giá (đổi giá, đơn cũ giữ nguyên giá) → Tài khoản (tạo nhân viên, khóa tài khoản).

## 3. Chức năng

- **Khách hàng**: đăng ký/đăng nhập, xem và tìm dịch vụ, gợi ý gói giặt, đặt đơn nhiều dịch vụ, hẹn giờ thu gom/giao, theo dõi tiến độ và lịch sử, nhận thông báo trên web, hủy đơn khi chưa tiếp nhận, thanh toán, sửa hồ sơ, đổi mật khẩu.
- **Nhân viên**: lọc/tìm đơn, tiếp nhận, trang Giao nhận (đi lấy, đi giao, gọi và chỉ đường), cân và kiểm tra đồ tại tiệm (kèm ảnh mặt cân), chuyển trạng thái kèm ghi chú, xác nhận thu tiền, hủy đơn.
- **Admin**: toàn bộ quyền nhân viên, quản lý dịch vụ (có tải ảnh) và bảng giá, phí giao nhận, tài khoản nhận tiền, quản lý tài khoản, thống kê doanh thu theo ngày/dịch vụ/trạng thái.

### Quy trình đơn hàng

```
Chờ tiếp nhận → Đã nhận → Đang giặt → Đã xong → Đang giao → Hoàn thành
      └──────────┴──→ Đã hủy
```

Quy tắc: không nhảy bước; khách không cần cân trước (chọn cỡ túi, giá tạm tính), tiệm cân ở bước "Đã nhận" rồi mới được giặt; khách chỉ báo chuyển khoản từ lúc "Đang giặt"; tiền mặt chỉ thu ở bước "Đang giao"; chỉ sửa số lượng khi chưa giặt và chưa thanh toán; phải thu tiền mới hoàn thành; đơn đã thanh toán không hủy được.

So với đề cương, hệ thống thêm 3 trạng thái *Chờ tiếp nhận*, *Hoàn thành*, *Đã hủy*.

## 4. Thiết kế

```mermaid
erDiagram
    User ||--o{ Order : "đặt"
    Order ||--|{ OrderItem : "gồm"
    Order ||--|{ OrderHistory : "lịch sử"
    Service ||--o{ OrderItem : "được chọn"
    User {
        int Id
        string FullName
        string Email
        string PasswordHash
        string Role
        bool IsActive
    }
    Service {
        int Id
        string Name
        string Category
        string Unit
        decimal Price
        int EstimatedHours
        string Tags
    }
    Order {
        int Id
        int CustomerId
        datetime PickupAt
        datetime DeliveryAt
        string Status
        string PaymentStatus
        decimal Total
    }
    OrderItem {
        int Id
        int OrderId
        int ServiceId
        decimal UnitPrice
        decimal Quantity
    }
    OrderHistory {
        int Id
        int OrderId
        string Status
        string ChangedBy
        datetime At
    }
    ShopSettings {
        int Id
        decimal ShippingFee
        decimal FreeShipFrom
        string BankAccountNo
    }
```

```
backend/Controllers   API: Auth, Catalog (dịch vụ, cấu hình, gợi ý), Orders, Admin
backend/Services      Quy tắc đơn hàng và tính giá, gợi ý, JWT, lưu ảnh riêng tư
backend/Data          Entity, DbContext, migration, dữ liệu mẫu
frontend/src/pages    Các trang giao diện Web (React + Vite + Bootstrap)
mobile/lib            Ứng dụng di động Khách hàng (Flutter, dùng chung REST API)
tests/smoke.mjs       Kiểm thử luồng nghiệp vụ và phân quyền
```

| API | Quyền |
|---|---|
| `POST /api/auth/register`, `login` | Công khai |
| `GET/PUT /api/auth/me`, `POST change-password` | Đã đăng nhập |
| `GET /api/services`, `GET /api/settings`, `POST /api/suggest` | Công khai |
| `POST/PUT/DELETE /api/services`, `POST /api/services/image`, `PUT /api/settings` | Admin |
| `GET/POST /api/orders`, `GET /api/orders/{id}`, `POST cancel`, `report-transfer`, `GET /api/orders/updates` (khách) | Đã đăng nhập (khách chỉ thấy đơn của mình) |
| `POST /api/orders/{id}/status`, `payment`, `scale-photo`, `PUT items`, `GET /api/orders/trips` | Nhân viên, Admin |
| `/api/admin/users`, `/api/admin/stats` | Admin |

### Bảo mật

- Mật khẩu băm bằng `PasswordHasher` (PBKDF2); JWT hết hạn sau 12 giờ; khóa ký tự sinh vào `backend/jwt.key`.
- Mỗi request kiểm tra lại trong database: khóa tài khoản, đổi quyền, đổi mật khẩu có hiệu lực ngay.
- Phân quyền theo vai trò ở máy chủ; giá tiền luôn tính ở máy chủ.
- Giới hạn số lần đăng nhập và gọi gợi ý mỗi phút; `RowVersion` chặn hai người sửa cùng một đơn.

## 5. Thanh toán

- Tiền mặt: thu khi giao đồ, nhân viên bấm "Đã giao & thu tiền mặt".
- Ảnh tải lên lưu ở `backend/uploads` (JPG/PNG/WEBP, tối đa 3 MB).
- Chuyển khoản: hiện mã VietQR (ảnh từ img.vietqr.io, cần mạng) kèm số tài khoản, số tiền, mã đơn. Khách bấm "Tôi đã chuyển khoản", nhân viên **tự kiểm tra tài khoản** rồi xác nhận. Hệ thống không tự đối soát.
- MoMo: hiển thị số điện thoại để chuyển thủ công. Tích hợp cổng thanh toán là hướng phát triển khi có sandbox.

Vào **Admin → Bảng giá** để nhập ngân hàng, số tài khoản và số MoMo thật. Dữ liệu mẫu dùng số giả `0000000000`.

## 6. Gợi ý gói giặt thông minh

Mặc định chấm điểm theo luật từ khóa và chất liệu của từng dịch vụ (Admin có thể tùy chỉnh từ khóa trực tiếp trong mục Bảng giá), hoạt động nhanh và không phụ thuộc dịch vụ bên thứ ba.

## 7. Chạy ứng dụng di động (Flutter)

```powershell
cd mobile
flutter pub get
flutter run
```

- Mặc định trên **Android Emulator**, app tự kết nối tới `http://10.0.2.2:5080/api` (cùng máy chủ và database `GiatUiDb` với bản Web).
- Khi chạy trên điện thoại thật cùng mạng Wi-Fi: chạy backend với `dotnet run --urls http://0.0.0.0:5080` rồi chạy `flutter run --dart-define=API_URL=http://<IP_MAY_TINH>:5080/api`.
- Cách trên chỉ dùng cho bản **debug** (`flutter run`). Bản **release** chỉ chấp nhận `API_URL=https://...` (ứng dụng tự chặn HTTP để không lộ mật khẩu). Cách đưa backend lên HTTPS, cấu hình email OTP và thông báo đẩy Firebase: xem [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).

## 8. Báo cáo kiểm định

Kết quả rà soát, danh sách lỗi đã sửa/còn mở và test case: [`docs/audit/`](docs/audit/FINAL_REPORT.md).

## 9. Hướng phát triển

- Đưa lên môi trường thực tế: bật HTTPS, đổi mật khẩu demo, tắt Swagger.
- Nối SMTP Email/FCM Push Notification thật và đối soát tự động cổng thanh toán VietQR.
- Mở rộng đa chi nhánh và phân tuyến shipper theo khu vực.
