#!/usr/bin/env python3
"""Upload the localized App Store screenshots for Card Games for iMessage, through the Asset Library.

Reads ~/DeckedOutCollection/ASC Listing/<Device> Localized/<Language>/ (numbered JPGs, made by that folder's
scripts/; see its README) and places each language's slides on the matching App Store version localization. DeckedOut
is a Messages-only app, so every slide goes in both the main slot and the iMessage slot of its device:

    iphone  iPhone Localized/  1284 x 2778  IPHONE_FACE_ID_LARGE_PROFILE + IMESSAGE_IPHONE_FACE_ID_LARGE_PROFILE  (6.5")
    ipad    iPad Localized/    2064 x 2752  IPAD_13_PROFILE + IMESSAGE_IPAD_13_PROFILE                            (13")
    duo     Duo Localized/     2007 x 2853  IPHONE_DUO_PROFILE + IMESSAGE_IPHONE_DUO_PROFILE                      (open)

Nothing is uploaded twice. Each slide goes up once as a library image and both slots place that one image; a slide
already in the library (same file name and size) is reused; and a slide whose pixels match one already going up for
another language (English UK's are English's but for slide 2) is placed from that one.

A slot whose placements already show the slides (same images by file name and size, in order) is left alone; in any other,
only the slides that changed are replaced (their old images stay in the library), and only once every new image has been
processed, so a failed upload never leaves a slot short. Only a version still being prepared can change; the live version
is never touched.
The plan is printed, and the script asks before changing anything (--yes skips the question).

Usage:
    ./run_screenshots.sh --version 3.7.0 --dry-run
    ./run_screenshots.sh --version 3.7.0 --sets ipad duo
    ./run_screenshots.sh --version 3.7.0 --sets iphone --locales ar-SA

Credentials as for upload_metadata.py (~/.appstoreconnect/config.env).
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np
import requests
from PIL import Image

from upload_metadata import METADATA_PATH, ASCClient, find_app_id, load_config

LISTING_ROOT = Path("~/DeckedOutCollection/ASC Listing").expanduser()

# set -> (folder, pixel size, [(placement group, placement type), ...]): main slot first, then the iMessage one
SETS: dict[str, tuple[str, tuple[int, int], list[tuple[str, str]]]] = {
    "iphone": ("iPhone Localized", (1284, 2778), [("IPHONE_FACE_ID_LARGE_PROFILE", "APP_SCREENSHOT"),
                                                   ("IMESSAGE_IPHONE_FACE_ID_LARGE_PROFILE", "IMESSAGE_APP_SCREENSHOT")]),
    "ipad": ("iPad Localized", (2064, 2752), [("IPAD_13_PROFILE", "APP_SCREENSHOT"),
                                              ("IMESSAGE_IPAD_13_PROFILE", "IMESSAGE_APP_SCREENSHOT")]),
    "duo": ("Duo Localized", (2007, 2853), [("IPHONE_DUO_PROFILE", "APP_SCREENSHOT"),
                                            ("IMESSAGE_IPHONE_DUO_PROFILE", "IMESSAGE_APP_SCREENSHOT")]),
}

# App Store Connect locale -> language folder (the listing folders' READMEs say the same). The store's other languages
# (da, fi, hi, no, pl, pt-PT, ru, sv, tr) have no slides of their own and show en-US's.
LOCALE_FOLDERS: dict[str, str] = {
    "en-US": "English", "en-GB": "English_UK", "ar-SA": "Arabic", "zh-Hans": "Chinese_S", "zh-Hant": "Chinese_T",
    "nl-NL": "Dutch", "fr-FR": "French", "de-DE": "German", "it": "Italian", "ja": "Japanese", "ko": "Korean",
    "pt-BR": "Portuguese", "es-ES": "Spanish", "vi": "Vietnamese", "he": "Hebrew", "th": "Thai", "id": "Indonesian",
    "ms": "Malay",
}

EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
MAX_PER_SLOT = 10
MAX_BYTES = 8 * 1024 * 1024
SAME_PIXELS = 4   # largest per-channel difference still counted as the same picture (JPEG noise)
NOT_READY = ("AWAITING_UPLOAD", "UPLOAD_COMPLETE")
UNUSABLE = NOT_READY + ("FAILED", "ARCHIVED")


# ---------- local files ----------

def slides(folder: Path, size: tuple[int, int]) -> list[Path]:
    files = sorted(p for p in folder.iterdir() if p.suffix.lower() in (".jpg", ".jpeg", ".png"))
    if not files or len(files) > MAX_PER_SLOT:
        sys.exit(f"{folder} has {len(files)} slides; a slot holds 1 to {MAX_PER_SLOT}")
    for p in files:
        with Image.open(p) as im:
            if im.size != size:
                sys.exit(f"{p} is {im.size}, expected {size}")
            if im.mode not in ("RGB", "L"):
                sys.exit(f"{p} has transparency or an unusual mode ({im.mode}); screenshots can't")
        if p.stat().st_size >= MAX_BYTES:
            sys.exit(f"{p} is over 8 MB")
    return files


class SamePicture:
    """Finds a slide already planned whose pixels match (within SAME_PIXELS), so it's placed instead of uploaded again."""

    def __init__(self) -> None:
        self.seen: list[tuple[np.ndarray, Path]] = []

    def canonical(self, path: Path) -> Path:
        with Image.open(path) as im:
            px = np.asarray(im.convert("RGB"), dtype=np.int16)
        thumb = px[::16, ::16]
        for other_px, other in self.seen:
            if other_px.shape == px.shape and np.abs(other_px[::16, ::16] - thumb).max() <= SAME_PIXELS \
                    and np.abs(other_px - px).max() <= SAME_PIXELS:
                return other
        self.seen.append((px, path))
        return path


# ---------- App Store Connect ----------

def find_version(client: ASCClient, app_id: str, version: str, dry_run: bool) -> tuple[str, str]:
    for v in client.get(f"apps/{app_id}/appStoreVersions", params={"limit": 20, "filter[platform]": "IOS"})["data"]:
        if v["attributes"]["versionString"] == version:
            state = v["attributes"]["appStoreState"]
            if state not in EDITABLE and not dry_run:
                sys.exit(f"Version {version} is {state}; its screenshots can't change now (--dry-run still shows the plan).")
            return v["id"], state
    sys.exit(f"No iOS version {version} in App Store Connect. Create it there first.")


def placements_in(client: ASCClient, loc_id: str, group: str) -> list[dict]:
    """A localization's placements in one group, in order: {id, fileName, fileSize} of each one's image."""
    r = client.get(f"appStoreVersionLocalizations/{loc_id}/placements", params={
        "filter[placementGroup]": group, "include": "image", "sort": "placementGroupPosition", "limit": 50})
    images = {i["id"]: i["attributes"] for i in r.get("included", []) if i["type"] == "appAssetLibraryImages"}
    out = []
    for p in r["data"]:
        image = ((p.get("relationships") or {}).get("image") or {}).get("data") or {}
        a = images.get(image.get("id"), {})
        out.append({"id": p["id"], "fileName": a.get("fileName"), "fileSize": a.get("fileSize")})
    return out


def key(path: Path) -> tuple[str, int]:
    return path.name, path.stat().st_size


def kept(existing: list[dict], files: list[Path]) -> dict[tuple[str, int], str]:
    """{(file name, size): placement id} of the placements that already show one of the slides; each slide once."""
    wanted, out = {key(f) for f in files}, {}
    for p in existing:
        k = (p["fileName"], p["fileSize"])
        if k in wanted and k not in out:
            out[k] = p["id"]
    return out


def find_library_image(client: ASCClient, lib_id: str, path: Path) -> tuple[str | None, str]:
    """(id of a usable library image holding this very file, or None; a free reference name for uploading it).
    Reference names are unique in the library, so a changed file of the same name goes up as "name (2)", "name (3)"…"""
    size = path.stat().st_size
    for n in range(1, 100):
        name = path.name if n == 1 else f"{path.name} ({n})"
        found = client.get(f"appAssetLibraries/{lib_id}/images", params={
            "filter[category]": "APP_SCREENSHOTS_AND_PREVIEWS", "filter[referenceName]": name, "limit": 50})["data"]
        if not found:
            return None, name
        for i in found:
            a = i["attributes"]
            if a.get("fileName") == path.name and a.get("fileSize") == size and a.get("state") not in UNUSABLE:
                return i["id"], name
    sys.exit(f"No free library name for {path.name}")


def upload_library_image(client: ASCClient, lib_id: str, path: Path, reference_name: str) -> str:
    data = path.read_bytes()
    reserved = client.post("appAssetLibraryImages", {"data": {
        "type": "appAssetLibraryImages",
        "attributes": {"category": "APP_SCREENSHOTS_AND_PREVIEWS", "fileName": path.name, "fileSize": len(data),
                       "referenceName": reference_name},
        "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": lib_id}}},
    }})["data"]
    for op in reserved["attributes"]["uploadOperations"]:
        headers = {h["name"]: h["value"] for h in op["requestHeaders"]}
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        for attempt in range(1, 6):
            r = requests.request(op["method"], op["url"], headers=headers, data=chunk, timeout=180)
            if r.ok:
                break
            if r.status_code in (429, 500, 502, 503, 504) and attempt < 5:
                time.sleep(2 ** attempt)
                continue
            sys.exit(f"Uploading {path.name} failed ({r.status_code}): {r.text}")
    client.patch(f"appAssetLibraryImages/{reserved['id']}", {"data": {
        "type": "appAssetLibraryImages", "id": reserved["id"], "attributes": {"uploaded": True}}})
    return reserved["id"]


def wait_until_processed(client: ASCClient, images: dict[str, str]) -> None:
    """Poll {image id: name} until App Store Connect has processed each; stop on the first failure."""
    pending, deadline = dict(images), time.time() + 900
    while pending:
        for image_id, name in list(pending.items()):
            a = client.get(f"appAssetLibraryImages/{image_id}")["data"]["attributes"]
            if a.get("state") == "FAILED":
                sys.exit(f"App Store Connect rejected {name}: {json.dumps(a.get('stateDetails'))}")
            if a.get("state") not in NOT_READY:
                del pending[image_id]
        if pending:
            if time.time() > deadline:
                sys.exit(f"Still processing after 15 minutes: {', '.join(pending.values())}. Re-run to finish.")
            time.sleep(5)


def create_placement(client: ASCClient, loc_id: str, image_id: str, group: str, placement_type: str) -> str:
    return client.post("appAssetLibraryPlacements", {"data": {
        "type": "appAssetLibraryPlacements",
        "attributes": {"placementType": placement_type, "placementGroup": group},
        "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image_id}},
                          "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}},
    }})["data"]["id"]


def order_placements(client: ASCClient, loc_id: str, group: str, placement_ids: list[str]) -> None:
    client.post("appAssetLibraryPlacementOrderingRequests", {"data": {
        "type": "appAssetLibraryPlacementOrderingRequests",
        "attributes": {"placementGroup": group},
        "relationships": {
            "orderedPlacements": {"data": [{"type": "appAssetLibraryPlacements", "id": i} for i in placement_ids]},
            "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}},
    }})


# ---------- plan + apply ----------

def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version", required=True, help="App Store version string, e.g. 3.7.0")
    parser.add_argument("--sets", nargs="+", choices=sorted(SETS), default=sorted(SETS), help="devices (default: all)")
    parser.add_argument("--locales", nargs="+", help="only these App Store Connect locales (default: every one with slides)")
    parser.add_argument("--root", type=Path, default=LISTING_ROOT, help="the ASC Listing folder")
    parser.add_argument("--dry-run", action="store_true", help="print the plan and change nothing")
    parser.add_argument("--yes", action="store_true", help="don't ask before changing anything")
    args = parser.parse_args()
    for locale in args.locales or []:
        if locale not in LOCALE_FOLDERS:
            sys.exit(f"Unknown locale {locale}; known: {' '.join(LOCALE_FOLDERS)}")

    load_config()
    client = ASCClient(dry_run=args.dry_run)
    app_id = find_app_id(client, json.loads(METADATA_PATH.read_text())["_meta"]["bundle_id"])
    version_id, state = find_version(client, app_id, args.version, args.dry_run)
    print(f"Version {args.version} ({state})\n")
    loc_ids = {l["attributes"]["locale"]: l["id"] for l in client.get(
        f"appStoreVersions/{version_id}/appStoreVersionLocalizations", params={"limit": 50})["data"]}
    lib_id = client.get(f"apps/{app_id}/assetLibrary")["data"]["id"]

    # what each slot should show: the slides, each mapped to the file that actually goes up (its pixel twin, if any)
    plan, skipped = [], []      # plan: (locale, group, placement type, [files to place], existing placements, action)
    for name in sorted(args.sets):
        folder_name, size, slots = SETS[name]
        twins = SamePicture()
        for locale in args.locales or list(LOCALE_FOLDERS):
            folder = args.root / folder_name / LOCALE_FOLDERS[locale]
            if not folder.is_dir():
                skipped.append(f"{locale} {name}: no folder {folder.relative_to(args.root)}")
                continue
            if locale not in loc_ids:
                skipped.append(f"{locale} {name}: no {locale} localization in {args.version}")
                continue
            files = [twins.canonical(p) for p in slides(folder, size)]
            for group, placement_type in slots:
                existing = placements_in(client, loc_ids[locale], group)
                same = [(p["fileName"], p["fileSize"]) for p in existing] == [key(f) for f in files]
                plan.append((locale, group, placement_type, files, existing,
                             "same" if same else ("replace" if existing else "new")))

    uploads = sorted({f for p in plan if p[5] != "same" for f in p[3] if key(f) not in kept(p[4], p[3])})
    to_upload, library = [], {}
    for f in uploads:
        image_id, ref_name = find_library_image(client, lib_id, f)
        if image_id:
            library[f] = image_id
        else:
            to_upload.append((f, ref_name))

    for locale, group, _, files, existing, action in plan:
        borrowed = [f for f in files if f.parent.name != LOCALE_FOLDERS[locale]]
        what = {"same": "up to date, left alone",
                "new": f"{len(files)} slides",
                "replace": f"replace {', '.join(f.stem[-2:] for f in files if key(f) not in kept(existing, files)) or 'none'}"
                           f"; {len(kept(existing, files))} of {len(files)} slides stay"}[action]
        if action != "same" and borrowed:
            what += f" ({len(borrowed)} of them {borrowed[0].parent.name}'s, the same pictures)"
        print(f"  {locale:8} {group:38} {what}")
    for s in skipped:
        print(f"  skip     {s}")
    work = [p for p in plan if p[5] != "same"]
    print(f"\n{len(to_upload)} image(s) to upload ({sum(f.stat().st_size for f, _ in to_upload) / 1e6:.0f} MB), "
          f"{len(library)} already in the library; {len(work)} slot(s) to fill.")
    if not work:
        print("Nothing to change.")
        return
    if args.dry_run:
        print("Dry run: nothing changed.")
        return
    if not args.yes and input(f"\nUpload and place them in {args.version}? [y/N] ").strip().lower() != "y":
        print("Nothing changed.")
        return

    print("\nUploading")
    fresh = {}
    for n, (f, ref_name) in enumerate(to_upload, 1):
        library[f] = upload_library_image(client, lib_id, f, ref_name)
        fresh[library[f]] = ref_name
        print(f"  {n}/{len(to_upload)} {f.parent.name}/{f.name}" + (f" as {ref_name}" if ref_name != f.name else ""))
    print("Waiting for App Store Connect to process them…")
    wait_until_processed(client, fresh)

    print("\nPlacing")
    for locale, group, placement_type, files, existing, action in work:
        stay = kept(existing, files)
        for p in existing:   # this version's placements only; their images stay in the library
            if p["id"] not in stay.values():
                client.delete(f"appAssetLibraryPlacements/{p['id']}")
        ids = [stay.get(key(f)) or create_placement(client, loc_ids[locale], library[f], group, placement_type) for f in files]
        order_placements(client, loc_ids[locale], group, ids)
        print(f"  {locale:8} {group:38} {len(ids) - len(stay)} placed, {len(stay)} kept, in order")
    print("\nDone.")


if __name__ == "__main__":
    main()
