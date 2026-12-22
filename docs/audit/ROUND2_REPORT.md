# Báo cáo rà soát và hoàn thiện đợt 2 (22/12/2026)

Nhánh `audit/fixes`, chưa push và chưa merge. Mọi kiểm thử chạy trên DB riêng `GiatUiDb_Audit`, backend kiểm thử ở cổng 5090. DB thật `GiatUiDb` không bị đụng tới.

Ký hiệu bằng chứng:
- **[KT]** đã chạy thật (API, trình duyệt hoặc emulator)
- **[Code]** mới đọc code
- **[Chặn]** không kiểm thử được, có ghi lý do

## 1. Đối chiếu phạm vi với yêu cầu

| Yêu cầu | Trạng thái | Bằng chứng | Còn lại |
|---|---|---|---|
| Commit đợt 1 lên `audit/fixes`, kiểm diff, không secret | Xong | 5 commit đợt 1; diff đã kiểm. `appsettings.json` chỉ có khóa rỗng | — |
| Đối chiếu số lỗi giữa CHANGELOG, BUG_REPORT và diff | Xong | B01–B14 có trong CHANGELOG và commit tương ứng. O01–O14 có cập nhật trạng thái trong BUG_REPORT | — |
| Rà soát kiến trúc / clean code 3 nền tảng | Một phần | Mục 4: số liệu file lớn và điểm nóng | Chưa tách `OrdersController` (1.016 dòng), `home_page.dart` (1.535 dòng), `OrderDetail.jsx` (841 dòng) |
| Thiết kế lại UI/UX Mobile | Một phần | Thiết kế lại Trang chủ, Thông báo, thanh điều hướng, thêm Đổi giờ lấy đồ. Có ảnh trước/sau | Đặt đơn, Tài khoản, Đăng nhập, Sổ địa chỉ mới chỉ đánh giá, chưa làm lại |
| Rà soát UI Web theo vai trò | Một phần | Dải "Cần xử lý", phân công, nhật ký, trung tâm thông báo, nới cột chi tiết đơn; ảnh trình duyệt | Chưa duyệt lại từng màn hình nhân viên giao nhận trên điện thoại |
| Kiểm thử 100% danh mục chức năng | **Chưa** | Chưa có danh mục đủ từng nút để làm cơ sở tính tỷ lệ; **không đưa ra tỷ lệ bao phủ** | Lập danh mục và chạy E2E (Playwright) cho trang Admin |
| 30 kịch bản nghiệp vụ | Phần lớn | Mục 6: 25 đạt, 1 không hỗ trợ, 4 chưa kiểm/kiểm một phần | — |
| Đồng bộ sổ địa chỉ qua backend | Xong | [KT] chuyển 3 địa chỉ cũ thành 2 (bỏ trùng); smoke test cách ly giữa khách, mặc định duy nhất, địa chỉ đơn cũ không đổi | — |
| Đổi giờ lấy đồ, thông báo, nhật ký, lịch sử | Xong | Smoke test + emulator | — |
| OTP qua SMTP (thử bằng SMTP cục bộ) | Xong (trừ SMTP thật) | [KT] smoke test qua `tests/smtp-sink.mjs`: gửi, sai 5 lần, gửi lại, đổi mật khẩu, mã dùng 1 lần | Tài khoản SMTP thật |
| HTTPS / APK release | Xong phần làm được | [KT] APK release dùng URL `http://` bị chặn (ảnh 20) | Domain + chứng chỉ thật |
| Push FCM thật | Code xong, **chưa xác minh** | Backend gửi FCM HTTP v1, app có firebase_messaging; không có Firebase project | Firebase project của tiệm (DEPLOYMENT.md mục 4) |
| Ma trận sự kiện, deep link, trung tâm thông báo, realtime, nhắc việc, outbox | Xong | NOTIFICATIONS_AND_OPERATIONS.md + [KT] mục 7 | — |
| Hiệu suất 100 / 1.000 / 10.000 đơn | Xong | Mục 8 | Chưa đo cuộn danh sách dài trên Mobile bằng profiler |
| Mất mạng trên emulator | Một phần | Mục 9 | Chưa giả lập "máy chủ đã lưu nhưng client không nhận phản hồi" trên app; đã kiểm bằng API |
| Commit theo nhóm logic | Xong | Mục 12 | — |

## 2. Những gì đợt 1 bỏ sót hoặc kết luận sai

1. **Kết luận sai về APK release.** Đợt 1 ghi "APK release bị Android chặn HTTP" nhưng không thử. Thử thật đợt này: `dart:io` **không** áp dụng chính sách cleartext của Android, nên APK release vẫn gửi mật khẩu/token qua HTTP. Đã sửa bằng cách tự chặn trong app (R2-02).
2. **Tab Đơn hàng trên Mobile chưa bao giờ tự làm mới.** Đợt 1 ghi có "polling 15 giây", nhưng thật ra mỗi 15 giây đều ném lỗi `setState() callback argument returned a Future` (thấy trong logcat). Đã sửa (R2-01).
3. Hiệu suất chưa đo; thực tế danh sách đơn ở 10.000 đơn mất 13 giây (R2-03).
4. Thông báo đẩy: đợt 1 chỉ ghi "chưa gửi". Thực tế app đăng ký token vào một endpoint, còn backend không hề gửi.

## 3. Lỗi mới phát hiện và đã sửa

| ID | Mức | Vấn đề | Bằng chứng | Sửa |
|---|---|---|---|---|
| R2-01 | P1 | Mobile: `setState(() => _future = ...)` trả về Future làm Flutter ném lỗi. Tab Đơn hàng và lịch sử đơn không tự làm mới | [KT] logcat `setState() callback argument returned a Future` mỗi 15 giây | Đổi sang khối `{ }`, kiểm 3 chỗ. Sau sửa logcat sạch, đơn tự cập nhật |
| R2-02 | P1 (bảo mật) | APK release vẫn gọi được backend HTTP, gửi mật khẩu không mã hóa | [KT] APK release với `API_URL=http://…` tải được danh sách đơn | `ApiClient.insecureInRelease`: bản release chỉ gọi `https://`. Bỏ `usesCleartextTraffic` khỏi manifest chính (chỉ giữ ở debug/profile) |
| R2-03 | P1 (hiệu suất) | Danh sách đơn trang 1 với 10.000 đơn: p50 **13.153 ms** (sắp xếp toàn bảng, xin 54 MB bộ nhớ trên SQL Express) | [KT] `bench.mjs` + DMV `sys.dm_exec_query_stats` | Index `(CreatedAt DESC, Id DESC)` và `(CustomerId, CreatedAt)`. Còn **14 ms** |
| R2-04 | P1 | Báo giá chờ khách mà khách không mở app thì đơn đình trệ, không ai được nhắc | [Code] | Push + realtime + nhắc sau 2 giờ cho khách, sau 1 ngày cho NV |
| R2-05 | P1 | Admin không giao được việc cho NV; NV nghỉ việc thì đơn kẹt | [Code] | Phân công (chỉ admin), khóa NV thì trả đơn về hàng chờ |
| R2-06 | P2 | Giờ mở cửa 7–21 viết cứng ở 3 nơi (backend, Web, Mobile) | [Code] | Cấu hình trong Settings, dùng chung |
| R2-07 | P2 | Mobile xóa / đặt mặc định địa chỉ không bắt lỗi (lỗi mạng làm văng thao tác im lặng) | [Code] | Hiện thông báo lỗi từ máy chủ |
| R2-08 | P3 | Web: chữ "Khách nhận thông báo trên web" sai sau khi có Mobile/push | [KT] ảnh trình duyệt | Sửa câu chữ |
| R2-09 | P3 | Thanh điều hướng Mobile chỉ có chữ ở tab đang chọn, các tab khác chỉ là biểu tượng | [KT] ảnh | Hiện nhãn cho cả 3 tab |

Các mục O03, O04, O05, O06, O10, O12 của đợt 1 đã xử lý (xem BUG_REPORT.md).

## 4. Kiến trúc và clean code

**Số liệu:**
- Backend: 2.973 dòng, không tính migration.
- Web: 3.485 dòng.
- Mobile: 11.171 dòng trong 46 file `lib/`, 82 lời gọi `setState`, 50 mã màu viết thẳng trong `pages/`.

| Nền tảng | Điểm nóng | Đánh giá |
|---|---|---|
| Backend | `OrdersController.cs` 1.016 dòng, 30 endpoint | Quy tắc trạng thái đã nằm trong `OrderFlow` (tách đúng). Controller vẫn ôm cả kiểm tra giờ, thông báo, thanh toán. Tách thành `OrderService` là việc nên làm tiếp nhưng rủi ro hồi quy cao. **Không tách trong đợt này** vì smoke test chưa phủ đủ mọi nhánh |
| Backend | Mới: `Notifier`, `Realtime`, `Push`, `Reminders`, `Email`, `Audit` | Mỗi file một trách nhiệm, đăng ký DI trong `Program.cs`. Outbox nằm trong bảng `Notifications`, không thêm hạ tầng |
| Web | `OrderDetail.jsx` 841 dòng (8 component con trong 1 file) | Đọc được vì đã chia component. Nên tách các component thao tác của NV ra file riêng khi sửa tiếp |
| Web | `useFetch` live | Mọi trang dữ liệu tự tải lại theo sự kiện realtime, quay lại tab, và poll 60 giây dự phòng. Thống nhất, không trùng code |
| Mobile | `home_page.dart` 1.535 dòng, `customer_order_detail_page.dart` 1.079 dòng | Widget lớn, mỗi màn tự gọi service và `setState`. Không có state management chung. **Chấp nhận ở quy mô này**; đưa vào Provider/Riverpod là viết lại lớn, không đáng rủi ro lúc này |
| Mobile | API client | Tập trung trong `ApiClient` (timeout, lỗi tiếng Việt, 401 thì đăng xuất). Service theo miền (`order_service`, `address_service`…) |
| Mobile | Lưu cục bộ | Sau đợt 2 chỉ còn cài đặt giao diện/ngôn ngữ và cache bảng giá (hợp lý). Sổ địa chỉ và thông báo đã lên máy chủ. Máy thử còn vài khóa cũ từ bản Supabase trước đây (`sb-…`, `*_v2_<uuid>`), không còn được đọc |
| Mobile | Theme | Có `design_tokens.dart`, `AppColors` và theme Material 3, nhưng 50 mã màu vẫn viết thẳng trong các trang |

**Cấu trúc mới thêm** (giữ nguyên bố cục cũ):

```
backend/Services/   Notifier.cs  Realtime.cs  Push.cs  Reminders.cs  Email.cs  Audit.cs
backend/Controllers/ NotificationsController.cs  AddressesController.cs
frontend/src/       realtime.js  Bell.jsx (trung tâm thông báo)  pages/Addresses.jsx  pages/AuditLog.jsx
mobile/lib/core/    app_nav.dart  push_service.dart  realtime_service.dart
mobile/lib/widgets/ shop_time_picker.dart (dùng chung cho đặt đơn và đổi giờ lấy)
```

## 5. Giao diện: trước và sau

Ảnh nằm trong `docs/audit/screenshots/`.

**Mobile, Trang chủ** (`mobile-before/01-home.jpg` → `mobile-after/01-home.jpg`, `02-home-scrolled.jpg`):
- Khối quảng cáo chiếm khoảng 40% màn hình đầu (khẩu hiệu 2 dòng cỡ 27, máy giặt 132 px), nên khách quen phải cuộn mới thấy đơn. Đã thu gọn còn 1 dòng.
- Đơn **chờ xác nhận giá luôn đứng đầu**, viền vàng, có câu giải thích "Tiệm đã cân đồ và chờ bạn đồng ý giá trước khi giặt".
- 2 đơn kế tiếp hiện dạng dòng gọn, bấm được, thay cho dòng "+3 đơn khác" không bấm được.
- Bỏ nút "Đặt ngay →" trùng với nút chính.
- Chuông hiện **số** chưa đọc thay cho một chấm.

**Mobile, Thông báo** (`mobile-before/04-notifications.jpg` → `mobile-after/04-notifications.jpg`):
- Trước: header gradient lớn, dữ liệu chỉ lưu trên máy (rỗng khi đổi máy).
- Sau:
  - AppBar chuẩn, bộ lọc dạng segmented.
  - Nhóm theo Hôm nay / Hôm qua / Trước đó; biểu tượng theo mức ưu tiên.
  - Nhãn "Cần bạn xử lý", chấm chưa đọc.
  - "Xem thông báo cũ hơn" (phân trang); trạng thái lỗi có nút "Thử lại".

**Mobile, thanh điều hướng:** hiện nhãn cả 3 tab.

**Mobile, chi tiết đơn:** thêm "Đổi giờ lấy đồ" khi đơn đang chờ.

**Mobile, chưa thiết kế lại** (đánh giá thẳng):
- Màn đặt đơn: 909 dòng, 1 trang dài, chưa chia bước.
- Tài khoản: nhiều thẻ trang trí "WashCare Member".
- Chi tiết đơn: header tối và lớn, khối VietQR to cả khi khách chọn tiền mặt.
- Banner thông báo trong app có thể đè lên thanh điều hướng 4 giây.

**Web:**
- Dải "Cần xử lý" trên trang đơn (bấm để lọc).
- Phân công NV ngay trong chi tiết đơn.
- Trang Nhật ký thao tác; trung tâm thông báo có nhóm ngày; cấu hình giờ mở cửa.
- Cột phải chi tiết đơn ở 1.200 px đã đủ rộng (đã kiểm bằng ảnh trình duyệt).

## 6. Kết quả 30 kịch bản nghiệp vụ

Nguồn bằng chứng:
- **SM:** `tests/smoke.mjs`, chạy lại sau mọi thay đổi: "OK - tất cả kiểm tra đạt", kể cả khi DB có 10.000 đơn.
- **SC:** script kịch bản đợt 2.
- **EMU:** thao tác trên emulator.
- **CC:** script tải đồng thời.

| # | Kịch bản | Kết quả | Bằng chứng |
|---|---|---|---|
| 01 | Đặt trên Mobile, xử lý trên Web | PASS | Đợt 1 (GU00080) + EMU đợt 2 |
| 02 | Đặt trên Web, theo dõi trên Mobile | PASS | EMU: GU00145 cập nhật realtime trên Mobile |
| 03 | Hủy khi đang chờ | PASS | SM |
| 04 | Yêu cầu hủy sau khi đã lấy đồ | Không hỗ trợ (theo thiết kế) | Khách không hủy được. Muốn dừng thì từ chối báo giá → tiệm trả đồ, không thu tiền (SM). Đánh giá: đủ cho nghiệp vụ |
| 05 | Khối lượng thực tế lớn hơn | PASS | EMU: 3kg → 5kg, báo giá 90.000đ |
| 06 | Khối lượng thực tế nhỏ hơn | PASS | SC: đặt 5kg (75.000đ), cân 2kg → chờ khách duyệt 30.000đ. Hệ thống vẫn hỏi khách cả khi giá giảm |
| 07 | Khách đồng ý báo giá | PASS | EMU + SM |
| 08 | Khách từ chối báo giá | PASS | SM (trả đồ, không thu tiền) |
| 09 | Khách không phản hồi báo giá | PASS | [KT] nhắc "Đơn GU00146 vẫn chờ bạn xác nhận giá" sinh tự động (DB + banner) |
| 10 | Đơn nhiều dịch vụ | PASS | SM |
| 11 | Khuyến mãi (ưu đãi khách thân thiết) | PASS | Đợt 1 (B10) |
| 12 | Phí giao nhận / miễn phí ship | PASS | SM, đợt 1 |
| 13 | Đơn hỏa tốc | PASS | SC: dịch vụ 6 giờ giao cùng ngày; dịch vụ 24 giờ đòi giao sau 3 giờ thì báo lỗi rõ |
| 14 | Đặt sát giờ đóng cửa | PASS | SC: lấy 21:00 hợp lệ, 21:30 bị chặn "từ 7:00 đến 21:00" |
| 15 | Lấy đồ thất bại | PASS | SC: hẹn lại 15:00 ngày kia, khách nhận "Tiệm chưa lấy được đồ đơn GU10052" |
| 16 | Giao hàng thất bại | PASS | SM |
| 17 | Hẹn giao lại | PASS | SM |
| 18 | Đổi nhân viên phụ trách | PASS | SM + [KT] trình duyệt |
| 19 | Hai nhân viên cùng xử lý một đơn | PASS | CC: 4 người cùng xác nhận thì `409,409,200,409`, lịch sử chỉ 1 dòng |
| 20 | Bấm đặt đơn liên tục | PASS | CC: 8 request cùng key tạo ra đúng 1 đơn |
| 21 | Đóng ứng dụng trong lúc đặt | Một phần | Key giữ trong trang đặt đơn; đóng hẳn app rồi đặt lại sẽ sinh key mới. Máy chủ đã lưu thì đơn có trên tab Đơn hàng, nhưng khách có thể đặt trùng nếu không kiểm tra |
| 22 | Mất mạng khi gửi | PASS | EMU: lỗi rõ ràng, không loading vô hạn |
| 23 | Mất mạng sau khi máy chủ đã lưu | PASS ở mức API | CC: gửi lại cùng key trả về cùng đơn. Chưa giả lập được trên app |
| 24 | Kết nối lại rồi thao tác lại | PASS | EMU: "Thử lại" tải được; backend khởi động lại thì app tự lấy dữ liệu mới |
| 25 | Token hết hạn | Một phần | 401 thì app đăng xuất về màn đăng nhập ([Code]). Khóa tài khoản thì token cũ hết hiệu lực ngay (SM). Chưa chờ hết 12 giờ thật |
| 26 | Đổi giá khi đang có đơn | PASS | SC: giá 15.000 → 20.000, đơn đã đặt vẫn 15.000 |
| 27 | Ngừng dịch vụ đang dùng | PASS | SC: xóa thì chuyển thành ngừng; đơn cũ vẫn hiện tên; đặt mới bị chặn |
| 28 | Khóa NV còn đơn | PASS | SM: đơn trả về hàng chờ, admin được báo |
| 29 | Hoàn tiền và doanh thu | PASS | SC: thu 60.000 thì doanh thu +60.000; hoàn 20.000 thì −20.000; hoàn vượt bị chặn |
| 30 | Nhiều thiết bị cùng tài khoản | PASS (Web + Mobile) | Trạng thái đọc lưu ở DB, phát qua realtime. Chưa thử 2 điện thoại thật |
| + | Báo giá cũ sau khi đã duyệt ở nơi khác | PASS | EMU: duyệt từ client khác thì Mobile tự chuyển "Đang giặt" sau khoảng 3 giây, nút xác nhận biến mất; API từ chối số tiền cũ |
| + | Đồng ý và từ chối báo giá cùng lúc | PASS | CC: `409,200,409`, chỉ một quyết định được ghi |

## 7. Thông báo và realtime: kiểm thử luồng 18 bước

| Bước | Kết quả |
|---|---|
| 1–2 Khách đặt, admin thấy đơn mới không cần tải lại | PASS: chuông 72 → 73 trong khoảng 2 giây (trình duyệt) |
| 3–4 Admin phân công, NV nhận thông báo | PASS: DB có thông báo `order.Assigned` cho NV, có nhật ký |
| 5–6 NV lấy đồ, cân, báo giá | PASS (API) |
| 7–8 Khách ở ngoài app, điện thoại nhận push | **BLOCKED**: chưa có Firebase project. `PushState=Skipped` |
| 9–10 Nhấn thông báo mở đúng màn xác nhận | PASS với banner trong app (nút "Xem"). Với push hệ thống: [Code] (`getInitialMessage`, `onMessageOpenedApp`), chưa kiểm |
| 11–12 Khách đồng ý, NV thấy ngay | PASS: realtime tới nhóm nhân viên |
| 13–16 Xử lý, giao, khách nhận "hoàn thành" | PASS (API + banner Mobile) |
| 17 Doanh thu cập nhật | PASS (S29) |
| 18 Lịch sử và trạng thái đọc đồng bộ | PASS |

## 8. Hiệu suất (backend kiểm thử, mỗi API đo 15 lần tuần tự, p50 / p95 ms)

| API | ~130 đơn | 1.000 | 10.000 (trước index) | 10.000 (sau index) |
|---|---|---|---|---|
| Danh sách đơn trang 1 | 8 / 37 | 11 / 38 | **13.153 / 35.060** | **14 / 180** |
| Tìm theo mã | 7 / 104 | 14 / 33 | 94 / 110 | 131 / 197 |
| Lọc trạng thái | 6 / 78 | 8 / 31 | 10 / 25 | 12 / 67 |
| Bảng "Cần xử lý" | 7 / 50 | 9 / 62 | 22 / 93 | 24 / 90 |
| Thống kê 30 ngày | 14 / 177 | 58 / 73 | 108 / 192 | 278 / 544 |
| Thống kê 1 năm | 12 / 54 | 75 / 97 | 210 / 235 | 247 / 372 |
| Khách: đơn đang chạy | 5 / 36 | 4 / 31 | 13 / 33 | 16 / 58 |
| Chi tiết đơn | 5 / 19 | 3 / 24 | 3 / 18 | 3 / 118 |

- 60 request đồng thời (danh sách, bảng cần xử lý, chi tiết, thống kê) xong trong 676 ms, không có lỗi.
- Tìm theo SĐT/tên dùng `LIKE '%x%'` nên phải quét bảng (131 ms ở 10.000 đơn). Chấp nhận được.
- Thống kê nạp toàn bộ đơn trong kỳ vào bộ nhớ: khoảng 0,25 giây ở 10.000 đơn. Ở khoảng 100.000 đơn sẽ cần tổng hợp bằng SQL.
- Chưa đo bằng profiler việc cuộn danh sách dài trên Mobile (danh sách dùng `ListView.builder`, phân trang 20).

## 9. Mất mạng và phục hồi (emulator Pixel 4, Android)

| Tình huống | Kết quả |
|---|---|
| Tắt Wi-Fi + dữ liệu, mở tab Đơn hàng | PASS: "Chưa tải được đơn hàng" + nút Thử lại, không loading vô hạn (ảnh 21) |
| Bật lại mạng, bấm Thử lại | PASS (ảnh 22) |
| Tắt backend rồi bật lại | PASS: lỗi rõ ràng; khi backend chạy lại, app tự lấy dữ liệu mới không cần bấm (ảnh 23) |
| Mất mạng khi đặt đơn | PASS ở mức API (Idempotency-Key, mục 6/20). Trên app chưa thao tác hết form khi mất mạng |
| Lỗi nhỏ còn lại | Khi tải thất bại, tab Đơn hàng bỏ dữ liệu cũ, hiện "Tất cả (0)" thay vì giữ danh sách cũ (P3) |

## 10. Đồng bộ Web và Mobile (khách hàng)

| Chức năng | Web | Mobile | Đồng bộ |
|---|---|---|---|
| Đặt đơn, giá, phí ship, ưu đãi | Có | Có | Cùng API, máy chủ tính tiền |
| Theo dõi đơn, lịch sử | Có | Có | Realtime cả hai |
| Xác nhận / từ chối báo giá | Có | Có | API chặn báo giá cũ |
| Đổi giờ lấy (đơn chờ) / đổi giờ giao | Có / Có | Có / Có | Mới thêm cho Mobile |
| Sổ địa chỉ | Có | Có | **Mới**: cùng bảng `Addresses` |
| Thông báo + trạng thái đọc | Có | Có | **Mới**: cùng bảng `Notifications` |
| Push hệ điều hành | Thông báo trình duyệt (khi tab ẩn) | FCM | FCM chưa xác minh trên máy thật |
| Giờ mở cửa | Theo cấu hình | Theo cấu hình | **Mới** |
| Khiếu nại, đánh giá, chuyển khoản | Có | Có | Cùng API |
| Vai trò nhân viên / admin | Web | Không có (có chủ đích) | Mobile chỉ dành cho khách |

## 11. Còn thiếu, chưa kiểm thử, rủi ro

**Còn thiếu (B):**
- Ngày nghỉ lễ.
- Giới hạn công suất theo khung giờ.
- Đối soát tiền mặt theo nhân viên cuối ngày.
- Chọn khách khi trùng SĐT ở quầy (O09).
- Bồi hoàn khiếu nại chưa trừ doanh thu (O08, cần quyết định nghiệp vụ).

**Chưa kiểm thử:**
- Push FCM trên máy thật.
- iOS.
- HTTPS thật.
- SMTP thật.
- Danh mục 100% nút bấm.
- Cuộn danh sách dài trên Mobile.
- Token hết hạn tự nhiên sau 12 giờ.

**Rủi ro:**
- `OrdersController` lớn, không có unit test C# (chỉ có smoke test qua API).
- Mobile không có state management chung.
- `applicationId = com.example.washcare`.
- Tìm kiếm `LIKE` khi dữ liệu rất lớn.
- Thống kê tính trong bộ nhớ.

## 12. Commit đợt 2 (nhánh `audit/fixes`)

```
1568a06 feat(backend): outbox thông báo + FCM + SignalR, nhắc việc, sổ địa chỉ, đổi giờ lấy, phân công, nhật ký, OTP qua SMTP, giờ mở cửa
0883baf test: smoke cho thông báo, địa chỉ, đổi giờ, phân công, nhật ký, OTP qua SMTP cục bộ
9367fd8 feat(backend): đếm việc cần xử lý và bộ lọc nhanh
e7dfab4 feat(web): trung tâm thông báo realtime, sổ địa chỉ, đổi giờ lấy, phân công, dải cần xử lý, nhật ký, giờ mở cửa
d2a87ba feat(mobile): sổ địa chỉ theo tài khoản, thông báo, push FCM, realtime, đổi giờ lấy, UI trang chủ/thông báo
e82ad8c perf(backend): index danh sách đơn (13,2 s → 14 ms ở 10.000 đơn)
d62a7b3 fix(mobile): bản release từ chối máy chủ HTTP
+ commit tài liệu và chỉnh câu chữ Web (cuối đợt)
```

## 13. Đánh giá thẳng thắn

| Câu hỏi | Trả lời |
|---|---|
| Giao diện đủ chuyên nghiệp để bán cho tiệm thật? | **Web: gần đủ** cho tiệm nhỏ. **Mobile: chưa.** Trang chủ và Thông báo đã ổn, nhưng màn Đặt đơn dài một trang, Chi tiết đơn nặng nề và còn chi tiết trang trí thừa |
| Người mới dùng được không cần hướng dẫn? | **Khách: được** (đặt đơn, theo dõi, xác nhận giá rõ ràng, có nhắc). **Nhân viên: cần hướng dẫn khoảng 15 phút** cho quy trình cân, báo giá, gom tuyến |
| Nhân viên dùng hằng ngày được không? | **Được trên Web** (có dải việc cần làm, thông báo realtime, phân công). Chưa có app riêng cho nhân viên giao nhận; Web trên điện thoại dùng được nhưng chưa tối ưu |
| Chủ tiệm quản lý kinh doanh được không? | **Được ở mức cơ bản**: doanh thu, hoàn tiền, việc tồn, quá hạn, nhật ký. **Chưa có** đối soát tiền mặt theo NV và báo cáo theo ca |
| Lập trình viên khác tiếp quản dễ không? | **Trung bình khá.** Cấu trúc rõ, có README, DEPLOYMENT và smoke test. Điểm trừ: vài file rất lớn, thiếu unit test backend, Mobile không có state management |
| Web và Mobile là hai nền tảng của một sản phẩm? | **Có, sau đợt 2.** Cùng dữ liệu (địa chỉ, thông báo, trạng thái đọc), cùng màu trạng thái, cùng giờ mở cửa, cập nhật realtime hai chiều |

**Kết luận:**
- **Bảo vệ đồ án:** đủ.
- **Demo khách hàng:** đủ.
- **Vận hành thử tại 1 tiệm:** đủ, **sau khi** cấu hình HTTPS, SMTP, Firebase, đổi mật khẩu demo và đặt lịch sao lưu.
- **Dùng thực tế đại trà:** chưa. Cần xác minh push trên máy thật, hoàn thiện UI Mobile, bổ sung đối soát tiền và kiểm thử E2E trang quản trị.

### Điểm (thang 10)

Cột "Đợt 1" lấy đúng số trong FINAL_REPORT.md. Vài điểm đợt 1 **chấm quá cao**, vì đợt 2 phát hiện thêm:
- APK release vẫn gửi HTTP (bảo mật).
- Tab Đơn hàng không tự làm mới (độ ổn định).
- Danh sách đơn 13 giây ở 10.000 đơn.
- Màn đặt đơn Mobile còn nặng nề.

Cột "Đợt 2" là đánh giá lại sau khi sửa, không cộng dồn từ số cũ.

| Hạng mục | Đợt 1 | Đợt 2 | Căn cứ |
|---|---|---|---|
| Kiến trúc | 7 | 7,5 | Outbox/realtime/nhắc việc thêm vào gọn, không đổi công nghệ; `OrdersController` vẫn 1.016 dòng |
| Chất lượng code | 7,5 | 7 | Hạ: lỗi setState có từ trước, widget 1.500 dòng, 50 mã màu viết thẳng. Đã bỏ hardcode giờ mở cửa |
| Backend | 8,5 | 8,5 | Thêm phân công, nhật ký, OTP qua SMTP, nhắc việc, chống trùng. Chưa có unit test C# |
| Database | 7,5 | 8 | Index đo được hiệu quả, bảng mới có ràng buộc/unique index; migration giữ token cũ |
| API | 8 | 8 | Thêm API nhất quán, phân trang thông báo, kiểm quyền |
| Nghiệp vụ | 8 | 8,5 | Đơn không còn treo vô hình; đổi giờ lấy; NV nghỉ việc không kẹt đơn. Thiếu đối soát tiền, ngày nghỉ |
| Website UI | 8 | 8 | Trung tâm thông báo, dải cần xử lý; trang chi tiết đơn vẫn dày |
| Website UX | 8 | 8,5 | Không cần tải lại trang; lọc 1 chạm theo việc cần làm; nhắc việc |
| Mobile UI | 8 | 7 | Đánh giá lại khắt khe: Trang chủ/Thông báo đã tốt hơn, nhưng Đặt đơn và Chi tiết đơn chưa đạt mức thương mại |
| Mobile UX | 7,5 | 7,5 | Realtime, banner, đơn cần làm lên đầu, đổi giờ, địa chỉ theo tài khoản; mất dữ liệu cũ khi tải lỗi |
| Đồng bộ Web–Mobile | 8 | 9 | Địa chỉ, thông báo, trạng thái đọc, giờ mở cửa dùng chung; realtime hai chiều đã kiểm |
| Bảo mật | 8 | 7,5 | Hạ vì đợt 1 bỏ sót APK release gửi HTTP (nay đã chặn). Chưa có HTTPS thật |
| Hiệu suất | Chưa đánh giá | 7,5 | Đo 3 mức dữ liệu, sửa nút thắt 13 giây; thống kê tính trong bộ nhớ |
| Độ ổn định | 8 | 7,5 | Phục hồi sau mất mạng/backend đã kiểm; push lỗi không làm hỏng nghiệp vụ; còn kịch bản 21 |
| Bảo trì | 7,5 | 7,5 | Thêm tài liệu triển khai và ma trận thông báo; file lớn còn đó |
| Mở rộng | 6 | 7 | Thêm loại thông báo / nhắc việc chỉ cần 1 dòng ma trận; giờ mở cửa cấu hình được |
| Triển khai thực tế | 5,5 | 6,5 | Có hướng dẫn HTTPS/SMTP/Firebase/sao lưu; chưa có HTTPS, SMTP, Firebase thật |
