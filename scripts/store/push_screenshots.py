# Uploads framed screenshots (frame_screenshots.swift output) to every App Store locale of the version being
# prepared, replacing what is there. 6.9-inch iPhone set (1320x2868).
# Run: uv run --with pyjwt --with cryptography python push_screenshots.py <framed dir> [locale,locale]
import hashlib, json, os, sys, urllib.request
from asc import call, app_id

HERE = os.path.dirname(os.path.abspath(__file__))
L = json.load(open(os.path.join(HERE, "listing.json"), encoding="utf-8"))
FRAMED = sys.argv[1]
ONLY = set(sys.argv[2].split(",")) if len(sys.argv) > 2 else None
DISPLAY = "APP_IPHONE_67"   # the 6.9-inch slot (1320x2868 and 1290x2796)

version = next(v for v in call("GET", f"/v1/apps/{app_id()}/appStoreVersions?limit=5")["data"]
               if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED"))
locs = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")["data"]


def upload(set_id, path):
    data = open(path, "rb").read()
    shot = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
        "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        request = urllib.request.Request(op["url"], data=chunk, method=op["method"])
        for header in op["requestHeaders"]:
            request.add_header(header["name"], header["value"])
        urllib.request.urlopen(request).read()
    call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


for loc in locs:
    store_locale = loc["attributes"]["locale"]
    key = L["asc_locales"].get(store_locale)
    if not key or (ONLY and key not in ONLY and store_locale not in ONLY):
        continue
    folder = os.path.join(FRAMED, key)
    files = sorted(f for f in os.listdir(folder) if f.endswith(".png")) if os.path.isdir(folder) else []
    if not files:
        print(f"{store_locale}: no screenshots in {folder}")
        continue
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
    target = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == DISPLAY), None)
    if target:
        for old in call("GET", f"/v1/appScreenshotSets/{target['id']}/appScreenshots")["data"]:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
    else:
        target = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": DISPLAY},
            "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
    for name in files:
        upload(target["id"], os.path.join(folder, name))
    print(f"{store_locale}: {len(files)} screenshots")
