# Thông báo, realtime, nhắc việc và rà soát vận hành (đợt 2)

## 1. Kiến trúc

```
Nghiệp vụ (OrdersController…) ──thêm dòng Notification── SaveChanges (cùng transaction với thay đổi đơn)
                                                              │
                     RealtimeInterceptor (sau khi lưu) ───────┼──► SignalR /hubs/notify: "order", "notification"
                                                              │        (Web + Mobile đang mở: cập nhật ngay)
                     NotificationDispatcher (nền) ◄── đánh thức ┘
                        └─ đọc Notification PushState=Pending → FCM HTTP v1 → Sent / Failed (thử lại) / Skipped
ReminderService (nền, mỗi ScanMinutes, chỉ trong giờ mở cửa) ── thêm Notification có DedupKey (không nhắc trùng)
```

- **Bảng `Notifications` vừa là lịch sử, vừa là outbox.** Thông báo được ghi trong cùng lần lưu với thay đổi đơn. Nếu lưu đơn thất bại thì không có thông báo. Nếu FCM lỗi thì đơn vẫn lưu, thông báo vẫn nằm trong app và được gửi lại.
- **Gửi lại:** tối đa 5 lần, chờ 30 s × 2ⁿ giữa các lần. Token hỏng (`UNREGISTERED`) bị xóa khỏi `DeviceTokens`. Backend khởi động lại sẽ gửi tiếp các dòng `Pending` còn lại.
- **Chống trùng:**
  - Mỗi thông báo có `tag = n{id}` trên Android, nên một lần gửi lại chỉ thay thế bản cũ, không hiện thêm.
  - Nhắc việc có `DedupKey` riêng cho từng mốc, kèm unique index `(UserId, DedupKey)`.
  - Sự kiện realtime chỉ là tín hiệu "có thay đổi". Client tải lại từ API, nên sự kiện đến trùng hoặc sai thứ tự không làm sai dữ liệu.
- **Màn hình khóa:** kênh Android `orders` đặt `VISIBILITY_PRIVATE`. Nội dung thông báo chỉ gồm mã đơn và số tiền, không có địa chỉ hay số điện thoại.
- **Đăng xuất / đổi tài khoản trên cùng máy:** app gọi `POST /api/devices/remove` rồi hủy token FCM. Khi đăng nhập tài khoản mới, `POST /api/devices` gán token cho tài khoản mới (một token chỉ thuộc một người). Máy cũ vì vậy không nhận thông báo của tài khoản cũ nữa.
- **Nhiều thiết bị:** mỗi thiết bị một token. Trạng thái đã đọc lưu trong DB và được phát qua sự kiện `notifications-read`, nên đọc trên máy này thì máy kia và Web cũng cập nhật.

## 2. Ma trận sự kiện

Ưu tiên:
- **Action:** người nhận cần làm gì đó. Hiện nhãn "Cần bạn xử lý".
- **Important:** quan trọng.
- **Info:** thông tin.

Kênh: thông báo luôn có trong app (chuông Web, trung tâm thông báo Mobile) và qua realtime. Push FCM gửi cho mọi thông báo của người có thiết bị đã đăng ký. Không gửi cho chính người thực hiện thao tác.

Nhấn vào thông báo luôn mở chi tiết đơn và tải lại trạng thái mới nhất từ máy chủ.

| Sự kiện | Người làm | Người nhận | Ưu tiên |
|---|---|---|---|
| Đơn mới | Khách | Nhân viên phụ trách, nếu chưa có thì toàn bộ nhân viên + admin | Action |
| Phân công | Admin | Nhân viên được giao | Action |
| Đã lấy đồ | NV | Khách | Info |
| Lấy đồ thất bại (kèm giờ hẹn lại) | NV | Khách | Action |
| Báo giá / sửa báo giá | NV | Khách | Action |
| Khách đồng ý giá | Khách | NV | Important |
| Khách từ chối giá | Khách | NV | Action |
| Đang giặt / giặt xong | NV | Khách | Info |
| Đang giao | NV | Khách | Important |
| Giao thất bại | NV | Khách | Action |
| Hoàn thành | NV | Khách | Info |
| Khách hủy | Khách | NV | Important |
| Tiệm hủy / trả lại đồ | NV | Khách | Important |
| Khách báo đã chuyển khoản | Khách | NV | Action |
| Xác nhận / từ chối chuyển khoản | NV | Khách | Info / Action |
| Hoàn tiền | Admin | Khách | Important |
| Khiếu nại mới | Khách | Admin | Action |
| Xử lý khiếu nại | NV/Admin | Khách | Important |
| Khách đổi giờ lấy / giao | Khách | NV | Important |
| Tiệm đổi lịch | NV | Khách | Important |
| Khóa NV còn đơn (đơn trả về hàng chờ) | Admin | Admin | Action |

**Nhắc việc tự động** (`ReminderService`). Các nhắc này chỉ báo, **không tự hủy đơn, không tự đồng ý giá, không tự ghi nhận thanh toán**. Tất cả dừng ngay khi đơn rời trạng thái liên quan.

| Nhắc | Khi nào | Người nhận | Dừng khi |
|---|---|---|---|
| Khách chưa xác nhận giá | Sau `QuoteRemindMinutes` (120 phút), mỗi lần báo giá nhắc 1 lần | Khách | Khách trả lời / tiệm sửa giá (lần sửa giá sau tạo mốc mới) |
| Báo giá bị treo | Sau `QuoteStalledMinutes` (1 ngày) | NV phụ trách / admin (gọi điện cho khách) | Như trên |
| Đơn chưa có người nhận | Trước giờ lấy `UnassignedBeforePickupMinutes` (60 phút) | Toàn bộ NV + admin | Có người được phân công |
| Sắp đến giờ lấy / giao | Trước `PickupSoonMinutes` (30 phút) / `DeliverySoonMinutes` (60 phút) | NV phụ trách | Đơn đã qua bước đó |
| Đơn quá hạn | Quá giờ lấy / giao / trả | Admin + NV phụ trách | Đơn qua bước đó |
| Khiếu nại chưa xử lý | Sau `ComplaintStalledMinutes` (1 ngày) | Admin | Đã xử lý |

Ngoài giờ mở cửa, hệ thống không chạy nhắc. Các nhắc đã quá mốc sẽ được tạo ở lần quét đầu tiên trong giờ mở cửa.

## 3. Giới hạn của hệ điều hành (không cam kết giao 100%)

- **App đang mở:** realtime hiện banner, nhấn "Xem" để mở đơn. Nếu realtime đang rớt, thông báo FCM ở tiền cảnh sẽ hiện banner thay.
- **App chạy nền / đã đóng bình thường / màn hình khóa:** Android hiện thông báo hệ thống từ FCM. Nhấn vào sẽ mở app và vào đúng đơn. Nếu phiên đã hết, app ghi nhớ đơn và mở ngay sau khi đăng nhập.
- **Force Stop, chế độ tiết kiệm pin mạnh của một số hãng (Xiaomi, Oppo…), hoặc người dùng tắt quyền thông báo:** Android **không** giao thông báo. Khách vẫn thấy toàn bộ thông báo trong app lần mở sau, vì lịch sử nằm trong DB.
- **Mất mạng:** FCM tự giữ và giao khi có mạng (trong thời hạn lưu của Google). Khi quay lại app, ứng dụng kết nối realtime lại và tải lại dữ liệu bị lỡ.

**Trạng thái kiểm thử:**
- Đã kiểm thử thật trên emulator: banner realtime, nhấn "Xem" mở đúng đơn, trạng thái đọc đồng bộ, tự cập nhật khi khách đồng ý giá ở nơi khác, nút xác nhận giá cũ biến mất.
- **Chưa kiểm thử được push FCM thật**: cần Firebase project của tiệm (xem `docs/DEPLOYMENT.md` mục 4). **Không coi push là đã hoạt động** cho tới khi điện thoại thật nhận được thông báo.

## 4. Mô phỏng một ngày vận hành: các thiếu sót và cách xử lý

A = bắt buộc để vận hành, B = cần để vận hành thuận tiện, C = mở rộng sau.

| # | Tình huống trong ngày | Trước đợt 2 | Sau đợt 2 | Loại |
|---|---|---|---|---|
| 1 | Khách đặt đơn lúc 7h. Ai biết? | Nhân viên phải tự mở trang và tải lại | Nhân viên/admin nhận thông báo realtime và push. Đơn chưa có người nhận được nhắc trước giờ lấy | A ✔ |
| 2 | Ai đi lấy đơn này? | NV tự "nhận chuyến", admin không giao việc được | Admin phân công NV, NV được báo, có nhật ký. Bảng "Cần xử lý" đếm đơn chưa phân công | A ✔ |
| 3 | NV cân xong, khách không mở app | Đơn treo, không ai biết | Push + nhắc sau 2 giờ. Sau 1 ngày nhắc NV gọi điện. Có thao tác "Khách đồng ý (qua điện thoại)" | A ✔ (push cần Firebase) |
| 4 | Khách bận, muốn đổi giờ lấy | Phải hủy rồi đặt lại | Đổi giờ khi đơn còn chờ (Web + Mobile). Kiểm tra giờ mở cửa và đủ thời gian xử lý, giờ giao dời theo. NV được báo | A ✔ |
| 5 | NV nghỉ việc còn đơn | Đơn mắc kẹt với người đã bị khóa | Khóa tài khoản thì đơn trả về hàng chờ, admin được báo | A ✔ |
| 6 | Chủ tiệm muốn biết việc tồn | Chỉ có số liệu thống kê | Dải "Cần xử lý": chưa phân công, quá hạn, chờ cân, chờ khách duyệt, chờ xác nhận chuyển khoản, khiếu nại. Bấm vào để lọc | A ✔ |
| 7 | Ai đã đổi giá dịch vụ / khóa tài khoản / hoàn tiền? | Không truy vết được | Trang Nhật ký: người làm, thời gian, hành động, đối tượng, nội dung (không ghi mật khẩu/OTP/token) | B ✔ |
| 8 | Tiệm đổi giờ mở cửa | Cố định 7–21h trong code (Web + Mobile + backend) | Admin cấu hình. Cả 3 nơi dùng chung | B ✔ |
| 9 | Khách quên mật khẩu (bản thật) | Không có kênh gửi mã | Gửi qua SMTP. Có hướng dẫn cấu hình, kiểm thử bằng SMTP cục bộ | A ✔ (cần SMTP của tiệm) |
| 10 | Khách đổi điện thoại | Mất sổ địa chỉ | Sổ địa chỉ theo tài khoản, tự chuyển dữ liệu cũ lên | B ✔ |
| 11 | Ngày nghỉ lễ / tiệm đóng cửa đột xuất | Chưa có | Chưa có. Admin hiện phải đổi giờ hoặc gọi khách | B ✘ |
| 12 | Công suất tối đa mỗi khung giờ (quá tải) | Chưa có | Chưa có. Khách vẫn đặt được vào giờ cao điểm | B ✘ |
| 13 | Đối soát tiền cuối ngày theo NV (tiền mặt NV đang giữ) | Thống kê doanh thu tổng | Chưa có báo cáo theo NV / theo ngày giao. Trường `PaidByName` đã có nhưng chưa dùng | B ✘ |
| 14 | Bàn giao ca | Chưa có | Một phần: dải "Cần xử lý" + "Việc của tôi". Chưa có ghi chú bàn giao | C |
| 15 | Khách muốn nhắn tin với tiệm | Chỉ gọi hotline | Giữ nguyên (gọi điện) | C |
| 16 | Hệ thống lỗi / mất điện | Không có hướng dẫn sao lưu | Hướng dẫn sao lưu DB + thư mục ảnh (DEPLOYMENT.md). Chưa tự động | B (một phần) |
