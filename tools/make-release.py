# Qt RT SDK: packs a release into C:\handoff\qt-rt-<tag>: the widgets sdk, the gl sdk, host-x64, a source zip
# (patches, scripts, toolchain, tools, tests, kits, docs of D:\repo\qt-rt), the release notes and SHA256SUMS.
#   python -I make-release.py <tag>            e.g. 6.12.1-rt1 (notes: docs\release-notes-<tag>.md)
# Run tools\finish-sdk.py on both sdks first (it makes them relocatable); this stops if one is not.
# It also lists text files in the sdks that still name this server's folders, so a leftover gets noticed.
import hashlib, os, re, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SDKROOT = 'F:/qt-rt/sdk'
PARTS = ['qt6-arm32-static', 'qt6-arm32-static-gl', 'host-x64']
SERVER = re.compile(r'(?i)(?:F:[\\/]+qt-rt|D:[\\/]+repo[\\/]+qt-rt|D:[\\/]+qt-rt-build|F:[\\/]+cr[\\/])')
TEXT = ('.cmake', '.bat', '.pri', '.prf', '.prl', '.conf', '.pc', '.txt', '.json', '.in', '.cmd', '.py', '.md')
# server folders that are fine to leave: build notes, defaults that the environment overrides, qt's own records
EXPECTED = ('QT-RT-SOURCE.txt', 'QT-RT-PGO.txt', 'README-qt-rt.md', 'thumbv7a-windows-rt24.cmake',
            'qmake.conf', 'QtBuildInternalsExtra.cmake', '.prl', 'target_qt.conf')
SKIP_DIRS = {'.git', '__pycache__'}


def sha256(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def check_relocated(sdk):
    qt6 = os.path.join(sdk, 'lib', 'cmake', 'Qt6')
    problems = []
    if not os.path.isfile(os.path.join(qt6, 'qtrt', 'thumbv7a-windows-rt24.cmake')):
        problems.append('no lib/cmake/Qt6/qtrt/thumbv7a-windows-rt24.cmake')
    for f, bad in (('qt.toolchain.cmake', 'D:/repo'), ('Qt6Dependencies.cmake', 'F:/qt-rt/sdk')):
        if bad in open(os.path.join(qt6, f), encoding='utf-8').read():
            problems.append('%s still names %s' % (f, bad))
    for bat in os.listdir(os.path.join(sdk, 'bin')):
        if bat.endswith('.bat') and re.search(r'(?i)[A-Z]:\\[^"\s]*host-x64', open(os.path.join(sdk, 'bin', bat)).read()):
            problems.append('bin/%s names an absolute host-x64' % bat)
    return problems


def scan(sdk):
    hits = []
    for dp, dns, fns in os.walk(sdk):
        dns[:] = [d for d in dns if d not in SKIP_DIRS]
        for fn in fns:
            if not fn.lower().endswith(TEXT):
                continue
            p = os.path.join(dp, fn)
            try:
                t = open(p, encoding='utf-8', errors='replace').read()
            except OSError:
                continue
            if SERVER.search(t):
                hits.append(os.path.relpath(p, sdk).replace('\\', '/'))
    return hits


def add_tree(zf, root, arcroot, skip=()):
    n = 0
    for dp, dns, fns in os.walk(root):
        dns[:] = sorted(d for d in dns if d not in SKIP_DIRS and os.path.join(dp, d) not in skip)
        for fn in sorted(fns):
            p = os.path.join(dp, fn)
            zf.write(p, arcroot + '/' + os.path.relpath(p, root).replace('\\', '/'))
            n += 1
    return n


def main():
    tag = sys.argv[1]
    notes = os.path.join(REPO, 'docs', 'release-notes-%s.md' % tag)
    if not os.path.isfile(notes):
        sys.exit('no release notes: ' + notes)
    out = 'C:/handoff/qt-rt-' + tag
    if os.path.lexists(out):
        sys.exit('exists already: ' + out)
    for part in PARTS[:2]:
        problems = check_relocated(os.path.join(SDKROOT, part))
        if problems:
            sys.exit('%s is not relocatable (run tools\\finish-sdk.py): %s' % (part, '; '.join(problems)))
    for part in PARTS:
        hits = scan(os.path.join(SDKROOT, part))
        odd = [h for h in hits if not h.endswith(EXPECTED)]
        print('%-20s %d files name a server folder (%d expected, %d to look at)' % (part, len(hits), len(hits) - len(odd), len(odd)))
        for h in odd[:20]:
            print('    look at:', h)
    os.makedirs(out)
    zips = []
    for part in PARTS:
        z = os.path.join(out, '%s-%s.zip' % (part, tag))
        with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            n = add_tree(zf, os.path.join(SDKROOT, part), part)
        zips.append(z)
        print('%s: %d files, %.1f MB' % (os.path.basename(z), n, os.path.getsize(z) / 1048576))
    # the source zip: the repo without .git, kits' build outputs or local caches
    z = os.path.join(out, 'qt-rt-%s-source.zip' % tag)
    with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        n = add_tree(zf, REPO, 'qt-rt-' + tag)
    zips.append(z)
    print('%s: %d files, %.1f MB' % (os.path.basename(z), n, os.path.getsize(z) / 1048576))
    with open(notes, 'rb') as f:
        b = f.read()
    with open(os.path.join(out, 'RELEASE-NOTES.md'), 'wb') as f:
        f.write(b)
    # the publish scripts (double-click publish-release.cmd; not release files, so not in SHA256SUMS.txt)
    for s in ('publish-release.cmd', 'publish-release.ps1'):
        with open(os.path.join(REPO, 'release', s), 'rb') as f:
            b = f.read()
        if s.endswith('.cmd'):
            b = b.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        with open(os.path.join(out, s), 'wb') as f:
            f.write(b)
    for z in zips:
        with zipfile.ZipFile(z) as zf:
            bad = zf.testzip()
        if bad is not None:
            sys.exit('testzip failed: %s (%s)' % (z, bad))
    with open(os.path.join(out, 'SHA256SUMS.txt'), 'w', newline='\n') as f:
        for p in zips + [os.path.join(out, 'RELEASE-NOTES.md')]:
            f.write('%s  %s\n' % (sha256(p), os.path.basename(p)))
    print('release ->', out)


main()
