#!/usr/bin/env python3
"""Second pass. Igor chose "all 10 now" on Dec 24 20:54 MSK: attach the newest processed build to each ASO draft version, fill an empty 
What's New, set export compliance, and send to App Review. Apps whose build isn't processed yet are skipped
(run again later). Output aso_out/asc_submit2.json"""
import json, os, sys
sys.path.insert(0, "tools/ci")
import asc
APPS = {"6844979693": "1.2.1", "6829664688": "1.3.4", "6835631114": "1.2.3", "6829664428": "1.1.2", "6839416707": "1.0.1",
        "6840007777": "1.0.1", "6831041474": "1.9.1", "6836491975": "1.5.1", "6836509249": "1.0.3", "6838479482": "1.1.1"}
WN = {"en": "Improvements and bug fixes.", "ru": "Улучшения и исправления ошибок.", "de": "Verbesserungen und Fehlerbehebungen.",
      "fr": "Améliorations et corrections de bugs.", "es": "Mejoras y corrección de errores.", "pt": "Melhorias e correções de erros.",
      "it": "Miglioramenti e correzioni di bug.", "nl": "Verbeteringen en bugfixes.", "pl": "Ulepszenia i poprawki błędów.",
      "tr": "İyileştirmeler ve hata düzeltmeleri.", "sv": "Förbättringar och buggfixar.", "da": "Forbedringer og fejlrettelser.",
      "no": "Forbedringer og feilrettinger.", "nb": "Forbedringer og feilrettinger.", "fi": "Parannuksia ja korjauksia.",
      "uk": "Покращення та виправлення помилок.", "ja": "改善とバグ修正。", "ko": "개선 사항 및 버그 수정.",
      "zh-Hans": "改进与错误修复。", "zh-Hant": "改進與錯誤修正。", "th": "ปรับปรุงและแก้ไขข้อบกพร่อง", "id": "Peningkatan dan perbaikan bug.",
      "vi": "Cải tiến và sửa lỗi.", "ar": "تحسينات وإصلاح أخطاء.", "hi": "सुधार और बग फ़िक्स।", "he": "שיפורים ותיקוני באגים.",
      "ms": "Penambahbaikan dan pembetulan pepijat.", "cs": "Vylepšení a opravy chyb.", "el": "Βελτιώσεις και διορθώσεις σφαλμάτων.",
      "hu": "Fejlesztések és hibajavítások.", "ro": "Îmbunătățiri și remedieri de erori.", "sk": "Vylepšenia a opravy chýb.",
      "hr": "Poboljšanja i ispravci pogrešaka.", "ca": "Millores i correccions d'errors."}
def wn(loc):
    return WN.get(loc) or WN.get(loc.split("-")[0]) or WN["en"]
ONLY = set(filter(None, os.environ.get("ONLY", "").split(",")))
log = {}
for aid, vs in APPS.items():
    if ONLY and aid not in ONLY: continue
    L = log[aid] = {"version": vs, "steps": []}
    def say(m): L["steps"].append(m); print(aid, vs, m, flush=True)
    try:
        v = next((x for x in asc.paged(f"/v1/apps/{aid}/appStoreVersions", {"limit": 50}) if x["attributes"]["versionString"] == vs), None)
        if not v: say("no such version"); continue
        st = v["attributes"]["appStoreState"]
        if st not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
            say(f"state {st}: nothing to do"); L["state"] = st; continue
        b = asc.call("GET", "/builds", params={"filter[app]": aid, "filter[preReleaseVersion.version]": vs,
                     "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": 1})["data"]
        if not b:
            any_b = asc.call("GET", "/builds", params={"filter[app]": aid, "filter[preReleaseVersion.version]": vs, "limit": 3})["data"]
            say("no processed build yet: " + ", ".join(f"{x['attributes']['version']}:{x['attributes']['processingState']}" for x in any_b)); continue
        b = b[0]; say(f"build {b['attributes']['version']}")
        if b["attributes"].get("usesNonExemptEncryption") is None:
            asc.call("PATCH", f"/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"], "attributes": {"usesNonExemptEncryption": False}}})
            say("export compliance: no non-exempt encryption")
        asc.call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
        say("build attached")
        for l in asc.paged(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
            if not (l["attributes"].get("whatsNew") or "").strip():
                asc.call("PATCH", f"/appStoreVersionLocalizations/{l['id']}", {"data": {"type": "appStoreVersionLocalizations",
                         "id": l["id"], "attributes": {"whatsNew": wn(l["attributes"]["locale"])}}})
        say("what's new filled")
        # new locales (en-GB etc.) need the URLs the primary locale has
        vls = asc.paged(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
        base = next((l for l in vls if l["attributes"]["locale"] == "en-US"), vls[0])["attributes"]
        for l in vls:
            fix = {k: base[k] for k in ("supportUrl", "marketingUrl", "description") if base.get(k) and not l["attributes"].get(k)}
            if fix:
                asc.call("PATCH", f"/appStoreVersionLocalizations/{l['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": l["id"], "attributes": fix}})
                say(f"{l['attributes']['locale']} filled {sorted(fix)}")
        infos = asc.call("GET", f"/apps/{aid}/appInfos")["data"]
        for inf in infos:
            if (inf["attributes"].get("state") or "") in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE"): continue
            ails = asc.paged(f"/v1/appInfos/{inf['id']}/appInfoLocalizations")
            b2 = next((l for l in ails if l["attributes"]["locale"] == "en-US"), ails[0])["attributes"]
            for l in ails:
                fix = {k: b2[k] for k in ("privacyPolicyUrl", "privacyChoicesUrl", "privacyPolicyText") if b2.get(k) and not l["attributes"].get(k)}
                if fix:
                    asc.call("PATCH", f"/appInfoLocalizations/{l['id']}", {"data": {"type": "appInfoLocalizations", "id": l["id"], "attributes": fix}})
                    say(f"{l['attributes']['locale']} filled {sorted(fix)}")
        subs = asc.paged("/v1/reviewSubmissions", {"filter[app]": aid, "filter[platform]": "IOS"})
        sub = next((s for s in subs if s["attributes"]["state"] == "READY_FOR_REVIEW"), None)
        if not sub:
            sub = asc.call("POST", "/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                           "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
        try:
            asc.call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
        except RuntimeError as e:
            if "already" not in str(e).lower(): raise
            say("already in submission")
        asc.call("PATCH", f"/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        say("SUBMITTED to App Review"); L["state"] = "WAITING_FOR_REVIEW"
    except Exception as e:
        say(f"ERROR {e}"[:3000])
os.makedirs("aso_out", exist_ok=True)
json.dump(log, open("aso_out/asc_submit2.json", "w"), ensure_ascii=False, indent=1)
# run 2: builds uploaded later (Bug Restorers, Hearthmend, ZenHab)
# run 3: Sortelier, Dawnwell
# run 4: Gumption
