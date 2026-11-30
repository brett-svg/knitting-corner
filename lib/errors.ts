// An error whose message is safe and useful to show the person (routes pass it through;
// any other error becomes a generic message, see serverError in lib/api.ts).
export class UserFacingError extends Error {
  constructor(message: string, readonly status = 400) {
    super(message);
  }
}
