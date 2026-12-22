using GiatUi.Api.Data;
using GiatUi.Api.Services;

namespace GiatUi.Api.Tests;

// Unit test cho quy tắc nghiệp vụ thuần (không cần DB): giá, trạng thái, thanh toán, lịch hẹn, ưu đãi, push.
public class PricingTests
{
    private static Order OrderOf(params (decimal price, decimal qty)[] items)
    {
        var o = new Order();
        foreach (var (price, qty) in items) o.Items.Add(new OrderItem { UnitPrice = price, Quantity = qty, Unit = "kg" });
        return o;
    }

    [Fact]
    public void Apply_ChargesShippingBelowThreshold()
    {
        var o = OrderOf((15000, 3));
        Pricing.Apply(o, shippingFee: 15000, freeShipFrom: 150000);
        Assert.Equal(45000, o.Subtotal);
        Assert.Equal(15000, o.ShippingFee);
        Assert.Equal(60000, o.Total);
    }

    [Fact]
    public void Apply_FreeShippingAtThreshold()
    {
        var o = OrderOf((15000, 10));
        Pricing.Apply(o, 15000, 150000);
        Assert.Equal(0, o.ShippingFee);
        Assert.Equal(150000, o.Total);
    }

    [Fact]
    public void Apply_RoundsEachLineToWholeDong()
    {
        var o = OrderOf((15000, 2.5m), (333.33m, 1));
        Pricing.Apply(o, 0, 0);
        Assert.Equal(37500 + 333, o.Subtotal);
    }

    [Fact]
    public void Apply_DiscountNeverMakesTotalNegative()
    {
        var o = OrderOf((10000, 1));
        o.LoyaltyDiscount = 50000;
        Pricing.Apply(o, 5000, 0);
        Assert.Equal(0, o.Total);
    }

    [Theory]
    [InlineData("kg", 2.5, true)]
    [InlineData("kg", 2.55, false)]
    [InlineData("cái", 2, true)]
    [InlineData("cái", 1.5, false)]
    [InlineData("kg", 0, false)]
    [InlineData("kg", 101, false)]
    public void CheckQuantity(string unit, double qty, bool ok) =>
        Assert.Equal(ok, Pricing.CheckQuantity(unit, (decimal)qty) is null);
}

public class OrderFlowTests
{
    private static Order At(OrderStatus s, PaymentStatus p = PaymentStatus.Unpaid, bool weighed = true, string unit = "kg")
    {
        var o = new Order { Status = s, PaymentStatus = p, WeighedAt = weighed ? DateTime.Now : null };
        o.Items.Add(new OrderItem { Unit = unit, UnitPrice = 1000, Quantity = 1 });
        return o;
    }

    [Theory]
    [InlineData(OrderStatus.Pending, OrderStatus.Received)]
    [InlineData(OrderStatus.Received, OrderStatus.Quoted)]
    [InlineData(OrderStatus.Quoted, OrderStatus.Washing)]
    [InlineData(OrderStatus.Washing, OrderStatus.Done)]
    [InlineData(OrderStatus.Done, OrderStatus.Delivering)]
    [InlineData(OrderStatus.Pending, OrderStatus.Cancelled)]
    [InlineData(OrderStatus.Received, OrderStatus.Returning)]
    [InlineData(OrderStatus.Quoted, OrderStatus.Returning)]
    [InlineData(OrderStatus.Returning, OrderStatus.Returned)]
    [InlineData(OrderStatus.Delivering, OrderStatus.Done)] // giao không được, hẹn giao lại
    public void AllowedTransitions(OrderStatus from, OrderStatus to) => Assert.Null(OrderFlow.CheckTransition(At(from), to));

    [Theory]
    [InlineData(OrderStatus.Pending, OrderStatus.Washing)]     // chưa lấy đồ đã giặt
    [InlineData(OrderStatus.Received, OrderStatus.Cancelled)]  // đồ đã ở tiệm: phải trả đồ, không hủy thẳng
    [InlineData(OrderStatus.Washing, OrderStatus.Returning)]   // đã giặt thì không hủy
    [InlineData(OrderStatus.Cancelled, OrderStatus.Received)]  // đơn đã hủy không xử lý tiếp
    [InlineData(OrderStatus.Completed, OrderStatus.Delivering)]
    [InlineData(OrderStatus.Pending, OrderStatus.Returned)]
    [InlineData(OrderStatus.Done, OrderStatus.Completed)]      // chưa giao đã hoàn thành
    public void RejectedTransitions(OrderStatus from, OrderStatus to) => Assert.NotNull(OrderFlow.CheckTransition(At(from), to));

    [Fact]
    public void Washing_RequiresWeighingForKgServices()
    {
        Assert.NotNull(OrderFlow.CheckTransition(At(OrderStatus.Quoted, weighed: false), OrderStatus.Washing));
        Assert.Null(OrderFlow.CheckTransition(At(OrderStatus.Quoted, weighed: false, unit: "cái"), OrderStatus.Washing));
    }

    [Fact]
    public void Completed_RequiresPayment()
    {
        Assert.NotNull(OrderFlow.CheckTransition(At(OrderStatus.Delivering), OrderStatus.Completed));
        Assert.Null(OrderFlow.CheckTransition(At(OrderStatus.Delivering, PaymentStatus.Paid), OrderStatus.Completed));
    }

    [Fact]
    public void PaidOrder_CannotBeCancelledWithoutRefund()
    {
        Assert.NotNull(OrderFlow.CheckTransition(At(OrderStatus.Pending, PaymentStatus.Paid), OrderStatus.Cancelled));
        Assert.NotNull(OrderFlow.CheckTransition(At(OrderStatus.Quoted, PaymentStatus.PendingConfirm), OrderStatus.Returning));
    }

    [Fact]
    public void CanEditItems_OnlyBeforeWashAndUnpaid()
    {
        Assert.True(OrderFlow.CanEditItems(At(OrderStatus.Received)));
        Assert.False(OrderFlow.CanEditItems(At(OrderStatus.Washing)));
        Assert.False(OrderFlow.CanEditItems(At(OrderStatus.Quoted, PaymentStatus.PendingConfirm)));
    }

    [Theory]
    [InlineData(OrderStatus.Delivering, PaymentMethod.Cash, true)]
    [InlineData(OrderStatus.Done, PaymentMethod.Cash, false)]          // tiền mặt chỉ thu khi giao
    [InlineData(OrderStatus.Washing, PaymentMethod.Transfer, true)]
    [InlineData(OrderStatus.Quoted, PaymentMethod.Transfer, false)]    // chưa đồng ý báo giá thì chưa chốt tiền
    public void CheckPayment_MarkPaid(OrderStatus status, PaymentMethod method, bool ok) =>
        Assert.Equal(ok, OrderFlow.CheckPayment(At(status), PaymentStatus.Paid, method) is null);

    [Fact]
    public void CheckPayment_PaidOrderCannotBePaidAgain() =>
        Assert.NotNull(OrderFlow.CheckPayment(At(OrderStatus.Delivering, PaymentStatus.Paid), PaymentStatus.Paid, PaymentMethod.Cash));

    [Fact]
    public void IsOverdue_UsesDeadlineOfCurrentStep()
    {
        var now = new DateTime(2026, 12, 22, 12, 0, 0);
        var o = new Order { Status = OrderStatus.Pending, PickupAt = now.AddHours(-1), DeliveryAt = now.AddDays(1) };
        Assert.True(OrderFlow.IsOverdue(o, now));
        o.Status = OrderStatus.Washing;
        Assert.False(OrderFlow.IsOverdue(o, now));
        o.Status = OrderStatus.Returning;
        o.ReturnAt = now.AddMinutes(-5);
        Assert.True(OrderFlow.IsOverdue(o, now));
        o.Status = OrderStatus.Completed;
        o.DeliveryAt = now.AddDays(-3);
        Assert.False(OrderFlow.IsOverdue(o, now));
    }
}

public class ScheduleTests
{
    private static readonly DateTime Now = new(2026, 12, 22, 10, 0, 0);

    [Theory]
    [InlineData(7, 0, true)]
    [InlineData(6, 59, false)]
    [InlineData(20, 59, true)]
    [InlineData(21, 0, true)]   // đúng giờ đóng cửa vẫn nhận
    [InlineData(21, 30, false)]
    public void InHours(int h, int m, bool ok) => Assert.Equal(ok, Schedule.InHours(new DateTime(2026, 12, 23, h, m, 0), 7, 21));

    [Fact]
    public void CheckPickup_NeedsLeadTimeAndLimit()
    {
        Assert.NotNull(Schedule.CheckPickup(Now.AddMinutes(30), Now));
        Assert.Null(Schedule.CheckPickup(Now.AddHours(1), Now));
        Assert.NotNull(Schedule.CheckPickup(Now.AddDays(31), Now));
    }

    [Fact]
    public void CheckDelivery_NeedsProcessingTime()
    {
        var pickup = Now.AddHours(2);
        Assert.NotNull(Schedule.CheckDelivery(pickup, pickup.AddHours(3), processingHours: 24));
        Assert.Null(Schedule.CheckDelivery(pickup, pickup.AddHours(24), 24));
        Assert.Null(Schedule.CheckDelivery(pickup, pickup.AddHours(6), 6)); // hỏa tốc trong ngày
        Assert.NotNull(Schedule.CheckDelivery(pickup, pickup.AddDays(31), 24));
    }
}

public class LoyaltyAndPushTests
{
    [Theory]
    [InlineData(5, 0, 5, true)]
    [InlineData(4, 0, 5, false)]
    [InlineData(9, 1, 5, false)]  // đã dùng 1 lần ở mốc 5
    [InlineData(10, 1, 5, true)]
    [InlineData(10, 0, 0, false)] // tắt chương trình
    public void Loyalty_Eligible(int completed, int used, int every, bool ok) => Assert.Equal(ok, Loyalty.Eligible(completed, used, every));

    [Fact]
    public void Push_OnlyToRecipientDevicesRegisteredBeforeEvent()
    {
        var at = new DateTime(2026, 12, 22, 17, 0, 0);
        var n = new Notification { UserId = 1, CreatedAt = at };
        Assert.True(NotificationDispatcher.Targets(new DeviceToken { UserId = 1, UpdatedAt = at.AddMinutes(-5) }, n));
        Assert.False(NotificationDispatcher.Targets(new DeviceToken { UserId = 2, UpdatedAt = at.AddMinutes(-5) }, n)); // tài khoản khác
        Assert.False(NotificationDispatcher.Targets(new DeviceToken { UserId = 1, UpdatedAt = at.AddMinutes(5) }, n));  // máy đăng nhập sau sự kiện
    }
}

public class ClosedDatesTests
{
    [Fact]
    public void Parses_and_detects_closed_days()
    {
        Assert.Equal(2, Schedule.ParseClosedDates(" 2027-02-17, 2027-02-18 ,2027-02-17")!.Count);
        Assert.Empty(Schedule.ParseClosedDates("")!);
        Assert.Null(Schedule.ParseClosedDates("17/02/2027"));
        Assert.True(Schedule.IsClosed(new DateTime(2027, 2, 17, 9, 0, 0), "2027-02-17"));
        Assert.False(Schedule.IsClosed(new DateTime(2027, 2, 16, 9, 0, 0), "2027-02-17"));
    }
}

public class SlotTests
{
    [Fact]
    public void Slot_is_the_whole_hour() =>
        Assert.Equal(new DateTime(2027, 3, 1, 9, 0, 0), Schedule.SlotStart(new DateTime(2027, 3, 1, 9, 45, 30)));
}

public class ComplaintTests
{
    [Theory]
    [InlineData(OrderStatus.Completed, true)]
    [InlineData(OrderStatus.Returned, true)]
    [InlineData(OrderStatus.Cancelled, false)]
    [InlineData(OrderStatus.Delivering, false)]
    public void Only_after_items_came_back(OrderStatus status, bool allowed) =>
        Assert.Equal(allowed, OrderFlow.CanComplain(new Order { Status = status }));
}

public class SuggestRulesTests
{
    [Fact]
    public void ItemTypeOutranksMaterialAndUrgency()
    {
        var services = new[]
        {
            new Service { Id = 1, Name = "Giặt sấy hỏa tốc", Price = 25000, EstimatedHours = 6, Tags = "quần áo,cotton" },
            new Service { Id = 2, Name = "Giặt giày sneaker", Price = 50000, EstimatedHours = 48, Tags = "giày" },
        };
        var r = SuggestService.ByRules(services, "giày", "cotton", "", urgent: true);
        Assert.Equal(2, r.Suggestions[0].ServiceId);
    }
}
