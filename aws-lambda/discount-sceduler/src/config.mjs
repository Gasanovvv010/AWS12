function parseBoolean(value, defaultValue){
    if(value === undefined || value === null || value === "")
        return defaultValue;
    return value.toLowerCase() == "true"
}

function parseDiscountPercent(value){
    if(value === undefined || value === null || value.trim() === "")
        return 30;
    const percent = Number.parseInt(value, 10);
    if(!Number.isInteger(percent) || percent < 1 || percent > 99)
        throw new Error("Environment variable DISCOUNT_PERCENT must be an integer from 1 to 99");
    return percent;
}

function requireEnv(name){
    const value = process.env[name]
    if(!value || value.trim().length === 0)
        throw new Error(`Environment variable ${name} is reuired`)
    return value.trim();
}

export function loadConfig(){
    return{
        dbHost: requireEnv("DB_HOST"),
        dbPort: Number.parseInt(process.env.DB_PORT ?? "1433", 10),
        dbName: requireEnv("DB_NAME"),
        dbUser: requireEnv("DB_USER"),
        dbPassword: requireEnv("DB_PASSWORD"),
        dbEncrypt: parseBoolean(process.env.DB_ENCRYPT, true),
        dbTrustServerCertificate: parseBoolean(process.env.DB_TRUST_SERVER_CERTIFICATE, true),
        discountPercent: parseDiscountPercent(process.env.DISCOUNT_PERCENT),

    };
}