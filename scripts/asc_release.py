#!/usr/bin/env python3
"""Bereitet Version 1.3 (iOS) in App Store Connect vor und reicht sie auf ausdrückliches Wort ein (Epic #279).
Befehle: status (nur GET) | prepare | video <datei.mp4> | submit; geschrieben wird nur mit --apply.
prepare: Version anlegen falls nötig, Build 1.3 (46) zuordnen, Veröffentlichung AFTER_APPROVAL, „Was ist neu“ de/en aus
docs/appstore/neu-in-1.3.md (#400), Beschreibung und Werbetext aus docs/appstore/{de,en}.md (#385), Prüfhinweise aus docs/appstore/review-notes.md; alles wird zurückgelesen.
Umgebung: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH. Eigener Zaun, asc_lib.ALLOWED bleibt unverändert."""
import hashlib, os, re, sys, time, urllib.parse
from pathlib import Path
import asc_lib

ROOT = Path(__file__).resolve().parent.parent
VERSION, BUILD = "1.3", "46"
LOCALES = {"de-DE": "de", "en-US": "en"}
_ID = asc_lib._ID
FENCE = {
    "GET": [rf"/v1/apps\?filter\[bundleId\]={re.escape(asc_lib.BUNDLE)}", rf"/v1/apps/{_ID}/appStoreVersions",
            rf"/v1/builds\?filter\[app\]={_ID}&filter\[version\]=[0-9]+&filter\[preReleaseVersion\.version\]=[0-9.]+",
            rf"/v1/appStoreVersions/{_ID}", rf"/v1/appStoreVersions/{_ID}/(?:build|appStoreVersionLocalizations|appStoreReviewDetail)",
            rf"/v1/appStoreReviewDetails/{_ID}/appStoreReviewAttachments", rf"/v1/appStoreReviewAttachments/{_ID}",
            rf"/v1/reviewSubmissions\?filter\[app\]={_ID}&filter\[platform\]=IOS&filter\[state\]=[A-Z_,]+",
            rf"/v1/reviewSubmissions/{_ID}/items"],
    "POST": [r"/v1/appStoreVersions", r"/v1/appStoreReviewDetails", r"/v1/appStoreReviewAttachments",
             r"/v1/reviewSubmissions", r"/v1/reviewSubmissionItems"],
    "PATCH": [rf"/v1/appStoreVersions/{_ID}", rf"/v1/appStoreVersionLocalizations/{_ID}",
              rf"/v1/appStoreReviewDetails/{_ID}", rf"/v1/appStoreReviewAttachments/{_ID}", rf"/v1/reviewSubmissions/{_ID}"],
}


def check(method, path):
    if not any(re.fullmatch(p, path) for p in FENCE.get(method, [])):
        raise ValueError(f"Pfad nicht erlaubt: {method} {path.partition('?')[0]}")


def call(method, path, token, body=None, send=asc_lib.urllib_send):
    check(method, path)
    saved = asc_lib.check_path
    asc_lib.check_path = check  # asc_lib.api mit diesem Zaun statt der B2a-Liste
    try:
        return asc_lib.api(method, path, token, send=send, body=body)
    finally:
        asc_lib.check_path = saved


def texts():
    news = asc_lib.parse_texts(ROOT / "docs/appstore/neu-in-1.3.md")
    notes = asc_lib.parse_texts(ROOT / "docs/appstore/review-notes.md")["notes"]
    return {loc: news[lang] for loc, lang in LOCALES.items()}, notes


def store_texts():
    """Soll je Sprache: Attribut der Versions-Lokalisierung -> Text (whatsNew, description, promotionalText)."""
    news, _ = texts()
    out = {}
    for loc, lang in LOCALES.items():
        t = asc_lib.parse_texts(ROOT / f"docs/appstore/{lang}.md")
        out[loc] = {"whatsNew": news[loc], "description": t["description"], "promotionalText": t["promotional_text"]}
    return out


def app_id(token):
    data = call("GET", f"/v1/apps?filter[bundleId]={asc_lib.BUNDLE}", token)["data"]
    if len(data) != 1:
        raise RuntimeError("App nicht eindeutig")
    return data[0]["id"]


def versions(app, token):
    return [v for v in call("GET", f"/v1/apps/{app}/appStoreVersions", token)["data"] if v["attributes"]["platform"] == "IOS"]


def find_version(app, token):
    hits = [v for v in versions(app, token) if v["attributes"]["versionString"] == VERSION]
    if len(hits) > 1:
        raise RuntimeError("Version mehrfach vorhanden")
    return hits[0] if hits else None


def find_build(app, token):
    data = call("GET", f"/v1/builds?filter[app]={app}&filter[version]={BUILD}&filter[preReleaseVersion.version]={VERSION}",
                token)["data"]
    if len(data) != 1:
        raise RuntimeError(f"{len(data)} Builds {VERSION} ({BUILD}) statt genau 1")
    a = data[0]["attributes"]
    if a.get("processingState") != "VALID" or a.get("expired"):
        raise RuntimeError(f"Build nicht verwendbar: {a.get('processingState')}, abgelaufen={a.get('expired')}")
    return data[0]


def review_detail(ver_id, token):
    try:
        return call("GET", f"/v1/appStoreVersions/{ver_id}/appStoreReviewDetail", token).get("data")
    except RuntimeError as e:
        if str(e).startswith("HTTP 404"):
            return None
        raise


def status(token):
    app = app_id(token)
    ver = find_version(app, token)
    if not ver:
        print(f"Version {VERSION}: fehlt")
        return
    a = ver["attributes"]
    print(f"Version {VERSION}: {a['appVersionState']}, Veröffentlichung {a.get('releaseType')}")
    b = call("GET", f"/v1/appStoreVersions/{ver['id']}/build", token).get("data")
    print("Build:", f"{b['attributes']['version']} ({b['attributes'].get('processingState')}, "
          f"Verschlüsselung {b['attributes'].get('usesNonExemptEncryption')})" if b else "keiner")
    _, notes = texts()
    soll = store_texts()
    for loc in call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", token)["data"]:
        la = loc["attributes"]
        want = soll.get(la["locale"])
        if want is None:
            print(f"{la['locale']}: nicht Teil des Auftrags")
            continue
        for key, text in want.items():
            print(f"{key} {la['locale']}:", "ok" if la.get(key) == text else "Abweichung")
    det = review_detail(ver["id"], token)
    if not det:
        print("Prüfhinweise: fehlen")
        return
    da = det["attributes"]
    print("Prüfhinweise:", "ok" if da.get("notes") == notes else "Abweichung",
          "| Kontakt:", "gesetzt" if da.get("contactEmail") and da.get("contactPhone") else "leer",
          "| Demo-Konto nötig:", da.get("demoAccountRequired"))
    for att in call("GET", f"/v1/appStoreReviewDetails/{det['id']}/appStoreReviewAttachments", token)["data"]:
        aa = att["attributes"]
        print(f"Anhang {aa.get('fileName')}: {aa.get('fileSize')} Byte, {(aa.get('assetDeliveryState') or {}).get('state')}")


def prepare(token, apply):
    app = app_id(token)
    _, notes = texts()
    ver = find_version(app, token)
    build = find_build(app, token)
    if not ver:
        print(f"Version {VERSION} wird angelegt")
        if not apply:
            print("Trockenlauf, nichts geschrieben (--apply)")
            return
        ver = call("POST", "/v1/appStoreVersions", token, {"data": {
            "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": VERSION, "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    if ver["attributes"]["appVersionState"] != "PREPARE_FOR_SUBMISSION":
        raise RuntimeError(f"Version steht auf {ver['attributes']['appVersionState']}, nicht im Entwurf")
    print(f"Version {VERSION}: Build {BUILD} zuordnen, Veröffentlichung AFTER_APPROVAL")
    if apply:
        call("PATCH", f"/v1/appStoreVersions/{ver['id']}", token, {"data": {
            "type": "appStoreVersions", "id": ver["id"], "attributes": {"releaseType": "AFTER_APPROVAL"},
            "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
    locs = {x["attributes"]["locale"]: x for x in
            call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations", token)["data"]}
    for loc, want in store_texts().items():
        if loc not in locs:
            raise RuntimeError(f"Sprache {loc} fehlt an der Version")
        diff = {k: v for k, v in want.items() if locs[loc]["attributes"].get(k) != v}
        if diff:
            print(f"{loc}: wird gesetzt: {', '.join(sorted(diff))}")
            if apply:
                call("PATCH", f"/v1/appStoreVersionLocalizations/{locs[loc]['id']}", token, {"data": {
                    "type": "appStoreVersionLocalizations", "id": locs[loc]["id"], "attributes": diff}})
    det = review_detail(ver["id"], token)
    if not det:
        print("Prüfhinweise: werden mit dem Kontakt der letzten Version angelegt")
        prev = [v for v in versions(app, token) if v["id"] != ver["id"]]
        prev_det = review_detail(prev[0]["id"], token) if prev else None
        keep = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
        attrs = {k: (prev_det or {}).get("attributes", {}).get(k) for k in keep}
        attrs.update({"notes": notes, "demoAccountRequired": False})
        if apply:
            call("POST", "/v1/appStoreReviewDetails", token, {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
                 "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    elif det["attributes"].get("notes") != notes or det["attributes"].get("demoAccountRequired"):
        print("Prüfhinweise: werden gesetzt")
        if apply:
            call("PATCH", f"/v1/appStoreReviewDetails/{det['id']}", token, {"data": {
                "type": "appStoreReviewDetails", "id": det["id"], "attributes": {"notes": notes, "demoAccountRequired": False}}})
    if not apply:
        print("Trockenlauf, nichts geschrieben (--apply)")


def upload_parts(data, ops):
    for op in ops:
        if urllib.parse.urlparse(op["url"]).scheme != "https" or op["method"] != "PUT":
            raise RuntimeError("Upload-Operation nicht https/PUT, Abbruch")
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        status_code, _ = asc_lib.urllib_send("PUT", op["url"], headers, data[op["offset"]:op["offset"] + op["length"]])
        if not 200 <= status_code < 300:
            raise RuntimeError(f"Upload-Teil HTTP {status_code}")


def video(token, path, apply):
    data = Path(path).read_bytes()
    name = Path(path).name
    ver = find_version(app_id(token), token)
    det = review_detail(ver["id"], token) if ver else None
    if not det:
        raise RuntimeError("Erst prepare --apply: Prüfhinweise fehlen")
    have = call("GET", f"/v1/appStoreReviewDetails/{det['id']}/appStoreReviewAttachments", token)["data"]
    done = [a for a in have if a["attributes"].get("fileName") == name
            and (a["attributes"].get("assetDeliveryState") or {}).get("state") == "COMPLETE"]
    if done:
        print(f"Anhang {name}: schon COMPLETE")
        return
    print(f"Anhang {name}: {len(data)} Byte werden hochgeladen")
    if not apply:
        print("Trockenlauf, nichts geschrieben (--apply)")
        return
    att = call("POST", "/v1/appStoreReviewAttachments", token, {"data": {
        "type": "appStoreReviewAttachments", "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"appStoreReviewDetail": {"data": {"type": "appStoreReviewDetails", "id": det["id"]}}}}})["data"]
    upload_parts(data, att["attributes"]["uploadOperations"])
    call("PATCH", f"/v1/appStoreReviewAttachments/{att['id']}", token, {"data": {
        "type": "appStoreReviewAttachments", "id": att["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    for _ in range(60):
        state = (call("GET", f"/v1/appStoreReviewAttachments/{att['id']}", token)["data"]["attributes"]
                 .get("assetDeliveryState") or {}).get("state")
        print("Status:", state)
        if state in ("COMPLETE", "FAILED"):
            if state == "FAILED":
                raise RuntimeError("Apple meldet FAILED")
            return
        time.sleep(10)
    raise RuntimeError("Nach 10 min nicht COMPLETE")


def submit(token, apply):
    app = app_id(token)
    ver = find_version(app, token)
    if not ver or ver["attributes"]["appVersionState"] != "PREPARE_FOR_SUBMISSION":
        raise RuntimeError("Version nicht im Entwurf")
    if not call("GET", f"/v1/appStoreVersions/{ver['id']}/build", token).get("data"):
        raise RuntimeError("Kein Build zugeordnet")
    open_subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW",
                     token)["data"]
    print(f"Einreichung Version {VERSION}; offene Einreichungen: {len(open_subs)}")
    if not apply:
        print("Trockenlauf, nichts eingereicht (--apply)")
        return
    if len(open_subs) > 1:
        raise RuntimeError("Mehrere offene Einreichungen")
    sub = open_subs[0] if open_subs else call("POST", "/v1/reviewSubmissions", token, {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items", token)["data"]
    if not items:
        call("POST", "/v1/reviewSubmissionItems", token, {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", token, {"data": {
        "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
    state = call("GET", f"/v1/appStoreVersions/{ver['id']}", token)["data"]["attributes"]["appVersionState"]
    print("Version jetzt:", state)


def main(argv):
    if not argv or argv[0] not in ("status", "prepare", "video", "submit"):
        print(__doc__)
        return 2
    token, apply = asc_lib.make_token(os.environ), "--apply" in argv
    if argv[0] == "status":
        status(token)
    elif argv[0] == "prepare":
        prepare(token, apply)
        status(token)
    elif argv[0] == "video":
        video(token, argv[1], apply)
    else:
        submit(token, apply)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
