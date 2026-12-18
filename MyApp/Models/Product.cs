using System.ComponentModel.DataAnnotations;

namespace MyApp.Models;

public class Product
{
    public int Id { get; set; }
    [Required]
    [MaxLength(100)]
    public string Name { get; set; } = string.Empty;
    [MaxLength(1000)]
    public string? Description { get; set; }
    [Required]
    [MaxLength(100)]
    public string Category { get; set; } = string.Empty;
    [Range(0.01, 100000)]
    /// <summary>
    /// Current selling price. While a discount is active the scheduler stores the
    /// discounted price here and keeps the regular price in <see cref="OriginalPrice"/>.
    /// </summary>
    public decimal Price { get; set; }
    /// <summary>Regular (base) price; set only while <see cref="IsDiscountActive"/> is true.</summary>
    public decimal? OriginalPrice { get; set; }
    public string? ImageUrl { get; set; }
    public DateTime? DiscountStart { get; set; }
    public DateTime? DiscountEnd { get; set; }
    public bool IsDiscountActive { get; set; }
    public DateTime CreatedAt { get; set; }

}
