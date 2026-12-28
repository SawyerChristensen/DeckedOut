#!/usr/bin/env python3
"""Copies the sources one game's pictures need into the build folder, with the few changes an off-screen picture
needs made in the copies. Used by run.sh; the repo's own files are only read.

usage: prepare.py <game folder name, e.g. Hearts> <folder to write to>

Every change names the text it replaces. If that text is no longer in the source (or is there a different number of
times), nothing is drawn: the change below has to be brought up to date first, so that a picture is never quietly of
something else.
"""
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
EXT = HERE.parents[2] / "DeckedOut MessagesExtension"
SHIMS = HERE.parent / "table-harness" / "src" / "Shims.swift"

# Shared files that are left out: the menu, and what reaches the store, iCloud, Game Center or the speakers. What
# the games call of these is in src/Stubs.swift and in the table harness's Shims.swift.
LEFT_OUT = {
    "Utility": {"GameCenterManager", "HapticManager", "PlayTracker", "TableSim", "WinCloud", "WinTracker"},
    "Themes": {"SharedEntitlements", "StoreManager"},
    "Views": {"MainMenuView"},
    "Views/Transcript": {"BubblePicture"},  # it draws every game
    "Views/ViewComponents": {"DeckPreview", "HandWipe", "MenuCardWheel", "MenuFlipCard", "MiddleCardTurn", "WheelTicker"},
}

# Another game's file that every table uses.
SHARED_BY_GAMES = ["Games/Cribbage/UI/CribbageViewComponents.swift"]

# (file, text, replacement, how many times the text is there)
CHANGES = [
    # The system's Liquid Glass button can't be drawn off screen: a plain disc of its size stands in.
    ("Views/WinScreenView.swift", ".buttonStyle(.glass)", ".buttonStyle(GlassStandIn())", 1),
    # A picture is of the rules once every section has come in.
    ("Views/RulesView.swift", "@State private var isShown = false", "@State private var isShown = true", 1),
    # The Mac has no fold: `--folded` draws an iPhone Duo's (src/Stage.swift).
    ("Views/ViewComponents/TableShape.swift", "guard #available(iOS 27.1, *) else { return nil }\n        return reservedRegions(kind: .division).map(\\.frame).first { $0.width > $0.height && $0.minY > 0 && $0.maxY < size.height }", "return Options.fold", 1),
    # A picture is of the hand once it has been dealt.
    ("Views/Transcript/TranscriptDeal.swift", "private var isDown: Bool { isDealt || isBubblePicture || reduceMotion }", "private var isDown: Bool { true }", 1),
]


class Missing(Exception):
    pass


def replaced(text, old, new, count, name):
    found = text.count(old)
    if found != count:
        raise Missing(f'{name}: expected {count} of "{old.strip()}", found {found}. The source has changed: '
                      f'bring the change in docs/testing/render/prepare.py up to date.')
    return text.replace(old, new)


DECLARATION = re.compile(r"^(?:@\w+ )*(?:final |indirect )*(enum|struct|class|protocol|let|func|typealias|extension) (\w+)", re.M)


def declaration(text, start):
    """The top-level declaration that starts at `start`, to the end of its braces."""
    end_of_line = text.index("\n", start)
    if "{" not in text[start:end_of_line]:
        return text[start:end_of_line]
    return text[start:re.compile(r"^\}.*$", re.M).search(text, start).end()]


def names(text):
    """Every word of the code, without its comments and its plain strings."""
    text = re.sub(r"//.*", "", re.sub(r"/\*.*?\*/", "", text, flags=re.S))
    return set(re.findall(r"\b[A-Za-z_]\w*", re.sub(r'"(?:[^"\\\n(]|\\[^(])*"', "", text)))


def pieces(texts):
    """What the sources name of other games (the rules card asks Scopa for its target score, a seat's colours are
    shared): those declarations alone, so that another game being in the middle of an edit doesn't stop this one."""
    elsewhere = {}
    for path in sorted((EXT / "Games").rglob("*.swift")):
        if str(path.relative_to(EXT)) not in texts:
            text = path.read_text()
            for match in DECLARATION.finditer(text):
                elsewhere.setdefault(match[2], []).append((path, match[1], declaration(text, match.start())))
    known = {match[2] for text in texts.values() for match in DECLARATION.finditer(text) if match[1] != "extension"}
    found, unread = [], set().union(*(names(text) for text in texts.values()))
    while unread:
        wanted = [name for name in sorted(unread - known) if any(kind != "extension" for _, kind, _ in elsewhere.get(name, []))]
        known.update(wanted)
        unread = set()
        for name in wanted:
            for path, _, text in elsewhere[name]:
                found.append(f"// {path.relative_to(EXT)}\n{text}")
                unread |= names(text)
    return found


def main():
    game, out = sys.argv[1], pathlib.Path(sys.argv[2])
    sources = []
    for folder, left_out in LEFT_OUT.items():
        sources += [p for p in sorted((EXT / folder).glob("*.swift")) if p.stem not in left_out]
    sources += sorted((EXT / "Games" / game).rglob("*.swift"))
    sources += [EXT / p for p in SHARED_BY_GAMES if not p.startswith(f"Games/{game}/")]

    texts = {str(p.relative_to(EXT)): p.read_text() for p in sources}
    for name, old, new, count in CHANGES:
        texts[name] = replaced(texts[name], old, new, count, name)
    texts["Pieces.swift"] = "\n\n".join(["import SwiftUI"] + pieces(texts)) + "\n"
    # The table harness's stand-ins, less the one for CurrentTheme: the real one is compiled here.
    shims = SHIMS.read_text()
    start = shims.find("final class CurrentTheme {")
    if start < 0:
        raise Missing(f"{SHIMS.name}: its CurrentTheme isn't there to be left out")
    texts["Shims.swift"] = shims.replace(declaration(shims, start), "")

    # Every font written in place goes through `sizedFont`, which gives it the size an iPhone would (src/StandIns.swift).
    # A font handed over in a variable, `.font(labelFont)`, stays as it is.
    # VoiceOver's place and the way one text turns into the next can't be drawn off screen: they go to stand-ins too.
    texts = {name: re.sub(r"\.font\((?!\w+\))", ".sizedFont(", text).replace(".accessibilityFocused(", ".notFocused(")
             .replace(".contentTransition(", ".noContentTransition(") for name, text in texts.items()}

    # Only what changed is written, and what is no longer there is removed.
    kept = set()
    for name, text in texts.items():
        path = out / name
        kept.add(path)
        if not path.exists() or path.read_text() != text:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
    for path in out.rglob("*.swift"):
        if path not in kept:
            path.unlink()


if __name__ == "__main__":
    try:
        main()
    except (Missing, OSError) as problem:
        sys.exit(f"prepare.py: {problem}")
