"""Build the Steam Workshop folder for this mod.

Copies the mod into Zomboid/Workshop/LeaveTheTVOn, where the game's Workshop
screen uploads from, and writes workshop.txt with README.md converted to
Steam's BBCode as the description. The title, tags and visibility already in
workshop.txt are kept, because the game's upload screen saves changes there.

Nothing is uploaded. Run it from anywhere, then upload from the game:

    python tools/build_workshop.py
"""

import argparse
import re
import shutil
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MOD_ID = "LeaveTheTVOn"
# Without this ID the game would create a second Workshop item.
WORKSHOP_ID = "3866137762"
GITHUB_FILES = "https://github.com/KillerDom1123/Leave-The-TV-ON/blob/main/"
DEFAULTS = {"title": "Leave the TV On", "tags": "Build 42;QoL", "visibility": "private"}

# Limits enforced by the game (SteamWorkshopItem) or by Steam.
PREVIEW_SIZES = {(256, 256), (512, 512)}
PREVIEW_MAX_BYTES = 1_024_000
DESCRIPTION_MAX_BYTES = 8000


def inline_to_bbcode(text: str) -> str:
    """Convert bold text and links. Links to files in the repository go to GitHub."""

    def link(match: re.Match) -> str:
        label, target = match.groups()
        if "://" not in target:
            target = GITHUB_FILES + target
        return f"[url={target}]{label}[/url]"

    text = re.sub(r"\*\*(.+?)\*\*", r"[b]\1[/b]", text)
    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, text)


def table_to_bbcode(rows: list[str]) -> list[str]:
    """Convert the lines of a Markdown table, the second being its separator."""
    out = ["[table]"]
    for number, row in enumerate(rows):
        if number == 1:
            continue
        tag = "th" if number == 0 else "td"
        cells = [cell.strip() for cell in row.strip("|").split("|")]
        out += ["[tr]", *(f"[{tag}]{inline_to_bbcode(cell)}[/{tag}]" for cell in cells), "[/tr]"]
    return [*out, "[/table]"]


def readme_to_bbcode(markdown: str) -> str:
    """Convert the Markdown used in README.md to Steam's BBCode.

    The title is dropped because Steam shows the item's own, and images are
    dropped because Steam cannot load them from the repository.
    """
    out: list[str] = []
    for block in re.split(r"\n{2,}", markdown.strip()):
        lines = block.split("\n")
        if block.startswith(("# ", "![")):
            continue
        if block.startswith("## "):
            out.append(f"[h1]{block[3:]}[/h1]")
        elif block.startswith("|"):
            out.append("\n".join(table_to_bbcode(lines)))
        elif all(line.startswith("- ") for line in lines):
            items = [f"[*]{inline_to_bbcode(line[2:])}" for line in lines]
            out.append("\n".join(["[list]", *items, "[/list]"]))
        elif all(re.match(r"\d+\. ", line) for line in lines):
            items = [f"[*]{inline_to_bbcode(line.split('. ', 1)[1])}" for line in lines]
            out.append("\n".join(["[olist]", *items, "[/olist]"]))
        else:
            out.append(inline_to_bbcode(block))
    return "\n\n".join(out).replace("[/h1]\n\n", "[/h1]\n")


def read_settings(path: Path) -> dict[str, str]:
    """Read the single-line settings from workshop.txt, or the defaults without one."""
    settings = dict(DEFAULTS)
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            key, separator, value = line.partition("=")
            if separator and key in (*DEFAULTS, "id"):
                settings[key] = value.strip()
    return settings


def check_preview(path: Path) -> None:
    """Stop if the game would reject the preview image."""
    header = path.read_bytes()[:24]
    if header[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit(f"{path} is not a PNG")
    size = struct.unpack(">II", header[16:24])
    if size not in PREVIEW_SIZES or path.stat().st_size > PREVIEW_MAX_BYTES:
        sys.exit(f"{path} must be 256x256 or 512x512 and at most {PREVIEW_MAX_BYTES} bytes")


def build(item: Path) -> None:
    """Write the Workshop item. Everything is checked before a file is changed."""
    poster = REPO / "42" / "poster.png"
    check_preview(poster)

    description = readme_to_bbcode((REPO / "README.md").read_text(encoding="utf-8"))
    length = len(description.encode("utf-8"))
    if length > DESCRIPTION_MAX_BYTES:
        sys.exit(f"The description is {length} bytes; Steam allows {DESCRIPTION_MAX_BYTES}")

    settings_file = item / "workshop.txt"
    settings = read_settings(settings_file)
    if settings.get("id", WORKSHOP_ID) != WORKSHOP_ID:
        sys.exit(f"{settings_file} is for item {settings['id']}, not {WORKSHOP_ID}")

    target = item / "Contents" / "mods" / MOD_ID
    if target.exists():
        shutil.rmtree(target)
    shutil.copytree(REPO / "42", target / "42")
    shutil.copy2(REPO / "LICENSE", target)
    shutil.copy2(poster, item / "preview.png")

    lines = [
        "version=1",
        f"id={WORKSHOP_ID}",
        f"title={settings['title']}",
        *(f"description={line}" for line in description.split("\n")),
        f"tags={settings['tags']}",
        f"visibility={settings['visibility']}",
    ]
    settings_file.write_text("\n".join(lines) + "\n", encoding="utf-8")

    version = re.search(r"^modversion=(.+)$", (REPO / "42" / "mod.info").read_text(encoding="utf-8"), re.M)
    print(f"Built {settings['title']} {version[1] if version else ''} in {item}")
    print(f"Description: {length} of {DESCRIPTION_MAX_BYTES} bytes")
    print(f"Tags: {settings['tags']}")
    print(f"Visibility: {settings['visibility']}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument(
        "--item",
        type=Path,
        default=REPO.parents[1] / "Workshop" / MOD_ID,
        help="Workshop item folder (default: %(default)s)",
    )
    build(parser.parse_args().item)


if __name__ == "__main__":
    main()
