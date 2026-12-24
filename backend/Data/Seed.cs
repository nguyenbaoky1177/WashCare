using GiatUi.Api.Services;
using Microsoft.AspNetCore.Identity;

namespace GiatUi.Api.Data;

public static class Seed
{
    public static void Run(AppDbContext db, IPasswordHasher<User> hasher)
    {
        if (!db.Vouchers.Any())
        {
            db.Vouchers.AddRange(
            [
                new Voucher { Code = "WASHCARE20", Description = "Giảm 20.000đ cho đơn từ 100.000đ", DiscountType = VoucherType.Fixed, Value = 20000, MinOrderSubtotal = 100000, MaxUses = 200, AllowWalkIn = true, IsActive = true },
                new Voucher { Code = "FREESHIP", Description = "Miễn phí giao nhận cho đơn từ 60.000đ", DiscountType = VoucherType.FreeShip, Value = 0, MinOrderSubtotal = 60000, MaxUses = 200, AllowWalkIn = false, IsActive = true },
                new Voucher { Code = "GIAM10", Description = "Giảm 10% (tối đa 30.000đ) cho đơn từ 80.000đ", DiscountType = VoucherType.Percent, Value = 10, MinOrderSubtotal = 80000, MaxDiscount = 30000, MaxUses = 200, AllowWalkIn = false, IsActive = true },
            ]);
            db.SaveChanges();
        }
        if (db.Users.Any()) return;

        User NewUser(string name, string email, string phone, Role role, string password, string address = "")
        {
            var u = new User { FullName = name, Email = email, Phone = phone, Role = role, Address = address, CreatedAt = DateTime.Now.AddDays(-40) };
            u.PasswordHash = hasher.HashPassword(u, password);
            return u;
        }

        // Tài khoản DEMO - đổi mật khẩu trước khi dùng thật.
        var admin = NewUser("Quản trị viên", "admin@giatui.vn", "0900000001", Role.Admin, "Admin@123");
        var staff = NewUser("Nhân viên Lan", "nhanvien@giatui.vn", "0900000002", Role.Staff, "Staff@123");
        User[] customers =
        [
            NewUser("Khách hàng Minh", "khach@giatui.vn", "0900000003", Role.Customer, "Khach@123", "12 Nguyễn Trãi, Quận 1, TP.HCM"),
            NewUser("Trần Thu Hà", "ha@giatui.vn", "0900000004", Role.Customer, "Khach@123", "45 Lê Lợi, Quận 3, TP.HCM"),
        ];
        db.Users.AddRange([admin, staff, .. customers]);

        Service S(string icon, string image, string name, string category, string unit, decimal price, int hours, string tags, string desc) =>
            new() { Icon = icon, ImageUrl = $"/images/services/{image}.svg", Name = name, Category = category, Unit = unit, Price = price, EstimatedHours = hours, Tags = tags, Description = desc };

        Service[] services =
        [
            S("🧺", "wash", "Giặt sấy tiêu chuẩn", "Giặt sấy", "kg", 15000, 24, "quần áo,cotton,thun,jean,kaki,polyester,đồng phục,khăn", "Giặt, sấy khô và xếp gọn. Phù hợp quần áo hằng ngày."),
            S("⚡", "express", "Giặt sấy hỏa tốc", "Giặt sấy", "kg", 25000, 6, "quần áo,cotton,thun,jean,kaki,polyester,gấp", "Ưu tiên xử lý, trả đồ trong ngày."),
            S("🤵", "suit", "Giặt hấp vest / suit", "Giặt hấp", "bộ", 90000, 48, "vest,suit,len,dạ,công sở", "Giặt khô, hấp và ủi phẳng, giữ form áo."),
            S("👗", "dress", "Giặt hấp áo dài / đầm", "Giặt hấp", "cái", 60000, 48, "áo dài,đầm,váy,lụa,voan,ren,nhung", "Giặt nhẹ tay cho vải mỏng, dễ hư."),
            S("🧶", "knit", "Giặt đồ len / lụa", "Giặt hấp", "cái", 35000, 48, "len,lụa,cashmere,voan,áo khoác,dạ", "Nước giặt trung tính, phơi phẳng, không sấy nhiệt cao."),
            S("👟", "sneaker", "Giặt giày sneaker", "Giặt giày", "đôi", 50000, 48, "giày,sneaker,vải,canvas", "Vệ sinh đế, thân giày, dây giày và khử mùi."),
            S("👞", "leather", "Chăm sóc giày da", "Giặt giày", "đôi", 90000, 72, "giày,da,da lộn,boot", "Làm sạch, dưỡng và đánh bóng da."),
            S("🛏️", "blanket", "Giặt chăn mền", "Đồ gia dụng", "cái", 60000, 48, "chăn mền,chăn,mền,ga,rèm,drap,gối", "Giặt máy công suất lớn, sấy khô hoàn toàn."),
            S("🧸", "teddy", "Giặt gấu bông", "Đồ gia dụng", "cái", 40000, 48, "gấu bông,thú bông,bông", "Giặt, sấy và làm tơi bông, an toàn cho trẻ."),
            S("♨️", "iron", "Ủi đồ", "Ủi", "cái", 10000, 12, "ủi,sơ mi,quần tây,công sở", "Ủi phẳng bằng bàn ủi hơi nước."),
        ];
        db.Services.AddRange(services);

        // Số tài khoản 0000000000 là giả: Admin phải nhập tài khoản thật của tiệm trước khi nhận tiền.
        var settings = new ShopSettings
        {
            Id = 1, ShopName = "WashCare", ShopPhone = "0900000000", ShopAddress = "Thủ Đức",
            ShippingFee = 15000, FreeShipFrom = 150000,
            BankCode = "MB", BankAccountNo = "0000000000", BankAccountName = "TAI KHOAN DEMO",
        };
        db.Settings.Add(settings);
        db.SaveChanges();

        // Đơn mẫu: 39 đơn đã hoàn thành trong 30 ngày (để có thống kê) + mỗi trạng thái đang xử lý một đơn.
        var rnd = new Random(7);
        OrderStatus[] open = [OrderStatus.Pending, OrderStatus.Received, OrderStatus.Washing, OrderStatus.Done, OrderStatus.Delivering, OrderStatus.Pending];
        for (var i = 0; i < 39 + open.Length; i++)
        {
            var done = i < 39;
            var status = done ? OrderStatus.Completed : open[i - 39];
            var created = done ? DateTime.Today.AddDays(-rnd.Next(2, 30)).AddHours(rnd.Next(8, 20)) : DateTime.Now.AddHours(-(i - 38) * 3);
            var customer = customers[rnd.Next(customers.Length)];
            var pickup = created.Date.AddDays(1).AddHours(9);
            var order = new Order
            {
                CustomerId = customer.Id, ContactName = customer.FullName, Phone = customer.Phone, Address = customer.Address,
                CreatedAt = created, PickupAt = pickup, DeliveryAt = pickup.AddDays(3),
                Status = status, PaymentMethod = rnd.Next(2) == 0 ? PaymentMethod.Cash : PaymentMethod.Transfer,
            };
            foreach (var s in services.OrderBy(_ => rnd.Next()).Take(rnd.Next(1, 4)))
            {
                var qty = rnd.Next(1, s.Unit == "kg" ? 8 : 3);
                order.Items.Add(new OrderItem { ServiceId = s.Id, ServiceName = s.Name, Unit = s.Unit, UnitPrice = s.Price, Quantity = qty, EstimatedQuantity = qty });
            }
            if (status >= OrderStatus.Washing) order.WeighedAt = created.AddHours(1);
            Pricing.Apply(order, settings);
            if (done) { order.PaymentStatus = PaymentStatus.Paid; order.PaidAt = created.AddHours(20); }
            for (var n = 0; n <= (int)status; n++)
                order.History.Add(new OrderHistory { Status = (OrderStatus)n, ChangedBy = n == 0 ? customer.FullName : staff.FullName, At = created.AddMinutes(n * 30) });
            db.Orders.Add(order);
        }
        db.SaveChanges();
    }
}
