#!/usr/bin/env python3
"""Keep the download links on the newest successfully published preview."""
import argparse
import pathlib
import re

root = pathlib.Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("version")
args = parser.parse_args()
if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
    parser.error("Expected a semantic version")
url = "https://github.com/itcontrolcz/termich/releases/tag/v" + args.version
p = root / "README.md"
text, count = re.subn(r"(\[(?:Download the app ZIP|Latest macOS preview)\]\()https://github\.com/itcontrolcz/termich/releases/tag/v\d+\.\d+\.\d+(\))",
                      lambda m: m[1] + url + m[2], p.read_text())
if count != 2:
    raise SystemExit("Expected two canonical README download links")
p.write_text(text)
p = root / "README.txt"
text, count = re.subn(r"^Download the macOS ZIP(?: from GitHub Releases, or install through Homebrew\.|: https://github\.com/itcontrolcz/termich/releases/tag/v\d+\.\d+\.\d+)$",
                      "Download the macOS ZIP: " + url, p.read_text(), flags=re.MULTILINE)
if count != 1:
    raise SystemExit("Expected one canonical plain-text download link")
p.write_text(text)
print("Download links point to published version", args.version)
