// Shows the price of a product.
// Discount active   -> regular price struck through, then the discounted price.
// Discount inactive -> only the regular price.
export default function PriceTag({ product }) {
    const format = (value) => `$${Number(value).toFixed(2)}`;
    const hasDiscount = product.isDiscountActive && product.originalPrice != null;

    if (!hasDiscount) {
        return <span>{format(product.price)}</span>;
    }

    return (
        <span>
            <s className="text-muted">{format(product.originalPrice)}</s>
            {" - "}
            <strong className="text-danger">{format(product.price)}</strong>
        </span>
    );
}
