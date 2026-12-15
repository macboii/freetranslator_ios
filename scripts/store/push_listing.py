# Puts scripts/store/listing.json into App Store Connect: app info (name, subtitle, privacy URL) and version text
# (description, keywords, promotional text, what's new) for every locale, review details, categories and copyright.
# The app record must exist first. Run: uv run --with pyjwt --with cryptography python push_listing.py [build]
import json, os, subprocess, sys
from asc import call, app_id

HERE = os.path.dirname(os.path.abspath(__file__))
if subprocess.run([sys.executable, os.path.join(HERE, "lint_listing.py")], capture_output=True).returncode:
    sys.exit("listing.json fails lint_listing.py; fix it first.")
L = json.load(open(os.path.join(HERE, "listing.json"), encoding="utf-8"))
SITE = L["site"]
# Review contact (phone number) lives in a git-ignored file because this repository is public.
CONTACT = os.path.join(HERE, "review_contact.local.json")
if not os.path.exists(CONTACT):
    sys.exit("Create scripts/store/review_contact.local.json with contactFirstName/LastName/Phone/Email.")
L["review"].update(json.load(open(CONTACT, encoding="utf-8")))
if SITE == "TODO":
    sys.exit("Fill site (privacy/support pages) in listing.json first.")
APP = app_id()


def upsert(kind, parent_rel, parent_type, parent_id, existing, locale, attrs):
    if locale in existing:
        call("PATCH", f"/v1/{kind}/{existing[locale]}", {"data": {"type": kind, "id": existing[locale], "attributes": attrs}})
        return "updated"
    call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attrs},
                                          "relationships": {parent_rel: {"data": {"type": parent_type, "id": parent_id}}}}})
    return "created"


info = next(i for i in call("GET", f"/v1/apps/{APP}/appInfos")["data"] if i["attributes"]["state"] != "READY_FOR_DISTRIBUTION")
version = next(v for v in call("GET", f"/v1/apps/{APP}/appStoreVersions")["data"] if v["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION")

have = {x["attributes"]["locale"]: x["id"] for x in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]}
for loc, key in L["asc_locales"].items():
    t = L["locales"][key]
    print("info", loc, upsert("appInfoLocalizations", "appInfo", "appInfos", info["id"], have, loc,
                              {"name": t["name"], "subtitle": t["subtitle"], "privacyPolicyUrl": SITE + "/privacy"}))

have = {x["attributes"]["locale"]: x["id"] for x in call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]}
first_version = len(call("GET", f"/v1/apps/{APP}/appStoreVersions")["data"]) == 1
for loc, key in L["asc_locales"].items():
    t = L["locales"][key]
    attrs = {"description": t["description"], "keywords": t["keywords"], "promotionalText": t["promotionalText"],
             "supportUrl": SITE + "/support", "marketingUrl": SITE + "/"}
    if not first_version:  # App Store Connect rejects "What's New" on the first version
        attrs["whatsNew"] = t["whatsNew"]
    print("version", loc, upsert("appStoreVersionLocalizations", "appStoreVersion", "appStoreVersions", version["id"], have, loc, attrs))

rel = {}
if len(sys.argv) > 1:
    build = next(b for b in call("GET", f"/v1/builds?filter[app]={APP}&filter[version]={sys.argv[1]}")["data"])
    rel = {"build": {"data": {"type": "builds", "id": build["id"]}}}
call("PATCH", f"/v1/appStoreVersions/{version['id']}", {"data": {"type": "appStoreVersions", "id": version["id"],
                                                                    "attributes": {"copyright": L["copyright"]}, "relationships": rel}})
print("version copyright", "+ build " + sys.argv[1] if rel else "")

r = L["review"]
try:
    detail = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")["data"]
except Exception:
    detail = None
if detail:
    call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": r}})
else:
    call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": r,
                                                         "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
print("review details")

call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
    "primaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}},
    "secondaryCategory": {"data": {"type": "appCategories", "id": "REFERENCE"}}}}})
print("categories")

call("PATCH", f"/v1/apps/{APP}", {"data": {"type": "apps", "id": APP, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
print("content rights")
