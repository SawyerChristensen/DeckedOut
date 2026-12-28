#!/usr/bin/env python3
"""Rounds the card backs' corners to match the fronts: cuts `CardFace`'s outline (a continuous
rounded rectangle, its corners 10% of the width) into the alpha of every PNG under
`DeckedOut MessagesExtension/Assets.xcassets/cardBacks`, the `…Base` backs and countries included,
and under `Unreleased.xcassets/cardBacks`, the decks held back.
The backs are PocketPoker's, which rounds its own with the same script.

With the corners in the art, every back is card-shaped wherever it's drawn — the tables, the fans,
the opponents' hands, the transcripts, the theme wheel — without each view clipping it.

Safe to run again, and to run after adding or re-exporting a back: a pixel keeps the lower of its
own alpha and the outline's, so a back that's already round comes out unchanged.

    python3 scripts/round_card_backs.py [--dry-run]
"""
import argparse, glob, os, subprocess, tempfile
from PIL import Image, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
EXTENSION = os.path.join(HERE, "..", "DeckedOut MessagesExtension")
CATALOGS = [os.path.join(EXTENSION, name, "cardBacks") for name in ("Assets.xcassets", "Unreleased.xcassets")]


def outline_mask(size, cache, workdir):
    """The outline at `size`, drawn by SwiftUI (see card_outline_mask.swift)."""
    if size not in cache:
        path = os.path.join(workdir, "mask_%dx%d.png" % size)
        subprocess.run(["swift", os.path.join(HERE, "card_outline_mask.swift"), str(size[0]), str(size[1]), path],
                       check=True)
        cache[size] = Image.open(path).convert("L")
    return cache[size]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dry-run", action="store_true", help="list what would change without writing")
    args = parser.parse_args()

    masks = {}
    changed = 0
    with tempfile.TemporaryDirectory() as workdir:
        for path in sorted(path for catalog in CATALOGS for path in glob.glob(os.path.join(catalog, "**", "*.png"), recursive=True)):
            back = Image.open(path)
            icc = back.info.get("icc_profile")
            rgba = back.convert("RGBA")
            alpha = rgba.getchannel("A")
            rounded = ImageChops.darker(alpha, outline_mask(rgba.size, masks, workdir))
            if rounded.tobytes() == alpha.tobytes():
                continue
            changed += 1
            print(os.path.relpath(path, EXTENSION))
            if not args.dry_run:
                rgba.putalpha(rounded)
                rgba.save(path, optimize=True, **({"icc_profile": icc} if icc else {}))
    print("%d back%s %s" % (changed, "" if changed == 1 else "s", "to round" if args.dry_run else "rounded"))


if __name__ == "__main__":
    main()
