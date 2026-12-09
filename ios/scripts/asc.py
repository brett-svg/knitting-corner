"""Fill in Purlfolio's App Store listing through the App Store Connect API.

    build/asc-venv/bin/python scripts/asc.py all          # listing, age rating, price, screenshots, review info
    build/asc-venv/bin/python scripts/asc.py attach-build # after the uploaded build finishes processing
    build/asc-venv/bin/python scripts/asc.py whats-new    # an update's "What's New" text (not for 1.0)
    build/asc-venv/bin/python scripts/asc.py submit       # submit the version for App Review
    build/asc-venv/bin/python scripts/asc.py status

Reads appstore/metadata.json. The API key lives in ~/.appstoreconnect/private_keys (see asc_auth.py).
`submit` sends the version to Apple: run it only when the person has said to.
Apple doesn't expose creating the app or the App Privacy answers in the API; those are done on the website.
"""
import hashlib, json, pathlib, sys, re
import requests
from asc_auth import api

ROOT = pathlib.Path(__file__).resolve().parent.parent
META = json.loads((ROOT / "appstore/metadata.json").read_text())


def one(items, **match):
    for it in items:
        if all(it["attributes"].get(k) == v for k, v in match.items()):
            return it
    return None


def app_id():
    apps = api("GET", "/v1/apps", params={"filter[bundleId]": META["bundleId"]})["data"]
    if not apps:
        sys.exit("No app with that bundle ID in App Store Connect. Create it on the website first.")
    return apps[0]["id"]


def editable_version(app):
    versions = api("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS"})["data"]
    v = one(versions, versionString=META["version"])
    if v:
        return v
    return api("POST", "/v1/appStoreVersions", json={"data": {
        "type": "appStoreVersions",
        "attributes": {"platform": "IOS", "versionString": META["version"]},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]


def app_info(app):
    infos = api("GET", f"/v1/apps/{app}/appInfos")["data"]
    # The one still being edited (not the live listing).
    for i in infos:
        if i["attributes"].get("state") not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE"):
            return i
    return infos[0]


def step(name, fn):
    try:
        result = fn()
        print(f"✓ {name}{': ' + result if isinstance(result, str) else ''}")
        return True
    except Exception as e:  # report and keep going: each part is independent
        print(f"✗ {name}: {e}")
        return False


# ---------------------------------------------------------------- listing text

def listing(app):
    info = app_info(app)
    locs = api("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")["data"]
    loc = one(locs, locale=META["locale"]) or locs[0]
    api("PATCH", f"/v1/appInfoLocalizations/{loc['id']}", json={"data": {
        "type": "appInfoLocalizations", "id": loc["id"],
        "attributes": {"name": META["name"], "subtitle": META["subtitle"],
                       "privacyPolicyUrl": META["privacyPolicyUrl"]}}})
    api("PATCH", f"/v1/appInfos/{info['id']}", json={"data": {
        "type": "appInfos", "id": info["id"],
        "relationships": {
            "primaryCategory": {"data": {"type": "appCategories", "id": META["primaryCategory"]}},
            "secondaryCategory": {"data": {"type": "appCategories", "id": META["secondaryCategory"]}}}}})
    version = editable_version(app)
    api("PATCH", f"/v1/appStoreVersions/{version['id']}", json={"data": {
        "type": "appStoreVersions", "id": version["id"],
        "attributes": {"copyright": META["copyright"], "releaseType": META.get("releaseType", "AFTER_APPROVAL")}}})
    vlocs = api("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
    vloc = one(vlocs, locale=META["locale"]) or vlocs[0]
    api("PATCH", f"/v1/appStoreVersionLocalizations/{vloc['id']}", json={"data": {
        "type": "appStoreVersionLocalizations", "id": vloc["id"],
        "attributes": {"description": META["description"], "keywords": META["keywords"],
                       "promotionalText": META["promotionalText"], "supportUrl": META["supportUrl"]}}})
    return "name, subtitle, categories, privacy URL, description, keywords, promo text, support URL, copyright"


# ---------------------------------------------------------------- age rating

# Every question answered "none"/"no": no violence, mature themes, gambling, web browsing,
# chat, ads or shared user content (people's stashes are private to them).
def age_rating(app):
    info = app_info(app)
    decl = api("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    attrs = {}
    for key, value in decl["attributes"].items():
        # Overrides and Korea's GRAC fields stay unset: they only apply when overriding a rating.
        if key in ("kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride",
                   "developerAgeRatingInfoUrl") or key.startswith("grac") or "korea" in key.lower():
            continue
        attrs[key] = False if isinstance(value, bool) else "NONE" if isinstance(value, str) else None
    # Unknown (null) fields: booleans are usually yes/no questions; the rest are frequency levels.
    for key in [k for k, v in attrs.items() if v is None]:
        attrs[key] = "NONE"
    for _ in range(8):
        try:
            api("PATCH", f"/v1/ageRatingDeclarations/{decl['id']}", json={"data": {
                "type": "ageRatingDeclarations", "id": decl["id"], "attributes": attrs}})
            return f"{len(attrs)} questions answered none/no"
        except RuntimeError as e:
            # Drop or flip fields the API rejects, then try again.
            bad = set(re.findall(r'/data/attributes/(\w+)', str(e)))
            if not bad:
                raise
            for key in bad:
                if attrs.get(key) == "NONE":
                    attrs[key] = False
                else:
                    attrs.pop(key, None)
    raise RuntimeError("couldn't settle the age-rating fields")


# ---------------------------------------------------------------- price

def price(app):
    points = api("GET", f"/v1/apps/{app}/appPricePoints",
                 params={"filter[territory]": "USA", "limit": 200})["data"]
    free = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
    api("POST", "/v1/appPriceSchedules", json={
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app}},
            "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
        "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    return "Free"


def availability(app):
    # Apple creates availability for new apps; keep it if it's there.
    try:
        existing = api("GET", f"/v1/apps/{app}/appAvailabilityV2")["data"]
        if existing:
            return "already set (Apple's default for new apps)"
    except RuntimeError:
        pass
    territories = api("GET", "/v1/territories", params={"limit": 200})["data"]
    included = [{"type": "territoryAvailabilities", "id": f"${{{t['id']}}}", "attributes": {"available": True},
                 "relationships": {"territory": {"data": {"type": "territories", "id": t["id"]}}}}
                for t in territories]
    api("POST", "/v2/appAvailabilities", json={
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {
                     "app": {"data": {"type": "apps", "id": app}},
                     "territoryAvailabilities": {"data": [{"type": i["type"], "id": i["id"]} for i in included]}}},
        "included": included})
    return f"all {len(territories)} countries and regions"


# ---------------------------------------------------------------- screenshots

def screenshots(app):
    version = editable_version(app)
    vlocs = api("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
    vloc = one(vlocs, locale=META["locale"]) or vlocs[0]
    display = META["screenshots"]["displayType"]
    sets = api("GET", f"/v1/appStoreVersionLocalizations/{vloc['id']}/appScreenshotSets")["data"]
    shot_set = one(sets, screenshotDisplayType=display) or api("POST", "/v1/appScreenshotSets", json={"data": {
        "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
        "relationships": {"appStoreVersionLocalization": {
            "data": {"type": "appStoreVersionLocalizations", "id": vloc["id"]}}}}})["data"]
    # Replace whatever is there, so running this again doesn't duplicate.
    for old in api("GET", f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots")["data"]:
        api("DELETE", f"/v1/appScreenshots/{old['id']}")
    for name in META["screenshots"]["files"]:
        path = ROOT / META["screenshots"].get("dir", "appstore/screenshots") / f"{name}.png"
        data = path.read_bytes()
        shot = api("POST", "/v1/appScreenshots", json={"data": {
            "type": "appScreenshots", "attributes": {"fileName": path.name, "fileSize": len(data)},
            "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": shot_set["id"]}}}}})["data"]
        for op in shot["attributes"]["uploadOperations"]:
            chunk = data[op["offset"]:op["offset"] + op["length"]]
            headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
            r = requests.request(op["method"], op["url"], data=chunk, headers=headers, timeout=120)
            r.raise_for_status()
        api("PATCH", f"/v1/appScreenshots/{shot['id']}", json={"data": {
            "type": "appScreenshots", "id": shot["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return f"{len(META['screenshots']['files'])} × {display}"


# ---------------------------------------------------------------- review info

def notes(r):
    """The review notes, with the screen-recording link filled in. Refuses to send a placeholder."""
    text = r["notes"]
    if "{recording_link}" in text:
        link_file = ROOT / r.get("recordingLinkFile", "")
        link = link_file.read_text().strip() if link_file.is_file() else ""
        if not link:
            raise RuntimeError(f"put the screen-recording link (or 'attached …') in {r.get('recordingLinkFile')} first")
        text = text.replace("{recording_link}", link)
    return text


def review(app):
    version = editable_version(app)
    r = META["review"]
    password = (ROOT / r["demoPasswordFile"]).read_text().strip()
    attrs = {"contactFirstName": r["contactFirstName"], "contactLastName": r["contactLastName"],
             "contactEmail": r["contactEmail"], "demoAccountName": r["demoAccountName"],
             "demoAccountPassword": password, "demoAccountRequired": True, "notes": notes(r)}
    phone_file = ROOT / r.get("contactPhoneFile", "")
    phone = phone_file.read_text().strip() if phone_file.is_file() else ""
    if phone:
        attrs["contactPhone"] = phone
    try:
        existing = api("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")["data"]
    except RuntimeError:
        existing = None
    if existing:
        api("PATCH", f"/v1/appStoreReviewDetails/{existing['id']}", json={"data": {
            "type": "appStoreReviewDetails", "id": existing["id"], "attributes": attrs}})
    else:
        api("POST", "/v1/appStoreReviewDetails", json={"data": {
            "type": "appStoreReviewDetails", "attributes": attrs,
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    missing = "" if phone else " (contact phone still needed)"
    return f"contact, demo login, notes{missing}"


def review_attachment(app, path: pathlib.Path):
    """Attaches a file (the screen recording) to App Review Information, replacing earlier ones."""
    version = editable_version(app)
    detail = api("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")["data"]
    for old in api("GET", f"/v1/appStoreReviewDetails/{detail['id']}/appStoreReviewAttachments")["data"]:
        api("DELETE", f"/v1/appStoreReviewAttachments/{old['id']}")
    size = path.stat().st_size
    att = api("POST", "/v1/appStoreReviewAttachments", json={"data": {
        "type": "appStoreReviewAttachments", "attributes": {"fileName": path.name, "fileSize": size},
        "relationships": {"appStoreReviewDetail": {"data": {"type": "appStoreReviewDetails", "id": detail["id"]}}}}})["data"]
    md5 = hashlib.md5()
    with path.open("rb") as f:
        for op in att["attributes"]["uploadOperations"]:
            f.seek(op["offset"])
            chunk = f.read(op["length"])
            headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
            r = requests.request(op["method"], op["url"], data=chunk, headers=headers, timeout=300)
            r.raise_for_status()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(8 << 20), b""):
            md5.update(block)
    api("PATCH", f"/v1/appStoreReviewAttachments/{att['id']}", json={"data": {
        "type": "appStoreReviewAttachments", "id": att["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": md5.hexdigest()}}})
    return f"{path.name} ({size // 1_000_000} MB)"


# ---------------------------------------------------------------- build

def attach_build(app):
    builds = api("GET", "/v1/builds", params={"filter[app]": app, "filter[preReleaseVersion.version]": META["version"],
                                             "sort": "-uploadedDate", "limit": 5})["data"]
    if not builds:
        raise RuntimeError("no build uploaded for this version yet")
    build = builds[0]
    state = build["attributes"]["processingState"]
    if state != "VALID":
        raise RuntimeError(f"build {build['attributes']['version']} is still {state}; try again in a few minutes")
    version = editable_version(app)
    api("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
        json={"data": {"type": "builds", "id": build["id"]}})
    return f"build {build['attributes']['version']} attached"


def whats_new(app):
    version = editable_version(app)
    vlocs = api("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
    vloc = one(vlocs, locale=META["locale"]) or vlocs[0]
    api("PATCH", f"/v1/appStoreVersionLocalizations/{vloc['id']}", json={"data": {
        "type": "appStoreVersionLocalizations", "id": vloc["id"],
        "attributes": {"whatsNew": META["whatsNew"]}}})
    return f"{len(META['whatsNew'])} characters"


def submit(app):
    version = editable_version(app)
    if version["attributes"].get("appStoreState") not in (None, "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED"):
        return f"already {version['attributes'].get('appStoreState')}"
    # Reuse a submission that's open but not sent, or start one.
    open_subs = api("GET", "/v1/reviewSubmissions", params={
        "filter[app]": app, "filter[state]": "READY_FOR_REVIEW,WAITING_FOR_REVIEW", "filter[platform]": "IOS"})["data"]
    if open_subs and open_subs[0]["attributes"]["state"] == "WAITING_FOR_REVIEW":
        return "already waiting for review"
    sub_id = open_subs[0]["id"] if open_subs else api("POST", "/v1/reviewSubmissions", json={"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
    items = api("GET", f"/v1/reviewSubmissions/{sub_id}/items")["data"]
    if not items:
        api("POST", "/v1/reviewSubmissionItems", json={"data": {
            "type": "reviewSubmissionItems",
            "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                              "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    api("PATCH", f"/v1/reviewSubmissions/{sub_id}", json={"data": {
        "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}})
    return f"version {version['attributes']['versionString']} submitted for review"


def status(app):
    version = editable_version(app)
    builds = api("GET", "/v1/builds", params={"filter[app]": app, "sort": "-uploadedDate", "limit": 3})["data"]
    print(f"version {version['attributes']['versionString']}: {version['attributes'].get('appStoreState') or version['attributes'].get('appVersionState')}")
    for b in builds:
        print(f"  build {b['attributes']['version']}: {b['attributes']['processingState']}")


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else "status"
    app = app_id()
    if command == "all":
        ok = [step("Listing", lambda: listing(app)), step("Age rating", lambda: age_rating(app)),
              step("Price", lambda: price(app)), step("Availability", lambda: availability(app)),
              step("Screenshots", lambda: screenshots(app)), step("Review info", lambda: review(app))]
        sys.exit(0 if all(ok) else 1)
    elif command == "attach-recording":
        path = pathlib.Path(sys.argv[2]).expanduser()
        sys.exit(0 if step("Review attachment", lambda: review_attachment(app, path)) else 1)
    elif command == "whats-new":
        sys.exit(0 if step("What's New", lambda: whats_new(app)) else 1)
    elif command == "submit":
        sys.exit(0 if step("Submit for review", lambda: submit(app)) else 1)
    elif command == "attach-build":
        sys.exit(0 if step("Build", lambda: attach_build(app)) else 1)
    else:
        status(app)
