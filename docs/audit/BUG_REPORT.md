# Danh sách vấn đề (gồm cả UI/UX)

> Gộp BUG_REPORT và UI_UX_AUDIT. Cập nhật: 22/12/2026.
> Bằng chứng: **[KT]** kiểm thử thực tế (API/trình duyệt/emulator) · **[Code]** đọc mã nguồn.

## Đã sửa

| ID | Mức | Vấn đề | Bằng chứng | Cách sửa | Kiểm lại |
|---|---|---|---|---|---|
| B01 | P1 | Bấm "Đặt đơn" nhiều lần **cùng lúc** với cùng Idempotency-Key → 2/3 request trả **HTTP 500** (unique index vỡ, không bắt lỗi) | [KT] probe: `[[500],[200],[500]]` | `OrdersController.Create`: bắt `DbUpdateException`, trả lại đơn đã tạo | [KT] `[[200,60],[200,60],[200,60]]`, regression trong smoke test |
| B02 | P1 | Mobile sinh Idempotency-Key **mới mỗi lần bấm** (`mob-<thời gian>`) → mất mạng rồi bấm lại tạo **đơn trùng** | [Code] `order_service.dart` | Key sinh 1 lần cho mỗi lần mở trang đặt đơn, truyền vào `createOrder` | [KT] đặt đơn GU00081 trên emulator |
| B03 | P1 | Mobile **ép giờ giao ≥ 24 giờ** kể cả dịch vụ hỏa tốc 6 giờ (Web cho phép 6 giờ), khách **không chọn được giờ giao** | [Code] `deliveryType == 'standard'` | Tính giờ giao sớm nhất giống Web, thêm ô chọn giờ giao trả | [KT] màn hình hiện "Sớm nhất 09:00 25/12 (cần 48 giờ)", server lưu đúng |
| B04 | P1 | Mobile **âm thầm đổi giờ lấy đồ** thành now+2h nếu khách chọn < 65 phút, không báo | [Code] | Bỏ việc tự đổi; báo lỗi rõ ràng và yêu cầu chọn lại | [Code] + analyze |
| B05 | P2 | Gửi thời gian có múi giờ (`...Z`) bị hiểu sai giờ → đặt 9:00 sáng bị báo "ngoài giờ mở cửa" | [KT] probe mục 7 | `LocalDateTimeConverter` trong `Program.cs`: đổi thời gian có múi giờ về giờ tiệm | [KT] regression trong smoke test |
| B06 | P2 | `batch-status` cho phép đưa đơn **Đang giao → Đã giặt xong** không ghi lý do, không tăng `DeliveryFailCount` | [KT] probe mục 6 | Chặn trong batch, bắt buộc dùng "Giao không thành công" | [KT] trả 400, regression trong smoke test |
| B07 | P2 | OTP 6 số không giới hạn số lần nhập sai theo tài khoản (chỉ giới hạn theo IP) → dò được bằng nhiều IP | [KT] 25 lần sai liên tiếp không bị khóa | Sai 5 lần thì hủy mã (`IMemoryCache`) | [KT] regression trong smoke test |
| B08 | P2 | Hoàn tiền: kiểm tra trần bằng số chưa làm tròn nhưng cộng số đã làm tròn | [Code] | Làm tròn trước khi kiểm tra | [Code] + build |
| B09 | P2 | Web: hộp thoại xác nhận bị **icon thanh tiến trình đè lên** (modal nằm trong thẻ `sticky` có stacking context riêng) | [KT] ảnh chụp trang chi tiết đơn | `Modal` render qua `createPortal` ra `document.body` | [KT] ảnh chụp sau sửa |
| B10 | P2 | Web: bảng "Kiểm tra lại thông tin đơn" **bỏ quên ưu đãi khách thân thiết** → tổng khác cột bên phải (60.000đ vs 45.000đ) | [Code] + [KT] | Thêm dòng ưu đãi, trừ vào tổng | [KT] hiện −15.000đ, tổng 45.000đ |
| B11 | P2 | Mobile: chi tiết đơn **không hiện phí giao nhận và ưu đãi**, khách không đối chiếu được tổng | [KT] emulator | Thêm 2 dòng giống Web | [Code] + analyze |
| B12 | P3 | Màu trạng thái lệch giữa Web và Mobile; Web dùng cùng màu vàng cho "Chờ xác nhận giá" và "Đã giặt xong" | [Code] | Bảng màu chung (thêm `.pill-teal`) | [KT] test Flutter cập nhật |
| B13 | P3 | `vite.config.js` khóa cứng cổng backend 5080 | [Code] | Biến môi trường `API_TARGET` | [KT] chạy dev với cổng 5090 |
| B14 | P3 | Code chết ở Mobile: tham số `voucherCode`, `deliveryType`, hàm `isFirstOrderEligible` không dùng | [Code] | Xóa | analyze sạch |

## Chưa sửa (cần quyết định hoặc ngoài phạm vi an toàn)

| ID | Mức | Vấn đề | Ảnh hưởng | Đề xuất |
|---|---|---|---|---|
| O01 | P1 (vận hành thật) | Quên mật khẩu **không có kênh gửi OTP** (không SMTP/SMS); chỉ Development trả mã trong response | Production: khách quên mật khẩu không tự lấy lại được | Tích hợp SMTP (VD Gmail SMTP/SendGrid) — cần tài khoản thật của tiệm |
| O02 | P1 (vận hành thật) | APK **release** chặn HTTP (Android 9+). README hướng dẫn dùng `http://IP:5080` chỉ đúng với bản debug | APK release cài cho khách sẽ không kết nối được | Triển khai backend sau HTTPS (domain + reverse proxy). Không khuyến nghị bật cleartext |
| O03 | P2 | Khách **không đổi được giờ lấy đồ** khi đơn đang chờ (chỉ đổi giờ giao từ bước báo giá) | Phải hủy và đặt lại | Thêm `PUT /orders/{id}/pickup` cho trạng thái Pending + UI 2 nền tảng |
| O04 | P2 | Sổ địa chỉ Mobile lưu trên máy, không đồng bộ Web/thiết bị khác | Đổi máy mất địa chỉ | Thêm bảng `Address` nếu cần |
| O05 | P2 | Không có nhật ký thao tác cho dịch vụ, bảng giá, tài khoản, cấu hình | Không truy vết được ai đổi giá/khóa tài khoản | Bảng `AuditLog` đơn giản |
| O06 | P2 | Không có push notification (FCM token được lưu nhưng không gửi) | Khách chỉ biết khi mở app | Tích hợp FCM nếu cần |
| O07 | P2 | `applicationId = com.example.washcare` | Không đưa lên Google Play được | Đổi package khi phát hành |
| O08 | P2 | Bồi hoàn khiếu nại (`CompensationAmount`) không trừ vào doanh thu thống kê (khác với hoàn tiền) | Báo cáo doanh thu có thể cao hơn thực tế | Quyết định nghiệp vụ: bồi hoàn tính là chi phí hay giảm doanh thu |
| O09 | P2 | Nhiều khách trùng số điện thoại: đơn tại quầy gắn vào khách đầu tiên tìm thấy | Hiếm, nhưng có thể gắn nhầm đơn | Cho NV chọn khách khi trùng SĐT |
| O10 | P3 | Web ở 1200px: cột thao tác bên phải hẹp (chữ/nút bị cắt "Ghi chú (không bắ…") | Thẩm mỹ | Nới cột phải ở `lg`, hoặc xếp dưới ở < 1280px |
| O11 | P3 | Mobile: lỗi "Mật khẩu cần ít nhất 6 ký tự" không tự mất khi gõ lại (chỉ mất khi bấm Đăng nhập) | Gây hiểu nhầm | `autovalidateMode: onUserInteraction` |
| O12 | P3 | Mobile: SnackBar che thanh điều hướng dưới | Thẩm mỹ | `SnackBarBehavior.floating` + margin |
| O13 | P3 | Bundle Web 1 chunk 416 KB (119 KB gzip) | Chấp nhận được | Lazy-load trang admin nếu cần |
| O14 | P3 | Rate limit theo IP: nhiều người sau cùng NAT (cùng Wi-Fi) chung 30 lần đăng nhập/phút | Hiếm | Giữ nguyên ở quy mô hiện tại |

## Đánh giá UI/UX ngắn

**Website** — điểm mạnh: nhận diện WashCare rõ (xanh đậm + vàng CTA), typography Be Vietnam Pro, trạng thái rỗng/lỗi/đang tải có sẵn, bảng đơn tự chuyển thành thẻ ở màn hình điện thoại, có hỗ trợ `prefers-reduced-motion`, hộp thoại xác nhận cho thao tác quan trọng. Điểm yếu: trang chủ khá nhiều hiệu ứng trang trí (blob trôi, thẻ nổi), cột phải trang chi tiết đơn hẹp ở laptop (O10).

**Mobile** — điểm mạnh: CTA chính lớn, vùng chạm ≥ 48dp, bottom navigation rõ, thẻ đơn đang xử lý trên trang chủ có thanh tiến trình, bàn phím không che ô nhập (form cuộn), giữ đăng nhập sau khi tắt mở app, nút chặn bấm trùng khi đang gửi. Điểm yếu: O11, O12; trang đặt đơn dài (3 bước trên 1 trang cuộn) nhưng chấp nhận được.
