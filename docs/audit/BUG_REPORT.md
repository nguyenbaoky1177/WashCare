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
| O01 | P1 (vận hành thật) | **Đợt 2: đã làm phần mềm.** OTP gửi qua SMTP, kiểm thử bằng SMTP cục bộ. Còn cần tài khoản SMTP của tiệm | — | DEPLOYMENT.md mục 3 |
| O02 | P1 | **Đợt 2: kết luận đợt 1 sai.** APK release KHÔNG bị chặn HTTP (dart:io bỏ qua chính sách Android), nên đã gửi mật khẩu qua HTTP. Đã sửa: app tự chặn (R2-02). Còn cần domain + HTTPS | — | DEPLOYMENT.md mục 2 |
| O03 | P2 | **Đợt 2: đã sửa.** `PUT /orders/{id}/pickup` + UI Web/Mobile | — | — |
| O04 | P2 | **Đợt 2: đã sửa.** Bảng `Addresses`, tự chuyển dữ liệu cũ từ máy lên | — | — |
| O05 | P2 | **Đợt 2: đã sửa.** Bảng `AuditLogs` + trang Nhật ký | — | — |
| O06 | P2 | **Đợt 2: đã làm phần mềm** (outbox + FCM + realtime + nhắc việc). **Chưa xác minh trên máy thật** (cần Firebase project) | — | DEPLOYMENT.md mục 4 |
| O07 | P2 | `applicationId = com.example.washcare` | Không đưa lên Google Play được | Đổi package khi phát hành |
| O08 | P2 | Bồi hoàn khiếu nại (`CompensationAmount`) không trừ vào doanh thu thống kê (khác với hoàn tiền) | Báo cáo doanh thu có thể cao hơn thực tế | Quyết định nghiệp vụ: bồi hoàn tính là chi phí hay giảm doanh thu |
| O09 | P2 | Nhiều khách trùng số điện thoại: đơn tại quầy gắn vào khách đầu tiên tìm thấy | Hiếm, nhưng có thể gắn nhầm đơn | Cho NV chọn khách khi trùng SĐT |
| O10 | P3 | **Đợt 2: đã sửa** (cột `col-lg-5 col-xxl-4`, đã kiểm ảnh ở 1.200 px) | — | — |
| O11 | P3 | **Đợt hoàn thiện 23/12: đã sửa.** Bật `autovalidateMode: AutovalidateMode.onUserInteraction` trong `auth_page.dart` | — | — |
| O12 | P3 | **Đợt 2: một phần.** Banner trong app dạng floating, 4 giây; vẫn có thể đè thanh điều hướng | — | — |
| O13 | P3 | Bundle Web 1 chunk 416 KB (119 KB gzip) | Chấp nhận được | Lazy-load trang admin nếu cần |
| O14 | P3 | Rate limit theo IP: nhiều người sau cùng NAT (cùng Wi-Fi) chung 30 lần đăng nhập/phút | Hiếm | Giữ nguyên ở quy mô hiện tại |

## Đợt 2: lỗi mới (chi tiết trong ROUND2_REPORT.md mục 3)

| ID | Mức | Vấn đề | Trạng thái |
|---|---|---|---|
| R2-01 | P1 | Mobile `setState` trả về Future: tab Đơn hàng không bao giờ tự làm mới (logcat báo lỗi mỗi 15 giây) | Đã sửa, đã kiểm trên emulator |
| R2-02 | P1 | APK release gửi HTTP không mã hóa | Đã sửa, đã kiểm APK release |
| R2-03 | P1 | Danh sách đơn 13,2 giây ở 10.000 đơn | Đã sửa (index), còn 14 ms |
| R2-04 | P1 | Báo giá chờ khách không ai được nhắc, đơn đình trệ | Đã sửa (push / realtime / nhắc việc) |
| R2-05 | P1 | Không phân công được; NV nghỉ thì đơn kẹt | Đã sửa |
| R2-06 | P2 | Giờ mở cửa viết cứng ở 3 nơi | Đã sửa |
| R2-07 | P2 | Mobile xóa / đặt mặc định địa chỉ không bắt lỗi | Đã sửa |
| R2-08 | P3 | Câu chữ "thông báo trên web" lỗi thời | Đã sửa |
| R2-09 | P3 | Thanh điều hướng Mobile thiếu nhãn | Đã sửa |
| R2-10 | P3 | Tab Đơn hàng Mobile bỏ dữ liệu cũ khi tải lại thất bại ("Tất cả (0)") | Đã sửa đợt 3 |
| R2-11 | P2 | Đóng hẳn app giữa chừng rồi đặt lại thì sinh Idempotency-Key mới, có thể tạo đơn trùng nếu lần trước máy chủ đã lưu | Đã sửa đợt 3 (khóa lưu theo tài khoản, dùng lại 24 giờ) |
| R2-12 | B | Chưa có ngày nghỉ lễ, công suất theo khung giờ, đối soát tiền mặt theo NV | Đợt 3: đã làm ngày nghỉ và đối soát; **còn** công suất |

## Đánh giá UI/UX ngắn

**Website** — điểm mạnh: nhận diện WashCare rõ (xanh đậm + vàng CTA), typography Be Vietnam Pro, trạng thái rỗng/lỗi/đang tải có sẵn, bảng đơn tự chuyển thành thẻ ở màn hình điện thoại, có hỗ trợ `prefers-reduced-motion`, hộp thoại xác nhận cho thao tác quan trọng. Điểm yếu: trang chủ khá nhiều hiệu ứng trang trí (blob trôi, thẻ nổi), cột phải trang chi tiết đơn hẹp ở laptop (O10).

**Mobile** — điểm mạnh: CTA chính lớn, vùng chạm ≥ 48dp, bottom navigation rõ, thẻ đơn đang xử lý trên trang chủ có thanh tiến trình, bàn phím không che ô nhập (form cuộn), giữ đăng nhập sau khi tắt mở app, nút chặn bấm trùng khi đang gửi. Điểm yếu: O11, O12; trang đặt đơn dài (3 bước trên 1 trang cuộn) nhưng chấp nhận được.

## Đợt 3: lỗi mới (chi tiết trong ROUND3_REPORT.md)

| Mã | Mức | Lỗi | Trạng thái |
|---|---|---|---|
| R3-01 | P1 | Dispatcher push chỉ gửi 100 bản ghi/30 giây, thông báo mới chờ hàng giờ khi hàng đợi dồn | Đã sửa, đã kiểm với FCM thật |
| R3-02 | P2 | Thiết bị vừa đăng ký nhận lại toàn bộ thông báo cũ (48 cái) | Đã sửa, đã kiểm |
| R3-03 | P2 | Thẻ "bật lại quyền thông báo" không bao giờ hiện khi người dùng từ chối vĩnh viễn | Đã sửa, đã kiểm |
| R3-04 | P3 | Icon thông báo / app là logo Flutter | Đã sửa hoàn chỉnh (kể cả splash Android <12 và Android 12+ với nền `#1D5FE0` + icon giọt nước WashCare) |
| R3-05 | P2 | Màn Đặt đơn Mobile một trang dài, không xem lại trước khi đặt | Đã sửa (3 bước) |
| R3-06 | P3 | Chi tiết đơn: không gọi tiệm được ở đa số trạng thái; QR lớn cho cả đơn tiền mặt | Đã sửa |
| R3-07 | P3 | Thông báo "chờ xác nhận" cũ vẫn trên thanh thông báo sau khi đã đồng ý | Đã sửa: 1 thông báo/đơn, gỡ khi mở đơn và khi đăng xuất (kiểm trên emulator, trừ đăng xuất) |
| R3-08 | P3 | Enter ở ô mật khẩu Mobile không đăng nhập | Đã sửa, kiểm trên emulator (`mobile-after/52-enter-login-done`) |
| R3-09 | P2 | Thanh đặt đơn Mobile tràn 225px ở màn 320px khi tăng cỡ chữ hệ thống (widget test cũ kiểm một widget không còn dùng) | Đã sửa, có widget test |
| R3-10 | P3 | Câu lỗi mạng/5xx khác nhau giữa Web và Mobile; đánh giá đơn thất bại không nói lý do | Đã sửa |
| R3-11 | P3 | Code chết: 3 file Mobile không ai dùng, thư mục windows/linux/macos/web của Flutter | Đã xóa |
| R3-12 | P3 | Cuộn lên ở Trang chủ, Đơn hàng, Chi tiết đơn, Tài khoản: chữ đè lên giờ/pin của thanh trạng thái | Đã sửa, kiểm trên emulator |
| R3-13 | P2 | Không giới hạn số đơn lấy mỗi giờ, tiệm có thể nhận quá sức shipper | Đã thêm cấu hình (`MaxPickupsPerHour`), mặc định 0 = không giới hạn; đã khóa đồng thời bằng SQL Server `sp_getapplock` (`LockSlot`) theo thứ tự cố định `loyalty:* → pickup-slot:*` (có test `tests/capacity-concurrency.mjs`) |
| R3-14 | P2 | Không có bàn giao ca: nhân viên nghỉ thì chuyến vẫn treo tên họ | Đã thêm "Bàn giao ca" |
