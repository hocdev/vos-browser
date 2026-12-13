#!/usr/bin/env python3
"""Replace user-facing 'Chromium' UI strings with 'VOS Browser' / 'Trình duyệt VOS'
while preserving XML structure, message IDs, URLs, and BSD copyright/credits."""

import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

SKIP_IDS = {
    "IDS_ABOUT_VERSION_COPYRIGHT",
    "IDS_ABOUT_VERSION_LICENSE",
    "IDS_ABOUT_VERSION_LICENSE_CHROMIUM",
    "IDS_VERSION_UI_LICENSE",
    "IDS_SETTINGS_ABOUT_PAGE_BROWSER_LICENSE",
}

PRESERVE_PATTERNS = (
    re.compile(r"The Chromium Authors", re.I),
    re.compile(r"Tác giả Chromium", re.I),
    re.compile(r"Chromium open[- ]source", re.I),
    re.compile(r"mã nguồn mở Chromium", re.I),
    re.compile(r"Chromium\s*OS", re.I),
    re.compile(r"chromium\.org", re.I),
    re.compile(r"Copyright", re.I),
)

# Match standalone "Chromium" not part of a URL/identifier/compound like ChromiumOS.
CHROMIUM_WORD = re.compile(r"(?<![A-Za-z0-9_./-])Chromium(?![A-Za-z0-9_./-])")


def should_skip_text(text: str) -> bool:
    return any(p.search(text) for p in PRESERVE_PATTERNS)


def replace_in_text(text: str, replacement: str) -> tuple[str, int]:
    if not text or "Chromium" not in text or should_skip_text(text):
        return text, 0
    return CHROMIUM_WORD.subn(replacement, text)


def rewrite_xml_file(path: Path, tag_name: str, replacement: str) -> int:
    if not path.is_file():
        return 0
    raw = path.read_text(encoding="utf-8")
    # Preserve exact XML formatting by rewriting only inside <message ...>...</message>
    # or <translation ...>...</translation> blocks.
    block_re = re.compile(
        rf"(<{tag_name}\b([^>]*)>)(.*?)(</{tag_name}>)",
        re.DOTALL,
    )
    tag_split_re = re.compile(r"(<[^>]+>)")
    name_re = re.compile(r'\bname="([^"]+)"')
    total_changes = 0

    def rewrite_block(match: re.Match) -> str:
        nonlocal total_changes
        open_tag, attrs, body, close_tag = match.groups()
        name_m = name_re.search(attrs)
        if name_m and name_m.group(1) in SKIP_IDS:
            return match.group(0)
        if "Chromium" not in body or should_skip_text(body):
            return match.group(0)

        parts = tag_split_re.split(body)
        changed = False
        for i, part in enumerate(parts):
            if part.startswith("<"):
                continue
            new_part, n = replace_in_text(part, replacement)
            if n:
                parts[i] = new_part
                total_changes += n
                changed = True
        if not changed:
            return match.group(0)
        return open_tag + "".join(parts) + close_tag

    updated = block_re.sub(rewrite_block, raw)
    if total_changes:
        # Validate well-formed XML before writing back (wrap bare .grdp fragments).
        check_xml = updated
        stripped = updated.lstrip()
        if path.suffix == ".grdp" and not stripped.startswith(("<?xml", "<grit-part")):
            check_xml = f"<grit-part>{updated}</grit-part>"
        ET.fromstring(check_xml)
        path.write_text(updated, encoding="utf-8", newline="\n")
    return total_changes


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(f"Usage: {sys.argv[0]} <chromium_src_dir>")
    src = Path(sys.argv[1])

    targets: list[tuple[Path, str, str]] = [
        (src / "chrome/app/chromium_strings.grd", "message", "VOS Browser"),
        (src / "components/components_chromium_strings.grd", "message", "VOS Browser"),
        (src / "chrome/app/resources/chromium_strings_vi.xtb", "translation", "Trình duyệt VOS"),
        (src / "components/strings/components_chromium_strings_vi.xtb", "translation", "Trình duyệt VOS"),
    ]
    for grdp in sorted((src / "chrome/app").glob("*chromium_strings*.grdp")):
        targets.append((grdp, "message", "VOS Browser"))

    grand_total = 0
    for path, tag, repl in targets:
        n = rewrite_xml_file(path, tag, repl)
        if n:
            print(f"Rebranded {n:4d} strings in {path.relative_to(src)}")
            grand_total += n
    print(f"Total VOS Browser string replacements: {grand_total}")


if __name__ == "__main__":
    main()
