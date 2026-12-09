// Database ids are UUIDs. Checking the shape first turns a malformed id into a plain 404/400
// instead of a Postgres "invalid input syntax for type uuid" error (a 500 and an alert).
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isId(value: unknown): value is string {
  return typeof value === "string" && UUID.test(value);
}
