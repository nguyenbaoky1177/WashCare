# WashCare Mobile (Flutter)

Ứng dụng cho **khách hàng**: đặt đơn, theo dõi, xác nhận báo giá, thanh toán, thông báo đẩy. Dùng chung REST API và database với website (xem `../README.md`). Nhân viên và quản trị làm việc trên website.

## Chạy

```powershell
flutter pub get
flutter run                                   # Android Emulator → http://10.0.2.2:5080/api
flutter run --dart-define=API_URL=http://<IP-máy-tính>:5080/api   # điện thoại thật cùng Wi-Fi (chỉ bản debug)
```

Bản release chỉ nhận `API_URL=https://...`. Thông báo đẩy cần thêm cấu hình Firebase:
`--dart-define-from-file=<thư mục bí mật>/firebase-defines.json` (cách tạo: `../docs/DEPLOYMENT.md` mục 4). Không có file này app vẫn chạy, chỉ không nhận push.

## Kiểm tra

```powershell
flutter analyze
flutter test
```

## Cấu trúc `lib/`

| Thư mục | Nội dung |
|---|---|
| `core/` | Gọi API (`api_client.dart`, `*_service.dart`), phiên đăng nhập, push FCM, realtime SignalR, điều hướng từ thông báo (`app_nav.dart`), màu và kích thước chuẩn (`app_colors.dart`, `design_tokens.dart`) |
| `models/` | Dữ liệu trả về từ API (`fromJson`) |
| `pages/` | Mỗi màn hình một file; `main_navigation_page.dart` là khung 3 tab |
| `widgets/` | Thành phần dùng chung: badge trạng thái, thanh đặt đơn, bộ chọn giờ theo giờ mở cửa, các khối UI WashCare |

Quy tắc giá, trạng thái và lịch hẹn do backend quyết định; app chỉ kiểm tra sớm để báo lỗi nhanh hơn.
