# Báo cáo nghiệm thu WashCare (22/12/2026)

Báo cáo này tổng hợp cả 3 đợt rà soát. Chi tiết từng đợt nằm trong `FINAL_REPORT.md` (đợt 1), `ROUND2_REPORT.md`, `ROUND3_REPORT.md`. Danh mục màn hình và trạng thái kiểm thử nằm trong `INVENTORY.md`. Danh sách lỗi nằm trong `BUG_REPORT.md`.

Mọi kiểm thử chạy trên DB riêng `GiatUiDb_Audit` (backend cổng 5090). DB thật `GiatUiDb` không bị đụng tới. Chưa push, chưa merge.

## A. Giao diện

| | Web | Mobile |
|---|---|---|
| Số màn | 14 (+ chuông thông báo, 6 hộp thoại) | 9 (+ 7 hộp thoại / bottom sheet) |
| Đã mở và xem ảnh thật | 14 | 9 |
| Đã sửa giao diện qua 3 đợt | Chi tiết đơn, Giao nhận, Thống kê (đối soát), Dịch vụ (cấu hình), Đặt đơn, chuông | Trang chủ, Đặt đơn (3 bước), Chi tiết đơn, Đơn hàng, Thông báo, thanh điều hướng, thanh trạng thái khi cuộn |
| Giữ nguyên | Đăng nhập/Đăng ký, Tài khoản, Nhật ký, Tài khoản quản trị: dùng được, gọn, không thấy lỗi bố cục ở 360–1920px | Tài khoản, Sổ địa chỉ, Đăng nhập: bố cục ổn; chỉ sửa lỗi chữ đè thanh trạng thái |

Ảnh trước và sau: `screenshots/mobile-before`, `mobile-after`, `push`, `web`.

**Còn tồn tại**
- Trang chủ Mobile vẫn dày: 1.636 dòng, thẻ dịch vụ dùng gradient và icon to.
- Thẻ thành viên dùng nền tối gradient. Đây là chủ ý làm điểm nhấn, nhưng hơi "template".
- Splash của bản debug vẫn là logo Flutter.
- Bộ chọn ngày khi có ngày nghỉ chưa được bấm thử trên emulator.

## B. Chức năng

- Số nhóm thao tác: 26 (17 Web, 9 Mobile).
- Kết quả: 21 PASS qua giao diện, 5 chỉ PASS qua API, 0 FAIL, 1 BLOCKED (push trên máy thật).
- Tỷ lệ bao phủ **theo từng nút** chưa tính, vì 327 điểm gắn sự kiện chưa được đánh mã riêng lẻ.

**Bộ kiểm thử tự động chạy lại được**

| Bộ | Kết quả cuối (22/12) |
|---|---|
| `dotnet test backend.Tests` | 52/52 |
| `tests/smoke.mjs` (API + phân quyền + OTP qua SMTP cục bộ) | Đạt |
| `tests/scenarios.mjs` (kịch bản vận hành) | Đạt |
| `tests/scenario-refund.mjs` | Doanh thu +60.000, sau hoàn −20.000, khớp |
| `npm run test:e2e` (Playwright, Edge) | 13/13, gồm 2 luồng xuyên vai trò và responsive 10 trang × 6 chiều rộng |
| `flutter analyze` / `flutter test` | Sạch / 31/31 |
| `npm run lint` / `npm run build` | 0 lỗi (4 cảnh báo `Date.now` trong render, có sẵn từ trước) / đạt |
| APK debug | Build và cài lên emulator đạt |

**Chưa kiểm qua giao diện**
- Tải ảnh dịch vụ và ảnh mặt cân.
- Xuất CSV.
- Gom chuyến.
- Hoàn tiền và hoàn tác.
- Đổi mật khẩu trong app.
- Đăng xuất gỡ thông báo.

Các mục này đã kiểm qua API, trừ mục Mobile cuối. Enter để đăng nhập đã kiểm trên emulator (`mobile-after/52`).

## C. Code

**Trước khi rà soát**
- `OrdersController` 1.016 dòng, chứa luôn DTO và quy tắc nghiệp vụ.
- Không có unit test C#.
- Mobile có file chết, thư mục desktop/web không dùng, và README mô tả sai công nghệ (Supabase/React Native).

**Sau khi rà soát**
- `OrdersController` 860 dòng. DTO nằm ở `OrderRequests.cs` / `OrderViews.cs`. Quy tắc thuần nằm ở `Services/OrderRules.cs`, có test. Thông báo nằm ở `Notifier`.
- Thêm `ShiftController` riêng cho bàn giao ca.
- Đã xóa:
  - 3 file Dart chết.
  - 66 file nền tảng Flutter không dùng.
  - Widget test giả (kiểm một widget không còn dùng).
- Câu báo lỗi mạng và 5xx giống nhau giữa Web và Mobile.
- Thêm `StatusBarScrim` dùng chung.
- Thêm `.editorconfig`; định dạng Dart thống nhất bằng `dart format`.

**Còn tồn tại (người tiếp quản cần biết)**
- `OrdersController` vẫn là file lớn nhất (860 dòng, khoảng 30 endpoint). Chưa tách thêm vì mỗi endpoint đã ngắn; tách thêm lúc này chủ yếu là dời code đi chỗ khác.
- Web: `OrderDetail.jsx` 841 dòng. Mobile: `home_page.dart` 1.636 dòng, `customer_order_detail_page.dart` 1.185 dòng. Đây là ứng viên tách widget tiếp theo.
- Mobile dùng `setState` + service tĩnh, không có state management chung. Đủ dùng ở quy mô hiện tại.
- Có 2 bộ quy tắc hiển thị trạng thái (Web `format.js`, Mobile `order_model.dart`) phải sửa song song.

## D. Nghiệp vụ

**Luồng đã kiểm**
- Qua giao diện:
  - E2E FLOW-01: đặt → lấy → cân → báo giá → đồng ý → giặt → giao → thu tiền → đối soát.
  - E2E FLOW-02: từ chối báo giá → trả đồ, không thu tiền.
  - Đơn GU00080 Web ↔ Mobile (đợt 1).
  - Push GU10146 trên emulator (đợt 3).
- Qua API: 30 kịch bản đợt 2 cùng các kịch bản mới (ngày nghỉ, công suất, bàn giao ca, đối soát).

**Thêm trong đợt này**
- Giới hạn số đơn lấy mỗi giờ, có gợi ý khung trống gần nhất.
- Bàn giao ca: trả chuyến về hàng chờ, báo admin, ghi nhật ký.
- Mỗi đơn chỉ còn 1 thông báo trên máy, gỡ khi khách mở đơn.
- Enter ở ô mật khẩu để đăng nhập.

**Đánh giá lại trường hợp "khách không tự hủy sau khi tiệm đã lấy đồ"**
- Giữ như vậy là đúng nghiệp vụ, vì đồ đã nằm ở tiệm.
- Lối thoát hiện có:
  - Ở bước báo giá: khách bấm "Không đồng ý, trả lại đồ".
  - Ở các bước khác: nút "Gọi tiệm" luôn có trên Mobile, rồi nhân viên hoặc admin xử lý.
  - Sau khi nhận lại đồ: khách gửi khiếu nại.
- Không có nút "yêu cầu hủy" ở giữa quy trình. Đây là mức B, chưa làm, để tránh thêm trạng thái mới.

**Đồng bộ Web ↔ Mobile**
- Cùng API, cùng trạng thái và màu, cùng sổ địa chỉ (lưu trên server).
- Thông báo đồng bộ cả trạng thái đã đọc; realtime qua SignalR.
- Nhân viên và admin chỉ dùng Web. Đây là quyết định phạm vi, không phải thiếu sót.

**Còn thiếu**
- Ca làm việc có giờ vào/ra.
- Phân tuyến theo khu vực.
- Đối soát tự động VietQR.
- Nhiều chi nhánh.

## E. Chất lượng

- Build, lint và test: xem bảng ở mục B.
- Hiệu suất (đợt 2, 10.000 đơn): danh sách đơn và thống kê có index, thời gian phản hồi ghi trong `ROUND2_REPORT.md` mục 11. Đợt này không đo lại.
- Bàn giao: README gốc đã cập nhật cấu trúc, quy trình đơn, cách chạy và bảng lệnh test. `mobile/README.md` viết lại. Cấu hình HTTPS, SMTP và Firebase nằm trong `docs/DEPLOYMENT.md`.
- Thư mục `mobile/backend`, `mobile/clients`, `mobile/docs`, `mobile/supabase`, `mobile/tools`, `mobile/output` là dự án cũ còn sót trên máy. Các thư mục này đã nằm trong `.gitignore` và không có trong Git. Tôi không xóa vì là file của bạn.

## F. Git

- Nhánh `audit/fixes`, 34 commit trên nền 2 commit gốc. Thay đổi: 199 file, +11.691 / −6.160 dòng, không tính ảnh.
- Mỗi commit là một nhóm logic (fix / feat / refactor / test / docs), nên có thể `git revert <commit>` từng phần.
- Bỏ toàn bộ: `git checkout main` (nhánh chính không bị đổi).
- Đã quét secret: file khóa Firebase và `google-services.json` nằm ngoài repo (`D:\DoAnGiatUi\secrets`) và được chặn trong `.gitignore`.

Đợt nghiệm thu này có 6 commit:

| Commit | Nội dung |
|---|---|
| `2416121` | Push mỗi đơn chỉ 1 thông báo, gỡ khi mở đơn hoặc đăng xuất; Enter để đăng nhập |
| `c1b22c2` | Giới hạn số đơn lấy mỗi giờ, bàn giao ca |
| `a63dbdc` | Dọn code chết Mobile, test đúng thanh đặt đơn, thống nhất câu báo lỗi |
| `9e1c2b6`, `d52f118` | E2E Playwright |
| `cad95b3` | Thanh trạng thái Mobile, định dạng Dart |
| `96a0b69` | `.editorconfig` |

## Tự đánh giá

1. **Là khách hàng, có dùng hằng ngày không?** Có, với luồng đặt, theo dõi và xác nhận giá. Trang chủ Mobile vẫn hơi nhiều khối, chưa tinh như app thương mại lớn.
2. **Là nhân viên, xử lý có nhanh không?** Nhanh với luồng chuẩn: mỗi bước một nút chính cộng một hộp xác nhận, đo được 14 giây cho cả luồng trong E2E. Chỉ dùng được trên web, nên ngoài đường phải mở trình duyệt điện thoại.
3. **Là chủ tiệm, quản lý được không?** Được ở quy mô 1 tiệm: bảng cần xử lý, quá hạn, đối soát tiền, nhật ký, bàn giao ca. Chưa có quản lý ca hay lương.
4. **Là Senior Dev review code, có chấp nhận không?** Chấp nhận có điều kiện: backend rõ và có test. Ba màn lớn ở Web và Mobile cần tách trước khi thêm tính năng.
5. **Lập trình viên mới tiếp quản có dễ không?** Khá dễ: README đúng với code, có lệnh test cho từng phần, mỗi quy tắc nghiệp vụ nằm một chỗ ở backend.
6. **Giao diện có chuyên nghiệp không?** Web gọn và nhất quán. Mobile tốt hơn nhiều so với ban đầu nhưng chưa đạt mức "bán được ngay" ở Trang chủ.
7. **Còn dấu hiệu sơ sài nào?** Splash Flutter mặc định, applicationId `com.example.washcare`, mật khẩu demo trong seed, hotline `0900000000`.
8. **Điều gì còn chặn triển khai thật?**
   - Chưa có HTTPS và tên miền.
   - Chưa có tài khoản SMTP.
   - Chưa thử push trên điện thoại thật.
   - Cần đổi `applicationId` trước khi phát hành. Đổi thì phải đăng ký lại app trên Firebase.
   - Chưa có backup DB định kỳ.
9. **Mức sẵn sàng:**
   - Bảo vệ đồ án: **đủ**.
   - Demo cho khách hàng: **đủ**.
   - Vận hành thử ở 1 tiệm: **được, sau khi xử lý mục 8**.
   - Dùng thực tế đại trà: **chưa**.
