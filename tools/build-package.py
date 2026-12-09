#!/usr/bin/env python3
"""Build the complete, self-contained S7R-d theme pack zip.

    python3 tools/build-package.py --out dist \
        [--wallpapers DIR]   # extra wallpaper JPGs (e.g. the portrait set from Wallpaper-Source)
        [--lively ZIP]       # finished Lively package -> Animated/S7Rd-Lively.zip
        [--base DIR]         # an older unpacked pack: its assets are kept (icons, cursors, wallpapers ...)

Everything tracked in git is copied. Missing assets are generated: the 3D icon set, the OEM
logo and account picture (Icon-Source) and the static cursors (Cursor-Source). Assets in
--base win over generated ones, so an existing hand-made set is never replaced.
Finally SHA256SUMS.txt is rebuilt in the installer's format and the zip is written.
"""
import argparse, hashlib, os, shutil, subprocess, sys, tempfile, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION = '8.3.2'
NAME = 'S7R-d-Theme-Pack-v' + VERSION
ASSET_DIRS = ('Wallpapers', 'Sounds', 'Icons', 'Cursors', 'Branding', 'AccountPicture')
TEXT_CRLF = ('.ps1', '.cmd', '.txt')


def git_files():
    out = subprocess.check_output(['git', '-C', ROOT, 'ls-files', '-z']).decode()
    return [f for f in out.split('\0') if f and f != '.gitattributes' and not f.startswith('tools/')]


def copy_tree_missing(src, dst):
    """Copy src into dst, never overwriting files that already exist."""
    for base, _, files in os.walk(src):
        rel = os.path.relpath(base, src)
        for f in files:
            d = os.path.join(dst, rel, f)
            if not os.path.exists(d):
                os.makedirs(os.path.dirname(d), exist_ok=True)
                shutil.copy2(os.path.join(base, f), d)


def crlf(path):
    b = open(path, 'rb').read()
    n = b.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    if n != b:
        open(path, 'wb').write(n)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default='dist')
    ap.add_argument('--wallpapers')
    ap.add_argument('--lively')
    ap.add_argument('--base')
    a = ap.parse_args()

    stage_root = tempfile.mkdtemp(prefix='s7rd-pkg-')
    stage = os.path.join(stage_root, NAME)
    os.makedirs(stage)

    # 1. an older pack first (its assets take priority over generated ones)
    if a.base:
        for d in ASSET_DIRS:
            if os.path.isdir(os.path.join(a.base, d)):
                copy_tree_missing(os.path.join(a.base, d), os.path.join(stage, d))
    # 2. repository files (scripts, launchers, sounds, animated cursors, sources, docs) - always newest
    for f in git_files():
        d = os.path.join(stage, f)
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copy2(os.path.join(ROOT, f), d)
    # 3. wallpapers
    if a.wallpapers:
        wd = os.path.join(stage, 'Wallpapers'); os.makedirs(wd, exist_ok=True)
        for f in sorted(os.listdir(a.wallpapers)):
            if f.lower().endswith(('.jpg', '.jpeg', '.png')) and f.startswith('S7Rd-'):
                shutil.copy2(os.path.join(a.wallpapers, f), os.path.join(wd, f))
    # 4. generated assets fill the gaps
    gen = tempfile.mkdtemp(prefix='s7rd-gen-')
    subprocess.check_call([sys.executable, os.path.join(ROOT, 'Icon-Source', 'make-s7rd-icons.py'), gen])
    subprocess.check_call([sys.executable, os.path.join(ROOT, 'Cursor-Source', 'make-s7rd-cursors.py'), gen])
    for d in ('Icons', 'Cursors', 'Branding', 'AccountPicture'):
        copy_tree_missing(os.path.join(gen, d), os.path.join(stage, d))
    shutil.rmtree(gen, ignore_errors=True)
    # 5. Lively package
    if a.lively:
        os.makedirs(os.path.join(stage, 'Animated'), exist_ok=True)
        shutil.copy2(a.lively, os.path.join(stage, 'Animated', 'S7Rd-Lively.zip'))
    # 6. Windows line endings for scripts and text files
    for base, _, files in os.walk(stage):
        for f in files:
            if f.lower().endswith(TEXT_CRLF):
                crlf(os.path.join(base, f))
    # 7. manifest in the installer's format: "<SHA256 upper>  <relative\path>"
    lines = []
    for d in ASSET_DIRS:
        p = os.path.join(stage, d)
        for base, _, files in sorted(os.walk(p)):
            for f in sorted(files):
                full = os.path.join(base, f)
                h = hashlib.sha256(open(full, 'rb').read()).hexdigest().upper()
                lines.append('%s  %s' % (h, os.path.relpath(full, stage).replace('/', '\\')))
    with open(os.path.join(stage, 'SHA256SUMS.txt'), 'w', newline='\r\n') as fh:
        fh.write('\n'.join(lines) + '\n')
    # 8. zip
    os.makedirs(a.out, exist_ok=True)
    zpath = os.path.abspath(os.path.join(a.out, NAME + '.zip'))
    with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for base, _, files in sorted(os.walk(stage)):
            for f in sorted(files):
                full = os.path.join(base, f)
                ct = zipfile.ZIP_STORED if f.lower().endswith(('.jpg', '.png', '.zip')) else zipfile.ZIP_DEFLATED
                z.write(full, os.path.relpath(full, stage_root), compress_type=ct)
    counts = {d: sum(len(fs) for _, _, fs in os.walk(os.path.join(stage, d))) for d in ASSET_DIRS}
    print('built', zpath, '(%.1f MB)' % (os.path.getsize(zpath) / 1e6))
    print('assets:', ', '.join('%s %d' % kv for kv in counts.items()), '| manifest', len(lines))
    shutil.rmtree(stage_root, ignore_errors=True)


if __name__ == '__main__':
    main()
