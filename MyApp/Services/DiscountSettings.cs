namespace MyApp.Services;

/// <summary>Discount rules. Keep <see cref="Percent"/> in sync with DISCOUNT_PERCENT of the discount-scheduler Lambda.</summary>
public static class DiscountSettings
{
    public const int Percent = 30;

    public static decimal Apply(decimal basePrice) =>
        Math.Round(basePrice * (100 - Percent) / 100m, 2, MidpointRounding.AwayFromZero);
}
