"""usage:
  python3 add_language.py "<repo>/DeckedOut MessagesExtension/Localizable.xcstrings" --list-missing [N]
  python3 add_language.py "<repo>/DeckedOut MessagesExtension/Localizable.xcstrings" entries.json [--dry-run] [--overwrite]

Adds the `ar` (Arabic) localization to keys already present in an Xcode .xcstrings catalog,
preserving Xcode's exact formatting and key order. Unlike merge_strings.py (which adds new keys
across all 21 existing languages at once), this only ever writes one new language onto keys that
already exist.

--list-missing: print every catalog key that has no `ar` localization yet, in catalog order.
  With N, print them split into batches of N keys (for planning the next translation batch).

entries JSON shape: { "<key>": "<arabic value>", ... }
- Refuses to touch a key that already has `ar` unless --overwrite.
- Refuses a key not already present in the catalog (this tool never creates keys).
- Format specifiers in every Arabic value must match the key's specifiers (as a multiset,
  positional forms normalized), same rule as merge_strings.py.
"""
import json, re, subprocess, sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
SORTER = os.path.join(os.path.dirname(HERE), "..", "..", "cribbage", "tools", "l10n", "sortkeys")
SORTER = os.path.normpath(SORTER)
SORTER_SRC = os.path.join(os.path.dirname(SORTER), "sortkeys.swift")
LANG = "ar"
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

def list_missing(strings, chunk_size):
    missing = [k for k, v in strings.items() if LANG not in v.get("localizations", {})]
    if chunk_size:
        for i in range(0, len(missing), chunk_size):
            batch = missing[i:i + chunk_size]
            print(f"--- batch {i // chunk_size + 1} ({len(batch)} keys) ---")
            for k in batch: print(k)
    else:
        for k in missing: print(k)
    print(f"\n{len(missing)} of {len(strings)} keys missing '{LANG}'")

def merge(catalog_path, entries_path, dry, overwrite):
    original = open(catalog_path, encoding="utf-8").read()
    data = json.loads(original)
    strings = data["strings"]
    entries = json.load(open(entries_path, encoding="utf-8"))
    errors, added, skipped = [], 0, 0
    for key, value in entries.items():
        entry = strings.get(key)
        if entry is None:
            errors.append(f"{key!r}: not present in catalog (this tool only adds '{LANG}' to existing keys)")
            continue
        key_specs = specifiers(key)
        multi = len(key_specs) > 1
        if specifiers(value) != key_specs:
            errors.append(f"{key!r} [{LANG}]: specifiers {specifiers(value)} != {key_specs} in {value!r}")
            continue
        loc_out = entry.get("localizations", {})
        if LANG in loc_out and not overwrite:
            skipped += 1
            continue
        loc_out[LANG] = {"stringUnit": {"state": "translated", "value": positional(value) if multi else value}}
        entry["localizations"] = dict(sorted(loc_out.items()))
        strings[key] = dict(sorted(entry.items()))
        added += 1
    if errors:
        print("VALIDATION ERRORS:"); [print("  " + e) for e in errors]
        sys.exit(1)
    if not os.path.exists(SORTER):
        subprocess.run(["swiftc", "-O", SORTER_SRC, "-o", SORTER], check=True)
    order = json.loads(subprocess.run([SORTER], input=json.dumps(list(strings.keys()), ensure_ascii=False).encode(), capture_output=True, check=True).stdout)
    data["strings"] = {k: strings[k] for k in order}
    out = json.dumps(data, indent=2, ensure_ascii=False, separators=(",", " : "))
    if original.endswith("\n") and not out.endswith("\n"): out += "\n"
    print(f"added {added}, skipped (already had '{LANG}') {skipped}, total keys {len(order)}; identical to original: {out == original}")
    if not dry:
        with open(catalog_path, "w", encoding="utf-8") as f: f.write(out)

def main():
    catalog_path = sys.argv[1]
    data = json.loads(open(catalog_path, encoding="utf-8").read())
    strings = data["strings"]
    if "--list-missing" in sys.argv:
        idx = sys.argv.index("--list-missing")
        chunk_size = int(sys.argv[idx + 1]) if len(sys.argv) > idx + 1 and sys.argv[idx + 1].isdigit() else None
        list_missing(strings, chunk_size)
        return
    entries_path = sys.argv[2]
    merge(catalog_path, entries_path, "--dry-run" in sys.argv, "--overwrite" in sys.argv)

if __name__ == "__main__":
    main()
