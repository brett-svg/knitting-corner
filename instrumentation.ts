import type { Instrumentation } from "next";
import { alertServerError } from "@/lib/alerts";

// Errors nothing caught (pages, server components, routes without their own handling).
// routePath is the file pattern, e.g. /app/projects/[id]/page: no ids, no query strings.
export const onRequestError: Instrumentation.onRequestError = async (err, _request, context) => {
  await alertServerError(context.routePath || "an unknown route", err);
};
