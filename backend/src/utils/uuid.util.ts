const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Guards every id that reaches a query.
 *
 * Postgres raises `invalid input syntax for type uuid` on anything else, which
 * arrives as an unhandled 500 rather than the 400 or 404 the caller deserves.
 */
export function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}
