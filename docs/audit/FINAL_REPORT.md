# Báo cáo đánh giá cuối – WashCare

> Ngày 22/12/2026. Chi tiết: [ARCHITECTURE_AND_FLOWS.md](ARCHITECTURE_AND_FLOWS.md), [BUG_REPORT.md](BUG_REPORT.md), [TEST_CASES.md](TEST_CASES.md), [PROGRESS.md](PROGRESS.md).

## 1. Đánh giá ban đầu

Dự án **tốt hơn mức thường gặp ở đồ án**: backend là nơi kiểm soát quy tắc (giá tính ở server, không nhảy trạng thái, chặn hai người sửa cùng đơn bằng RowVersion, snapshot giá khi đổi bảng giá, xóa dịch vụ đã dùng thì chỉ ngừng cung cấp), có state machine riêng cho báo giá/trả đồ/giao thất bại, có smoke test API khá đầy đủ. Không phát hiện mock data trong luồng thật.

Các lỗi thật nằm ở **biên và đồng bộ**: request đồng thời gây lỗi 500, Mobile tự đặt quy tắc giờ giao khác Web, cơ chế chống tạo trùng đơn trên Mobile vô hiệu, múi giờ, và vài lỗi hiển thị làm tổng tiền trên màn hình khác nhau.

## 2. Vấn đề theo mức độ

- **P0**: không phát hiện (không mất dữ liệu, không sai tiền ở server, không vượt quyền trong phạm vi đã thử).
- **P1**: 4 lỗi đã sửa (B01–B04) · 2 rủi ro vận hành chưa xử lý được trong phạm vi an toàn (O01 OTP không có kênh gửi, O02 APK release chặn HTTP).
- **P2**: 7 lỗi đã sửa (B05–B11) · 7 điểm còn mở (O03–O09).
- **P3**: 3 đã sửa (B12–B14) · 5 còn mở (O10–O14).

## 3. Thay đổi đã thực hiện

**Nghiệp vụ / backend**: chống tạo trùng đơn khi gửi đồng thời; đổi giờ có múi giờ về giờ tiệm; chặn gom tuyến bỏ qua bước giao thất bại; khóa mã OTP sau 5 lần sai; làm tròn tiền hoàn trước khi kiểm tra.
**Mobile**: Idempotency-Key cố định cho mỗi lần đặt; giờ giao tính giống Web và cho khách chọn; không tự đổi giờ lấy đồ; hiện phí ship + ưu đãi trong chi tiết đơn; màu trạng thái chung với Web; xóa code chết.
**Website**: modal qua portal (hết bị đè); bảng xem lại đơn trừ ưu đãi; màu "Đã giặt xong" tách khỏi "Chờ xác nhận giá"; cổng backend dev cấu hình được.
**Kiến trúc**: không thay đổi lớn — kiến trúc hiện tại phù hợp quy mô, không cần thêm tầng Repository hay viết lại.
**Kiểm thử**: thêm 4 nhóm regression vào `tests/smoke.mjs`; cập nhật test màu Flutter.

## 4. Chấm điểm (thang 10)

| Hạng mục | Trước | Sau | Căn cứ |
|---|---|---|---|
| Kiến trúc phần mềm | 7 | 7 | Tách rõ Controllers/Services/Data; một controller lớn; không đổi cấu trúc |
| Chất lượng code | 7 | 7.5 | Code ngắn gọn, có chú thích nghiệp vụ; Mobile còn trường di sản trong model; đã xóa code chết |
| Backend | 7.5 | 8.5 | Quy tắc ở server; đã sửa lỗi 500 khi đồng thời, múi giờ, batch |
| Database | 7.5 | 7.5 | Khóa ngoại Restrict, unique index, index trạng thái, decimal(18,2), RowVersion; không thay schema |
| API | 7 | 8 | REST nhất quán, thông báo lỗi tiếng Việt; đã sửa idempotency đồng thời |
| Nghiệp vụ | 7.5 | 8 | State machine hợp lý với báo giá/trả đồ/giao lại; còn thiếu đổi giờ lấy, OTP thật |
| Website UI | 8 | 8 | Nhận diện tốt, nhất quán; còn cột phải hẹp ở laptop |
| Website UX | 7.5 | 8 | Đã sửa modal bị đè và tổng tiền lệch |
| Mobile UI | 7.5 | 8 | Đẹp, rõ ràng; đã thống nhất màu trạng thái |
| Mobile UX | 6.5 | 7.5 | Đã cho chọn giờ giao, bỏ đổi giờ âm thầm, hiện chi tiết tiền |
| Đồng bộ Web–Mobile | 6 | 8 | Đã kiểm chứng chéo một đơn end-to-end; còn sổ địa chỉ cục bộ, không realtime |
| Bảo mật | 7.5 | 8 | PBKDF2, JWT kiểm lại DB, ảnh riêng tư, kiểm nội dung file; đã chặn dò OTP. Chưa có HTTPS cấu hình sẵn |
| Hiệu suất | — | — | **Chưa đủ bằng chứng** (chưa đo với dữ liệu lớn). Danh sách có phân trang, query không N+1 rõ rệt |
| Độ ổn định | 6.5 | 8 | Lỗi 500 đồng thời đã hết; toàn bộ test PASS |
| Khả năng bảo trì | 7 | 7.5 | README tốt, smoke test chạy được; đã thêm tài liệu audit |
| Khả năng mở rộng | 6 | 6 | Một tiệm, một cấu hình; không đa chi nhánh — đúng phạm vi đồ án |
| Khả năng triển khai thực tế | 5 | 5.5 | Chạy tốt trên máy dev; thiếu HTTPS, SMTP, backup, APK release kết nối HTTP |

## 5. Rủi ro còn tồn tại khi vận hành

1. Không có HTTPS sẵn → JWT và mật khẩu đi trên HTTP nếu đưa lên mạng nguyên trạng; APK release không kết nối HTTP.
2. Quên mật khẩu không dùng được ở production (O01).
3. Đối soát chuyển khoản hoàn toàn thủ công.
4. Không có backup tự động DB; ảnh lưu trên đĩa máy chủ.
5. Không có nhật ký thao tác admin ngoài lịch sử đơn (O05).
6. Không có thông báo đẩy, khách phải mở app.

## 6. Việc cần làm trước khi triển khai thật

1. Đặt backend sau HTTPS (domain + IIS/Nginx/Caddy), `ASPNETCORE_ENVIRONMENT=Production`, `Jwt:Key` qua biến môi trường.
2. Đổi toàn bộ mật khẩu demo, nhập tài khoản ngân hàng thật trong Admin → Bảng giá.
3. Tích hợp SMTP cho OTP (O01).
4. Build APK release với `API_URL=https://...`, đổi `applicationId` (O07), ký bằng keystore riêng.
5. Lên lịch backup SQL Server + thư mục `uploads/`, `private_uploads/`.
6. Cân nhắc O03 (đổi giờ lấy đồ) và O05 (nhật ký admin).

## 7. Kết luận

- **Bảo vệ đồ án: ĐỦ.** Luồng nghiệp vụ hoàn chỉnh, có state machine thực tế, đồng bộ Web–Mobile đã kiểm chứng end-to-end, có kiểm thử tự động.
- **Demo cho khách hàng: ĐỦ**, chạy trên máy dev/LAN với bản debug, dùng kịch bản trong README.
- **Vận hành thử nghiệm (pilot nội bộ một tiệm): ĐỦ CÓ ĐIỀU KIỆN** — sau khi làm mục 6.1, 6.2, 6.5 và chấp nhận quên mật khẩu do tiệm đặt lại thủ công (Admin → Tài khoản).
- **Sử dụng thực tế với khách hàng đại trà: CHƯA.** Cần HTTPS, OTP qua email, APK release đúng chuẩn, backup và nhật ký admin. Chưa kiểm thử iOS và tải lớn.
