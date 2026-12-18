import {getPool, sql} from "./db.mjs";
import {loadConfig} from "./config.mjs";

const {discountPercent} = loadConfig();

// Discount is over (or its range was changed): put the regular price back.
const DEACTIVATE_DISCOUNT_SQL = `
UPDATE p
SET p.Price = ISNULL(p.OriginalPrice, p.Price),
    p.OriginalPrice = NULL,
    p.IsDiscountActive = 0
FROM Products p
WHERE p.IsDiscountActive = 1
  AND (
       p.DiscountStart IS NULL
    OR p.DiscountEnd IS NULL
    OR p.DiscountStart > @nowUtc
    OR p.DiscountEnd <= @nowUtc
  )
`

// Discount period is running: remember the regular price in OriginalPrice and apply -N%.
// "OriginalPrice IS NULL" also repairs rows that were flagged active without a price change.
// On the right-hand side SQL Server always reads the values from before the UPDATE.
const ACTIVATE_DISCOUNT_SQL = `
UPDATE p
SET p.OriginalPrice = p.Price,
    p.Price = CAST(ROUND(p.Price * (100 - @discountPercent) / 100.0, 2) AS DECIMAL(10, 2)),
    p.IsDiscountActive = 1
FROM Products p
WHERE (p.IsDiscountActive = 0 OR p.OriginalPrice IS NULL)
  AND p.DiscountStart IS NOT NULL
  AND p.DiscountStart <= @nowUtc
  AND p.DiscountEnd IS NOT NULL
  AND p.DiscountEnd > @nowUtc
`

async function runUpdate(transaction, sqlText, nowUtc){
    const request = new sql.Request(transaction)

    request.input("nowUtc", sql.DateTime2, nowUtc)
    request.input("discountPercent", sql.Int, discountPercent)

    const result = await request.query(sqlText)
    return result.rowsAffected?.[0]??0;
}

export const handler = async (event) => {
    const startedAt = new Date()
    console.info("Discount scheduler started:" ,
        {event,
            startedAtUtc: startedAt.toISOString()});

    let transaction = null;
    try {
        const pool = await getPool();

        // both statements in one transaction: prices never end up half-updated
        transaction = new sql.Transaction(pool);
        await transaction.begin();

        const deactivatedCount = await runUpdate(transaction, DEACTIVATE_DISCOUNT_SQL, startedAt);
        const activatedCount = await runUpdate(transaction, ACTIVATE_DISCOUNT_SQL, startedAt);

        await transaction.commit();

        const message = {
            status:"ok",
            startedAtUtc: startedAt.toISOString(),
            discountPercent,
            activatedCount,
            deactivatedCount
        }
        console.info("Discount scheduler finished",message);
        return {
            statusCode:200,
            body: JSON.stringify(message),
        }
    }
    catch (error) {
        if (transaction) {
            try { await transaction.rollback(); } catch { /* transaction is already closed */ }
        }
        console.error("Discount scheduler failed",{
            message: error.message,
            stack: error.stack,
            code: error.code,
            name: error.name,
        });
        return {
            statusCode:500,
            body: JSON.stringify({
                status:"error",
                errorMessage: error.message,
            }),
        }
    }
}
