# Báo cáo đợt 3 – Firebase Push và hoàn thiện tồn đọng (22/12/2026)

Nhánh `audit/fixes`, chưa push, chưa merge. Mọi kiểm thử chạy trên DB `GiatUiDb_Audit` (backend kiểm thử cổng 5090), không đụng `GiatUiDb`.

## 1. Firebase Cloud Messaging

| Hạng mục | Kết quả |
|---|---|
| Project | `washcare-ca1f0`, gói Spark (miễn phí), tắt Analytics và Gemini, không gắn thẻ. Project có sẵn "baoky" không bị đụng tới. |
| App Android | `com.example.washcare` (đọc từ `mobile/android/app/build.gradle.kts`). |
| File cấu hình | `D:\DoAnGiatUi\secrets\` (ngoài repo): `google-services.json`, `firebase-admin.json` (ACL chỉ tài khoản Windows của chủ máy), `firebase-defines.json`. `.gitignore` chặn các tên này. |
| Build | `flutter build apk --dart-define-from-file=D:/DoAnGiatUi/secrets/firebase-defines.json --dart-define=API_URL=...` |
| Backend | `Firebase__CredentialsPath=<đường dẫn file admin>` qua biến môi trường. |

**Đã kiểm thử bằng thông báo thật từ FCM** (emulator Pixel 4, ảnh Google Play, API 37; ảnh ở `screenshots/push/`):

| Trạng thái app | Kết quả | Ảnh |
|---|---|---|
| Đang mở | Banner trong app, không tạo thông báo hệ điều hành trùng | p16 |
| Chạy nền | Nhận thông báo | p03, p04 |
| Đã đóng (process bị kill) | Nhận thông báo | p06 |
| Nhấn khi app chưa chạy | Mở đúng đơn, đúng thẻ báo giá; đã chống mở 2 lần | p07, p08 |
| Đồng ý báo giá từ đó | Đơn chuyển Đang giặt; admin và nhân viên nhận `QuoteApproved` | p09 |
| Màn hình khóa | Mặc định Android: hiện mã đơn, trạng thái, số tiền (không có địa chỉ/SĐT). Khi tắt "nội dung nhạy cảm": chỉ "WashCare" | p10–p12 |
| Từ chối quyền | App hiện thẻ "Bật thông báo"; bấm mở đúng màn cài đặt; bật xong thẻ tự ẩn | p13–p15 |
| Đăng xuất / đổi tài khoản | Token bị xóa khỏi DB khi đăng xuất; tài khoản mới chỉ nhận thông báo của mình; thông báo của tài khoản cũ bị đánh dấu Skipped | (DB) |

**Chưa kiểm thử:** điện thoại thật; 2 thiết bị cùng tài khoản; FCM lỗi rồi thử lại (mới đọc code); token tự làm mới (mới đọc code); Force Stop (Android không giao thông báo cho app bị Force Stop, đây là giới hạn của hệ điều hành).

**Lỗi tìm ra khi chạy thật và đã sửa:**
- Dispatcher chỉ gửi 100 thông báo mỗi 30 giây; hàng đợi dồn ~13.000 bản ghi thì thông báo mới chờ hàng giờ. Nay gửi liên tục đến hết hàng đợi, thông báo quá 1 giờ thì bỏ (Skipped).
- Thiết bị vừa đăng ký nhận 48 thông báo cũ. Nay chỉ gửi thông báo tạo sau thời điểm đăng ký token.
- Thẻ "quyền bị từ chối" không bao giờ hiện vì plugin trả `notDetermined` khi người dùng từ chối vĩnh viễn.
- Icon thông báo và icon app là logo Flutter. Nay dùng icon giọt nước WashCare.

**Còn tồn tại:** sau khi khách đồng ý báo giá, các thông báo "chờ xác nhận" cũ vẫn nằm trên thanh thông báo (nhấn vào thì app tải trạng thái mới nhất, không cho đồng ý lại).

## 2. Lỗi tồn đọng đợt 2

| Mã | Đã làm | Bằng chứng |
|---|---|---|
| R2-11 | Khóa chống trùng của lần đặt đơn chưa rõ kết quả được lưu theo tài khoản. Mở lại app và gửi lại cùng nội dung trong 24 giờ thì dùng lại khóa cũ, backend trả về đơn đã tạo thay vì tạo đơn mới. Khóa bị xóa khi đặt thành công hoặc khi máy chủ từ chối rõ ràng (4xx). | `test/order_key_test.dart`; idempotency API đã có smoke test. **Chưa** tái hiện tắt app đúng lúc gửi trên emulator. |
| R2-10 | Tab Đơn hàng giữ danh sách lần trước khi tải lại lỗi, kèm dải cam "Chưa cập nhật được" và nút Thử lại. | Đọc code + analyze; đã kiểm mất mạng ở đợt 2. |

## 3. Giao diện Mobile

| Màn | Trước | Sau | Ảnh |
|---|---|---|---|
| Đặt đơn | Một trang dài: 9 dịch vụ, rồi form địa chỉ, rồi thanh toán. Phải cuộn rất xa mới thấy giờ lấy đồ; nút "Đặt đơn ngay" bấm được khi chưa điền gì | 3 bước có thanh tiến trình: Dịch vụ → Lấy & giao → Xác nhận. Kiểm tra từng bước trước khi qua bước sau. Bước 3 có phần xem lại (dịch vụ × số lượng, người nhận, địa chỉ, giờ), bấm vào để quay lại sửa. Nút Back hệ thống lùi về bước trước, không mất dữ liệu | before/10–12 → after/40–43 |
| Chi tiết đơn | Header tối kiểu website, bong bóng trang trí; nút gọi tiệm chỉ có khi hủy được hoặc đã hoàn thành; mã QR 220 px hiện cả cho đơn tiền mặt | Header sáng: trạng thái, số tiền (ghi "Tạm tính" khi chưa cân), câu "việc sắp diễn ra" theo trạng thái. "Gọi tiệm" luôn có. Đơn tiền mặt thì QR thu gọn | before/05–06 → after/30 |
| Toàn app | Thông báo đẩy dùng icon Flutter | Icon WashCare cho app và thông báo; thẻ bật lại quyền thông báo trên Trang chủ và Tài khoản | push/ |

Đã đi trọn luồng đặt đơn 3 bước trên emulator: bỏ trống địa chỉ bị chặn ở bước 2, Back về bước 2, đặt thành công đơn GU10105 (55.000đ, DB ghi đúng địa chỉ và khóa chống trùng).

## 4. Backend: kiến trúc và test

- `OrdersController` 1.016 → 840 dòng. DTO chuyển sang `OrderRequests.cs`, dữ liệu trả về sang `OrderViews.cs`. Quy tắc lịch lấy/giao, ưu đãi, quá hạn, ngày nghỉ và đích gửi push thành hàm thuần trong `Services/OrderRules.cs` và `Push.cs`, dùng chung cho đặt đơn, đổi giờ, thống kê, nhắc việc.
- Thêm dự án `backend.Tests` (xUnit): **51 test** cho giá, số lượng, chuyển trạng thái, cân, thanh toán, quá hạn, lịch hẹn, ưu đãi, đích push, ngày nghỉ. Tất cả đạt.
- Chưa có integration test C# với DB; luồng API vẫn do `tests/smoke.mjs` và `tests/scenarios.mjs` kiểm.

## 5. Nghiệp vụ vận hành mới

| Nghiệp vụ | Nhóm | Đã làm | Kiểm thử |
|---|---|---|---|
| Đối soát tiền cuối ngày | A | Ghi người thu tiền ở cả 3 đường thu (xác nhận thanh toán, giao & thu tiền mặt, nhận tại quầy). Thẻ "Đối soát tiền trong ngày" trên trang Thống kê: tiền mặt từng nhân viên cần nộp, chuyển khoản, hoàn tiền, chi tiết từng khoản. Chỉ Admin xem | API + smoke (nhân viên bị 403); giao đơn GU10069 thu 60.000đ → hiện dưới "Nhân viên Lan" trên Web (`screenshots/web/cashbook.jpg`). Đơn thu trước khi có tính năng hiện "Chưa rõ" |
| Ngày nghỉ (lễ, Tết) | A | Admin nhập ngày nghỉ. Backend chặn lịch lấy/giao, đổi giờ, hẹn lại vào ngày nghỉ; không nhắc việc ngày nghỉ. Mobile khóa ngày nghỉ trong bộ chọn ngày; Web hiện ngày nghỉ ở trang đặt đơn | API: sai định dạng bị từ chối, đặt vào ngày nghỉ → 400 "Tiệm nghỉ ngày 24/12/2026". Unit test C# + Flutter. **Chưa** mở bộ chọn ngày trên emulator khi có ngày nghỉ |
| Giới hạn công suất theo khung giờ | B | **Chưa làm** | — |
| Bàn giao ca | B | **Chưa làm**; bảng "Cần xử lý" + phân công hiện có thay thế một phần | — |

## 6. Kết quả kiểm thử cuối đợt

- `dotnet test`: 51/51 đạt.
- `flutter analyze`: sạch; `flutter test`: 31/31.
- `tests/smoke.mjs`: đạt (thêm kiểm tra sổ quỹ). `tests/scenarios.mjs`: đạt.
- Web: `npm run lint` không lỗi (4 cảnh báo purity có sẵn); `npm run build` đạt.

**Chưa làm trong đợt này:** danh mục 100% nút bấm và E2E Playwright cho Admin (nên không đưa ra tỷ lệ bao phủ); kiểm lại realtime màn nhân viên Web sau khi khách đồng ý trên Mobile (đã kiểm ở đợt 2, chưa kiểm lại sau thay đổi đợt này).

## 7. Đánh giá thẳng

- **Push:** chạy thật trên emulator có Google Play, đủ các trạng thái chính. Chưa thể nói "chạy trên điện thoại thật" cho đến khi cài APK lên một máy thật.
- **Mobile UI:** Đặt đơn và Chi tiết đơn giờ ở mức dùng được cho khách mới không cần hướng dẫn. Các màn phụ (Tài khoản, Sổ địa chỉ) chưa được thiết kế lại; splash debug vẫn là icon Flutter.
- **Vận hành:** chủ tiệm giờ đối soát được tiền mặt từng nhân viên và khóa được ngày nghỉ. Vẫn thiếu giới hạn công suất: ngày đông khách tiệm phải tự gọi khách dời lịch.
- **Bàn giao code:** có unit test và quy tắc gom một chỗ nên dễ tiếp quản hơn. `OrdersController` 840 dòng vẫn lớn nhưng mỗi action giờ ngắn và đọc được.
- **Kết luận giữ nguyên:** đủ bảo vệ đồ án và demo; vận hành thử 1 tiệm sau khi có HTTPS, SMTP và thử push trên máy thật; chưa đủ dùng đại trà.
