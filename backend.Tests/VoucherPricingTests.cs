using GiatUi.Api.Data;
using GiatUi.Api.Services;
using Xunit;

namespace GiatUi.Api.Tests;

public class VoucherPricingTests
{
    private static readonly DateTime Now = new(2026, 12, 24, 12, 0, 0);

    [Fact]
    public void FixedVoucher_AppliesExactAmountWhenEligible()
    {
        var v = new Voucher { Code = "WASH20", DiscountType = VoucherType.Fixed, Value = 20000, MinOrderSubtotal = 100000, IsActive = true };
        var (discount, err) = Pricing.CalculateVoucher(v, 120000, 15000, Now);
        Assert.Null(err);
        Assert.Equal(20000, discount);
    }

    [Fact]
    public void PercentVoucher_RespectsMaxDiscountCap()
    {
        var v = new Voucher { Code = "GIAM10", DiscountType = VoucherType.Percent, Value = 10, MinOrderSubtotal = 50000, MaxDiscount = 30000, IsActive = true };
        var (discount, err) = Pricing.CalculateVoucher(v, 500000, 0, Now);
        Assert.Null(err);
        Assert.Equal(30000, discount);
    }

    [Fact]
    public void FreeShipVoucher_DiscountsShippingAndRejectsAlreadyFree()
    {
        var v = new Voucher { Code = "FREESHIP", DiscountType = VoucherType.FreeShip, MinOrderSubtotal = 60000, IsActive = true };
        var (discount, err) = Pricing.CalculateVoucher(v, 80000, 15000, Now);
        Assert.Null(err);
        Assert.Equal(15000, discount);

        var (d2, err2) = Pricing.CalculateVoucher(v, 200000, 0, Now);
        Assert.Equal(0, d2);
        Assert.NotNull(err2);
    }

    [Fact]
    public void VoucherAmount_FollowsActualWeight()
    {
        var fixedV = new Voucher { DiscountType = VoucherType.Fixed, Value = 50000, MinOrderSubtotal = 100000 };
        Assert.Equal(50000, Pricing.VoucherAmount(fixedV, 150000, 0));
        Assert.Equal(0, Pricing.VoucherAmount(fixedV, 30000, 15000));
        var percent = new Voucher { DiscountType = VoucherType.Percent, Value = 50, MaxDiscount = 60000 };
        Assert.Equal(37500, Pricing.VoucherAmount(percent, 75000, 15000));
        Assert.Equal(60000, Pricing.VoucherAmount(percent, 200000, 0));
        var ship = new Voucher { DiscountType = VoucherType.FreeShip };
        Assert.Equal(0, Pricing.VoucherAmount(ship, 300000, 0));
        // Mã hết hạn hoặc hết lượt sau khi khách đặt vẫn giữ cho đơn đó.
        var used = new Voucher { DiscountType = VoucherType.Fixed, Value = 10000, MaxUses = 1, UsedCount = 1, ExpiresAt = Now.AddDays(-1) };
        Assert.Equal(10000, Pricing.VoucherAmount(used, 50000, 15000));
    }

    [Fact]
    public void Voucher_RejectsExpiredExhaustedInactiveOrBelowMin()
    {
        var expired = new Voucher { Code = "EXP", DiscountType = VoucherType.Fixed, Value = 10000, ExpiresAt = Now.AddMinutes(-1), IsActive = true };
        Assert.NotNull(Pricing.CalculateVoucher(expired, 100000, 15000, Now).Error);

        var exhausted = new Voucher { Code = "MAX", DiscountType = VoucherType.Fixed, Value = 10000, MaxUses = 5, UsedCount = 5, IsActive = true };
        Assert.NotNull(Pricing.CalculateVoucher(exhausted, 100000, 15000, Now).Error);

        var inactive = new Voucher { Code = "OFF", DiscountType = VoucherType.Fixed, Value = 10000, IsActive = false };
        Assert.NotNull(Pricing.CalculateVoucher(inactive, 100000, 15000, Now).Error);

        var low = new Voucher { Code = "MIN", DiscountType = VoucherType.Fixed, Value = 10000, MinOrderSubtotal = 100000, IsActive = true };
        Assert.NotNull(Pricing.CalculateVoucher(low, 50000, 15000, Now).Error);
    }

    [Fact]
    public void PricingApply_CombinesLoyaltyAndVoucherAndClampsAtZero()
    {
        var order = new Order
        {
            Items = [new OrderItem { UnitPrice = 50000, Quantity = 1 }],
            LoyaltyDiscount = 30000,
            VoucherDiscount = 40000,
        };
        Pricing.Apply(order, shippingFee: 15000, freeShipFrom: 150000);
        Assert.Equal(50000, order.Subtotal);
        Assert.Equal(15000, order.ShippingFee);
        Assert.Equal(0, order.Total);
    }

    [Fact]
    public void WalkIn_OnlyAllowsVouchersMarkedAllowWalkInAndNeverFreeShip()
    {
        var allowed = new Voucher { Code = "WASHCARE20", DiscountType = VoucherType.Fixed, Value = 20000, MinOrderSubtotal = 100000, AllowWalkIn = true, IsActive = true };
        var (d1, e1) = Pricing.CalculateVoucher(allowed, 120000, 0, Now, isWalkIn: true);
        Assert.Null(e1);
        Assert.Equal(20000, d1);

        var onlineOnly = new Voucher { Code = "GIAM10", DiscountType = VoucherType.Percent, Value = 10, MinOrderSubtotal = 50000, AllowWalkIn = false, IsActive = true };
        Assert.NotNull(Pricing.CalculateVoucher(onlineOnly, 120000, 0, Now, isWalkIn: true).Error);

        var freeShip = new Voucher { Code = "FREESHIP", DiscountType = VoucherType.FreeShip, AllowWalkIn = true, IsActive = true };
        Assert.NotNull(Pricing.CalculateVoucher(freeShip, 120000, 0, Now, isWalkIn: true).Error);
    }
}
