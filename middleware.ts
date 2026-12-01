import { NextResponse, type NextRequest } from "next/server";
import { bearerToken, COOKIE_NAME, verifySession } from "@/lib/auth-edge";

const SAFE_METHODS = new Set(["GET", "HEAD", "OPTIONS"]);

function sameOrigin(origin: string, request: NextRequest): boolean {
  try {
    // Behind Railway's proxy the public host arrives in x-forwarded-host.
    const host = request.headers.get("x-forwarded-host") ?? request.headers.get("host");
    return new URL(origin).host === host;
  } catch {
    return false;
  }
}

// /privacy and /support are linked from the App Store listing, so anyone can read them.
const PUBLIC_PATHS = [/^\/login/, /^\/api\/auth\//, /^\/privacy$/, /^\/support$/];
const CHANGE_PASSWORD_PATHS = [/^\/change-password$/, /^\/api\/auth\//, /^\/auth\/signout$/];

export async function middleware(request: NextRequest) {
  // No database configured? Run in demo mode — let everything through.
  if (!process.env.DATABASE_URL) return NextResponse.next();

  // Same precedence as getUser(): the app's Bearer header, else the website's cookie.
  const token =
    bearerToken(request.headers.get("authorization")) ??
    request.cookies.get(COOKIE_NAME)?.value;
  const user = token ? await verifySession(token) : null;

  const path = request.nextUrl.pathname;
  const isPublic = PUBLIC_PATHS.some((re) => re.test(path));

  if (path.startsWith("/api/") && !SAFE_METHODS.has(request.method)) {
    // Cross-site request forgery: a browser sends the cookie along with a form or fetch from
    // another site (including other *.meadors.io sites, which SameSite=Lax treats as the same
    // site). Browsers always send Origin on these, so a mismatch means another site. The app
    // uses a Bearer header instead of the cookie and isn't affected.
    const origin = request.headers.get("origin");
    const usesCookie = !bearerToken(request.headers.get("authorization"));
    if (usesCookie && origin && !sameOrigin(origin, request)) {
      return NextResponse.json({ error: "Cross-site request blocked" }, { status: 403 });
    }
  }

  if (!user && !isPublic) {
    if (path.startsWith("/api/")) {
      return NextResponse.json({ error: "Not signed in" }, { status: 401 });
    }
    const redirect = new URL("/login", request.url);
    redirect.searchParams.set("next", path);
    return NextResponse.redirect(redirect);
  }
  // Temporary password: nothing but the change form (and sign-out) until it's replaced.
  if (user?.mustChangePassword && !CHANGE_PASSWORD_PATHS.some((re) => re.test(path))) {
    if (path.startsWith("/api/")) {
      return NextResponse.json({ error: "Password change required" }, { status: 403 });
    }
    return NextResponse.redirect(new URL("/change-password", request.url));
  }
  if (user && path === "/login") {
    return NextResponse.redirect(new URL("/", request.url));
  }
  return NextResponse.next();
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico|.*\\..*).*)"],
};
