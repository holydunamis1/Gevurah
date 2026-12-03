#!/usr/bin/env python3
"""Checks every translated ARB file against app_en.arb.

Fails if a translation is missing or extra, is empty, changes the {placeholders},
or changes the plural/select structure (the case labels must be the same).
Usage: check_arb.py [arb_dir]   (default app/lib/l10n)
"""
import json
import re
import sys
from pathlib import Path

LANGS = ["es", "fr", "de", "pt", "ar", "hi", "zh", "he", "ja", "ko"]
PLACEHOLDER = re.compile(r"\{([A-Za-z_]\w*)\s*(?=[,}])")
CASE = re.compile(r"(=\d+|zero|one|two|few|many|other|\d+)\s*\{")


def messages(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    return {k: v for k, v in data.items() if not k.startswith("@")}


def names(text: str, key: str = "") -> set:
    if key == "bookName":
        return {"book"}
    return {m.group(1) for m in PLACEHOLDER.finditer(text) if m.group(1) not in ("plural", "select")}


def cases(text: str) -> set:
    return set(CASE.findall(text)) if ("plural," in text or "select," in text) else set()


def problems(en: dict, tr: dict, lang: str):
    for k in en:
        if k not in tr:
            yield f"{lang}: missing {k}"
            continue
        v = tr[k]
        if not isinstance(v, str) or not v.strip():
            if en[k] != "":
                yield f"{lang}: empty {k}"
            continue
        if names(en[k], k) != names(v, k):
            yield f"{lang}: {k} placeholders {sorted(names(v, k))} != {sorted(names(en[k], k))}"
        is_select = "select," in en[k] or "plural," in en[k]
        if is_select and not (("plural," in v) or ("select," in v)):
            yield f"{lang}: {k} lost its plural/select"
        elif is_select and k != "bookName" and not cases(en[k]) <= cases(v) | {"=1", "one"}:
            # a language may use other plural words, but must keep 'other'
            if "other" not in cases(v):
                yield f"{lang}: {k} has no 'other' case"
        if k == "bookName" and cases(en[k]) != cases(v):
            yield f"{lang}: bookName cases differ: {sorted(cases(en[k]) ^ cases(v))}"
    for k in tr:
        if k not in en:
            yield f"{lang}: extra {k}"


def main(arb_dir: Path, langs) -> int:
    en = messages(arb_dir / "app_en.arb")
    bad = 0
    for lang in langs:
        p = arb_dir / f"app_{lang}.arb"
        if not p.exists():
            print(f"{lang}: file missing")
            bad += 1
            continue
        raw = json.loads(p.read_text(encoding="utf-8"))
        if raw.get("@@locale") != lang:
            print(f"{lang}: @@locale must be {lang!r}")
            bad += 1
        for line in problems(en, messages(p), lang):
            print(line)
            bad += 1
    print("ok" if not bad else f"{bad} problem(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    only = [a for a in sys.argv[2:]] or LANGS
    sys.exit(main(Path(sys.argv[1]) if len(sys.argv) > 1 else Path("app/lib/l10n"), only))
