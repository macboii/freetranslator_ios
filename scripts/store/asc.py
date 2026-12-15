# Minimal App Store Connect API client (same account and key as minihouse/tools/store/asc.py).
# Run: uv run --with pyjwt --with cryptography python asc.py GET /v1/apps
import json, sys, time, urllib.request, urllib.error, os
import jwt

ISSUER = "d5dca410-48fc-426b-bea9-c7e507e692ea"
KEY_ID = "96BY9V6NGL"
KEY = os.path.expanduser(f"~/.appstoreconnect/private_keys/AuthKey_{KEY_ID}.p8")
BUNDLE_ID = "com.appscape.translator"


def token():
    now = int(time.time())
    return jwt.encode({"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                      open(KEY).read(), algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            data = r.read()
            return json.loads(data) if data else {}
    except urllib.error.HTTPError as e:
        print(e.code, e.read().decode(), file=sys.stderr)
        raise


def app_id():
    apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"]
    if not apps:
        sys.exit(f"No App Store Connect app for {BUNDLE_ID}. Create the app record in App Store Connect first.")
    return apps[0]["id"]


if __name__ == "__main__":
    print(json.dumps(call(sys.argv[1], sys.argv[2], json.loads(sys.argv[3]) if len(sys.argv) > 3 else None), ensure_ascii=False, indent=1))
