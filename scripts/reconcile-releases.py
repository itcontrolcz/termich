#!/usr/bin/env python3
"""Reconcile tagged Termich releases using verified, already-built archives."""
import argparse
import hashlib
import json
import os
import pathlib
import plistlib
import re
import subprocess
import tempfile
import time
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TAG = re.compile(r"v(\d+)\.(\d+)\.(\d+)$")

def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)

def pages(text):
    result = []
    decoder = json.JSONDecoder()
    while text.strip():
        page, end = decoder.raw_decode(text.lstrip())
        result.extend(page)
        text = text.lstrip()[end:]
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", default=os.environ.get("GITHUB_REPOSITORY", "itcontrolcz/termich"))
    parser.add_argument("--releases-json", type=pathlib.Path)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repository):
        parser.error("Invalid repository")
    if args.releases_json and args.apply:
        parser.error("--apply must read live GitHub release state")
    raw = args.releases_json.read_text() if args.releases_json else subprocess.check_output(
        ["gh", "api", "--paginate", f"repos/{args.repository}/releases?per_page=100"], text=True)
    releases = {r["tag_name"]: r for r in pages(raw)}
    tags = sorted((t for t in git("tag", "--list", "v*").decode().splitlines() if TAG.fullmatch(t)),
                  key=lambda t: tuple(map(int, TAG.fullmatch(t).groups())))
    tracked = set(git("ls-files").decode().splitlines())
    plans = []
    def source(tag, name, optional=False):
        path = f"release-assets/{tag}/{name}"
        if path in tracked and (ROOT / path).is_file():
            return (ROOT / path).read_bytes()
        found = subprocess.run(["git", "show", f"{tag}:{path}"], cwd=ROOT, capture_output=True)
        if found.returncode == 0:
            return found.stdout
        if optional:
            return None
        raise RuntimeError(f"Missing archived asset: {tag}/{name}")
    # Validate every version before making any external changes.
    with tempfile.TemporaryDirectory(prefix="termich-release-reconcile-") as temporary:
        directory = pathlib.Path(temporary)
        for tag in tags:
            version = tag[1:]
            folder = directory / tag
            folder.mkdir()
            notes = ROOT / "docs/releases" / f"{tag}.md"
            if not notes.is_file() or not notes.read_text().strip():
                raise RuntimeError(f"Missing release notes: {tag}")
            archive_name = f"Termich-{version}-macOS-arm64.zip"
            checksums = source(tag, "SHA256SUMS.txt")
            archive = source(tag, archive_name)
            digest = hashlib.sha256(archive).hexdigest()
            checksum_rows = {line.split()[-1].lstrip("*"): line.split()[0]
                             for line in checksums.decode().splitlines() if line.strip()}
            if checksum_rows.get(archive_name) != digest:
                raise RuntimeError(f"Archive checksum mismatch: {tag}")
            archive_path = folder / archive_name
            archive_path.write_bytes(archive)
            with zipfile.ZipFile(archive_path) as bundle:
                candidates = [p for p in bundle.namelist() if len(pathlib.PurePosixPath(p).parts) == 3
                              and p.endswith(".app/Contents/Info.plist")]
                if len(candidates) != 1:
                    raise RuntimeError(f"Ambiguous app archive: {tag}")
                info = plistlib.loads(bundle.read(candidates[0]))
            if info.get("CFBundleShortVersionString") != version:
                raise RuntimeError(f"Wrong application version in {tag}")
            assets = {archive_name: archive_path, "SHA256SUMS.txt": folder / "SHA256SUMS.txt"}
            assets["SHA256SUMS.txt"].write_bytes(checksums)
            signature = source(tag, archive_name + ".sig", optional=True)
            if signature is not None:
                public_key = info.get("SUPublicEDKey")
                if not public_key:
                    raise RuntimeError(f"Signed archive lacks update public key: {tag}")
                subprocess.run(["python3", str(ROOT / "scripts/verify-update.py"), public_key,
                                signature.decode().strip(), str(archive_path)], check=True, stdout=subprocess.DEVNULL)
                path = folder / (archive_name + ".sig")
                path.write_bytes(signature)
                assets[path.name] = path
            release = releases.get(tag)
            current = {a["name"]: a for a in release["assets"]} if release else {}
            missing = []
            for name, path in assets.items():
                if name not in current:
                    missing.append(path)
                elif current[name].get("digest") != "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest():
                    raise RuntimeError(f"Existing GitHub asset differs from the verified archive: {tag}/{name}")
            changed_notes = release is not None and release.get("body", "").replace("\r\n", "\n").strip() != notes.read_text().strip()
            draft = bool(release and release.get("draft"))
            plans.append((tag, notes, release is None, changed_notes, missing, draft))
            if release is None or changed_notes or missing or draft:
                print(f"{tag}: create={release is None}, notes={changed_notes}, assets={[p.name for p in missing]}", flush=True)
        print(f"Validated {len(tags)} tagged application archives; missing releases: {sum(p[2] for p in plans)}", flush=True)
        if not args.apply:
            return
        def publish(command):
            subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
            # Keep bulk backfills below GitHub's content-generation rate limits.
            time.sleep(1)
        for tag, notes, create, changed_notes, assets, draft in plans:
            base = ["gh", "release"]
            if create:
                publish(base + ["create", tag, "--repo", args.repository, "--verify-tag", "--draft", "--prerelease",
                                "--latest=false", "--title", f"Termich {tag[1:]} — macOS Preview",
                                "--notes-file", str(notes)])
            elif changed_notes:
                publish(base + ["edit", tag, "--repo", args.repository, "--notes-file", str(notes)])
            if assets:
                publish(base + ["upload", tag, "--repo", args.repository, *map(str, assets)])
            if create or draft:
                publish(base + ["edit", tag, "--repo", args.repository, "--draft=false", "--prerelease", "--latest=false"])
        print("All tagged versions have public release notes and verified downloadable assets.", flush=True)

if __name__ == "__main__":
    main()
