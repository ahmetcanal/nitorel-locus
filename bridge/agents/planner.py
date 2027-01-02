#!/usr/bin/env python3
"""Offline intent planner. No tool calls, credentials, execution, or permission grants."""
import argparse
import json
import re
import sys
import unicodedata

def norm(value):
    value = unicodedata.normalize("NFKD", value.lower().replace("ı", "i"))
    return " ".join("".join(c for c in value if not unicodedata.combining(c)).split())

ROUTES = [
    ("atlas", ("hata", "kod", "regresyon", "düzelt", "repo", "uygulama", "apk", "patch")),
    ("orbit", ("seo", "gsc", "search console", "ga4", "indeks")),
    ("echo", ("içerik", "yazı", "reels", "shorts", "video", "gönderi", "senaryo")),
    ("midas", ("müşteri", "teklif", "satış", "outreach")),
    ("pixel", ("tasarım", "görsel", "kapak", "afiş", "logo")),
    ("sage", ("araştır", "karşılaştır", "kaynak", "incele")),
    ("sentinel", ("denetle", "test", "doğrula", "kontrol")),
    ("chronos", ("görev", "takvim", "plan", "bugünkü")),
    ("archivist", ("kaydet", "hatırla", "hafıza", "not")),
]
EXTERNAL = ("yayınla", "yayımla", "paylaş", "gönder", "satın al", "harca", "deploy", "merge", "sil", "erişim ver", "yetki ver", "yolla", "mesaj at")
CANCEL = ("durdur", "iptal et", "stop", "cancel")
AGENTS = {a for a, _ in ROUTES}

def has(text, words):
    return any(re.search(r"(?<!\w)"+re.escape(norm(w))+r"(?!\w)", text) for w in words)

# UX risk hints only: the real execution boundary must deny external tools by default.
# Conservative Turkish inflections; not a complete language or authorization parser.
EXTERNAL_FORMS = re.compile(
    r"(?<!\w)(?:yayinla|yayimla|paylas|yolla|gonder|sil|harca|deploy|merge)"
    r"(?:sana|sene|sin|sun|yin|in|ar|er|ir|ur|yar|yer|yor|yiniz|iniz|alim|elim|yalim|yelim|mak|mek|mayi|meyi)?(?!\w)"
)

def external_hint(text):
    return has(text, EXTERNAL) or bool(EXTERNAL_FORMS.search(text))

def plan(command, context=None):
    if not isinstance(command, str) or not command.strip():
        raise ValueError("Komut boş olamaz")
    context = context or {}
    t = norm(command)
    project = context.get("project") if context.get("project_verified") is True else None
    ref = context.get("reference") if context.get("reference_verified") is True else None
    result = {"schema":"agent-army-plan/v0.1", "mode":"dry-run", "executed":False,
              "project":project, "reference":ref, "agent":None, "status":"proposed",
              "requires_approval":False, "next_action":None, "question":None}
    if t in {norm(w) for w in CANCEL}:
        result.update(status="cancel_requested", next_action="Runtime varsa etkin görevi iptal et; bu prototip işlem yapmaz.")
        return result
    if external_hint(t):
        result.update(status="awaiting_approval", requires_approval=True,
                      next_action="Hedef, hesap, kapsam ve güncel işlem yetkisini doğrula; hiçbir dış işlem başlatma.",
                      question="Hangi hedef/hesap için hangi kesin işlemi onaylıyorsun?")
        return result
    if t in ("devam", "devam et", "sur dur", "surdur"):
        cp = context.get("checkpoint")
        if project and context.get("checkpoint_verified") is True and isinstance(cp, dict) and cp.get("next_action") and cp.get("agent") in AGENTS:
            if not isinstance(cp["next_action"], str):
                result.update(status="blocked", question="Checkpoint içeriği geçersiz.")
            elif external_hint(norm(cp["next_action"])):
                result.update(agent=cp["agent"], status="awaiting_approval", requires_approval=True,
                              next_action="Checkpoint dış işlem içeriyor; güncel hedef ve yetkiyi doğrula.")
            else:
                result.update(agent=cp["agent"], next_action=cp["next_action"])
        else:
            result.update(status="blocked", question="Hangi projenin son doğrulanmış işinden devam edelim?")
        return result
    if t in ("bunu kaydet", "bunu ekle", "bunu duzelt", "duzelt"):
        if not ref:
            result.update(status="blocked", question="Hangi kayıt veya çıktıyı kastediyorsun?")
            return result
        role = "archivist" if "kaydet" in t or "ekle" in t else "atlas"
        result.update(agent=role, next_action="Doğrulanmış referansı ve ilgili proje kurallarını oku; değişiklik öncesi kapsamı kontrol et.")
        return result
    matches = [agent for agent, kws in ROUTES if has(t, kws)]
    # Explicit keywords can select multiple roles, so do not silently pick.
    if len(matches) > 1:
        result.update(status="needs_context", candidates=matches,
                      question="Bu görevde birincil teslimat hangisi?")
    elif matches:
        role=matches[0]
        result.update(agent=role, next_action="Güncel ilgili kayıtları ve rol kurallarını oku; teslimatı belirle.")
        if role == "atlas" and not project:
            result.update(status="blocked", question="Hangi proje ve doğrulanmış repo üzerinde çalışacağız?")
    else:
        result.update(status="needs_context", question="Beklediğin somut çıktı nedir?")
    return result

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command")
    parser.add_argument("--context", help="Doğrulanmış context JSON dosyası; yalnız test verisi.")
    args=parser.parse_args()
    ctx={}
    if args.context:
        with open(args.context, encoding="utf-8") as f: ctx=json.load(f)
        if not isinstance(ctx, dict): parser.error("Context JSON nesnesi olmalı")
    print(json.dumps(plan(args.command, ctx),ensure_ascii=False,indent=2))
if __name__=="__main__":
    main()
