#!/usr/bin/env python3
"""Keep Tiroir's 49 translations in step with its English catalogs: Tiroir's
own (src/i18n) and each bundled plugin's (plugins/<id>/i18n).

Subcommands:
  pending  Print what each language still needs, as JSON.
  add      Take one language's translations from a JSON file, check each,
           and write the ones that fit into its catalogs.

A catalog maps English source text to its translation, so a changed
English string is a new key: a string is pending when its key is missing
from a language's catalog or its translation doesn't fit (a broken
placeholder, the wrong plural forms). Keys en.json no longer has are
pruned. Pending strings fall back to English in the app.
"""
import argparse
import json
import os
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# Every folder of catalogs: Tiroir's, then each bundled plugin's. A language
# is translated in one pass over all of them, so a term reads the same in
# Tiroir and its plugins, and each folder gets back only its own strings.
CATALOGS = [ROOT / "src/i18n", *sorted(path.parent for path in ROOT.glob("plugins/*/i18n/en.json"))]

# Omarchy's 49 translations (default/i18n/locales.json), by English name.
LANGUAGES = {
    "ar": "Arabic", "bg": "Bulgarian", "bn": "Bengali", "ca": "Catalan", "cs": "Czech", "da": "Danish",
    "de": "German", "el": "Greek", "es-MX": "Mexican Spanish", "et": "Estonian", "fa": "Persian",
    "fi": "Finnish", "fil": "Filipino", "fr": "French", "ga": "Irish", "he": "Hebrew", "hi": "Hindi",
    "hr": "Croatian", "hu": "Hungarian", "id": "Indonesian", "is": "Icelandic", "it": "Italian",
    "ja": "Japanese", "ko": "Korean", "lt": "Lithuanian", "lv": "Latvian", "ms": "Malay", "nl": "Dutch",
    "no": "Norwegian Bokmål", "pl": "Polish", "pt": "European Portuguese", "pt-BR": "Brazilian Portuguese",
    "ro": "Romanian", "ru": "Russian", "si": "Sinhala", "sk": "Slovak", "sl": "Slovenian", "sr": "Serbian",
    "sv": "Swedish", "sw": "Swahili", "ta": "Tamil", "th": "Thai", "tr": "Turkish", "uk": "Ukrainian",
    "ur": "Urdu", "uz": "Uzbek", "vi": "Vietnamese", "zh-CN": "Simplified Chinese",
    "zh-TW": "Traditional Chinese",
}

# The CLDR categories a plural entry needs in each language: every category
# Translator::pluralCategory (src/translator.cpp) reaches, plus "other". The
# catalog test checks translations against the C++ rules, so a drift here
# fails the tests rather than shipping.
PLURALS = {
    **dict.fromkeys(["ja", "ko", "zh-CN", "zh-TW", "th", "vi", "id", "ms"], ["other"]),
    **dict.fromkeys(["fr", "pt-BR", "ca", "es-MX", "it", "pt"], ["one", "many", "other"]),
    **dict.fromkeys(["cs", "sk", "hr", "sr", "lt", "ro"], ["one", "few", "other"]),
    **dict.fromkeys(["pl", "ru", "uk"], ["one", "few", "many", "other"]),
    "sl": ["one", "two", "few", "other"],
    "lv": ["zero", "one", "other"],
    "ar": ["zero", "one", "two", "few", "many", "other"],
    "he": ["one", "two", "other"],
    "ga": ["one", "two", "few", "many", "other"],
}


class SyncError(Exception):
    pass


def read_json(path, default=None):
    path = Path(path)
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else default


def write_catalog(path, data):
    text = json.dumps(dict(sorted(data.items())), ensure_ascii=False, indent=2) + "\n"
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    with os.fdopen(fd, "w", encoding="utf-8") as stream:
        stream.write(text)
    # mkstemp's file is its owner's alone, and an installed catalog is everyone's.
    os.chmod(temporary, 0o644)
    os.replace(temporary, path)


def placeholders(text):
    return sorted(re.findall(r"%L?[1-9n]", text))


def valid(source, value, categories):
    """Whether a translation fits its English source, by the catalog test's
    rules (catalogProblems in tests/test_i18n.cpp)."""
    if isinstance(source, str):
        return isinstance(value, str) and bool(value.strip()) and placeholders(value) == placeholders(source)
    if not isinstance(value, dict) or set(value) != set(categories):
        return False
    needed = set(placeholders(source["other"]))
    fixed = needed - {"%n", "%Ln"}
    for form, text in value.items():
        if not isinstance(text, str) or not text.strip():
            return False
        present = set(placeholders(text))
        if form == "other" and present != needed or not fixed <= present <= needed:
            return False
    return True


def checked(code, catalog, english):
    """The entries of a catalog that are current and valid."""
    if not isinstance(catalog, dict):
        return {}
    categories = PLURALS.get(code, ["one", "other"])
    return {key: value for key, value in catalog.items()
            if key in english and valid(english[key], value, categories)}


def english():
    """Every English string, from all the catalogs."""
    return {key: value for folder in CATALOGS for key, value in read_json(folder / "en.json").items()}


def translations(code):
    """A language's valid translations, from all its catalogs."""
    merged = {}
    for folder in CATALOGS:
        merged.update(checked(code, read_json(folder / f"{code}.json", {}), read_json(folder / "en.json")))
    return merged


def write_translations(code, catalog):
    """Writes each folder's <code>.json with the valid entries for its own
    English strings."""
    for folder in CATALOGS:
        write_catalog(folder / f"{code}.json", checked(code, catalog, read_json(folder / "en.json")))


def language(code):
    if code not in LANGUAGES:
        raise SyncError(f"not one of Omarchy's language codes: {code}")
    return code


def cmd_pending(args):
    jobs = {}
    for code in [language(args.locale)] if args.locale else LANGUAGES:
        pending = []
        seen_pending = set()
        stale = []
        for folder in CATALOGS:
            own = read_json(folder / "en.json")
            existing = read_json(folder / f"{code}.json", {})
            good = checked(code, existing, own)
            for key in own:
                if key not in good and key not in seen_pending:
                    seen_pending.add(key)
                    pending.append(key)
            if isinstance(existing, dict):
                stale.extend(key for key in existing if key not in good)
        if pending or stale:
            jobs[code] = {"pending": pending, "stale": stale}
    print(json.dumps({"locales": sorted(jobs), "jobs": jobs}, ensure_ascii=False, indent=2))


def cmd_add(args):
    code = language(args.locale)
    try:
        incoming = read_json(args.file)
    except ValueError as exc:
        raise SyncError(f"{args.file} is not JSON: {exc}") from None
    if not isinstance(incoming, dict):
        raise SyncError(f"{args.file} is missing, or not a JSON object from English text to translation")
    source = english()
    fits = checked(code, incoming, source)
    write_translations(code, {**translations(code), **fits})
    for key in incoming:
        if key not in fits:
            why = "its placeholders or plural forms don't fit" if key in source else "not a string of en.json"
            print(f"{code}: left out {key!r}: {why}", file=sys.stderr)
    print(f"{code}: {len(fits)} added, {len(source) - len(translations(code))} still pending")
    return 0 if len(fits) == len(incoming) else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("pending")
    p.add_argument("--locale")
    p.set_defaults(fn=cmd_pending)
    p = sub.add_parser("add")
    p.add_argument("--locale", required=True)
    p.add_argument("file", help="a JSON object from English text to its translation")
    p.set_defaults(fn=cmd_add)
    args = parser.parse_args()
    try:
        return args.fn(args) or 0
    except SyncError as exc:
        print(f"i18n-sync: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
