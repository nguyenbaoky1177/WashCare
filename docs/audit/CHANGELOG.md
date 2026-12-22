# Changelog nghiệm thu – 22/12/2026

- Giới hạn số đơn lấy mỗi giờ (`Settings.MaxPickupsPerHour`, migration `PickupCapacity`), gợi ý khung trống gần nhất.
- Bàn giao ca (`api/shift`, nút "Bàn giao ca" ở trang Giao nhận).
- Push: 1 thông báo/đơn (tag `o{id}`), gỡ khi mở đơn và khi đăng xuất; Enter ở ô mật khẩu Mobile để đăng nhập.
- Mobile: xóa code chết và thư mục nền tảng không dùng; sửa tràn thanh đặt đơn ở màn hẹp; chữ không còn đè thanh trạng thái khi cuộn; `dart format`.
- Web: E2E Playwright 13 bài (`npm run test:e2e`).
- `.editorconfig`; README gốc và `mobile/README.md` viết lại cho đúng code; `INVENTORY.md`, `ACCEPTANCE_REPORT.md`.

# Changelog audit đợt 3 – 22/12/2026

- Push FCM chạy thật: project Spark `washcare-ca1f0`, file khóa ngoài repo; dispatcher gửi hết hàng đợi, không đẩy lịch sử cũ cho thiết bị mới; icon thương hiệu; thẻ bật lại quyền; chống mở trùng khi nhấn.
- Mobile: R2-11 (khóa chống trùng qua khi tắt app), R2-10 (giữ danh sách khi tải lỗi); Đặt đơn 3 bước có xem lại; Chi tiết đơn nền sáng, "việc sắp diễn ra", Gọi tiệm luôn có.
- Backend: tách DTO/view khỏi `OrdersController`, quy tắc lịch/ưu đãi/quá hạn thành hàm thuần; dự án `backend.Tests` 51 test.
- Nghiệp vụ: đối soát tiền theo người thu (`GET /api/admin/cashbook`), ngày nghỉ của tiệm (`Settings.ClosedDates`, migration `ShopClosedDates`).

# Changelog audit đợt 2 – 22/12/2026

### Backend
- Thông báo:
  - Bảng `Notifications` (lịch sử + outbox), `DeviceTokens`.
  - `Notifier` (ma trận sự kiện), `NotificationDispatcher` (FCM HTTP v1, thử lại, xóa token hỏng).
  - SignalR `/hubs/notify`, `ReminderService` (nhắc việc có DedupKey).
- API mới:
  - `/api/notifications` (phân trang, đọc, đọc tất cả), `/api/devices`.
  - `/api/addresses` (CRUD, mặc định, import).
  - `PUT /orders/{id}/pickup`, `GET /orders/attention`, bộ lọc `need`, `GET /admin/audit`.
- Phân công NV chỉ dành cho admin. Khóa NV thì trả đơn về hàng chờ. Nhật ký cho dịch vụ, cấu hình, tài khoản, hoàn tiền, can thiệp đơn.
- OTP gửi qua SMTP: không trả mã ở production, gửi lỗi thì hủy mã, chờ 60 giây giữa 2 lần xin mã.
- Giờ mở cửa cấu hình được (`Settings.OpenHour/CloseHour`). Rate limit cấu hình được.
- Index `(CreatedAt, Id)` và `(CustomerId, CreatedAt)`: danh sách đơn 13,2 giây → 14 ms ở 10.000 đơn.

### Website
- Trung tâm thông báo (nhóm theo ngày, ưu tiên, đọc tất cả, tải thêm, thông báo trình duyệt khi tab ẩn).
- `useFetch` tự tải lại theo realtime.
- Sổ địa chỉ, chọn địa chỉ khi đặt đơn, đổi giờ lấy đồ.
- Phân công NV, dải "Cần xử lý", trang Nhật ký, cấu hình giờ mở cửa.
- Nới cột chi tiết đơn; sửa câu chữ thông báo.

### Mobile
- Sổ địa chỉ qua API (chuyển dữ liệu cũ lên, bỏ trùng). Thông báo qua API.
- Push FCM (cấu hình bằng `--dart-define`), realtime SignalR, banner trong app.
- Mở đúng đơn khi nhấn thông báo (kể cả khi chưa đăng nhập).
- Đổi giờ lấy đồ; giờ mở cửa theo cấu hình.
- Bản release chỉ gọi HTTPS; kênh thông báo `orders` (ẩn nội dung trên màn khóa); quyền `POST_NOTIFICATIONS`.
- Sửa `setState` trả Future (tab Đơn hàng không tự làm mới).
- UI: Trang chủ gọn, đơn cần xác nhận giá lên đầu; màn Thông báo mới; nhãn thanh điều hướng.

### Kiểm thử
- `tests/smoke.mjs`: thông báo, địa chỉ, đổi giờ, phân công, khóa NV, nhật ký, OTP qua `tests/smtp-sink.mjs`.
- `mobile/test/sync_models_test.dart`.
- Script đo hiệu suất / tải đồng thời / kịch bản: kết quả trong ROUND2_REPORT.md.

# Changelog audit – 22/12/2026

### Backend
- `OrdersController.Create`: request đặt đơn đồng thời cùng Idempotency-Key trả lại đơn đã tạo thay vì lỗi 500 (B01).
- `OrdersController.BatchStatus`: không cho gom tuyến chuyển Đang giao → Đã giặt xong (B06).
- `OrdersController.Refund`: làm tròn số tiền trước khi kiểm tra trần (B08).
- `AuthController.ResetPassword`: hủy mã OTP sau 5 lần nhập sai (B07).
- `Program.cs`: `LocalDateTimeConverter` đổi thời gian có múi giờ về giờ tiệm; đăng ký `AddMemoryCache` (B05).

### Website
- `ui.jsx`: `Modal` render qua `createPortal` (B09).
- `Checkout.jsx`: bảng xem lại hiện và trừ ưu đãi khách thân thiết (B10).
- `format.js`, `style.css`: màu "Đã giặt xong" = teal, đồng bộ với Mobile (B12).
- `vite.config.js`: biến môi trường `API_TARGET` (B13).

### Mobile
- `order_service.dart`: `createOrder` nhận `deliveryTime` và `idempotencyKey`; bỏ tự đổi giờ, bỏ tham số không dùng (B02–B04, B14).
- `order_page.dart`: Idempotency-Key cố định, ô chọn giờ giao trả, kiểm tra giờ lấy ≥ 1 giờ (B02–B04).
- `customer_order_detail_page.dart`, `order_model.dart`: dòng phí giao nhận/ưu đãi; bảng màu trạng thái chung (B11, B12).

### Kiểm thử
- `tests/smoke.mjs`: regression cho B01, B05, B06, B07.
- `mobile/test/models_test.dart`: cập nhật màu trạng thái.
