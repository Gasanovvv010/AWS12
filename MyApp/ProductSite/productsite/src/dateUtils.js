// The API/scheduler work in UTC; <input type="datetime-local"> works in local time.
export function toUtcIso(localValue) {
    return localValue ? new Date(localValue).toISOString() : "";
}

export function toLocalInput(utcValue) {
    if (!utcValue) return "";
    // the API returns datetimes without a time zone suffix -> they are UTC
    const date = new Date(/(Z|[+-]\d\d:?\d\d)$/.test(utcValue) ? utcValue : `${utcValue}Z`);
    const pad = (n) => String(n).padStart(2, "0");
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}
