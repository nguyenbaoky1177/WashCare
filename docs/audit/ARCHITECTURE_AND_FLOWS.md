# Tổng quan, kiến trúc, chức năng và luồng nghiệp vụ

> Gộp các tài liệu PROJECT_OVERVIEW, ARCHITECTURE, FEATURE_MATRIX, BUSINESS_FLOW, WEB_MOBILE_SYNC để tránh trùng lặp.
> Cập nhật: 22/12/2026.

## 1. Công nghệ và cấu trúc

| Thành phần | Công nghệ | Thư mục | Cách chạy |
|---|---|---|---|
| Backend REST API | ASP.NET Core 9, EF Core 9 (SQL Server), JWT | `backend/` | `dotnet run` (cổng 5080) |
| Database | SQL Server Express, DB `GiatUiDb`, 7 migration | `backend/Data/Migrations` | Tự migrate + seed khi khởi động |
| Website (khách + nhân viên + admin) | React 19, Vite 8, Bootstrap 5 | `frontend/` | `npm run dev` (5173) hoặc build vào `backend/wwwroot` |
| Mobile (chỉ vai trò Khách hàng) | Flutter 3.47 (Android/iOS), `http`, `shared_preferences` | `mobile/` | `flutter run --dart-define=API_URL=...` |
| Kiểm thử API | Node 24 script | `tests/smoke.mjs` | `node tests/smoke.mjs` (BASE=...) |

Dịch vụ bên thứ ba: VietQR (ảnh QR từ img.vietqr.io, cần Internet), Anthropic API cho "Gợi ý gói giặt" (tùy chọn — không có API key thì dùng luật từ khóa). Không có SMTP, SMS, FCM hay cổng thanh toán thật.

`backup/` (ngoài repo) là bản sao cũ, không dùng. `mobile/backend`, `mobile/clients`, `mobile/supabase`, `mobile/tools`, `mobile/docs` là thư mục di sản đã bị `.gitignore`.

## 2. Kiến trúc

```mermaid
flowchart LR
  W[Website React<br/>khách / nhân viên / admin] -- "/api (cùng origin)" --> API
  M[App Flutter<br/>khách hàng] -- "HTTP JSON + JWT" --> API
  API[ASP.NET Core API<br/>Controllers → OrderFlow/Pricing → EF Core] --> DB[(SQL Server<br/>GiatUiDb)]
  API --> FS[uploads/ (ảnh dịch vụ, công khai)<br/>private_uploads/ (ảnh cân, ảnh giao — cần quyền)]
  W -. ảnh QR .-> Q[img.vietqr.io]
  M -. ảnh QR .-> Q
```

- Controller mỏng gọi thẳng `AppDbContext`; quy tắc nghiệp vụ tập trung ở `Services/OrderRules.cs` (`OrderFlow`, `Pricing`). Không có tầng Repository — phù hợp quy mô đồ án, **không cần thêm**.
- `OrdersController.cs` (~930 dòng) lớn nhất; vẫn đọc được vì mỗi action ngắn. Có thể tách theo nhóm (giao nhận / thanh toán / khiếu nại) nếu mở rộng tiếp.
- Đồng bộ Web–Mobile: **cả hai gọi cùng một API và một DB**, không có cache phía máy chủ. Web tự làm mới trang đơn mỗi 15 giây; Mobile làm mới khi kéo xuống / mở lại màn hình. Không có realtime (WebSocket/Push).
- Xác thực: JWT 12 giờ; mỗi request kiểm tra lại DB (khóa tài khoản, đổi quyền, đổi mật khẩu → token cũ mất hiệu lực ngay). Nhiều thiết bị cùng đăng nhập được; đổi mật khẩu đăng xuất mọi thiết bị khác.
- Đồng thời: cột `RowVersion` trên `Order` + mọi thao tác ghi đều ghi lại dòng Order → hai người sửa cùng lúc thì người sau nhận 409.

## 3. Vai trò và ma trận chức năng

Trạng thái: ✅ đã kiểm thử thực tế · 🟡 chỉ đọc code / kiểm qua API · ❌ chưa có.

| Chức năng | Vai trò | Web | Mobile | API | Trạng thái / ghi chú |
|---|---|---|---|---|---|
| Đăng ký / đăng nhập / đăng xuất | Khách | ✅ | ✅ | `/auth/register`, `/auth/login` | Đã đăng nhập cùng tài khoản trên cả hai |
| Quên mật khẩu (OTP) | Mọi người | 🟡 | 🟡 | `/auth/forgot-password`, `/auth/reset-password` | **Chỉ chạy ở Development** (OTP trả trong response). Không có email/SMS → production chưa dùng được |
| Đổi mật khẩu, sửa hồ sơ | Mọi người | 🟡 | 🟡 | `/auth/change-password`, `PUT /auth/me` | Smoke test kiểm tra đổi tên |
| Quản lý nhiều địa chỉ | Khách | ❌ (1 địa chỉ hồ sơ) | 🟡 lưu **trên máy** | — | Địa chỉ Mobile không đồng bộ sang Web |
| Xem dịch vụ, bảng giá, gợi ý | Công khai | ✅ | ✅ | `/services`, `/suggest` | |
| Đặt đơn (giờ lấy, giờ giao, ghi chú, phương thức) | Khách | ✅ | ✅ (đã sửa) | `POST /orders` | Giá luôn tính ở server |
| Ưu đãi khách thân thiết | Khách | ✅ | ✅ | `/auth/loyalty` | Không có mã khuyến mãi (voucher) |
| Theo dõi đơn, lịch sử | Khách | ✅ | ✅ | `/orders`, `/orders/{id}` | |
| Hủy đơn (khi chưa lấy đồ) | Khách | 🟡 | 🟡 | `/orders/{id}/cancel` | |
| Xác nhận / từ chối báo giá | Khách | 🟡 | ✅ | `/orders/{id}/decision` | |
| Báo đã chuyển khoản (VietQR) | Khách | 🟡 | 🟡 | `/orders/{id}/report-transfer` | Nhân viên đối soát thủ công |
| Đổi giờ giao | Khách / NV | 🟡 | ❌ | `PUT /orders/{id}/delivery` | Chỉ khi Quoted/Washing/Done |
| Đổi giờ lấy đồ khi đơn đang chờ | Khách | ❌ | ❌ | ❌ | **Thiếu**: phải hủy và đặt lại |
| Đánh giá, khiếu nại | Khách | 🟡 | 🟡 | `/review`, `/complaint` | |
| Thông báo trong app | Mọi người | 🟡 (chuông) | 🟡 | `/orders/updates`, `/updates/seen` | Mốc đã đọc lưu DB → đồng bộ đa thiết bị. Không có push |
| Tiếp nhận, cân/đếm, báo giá, ảnh cân | Nhân viên | ✅ | — | `/status`, `PUT /items`, `/scale-photo` | |
| Giao nhận: nhận chuyến, lấy thất bại, giao thất bại, gom tuyến | Nhân viên | ✅ (tải trang) | — | `/assign`, `/pickup-failed`, `/delivery-failed`, `/batch-status`, `/trips` | |
| Thu tiền, hoàn thành | Nhân viên | 🟡 | — | `/payment`, `/complete-cash` | |
| Đơn tại quầy (walk-in) | Nhân viên | 🟡 | — | `/walk-in` | |
| Trả đồ khi khách từ chối / tiệm không nhận | Nhân viên | 🟡 | — | `/cancel`, `/return-time`, `/return-failed` | |
| Hoàn tác trạng thái, hoàn tiền | Admin | 🟡 | — | `/override`, `/refund` | Có ghi lịch sử kèm lý do |
| Dịch vụ & bảng giá, cấu hình tiệm | Admin | 🟡 | — | `/services`, `/settings` | Đổi giá không ảnh hưởng đơn cũ (snapshot giá) |
| Tài khoản, phân quyền, khóa | Admin | ✅ (tải trang) | — | `/admin/users` | |
| Thống kê doanh thu, xuất CSV | Admin | ✅ | — | `/admin/stats` | Doanh thu tính theo ngày thu tiền, trừ hoàn tiền |
| Nhật ký thao tác | Admin | 🟡 | — | `OrderHistory` | Chỉ có cho đơn hàng; thao tác trên dịch vụ/tài khoản/cấu hình **không** được ghi log |

Không có mock data trong luồng thật. Các trường di sản trong `OrderModel` Mobile (`momoPaymentStatus`, `codCollected*`) được ánh xạ từ dữ liệu API thật.

## 4. Vòng đời đơn hàng (state machine thực tế)

```mermaid
stateDiagram-v2
  [*] --> Pending: Khách đặt online
  [*] --> Washing: Đơn tại quầy (đã cân)
  Pending --> Pending: Lấy đồ thất bại (đếm số lần, hẹn lại)
  Pending --> Cancelled: Khách/tiệm hủy (chưa thanh toán)
  Pending --> Received: NV đã lấy đồ
  Received --> Quoted: Cân/đếm khác ước tính → gửi báo giá
  Received --> Washing: Đếm đúng như đặt (không có dịch vụ kg)
  Quoted --> Quoted: Cân lại, sửa báo giá
  Quoted --> Washing: Khách đồng ý (đúng số tiền đang thấy)
  Quoted --> Returning: Khách từ chối
  Received --> Returning: Tiệm không nhận giặt
  Washing --> Done
  Done --> Delivering
  Delivering --> Done: Giao thất bại (bắt buộc lý do, đếm số lần)
  Delivering --> Completed: Đã thu tiền
  Returning --> Returned: Đã trả đồ, không thu tiền
  Completed --> [*]
  Cancelled --> [*]
  Returned --> [*]
```

| Trạng thái | Ai chuyển tới | Điều kiện chính (thực thi ở backend) |
|---|---|---|
| Received | NV/Admin | Chỉ từ Pending |
| Quoted | Tự động khi NV nhập cân | Đồ ở tiệm, chưa thanh toán; phải nhập đủ kg |
| Washing | Khách (hoặc NV ghi thay qua điện thoại) | Từ Quoted, số tiền gửi lên phải bằng báo giá hiện tại |
| Done / Delivering | NV/Admin | Đúng thứ tự, không nhảy bước |
| Completed | NV/Admin | `PaymentStatus = Paid` |
| Cancelled | Khách, NV | Chỉ từ Pending và chưa thanh toán |
| Returning | Khách (từ chối giá), NV (không nhận giặt) | Đồ ở tiệm, chưa giặt, chưa thanh toán |
| Bất kỳ | Admin (`/override`) | Bắt buộc lý do, ghi lịch sử; không cho Completed khi chưa thanh toán |

Trạng thái thanh toán tách riêng: `Unpaid → PendingConfirm (khách báo CK) → Paid`. Chuyển khoản chỉ từ khi khách đã đồng ý giá; tiền mặt chỉ thu khi Đang giao. Trạng thái giao nhận được ghi bằng `AssignedStaffId`, `PickupFailCount`, `DeliveryFailCount`.

Đã kiểm chứng các trạng thái vô lý đều bị chặn: giặt khi chưa cân, hoàn thành khi chưa thu tiền, hủy đơn đã thanh toán, sửa số lượng sau khi giặt, đơn đã hủy tiếp tục xử lý, hai nhân viên cùng nhận chuyến (xem TEST_CASES.md).

## 5. Đồng bộ Web – Mobile (khách hàng)

| Nghiệp vụ | Kết quả | Ghi chú |
|---|---|---|
| Nguồn dữ liệu | Đồng bộ | Cùng API/DB |
| Tên trạng thái | Đồng bộ | Cùng nhãn tiếng Việt |
| Màu trạng thái | **Đã sửa** → đồng bộ | Trước đây lệch (VD "Chờ lấy đồ" Web xám / Mobile cam) |
| Cách tính tạm tính, phí ship, ưu đãi | Đồng bộ | Cùng công thức; server là nguồn chốt |
| Giờ giao | **Đã sửa** → đồng bộ | Mobile từng ép tối thiểu 24 giờ và không cho chọn giờ giao |
| Chống tạo trùng đơn | **Đã sửa** → đồng bộ | Mobile từng sinh Idempotency-Key mới mỗi lần bấm |
| Hiển thị phí ship / ưu đãi trong chi tiết đơn | **Đã sửa** | Mobile từng chỉ hiện tổng |
| Thông báo đã đọc | Đồng bộ | Lưu `LastSeenHistoryId` trong DB |
| Hồ sơ | Đồng bộ | Mobile lấy `/auth/me` khi mở |
| Sổ địa chỉ | **Không đồng bộ** | Mobile lưu trên máy; Web chỉ có 1 địa chỉ hồ sơ |
| Cập nhật khi bên kia thay đổi | Polling | Web 15 giây; Mobile kéo để làm mới |
