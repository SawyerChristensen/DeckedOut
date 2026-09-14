"""usage: python3 merge_strings.py "<repo>/DeckedOut MessagesExtension/Localizable.xcstrings" entries.json [--dry-run] [--overwrite]

Merge new/updated entries into an Xcode .xcstrings catalog, preserving Xcode's exact formatting and key order.

entries JSON shape: { "<key>": { "comment": str?, "manual": bool?, "localizations": { "<lang>": "<value>", ... } }, ... }
- New keys are created with state "translated"; existing translations are never overwritten unless --overwrite.
- Keys are re-ordered with Foundation's localizedStandardCompare (matches Xcode) via ./sortkeys.
- Format specifiers in every translation must match the key's specifiers (as a multiset, positional forms normalized).
"""
import json, re, subprocess, sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
LANGS = ["da", "de", "de-CH", "es", "fi", "fr", "hi", "it", "ja", "ko", "nb", "nl", "pl", "pt-BR", "pt-PT", "ru", "sv", "tr", "vi", "zh-Hans", "zh-Hant"]
SPEC_RE = re.compile(r"%(?:(\d+)\$)?(lld|ld|d|@|f|\.\d+f|u|llu)")

def specifiers(text):
    return sorted(m.group(2) for m in SPEC_RE.finditer(text.replace("%%", "")))

def positional(text):
    """'%lld of %@' -> '%1$lld of %2$@' (Xcode's form for multi-argument strings)."""
    counter = [0]
    def repl(m):
        if m.group(1): return m.group(0)
        counter[0] += 1
        return f"%{counter[0]}${m.group(2)}"
    return SPEC_RE.sub(repl, text)

def main():
    catalog_path, entries_path = sys.argv[1], sys.argv[2]
    overwrite = "--overwrite" in sys.argv
    dry = "--dry-run" in sys.argv
    original = open(catalog_path, encoding="utf-8").read()
    data = json.loads(original)
    strings = data["strings"]
    entries = json.load(open(entries_path, encoding="utf-8"))
    errors, added, updated = [], 0, 0
    for key, spec in entries.items():
        key_specs = specifiers(key)
        multi = len(key_specs) > 1
        locs = spec.get("localizations", {})
        missing = [l for l in LANGS if l not in locs]
        if missing: errors.append(f"{key!r}: missing languages {missing}")
        for lang, value in locs.items():
            if lang not in LANGS: errors.append(f"{key!r}: unknown language {lang}")
            if specifiers(value) != key_specs: errors.append(f"{key!r} [{lang}]: specifiers {specifiers(value)} != {key_specs} in {value!r}")
        entry = strings.get(key)
        is_new = entry is None
        if is_new:
            entry = {}
            added += 1
        else:
            updated += 1
        if spec.get("comment") and not entry.get("comment"):
            entry["comment"] = spec["comment"]
        if spec.get("manual"):
            entry["extractionState"] = "manual"
        loc_out = entry.get("localizations", {})
        if multi and "en" not in loc_out:
            loc_out["en"] = {"stringUnit": {"state": "new", "value": positional(key)}}
        for lang, value in locs.items():
            if lang in loc_out and not overwrite: continue
            loc_out[lang] = {"stringUnit": {"state": "translated", "value": positional(value) if multi else value}}
        entry["localizations"] = dict(sorted(loc_out.items()))
        strings[key] = dict(sorted(entry.items()))
    if errors:
        print("VALIDATION ERRORS:"); [print("  " + e) for e in errors]
        sys.exit(1)
    sorter = os.path.join(HERE, "sortkeys")
    if not os.path.exists(sorter):
        subprocess.run(["swiftc", "-O", os.path.join(HERE, "sortkeys.swift"), "-o", sorter], check=True)
    order = json.loads(subprocess.run([sorter], input=json.dumps(list(strings.keys()), ensure_ascii=False).encode(), capture_output=True, check=True).stdout)
    data["strings"] = {k: strings[k] for k in order}
    out = json.dumps(data, indent=2, ensure_ascii=False, separators=(",", " : "))
    if original.endswith("\n") and not out.endswith("\n"): out += "\n"
    print(f"added {added}, touched existing {updated}, total keys {len(order)}; identical to original: {out == original}")
    if not dry:
        with open(catalog_path, "w", encoding="utf-8") as f: f.write(out)

if __name__ == "__main__":
    main()
