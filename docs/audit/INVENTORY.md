# Danh mục màn hình và thao tác (22/12/2026)

Nguồn: routing `frontend/src/App.jsx`, `mobile/lib/pages/`, controller backend. Trạng thái: **PASS** (đã thao tác thật, có bằng chứng), **PASS-API** (chỉ kiểm qua API/smoke, chưa qua giao diện), **FAIL**, **BLOCKED**, **NOT TESTED**.

Bằng chứng: `E2E` = `frontend/e2e/*.spec.js` (Playwright, Edge), `SMOKE` = `tests/smoke.mjs`, `SCN` = `tests/scenarios.mjs`, `EMU` = thao tác trên Android Emulator (ảnh trong `screenshots/`), `UNIT` = `backend.Tests` / `mobile/test`.

## Website (14 màn, 225 điểm gắn sự kiện trong mã)

| Mã | Màn | Vai trò | Nhóm thao tác | Trạng thái | Bằng chứng |
|---|---|---|---|---|---|
| W01 | Trang chủ `/` | Khách | Chọn/bỏ dịch vụ, tìm, lọc danh mục, gợi ý gói giặt | PASS (chọn dịch vụ) · NOT TESTED (gợi ý qua UI) | E2E CUS-ORDER; SMOKE gợi ý |
| W02 | Đăng nhập | Tất cả | Đăng nhập đúng/sai, hiện mật khẩu | PASS | E2E AUTH-BAD, mọi bài E2E |
| W03 | Quên mật khẩu | Tất cả | Gửi OTP, nhập mã đúng/sai/hết hạn, gửi lại | PASS-API | SMOKE (SMTP sink cục bộ) |
| W04 | Đăng ký | Khách | Tạo tài khoản, trùng email | PASS-API | SMOKE |
| W05 | Đặt đơn `/dat-don` | Khách | Số lượng, cỡ túi, sổ địa chỉ, giờ lấy/giao, thanh toán, xem lại, xác nhận | PASS | E2E CUS-ORDER, FLOW-01/02 |
| W06 | Danh sách đơn `/don-hang` | Tất cả | Tìm, lọc trạng thái, lọc "cần xử lý", phân trang | PASS (hiển thị) · PASS-API (lọc) | E2E CUS-ORDER; SMOKE bộ lọc |
| W07 | Chi tiết đơn | Khách / NV / Admin | Lấy đồ, cân & báo giá, đồng ý / từ chối, giặt, giao, thu tiền, trả đồ | PASS | E2E FLOW-01, FLOW-02 |
| W07b | Chi tiết đơn – ngoại lệ | NV / Admin | Giao thất bại, hẹn lại, hoàn tác, hoàn tiền, khiếu nại, đổi giờ, phân công | PASS-API | SMOKE, SCN, scenario-refund |
| W08 | Giao nhận `/giao-nhan` | NV / Admin | 5 tab, lọc khu vực/trễ/của tôi, gom chuyến, bàn giao ca | PASS (bàn giao ca) · PASS-API (gom chuyến) | E2E STF-SHIFT; SMOKE batch |
| W09 | Tài khoản `/tai-khoan` | Tất cả | Sửa hồ sơ, đổi mật khẩu, sổ địa chỉ | PASS (hiển thị) · PASS-API (lưu) | E2E RESP-customer; SMOKE |
| W10 | Thống kê | Admin | Khoảng ngày, xuất CSV, đối soát tiền | PASS (trừ tải file CSV) | E2E ADM-DASH, FLOW-01 |
| W11 | Dịch vụ & cấu hình | Admin | Thêm/sửa/xóa dịch vụ, ảnh, cấu hình, công suất, ngày nghỉ | PASS (trừ tải ảnh) | E2E ADM-SVC, ADM-SVC-INVALID, ADM-CFG |
| W12 | Tài khoản (quản trị) | Admin | Tạo, tìm, lọc vai trò, sửa, khóa, đặt lại mật khẩu | PASS (tạo/tìm/khóa) | E2E ADM-USR |
| W13 | Nhật ký thao tác | Admin | Tìm, phân trang | PASS (hiển thị đúng hành động vừa làm) | E2E ADM-SVC |
| W14 | Chuông thông báo | Tất cả | Mở, đọc, đọc tất cả, tải thêm, đi tới đơn | PASS-API · đợt 2 đã kiểm tay | SMOKE thông báo |
| — | Responsive | — | 10 trang × 360/390/768/1024/1366/1920px không tràn ngang | PASS | E2E RESP-admin, RESP-customer |
| — | Phân quyền | — | Khách vào trang quản trị bị chặn; API 401/403 | PASS | E2E AUTH-GUARD; SMOKE |

## Mobile – khách hàng (9 màn + 7 hộp thoại/bottom sheet, 102 điểm gắn sự kiện)

| Mã | Màn | Nhóm thao tác | Trạng thái | Bằng chứng |
|---|---|---|---|---|
| M01 | Đăng nhập / Đăng ký / Quên mật khẩu | Đăng nhập, "Xong" trên bàn phím để gửi, đăng ký, OTP | PASS (đăng nhập, Enter để gửi) · PASS-API (OTP) | EMU đợt 2–3 |
| M02 | Trang chủ | Đặt đơn ngay, đơn đang xử lý, tìm/lọc dịch vụ, thẻ bật thông báo | PASS | EMU `mobile-after/01,02,51` |
| M03 | Đặt đơn (3 bước) | Chọn dịch vụ, Tiếp tục, địa chỉ, giờ (khóa ngày nghỉ), xem lại, Back lùi bước, đặt | PASS (trừ bộ chọn ngày khi có ngày nghỉ) | EMU `40–43`; widget test thanh đặt đơn |
| M04 | Đơn hàng (tab) | Lọc, kéo làm mới, giữ dữ liệu khi lỗi | PASS | EMU đợt 2 (`21-offline-orders`) |
| M05 | Chi tiết đơn | Đồng ý/từ chối báo giá, đổi giờ lấy, hủy, gọi tiệm, QR, đánh giá, khiếu nại | PASS (đồng ý, gọi tiệm, gỡ thông báo) · PASS-API (hủy, khiếu nại) | EMU `push/p09`, `p21`, `30` |
| M06 | Thông báo | Đọc, đọc tất cả, mở đơn | PASS | EMU đợt 2 (`04-notifications`) |
| M07 | Tài khoản | Sửa hồ sơ, đổi mật khẩu, giao diện, hotline, đăng xuất | PASS (hiển thị, đăng xuất) · NOT TESTED (đổi mật khẩu qua app) | EMU `50-account-scrolled` |
| M08 | Sổ địa chỉ | Thêm, sửa, xóa, mặc định, đồng bộ với Web | PASS | EMU đợt 2 (`10-addresses-synced`) |
| M09 | Push FCM | Nhận khi mở/nền/đã đóng/màn khóa, nhấn mở đúng đơn, 1 thông báo/đơn | PASS trên emulator · BLOCKED trên máy thật (chưa có thiết bị) | EMU `push/` |

Mobile không có màn cho nhân viên/quản trị: họ dùng website (quyết định thiết kế đã có từ trước).

## Tổng hợp

| Chỉ số | Web | Mobile |
|---|---|---|
| Màn hình | 14 | 9 (+7 hộp thoại) |
| Nhóm thao tác trong bảng | 17 | 9 |
| PASS qua giao diện (toàn phần hoặc phần chính) | 13 | 8 |
| Chỉ PASS-API | 4 | 1 |
| FAIL đang mở | 0 | 0 |
| BLOCKED | 0 | 1 (push trên máy thật) |

Tỷ lệ bao phủ **theo từng nút** chưa tính: 327 điểm gắn sự kiện chưa được đánh mã riêng lẻ. Các con số trên tính theo **nhóm thao tác**, kèm tên bài test và ảnh để kiểm chứng.
