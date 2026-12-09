// Server error alerts as phone notifications, through ntfy (https://ntfy.sh).
//
// Set NTFY_TOPIC to a long random topic name and subscribe to it in the ntfy app. Anyone who
// knows the name can read the topic, so the alert says only where it happened and what kind of
// error it was: never the message, which can contain people's data, and never request details.
// Unset (local development), nothing is sent.

const QUIET_MS = 15 * 60 * 1000; // one alert per place and kind every 15 minutes
const lastSent = new Map<string, number>();

/** "Error", "TypeError", or a database error's code ("PG 23505"). */
export function errorKind(err: unknown): string {
  if (!(err instanceof Error)) return typeof err;
  const code = (err as { code?: unknown }).code;
  if (typeof code === "string" && /^[A-Z0-9_]{1,12}$/.test(code)) return `${err.name} ${code}`;
  return err.name || "Error";
}

/** The API route a stack trace came from, e.g. "/api/projects/[id]", or null. */
export function routeFromStack(err: unknown): string | null {
  const stack = err instanceof Error ? err.stack ?? "" : "";
  const match = stack.match(/app\/(api\/[A-Za-z0-9_\-[\]/.]*?)\/route\.[jt]s/);
  return match ? `/${match[1]}` : null;
}

export async function alertServerError(where: string, err: unknown, now = Date.now()): Promise<boolean> {
  const topic = process.env.NTFY_TOPIC;
  if (!topic || !/^[A-Za-z0-9_-]{20,64}$/.test(topic)) return false;
  const kind = errorKind(err);
  const key = `${where}|${kind}`;
  if ((lastSent.get(key) ?? -Infinity) > now - QUIET_MS) return false;
  lastSent.set(key, now);
  try {
    await fetch(`https://ntfy.sh/${topic}`, {
      method: "POST",
      body: `${kind} in ${where}. Details are in the Railway logs.`,
      headers: { Title: "Purlfolio server error", Tags: "warning", Priority: "high" },
      signal: AbortSignal.timeout(3000),
    });
    return true;
  } catch (sendError) {
    console.error("[alerts] couldn't send", errorKind(sendError));
    return false;
  }
}

/** For tests. */
export function resetAlertThrottle() {
  lastSent.clear();
}
