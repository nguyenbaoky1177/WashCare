# Test case và kết quả

> Môi trường: Windows 11, SQL Server Express, **DB kiểm thử riêng `GiatUiDb_Audit`** (không đụng `GiatUiDb`), backend Development cổng 5090, Web `vite dev` trỏ tới 5090, Android Emulator Pixel_4 (API 36) chạy APK debug trỏ `http://10.0.2.2:5090/api`. Ngày 22/12/2026.
> Tài khoản: dữ liệu mẫu trong `backend/Data/Seed.cs`.

## A. Kiểm thử tự động

| Mã | Nội dung | Lệnh | Kết quả |
|---|---|---|---|
| AT-01 | Build backend | `dotnet build` | PASS, 0 cảnh báo |
| AT-02 | Smoke test API toàn luồng + phân quyền (khoảng 125 lệnh gọi API có kiểm tra kết quả) | `BASE=http://localhost:5090 node tests/smoke.mjs` | PASS (trước và sau sửa) |
| AT-03 | Regression mới: đặt trùng đồng thời, giờ UTC, batch giao thất bại, khóa OTP | nằm trong `tests/smoke.mjs` | PASS |
| AT-04 | Lint Web | `npm run lint` | PASS (chỉ cảnh báo react-purity vô hại) |
| AT-05 | Build Web production | `npm run build` | PASS, JS 416 KB (119 KB gzip) |
| AT-06 | Phân tích tĩnh Mobile | `flutter analyze` | PASS, 0 issue |
| AT-07 | Unit/widget test Mobile | `flutter test` | PASS 25/25 |
| AT-08 | Build APK debug | `flutter build apk --debug` | PASS |

## B. Kiểm thử đồng thời / biên (script thăm dò, API thật)

| Mã | Tình huống | Mong đợi | Thực tế trước sửa | Sau sửa |
|---|---|---|---|---|
| CC-01 | 3 request đặt đơn đồng thời, cùng Idempotency-Key | 1 đơn, cả 3 nhận 200 | **FAIL**: 500, 200, 500 | PASS |
| CC-02 | 2 request đặt đơn không có key | Tạo 2 đơn (không chặn được) | 2 đơn | Không đổi — Web/Mobile luôn gửi key |
| CC-03 | Nhân viên và admin cùng bấm "Đã lấy đồ" | 1 thành công, 1 nhận 409, lịch sử 1 dòng | PASS | PASS |
| CC-04 | Hai nhân viên cùng nhận một chuyến | 1 thành công, 1 nhận 409 | PASS | PASS |
| CC-05 | Khách hủy đúng lúc NV bấm "Đã lấy đồ" | 1 thao tác thắng, không lệch dữ liệu | PASS (NV thắng, khách 409) | PASS |
| CC-06 | Gom tuyến đưa đơn Đang giao → Đã giặt xong | Bị chặn | **FAIL**: 200 | PASS (400) |
| CC-07 | Gửi giờ dạng `2026-12-23T02:00:00Z` (= 9:00 VN) | Lưu 09:00 | **FAIL**: 400 "ngoài giờ" | PASS |
| CC-08 | Khách khác xem/hủy/hẹn trả đơn không phải của mình | 404 | PASS | PASS |
| CC-09 | Nhân viên gọi API hoàn tác của admin | 403 | PASS | PASS |
| CC-10 | Nhập sai OTP liên tục | Khóa mã sau 5 lần | **FAIL**: không khóa | PASS |
| CC-11 | Thu tiền mặt + hoàn thành bấm 2 lần | Lần 2 bị chặn | PASS | PASS |

## C. Kiểm thử chéo Web ↔ Mobile (thao tác giao diện thật)

| Mã | Bước | Nền tảng | Kết quả | Bằng chứng |
|---|---|---|---|---|
| X-01 | Khách đăng nhập `khach@giatui.vn`, chọn "Giặt sấy tiêu chuẩn" ~3kg, xem lại, đặt đơn | Web | PASS — GU00080, tạm tính 45.000đ (45.000 + ship 15.000 − ưu đãi 15.000) | Ảnh chụp, trang chi tiết đơn |
| X-02 | Cùng tài khoản đăng nhập Mobile | Mobile | PASS — trang chủ hiện GU00080 "Chờ lấy đồ" 45.000đ | Ảnh emulator |
| X-03 | Nhân viên mở GU00080 → "Đã lấy đồ" → nhập cân 5kg → gửi báo giá | Web | PASS — 75.000đ, trạng thái "Chờ xác nhận giá", lịch sử ghi "3 → 5 kg" | Ảnh chụp |
| X-04 | Khách kéo làm mới, mở đơn, thấy báo giá 75.000đ, bấm "Đồng ý giặt" | Mobile | PASS — chuyển "Đang giặt" | Ảnh emulator |
| X-05 | NV: Đã giặt xong → Đang giao → Giao & thu tiền mặt | API (vai trò NV) | PASS — Completed/Paid; doanh thu Admin tăng đúng 75.000đ | Output script |
| X-06 | Tắt hẳn app rồi mở lại | Mobile | PASS — vẫn đăng nhập, GU00080 rời danh sách đang xử lý | Ảnh emulator |
| X-07 | Đặt đơn sneaker trên Mobile (bản đã sửa), giờ giao tự đề xuất +48h | Mobile | PASS — GU00081, server lưu lấy 09:00 23/12, giao 09:00 25/12, 50.000đ | Truy vấn API |
| X-08 | NV mở GU00081 trên Web, mở hộp thoại "Đã lấy đồ" | Web | PASS — sau sửa B09 hộp thoại nằm trên cùng | Ảnh chụp trước/sau |
| X-09 | Danh sách đơn nhân viên ở 375×812 | Web | PASS — bảng chuyển thành thẻ, không tràn | Ảnh chụp |
| X-10 | Trang Thống kê, Giao nhận, Tài khoản (admin) | Web | PASS — tải dữ liệu, không lỗi console mới | Văn bản trang |

## D. Chưa kiểm thử được / bị chặn

| Mã | Nội dung | Lý do |
|---|---|---|
| BL-01 | Ứng dụng iOS | Không có máy Mac |
| BL-02 | APK release trên điện thoại thật | Không có thiết bị; xem O02 (HTTP bị chặn ở release) |
| BL-03 | Gửi OTP qua email/SMS | Chưa có tích hợp (O01) |
| BL-04 | Ảnh QR VietQR hiển thị | Phụ thuộc Internet tới img.vietqr.io; trong emulator khung QR trống lúc chụp |
| BL-05 | Gợi ý bằng AI (Anthropic) | Không cấu hình API key; đã kiểm nhánh dự phòng theo luật (`source: rules`) |
| BL-06 | Mất mạng giữa chừng trên Mobile (thực tế) | Chưa giả lập ngắt mạng emulator; logic đã kiểm bằng CC-01 + đọc code B02 |
| BL-07 | Hiệu suất với dữ liệu lớn (hàng chục nghìn đơn) | Chưa tạo bộ dữ liệu lớn; danh sách đã phân trang 15/trang, thống kê nạp đơn của khoảng thời gian vào bộ nhớ |
| BL-08 | Từng nút còn lại của các trang admin (sửa dịch vụ, tạo NV, hoàn tiền trên giao diện) | Đã kiểm qua API trong smoke test, chưa bấm từng nút trên giao diện |
