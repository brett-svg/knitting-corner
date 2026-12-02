"""App Store Connect API access: a short-lived token from the key in ~/.appstoreconnect/private_keys."""
import os, time, pathlib, jwt, requests

KEY_ID = os.environ.get("ASC_KEY_ID", "7V35T46AAX")
ISSUER_ID = os.environ.get("ASC_ISSUER_ID", "db06d9da-ca7f-4c99-a379-675f98e86d28")
KEY_PATH = pathlib.Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{KEY_ID}.p8"
BASE = "https://api.appstoreconnect.apple.com"

def token() -> str:
    now = int(time.time())
    return jwt.encode({"iss": ISSUER_ID, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      KEY_PATH.read_text(), algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})

def api(method: str, path: str, **kw):
    r = requests.request(method, path if path.startswith("http") else BASE + path,
                         headers={"Authorization": f"Bearer {token()}"}, timeout=60, **kw)
    if r.status_code >= 400:
        raise RuntimeError(f"{method} {path} -> {r.status_code}: {r.text[:800]}")
    return r.json() if r.text else {}
