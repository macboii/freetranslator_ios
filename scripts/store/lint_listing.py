# Offline check of listing.json against App Store limits and our copy rules (docs/09). No network.
# Run: python3 scripts/store/lint_listing.py
import json, os, re, sys

L = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "listing.json"), encoding="utf-8"))
LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promotionalText": 170, "description": 4000, "whatsNew": 4000}
# Price words must not appear in name, subtitle or keywords (guideline 2.3.7).
PRICE = re.compile(r"free|gratis|grátis|gratuit|kostenlos|darmow|бесплат|безкоштов|ücretsiz|مجان|मुफ़्त|मुफ्त|miễn phí|ฟรี|免费|免費|無料|무료", re.I)
BRANDS = re.compile(r"google|papago|deepl|itranslate|yandex|naver|microsoft|bing|baidu|translate now", re.I)
# ML Kit attribution requires naming Google Translate in the description, so Google is allowed there only.
COMPETITORS = re.compile(r"papago|deepl|itranslate|yandex|naver|microsoft|bing|baidu|translate now", re.I)
# Apple trademarks must not be used in the app name, subtitle or keywords.
APPLE_TM = re.compile(r"iphone|ipad|apple|\bios\b|siri|airpods", re.I)
ADS = re.compile(r"no ads|ad-free|광고 없|sin anuncios|sans pub|werbefrei|senza pubblicità|sem anúncios|без реклам|reklamsız|広告なし|无广告|無廣告", re.I)
bad = []

for key, t in L["locales"].items():
    for field, limit in LIMITS.items():
        v = t.get(field)
        if v is None:
            bad.append(f"{key}: missing {field}")
            continue
        if len(v) > limit:
            bad.append(f"{key}: {field} {len(v)} > {limit}")
    for field in ("name", "subtitle", "keywords"):
        if PRICE.search(t.get(field, "")):
            bad.append(f"{key}: price word in {field}")
        if APPLE_TM.search(t.get(field, "")):
            bad.append(f"{key}: Apple trademark in {field}")
    kw = t.get("keywords", "")
    if ", " in kw:
        bad.append(f"{key}: space after comma in keywords")
    if len(set(kw.split(","))) != len(kw.split(",")):
        bad.append(f"{key}: duplicate keyword")
    for field, v in t.items():
        if (COMPETITORS if field == "description" else BRANDS).search(v):
            bad.append(f"{key}: competitor/brand name in {field}")
        if ADS.search(v):
            bad.append(f"{key}: ad promise in {field}")
    if "cloud.google.com/translate" not in t.get("description", ""):
        bad.append(f"{key}: description lacks Google Translate attribution link")
    print(f"{key:7} name {len(t['name']):2} sub {len(t['subtitle']):2} kw {len(t['keywords']):3} promo {len(t['promotionalText']):3} desc {len(t['description']):4}  {t['name']} | {t['subtitle']}")

for loc, key in L["asc_locales"].items():
    if key not in L["locales"]:
        bad.append(f"asc locale {loc} -> missing text {key}")

print("\n" + ("\n".join("!! " + b for b in bad) if bad else "all ok"))
sys.exit(1 if bad else 0)
