#!/usr/bin/env python3
"""Repair the remote cache of Custom Shaders Patch for No Hesi.

CSP stores downloaded assets in cache/remote_assets/<name>, where <name> is
the first 12 bytes of the SHA-256 of the URL in urlsafe base64 without
padding. Downloads can end up written as all zero bytes: the No Hesi UI then
draws nothing (its shaders, fonts and icons are broken) and traffic fails.
This script:

  * finds files that are all zeros in cache/remote_assets and
    cache/remote_models and deletes the corrupt entries so CSP downloads
    them again;
  * puts back the No Hesi UI files (shaders, fonts, icons) from the official
    CDN when they are missing or corrupt.

Usage: nh_repair.py --game PATH [--quick] [--check] [--quiet]
Exit code: 0 clean or repaired, 1 still broken, 2 usage error.
"""
import argparse
import base64
import hashlib
import json
import os
import shutil
import sys
import tempfile
import urllib.error
import urllib.request
import zipfile

CDN = "https://cdn.nohesi.gg"
SHADERS_URL = CDN + "/scripts/dev/shaders_minimal.zip"
NEWUI_URL = CDN + "/misc/NewUIWholeAssets.zip"

# Files that must exist in a cache folder and how to validate them.
CRITICAL = [
    (SHADERS_URL, {"shaders_minimal.json": "json"}),
    (NEWUI_URL, {
        "fonts/InterTight.ttf": "font",
        "fonts/Roboto.ttf": "font",
        "fonts/EurostileExtendedBlack.ttf": "font",
        "fonts/RobotoFlex.ttf": "font",
        "assets/speedometer/ArcGradient.png": "png",
        "assets/rank_icons.zip": "zip",
    }),
]

QUIET = False


def info(msg):
    if not QUIET:
        print("[nh_repair] " + msg)


def error(msg):
    print("[nh_repair] error: " + msg, file=sys.stderr)


def cache_dir_for(url):
    digest = hashlib.sha256(url.encode("utf-8")).digest()
    return base64.urlsafe_b64encode(digest[:12]).decode("ascii").rstrip("=")


def is_all_zero(path):
    """True if path is a non-empty file made only of 0x00 bytes."""
    try:
        size = os.path.getsize(path)
        if size <= 0:
            return False
        with open(path, "rb") as f:
            while True:
                chunk = f.read(1 << 20)
                if not chunk:
                    return True
                if chunk.count(0) != len(chunk):
                    return False
    except OSError:
        return False


def valid_file(path, kind):
    try:
        size = os.path.getsize(path)
    except OSError:
        return False
    if size <= 0 or is_all_zero(path):
        return False
    if kind == "raw":
        return True
    try:
        with open(path, "rb") as f:
            head = f.read(4096)
    except OSError:
        return False
    if kind == "json":
        try:
            with open(path, "r", encoding="utf-8-sig") as f:
                data = json.load(f)
            return bool(data)
        except (OSError, ValueError):
            return False
    if kind == "font":
        return size > 1000 and head[:4] in (
            b"\x00\x01\x00\x00", b"OTTO", b"true", b"ttcf", b"wOFF")
    if kind == "png":
        return head.startswith(b"\x89PNG\r\n\x1a\n")
    if kind == "zip":
        return zipfile.is_zipfile(path)
    return True


def download(url, dest):
    req = urllib.request.Request(url, headers={"User-Agent": "nh_repair/1"})
    with urllib.request.urlopen(req, timeout=120) as r, open(dest, "wb") as f:
        shutil.copyfileobj(r, f)
    return os.path.getsize(dest)


def open_zip(path):
    """Open a ZIP file even when Python has no cp437 codec."""
    try:
        import codecs
        codecs.lookup("cp437")
        enc = None
    except LookupError:
        enc = "latin_1"
    return zipfile.ZipFile(path, metadata_encoding=enc)


def extract_zip(zpath, dest):
    """Extract files of the zip into dest, replacing old ones atomically."""
    with open_zip(zpath) as z:
        for zi in z.infolist():
            if zi.is_dir():
                continue
            rel = zi.filename.replace("\\", "/")
            parts = [p for p in rel.split("/") if p not in ("", ".")]
            if not parts or ".." in parts:
                continue
            target = os.path.join(dest, *parts)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            tmp = target + ".nh-new"
            with z.open(zi) as src, open(tmp, "wb") as out:
                shutil.copyfileobj(src, out)
            os.replace(tmp, target)


def ensure_asset(cache_root, url, checks, check_only):
    """Return True when every expected file is valid (or was repaired)."""
    folder = cache_dir_for(url)
    dest = os.path.join(cache_root, "remote_assets", folder)
    missing = [rel for rel, kind in checks.items()
               if not valid_file(os.path.join(dest, rel), kind)]
    if not missing:
        return True
    if check_only:
        info("UI assets missing or corrupt in %s: %s" % (folder, ", ".join(missing)))
        return False
    info("downloading %s again (missing or corrupt: %s)" % (url, ", ".join(missing)))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    tmpdir = tempfile.mkdtemp(prefix="nh_repair_")
    try:
        zpath = os.path.join(tmpdir, "asset.zip")
        try:
            size = download(url, zpath)
        except (urllib.error.URLError, OSError) as e:
            error("download failed: %s (%s)" % (url, e))
            return False
        if size <= 0 or not zipfile.is_zipfile(zpath):
            error("invalid download: %s" % url)
            return False
        try:
            extract_zip(zpath, dest)
        except (zipfile.BadZipFile, OSError) as e:
            error("extraction failed: %s (%s)" % (url, e))
            return False
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)
    still = [rel for rel, kind in checks.items()
             if not valid_file(os.path.join(dest, rel), kind)]
    if still:
        error("files still not valid in %s: %s" % (folder, ", ".join(still)))
        return False
    info("restored %s in %s" % (folder, ", ".join(sorted(checks))))
    return True


def scan_corrupt(cache_root, check_only):
    """Find (and delete) entries with all-zero files. Return count."""
    bad = []
    for sub in ("remote_assets", "remote_models"):
        root = os.path.join(cache_root, sub)
        if not os.path.isdir(root):
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            for name in filenames:
                path = os.path.join(dirpath, name)
                if not is_all_zero(path):
                    continue
                rel = os.path.relpath(path, root)
                top = rel.split(os.sep)[0]
                entry = (sub, top)
                if entry not in bad:
                    bad.append(entry)
    for sub, top in bad:
        entry = os.path.join(cache_root, sub, top)
        if check_only:
            continue
        try:
            if os.path.isdir(entry) and not os.path.islink(entry):
                shutil.rmtree(entry)
            else:
                os.remove(entry)
            info("removed from cache: %s/%s" % (sub, top))
        except OSError as e:
            error("could not remove %s: %s" % (entry, e))
            return -1
    return len(bad)


def main():
    global QUIET
    p = argparse.ArgumentParser(description="Repair the CSP cache for No Hesi.")
    p.add_argument("--game", required=True, help="Assetto Corsa folder")
    p.add_argument("--quick", action="store_true",
                   help="only the No Hesi UI assets (used at every start)")
    p.add_argument("--check", action="store_true",
                   help="check only, change nothing")
    p.add_argument("--quiet", action="store_true",
                   help="print errors and repairs only")
    a = p.parse_args()
    QUIET = a.quiet

    cache_root = os.path.join(a.game, "cache")
    if not os.path.isdir(cache_root):
        error("cache not found: %s" % cache_root)
        return 2

    ok = True
    if not a.quick:
        n = scan_corrupt(cache_root, a.check)
        if n < 0:
            ok = False
        elif n:
            if a.check:
                info("%d corrupt entries (all-zero files) in cache" % n)
                ok = False
            else:
                info("%d corrupt entries removed from cache" % n)
    for url, checks in CRITICAL:
        if not ensure_asset(cache_root, url, checks, a.check):
            ok = False
    if ok and not a.quiet:
        info("cache is ok" if a.check else "all clear")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
