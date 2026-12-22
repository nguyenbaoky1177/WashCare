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
