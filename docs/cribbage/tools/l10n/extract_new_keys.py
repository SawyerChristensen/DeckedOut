"""List localizable keys the compiler extracted (from *.stringsdata in a DerivedData dir) that are missing from the catalog.

usage: extract_new_keys.py <derivedDataDir> <Localizable.xcstrings> [--only-path-substring Cribbage] > new_keys.json
Output: { key: { "comments": [..unique..], "sources": [..file:line..] } }  (keys already in the catalog are skipped)
"""
import json, os, sys

def main():
    dd, catalog = sys.argv[1], sys.argv[2]
    only = None
    if "--only-path-substring" in sys.argv:
        only = sys.argv[sys.argv.index("--only-path-substring") + 1]
    existing = set(json.load(open(catalog, encoding="utf-8"))["strings"].keys())
    found = {}
    for root, _, files in os.walk(dd):
        if "Objects-normal" not in root: continue
        for name in files:
            if not name.endswith(".stringsdata"): continue
            data = json.load(open(os.path.join(root, name), encoding="utf-8"))
            src = data.get("source", "")
            if only and only not in src: continue
            for table, items in data.get("tables", {}).items():
                if table != "Localizable": continue
                for it in items:
                    key = it["key"]
                    if key in existing: continue
                    entry = found.setdefault(key, {"comments": [], "sources": []})
                    c = it.get("comment")
                    if c and c not in entry["comments"]: entry["comments"].append(c)
                    loc = f'{os.path.basename(src)}:{it.get("location", {}).get("startingLine", "?")}'
                    if loc not in entry["sources"]: entry["sources"].append(loc)
    json.dump(dict(sorted(found.items())), sys.stdout, indent=2, ensure_ascii=False)
    print(file=sys.stderr)
    print(f"{len(found)} new keys", file=sys.stderr)

if __name__ == "__main__":
    main()
