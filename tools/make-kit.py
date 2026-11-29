# Qt RT SDK: packs a device test kit from the test-app builds (scripts/build-tests.cmd output).
#   python -I make-kit.py <tests out dir> <kit name> [--force] [--profile]
#   --profile: profiling kit from the instrumented (QTRT_PGO=gen) cmake builds, scripts from kit-profile/
# e.g.  python -I make-kit.py F:/qt-rt/out/tests/lto qtrt-test-1
# -> F:/qt-rt/kits/<kit name>/ and C:/handoff/<kit name>.zip. Refuses when check-pe.py finds a problem
#    (use --force to pack anyway, e.g. for a kit that is meant to show the failure on the device).
import hashlib, os, shutil, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
READOBJ = 'F:/cr/rt24-cr/bin/llvm-readobj.exe'
DEVDLLS = 'F:/kodi-rt/results/stage0-run1/dlls'
APPS = [('gallery', 'gallery.exe'), ('probe', 'qtrt-probe.exe'), ('tour', 'qtrt-tour.exe')]
# qmake-only checks (scripts/build-tests.cmd builds them with qmake alone): VLC 3.0.24's Qt 6 setup
QMAKE_ONLY = [('vlcqt', 'qtrt-vlcqt.exe')]


def sha256(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def crlf_copy(src, dst):
    b = open(src, 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    open(dst, 'wb').write(b)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    force = '--force' in sys.argv
    # --profile: the counting (PGO instrumented) cmake builds go to bin-instr, with kit-profile's scripts
    profile = '--profile' in sys.argv
    out, name = args[0], args[1]
    kit = os.path.join('F:/qt-rt/kits', name)
    if os.path.lexists(kit):
        sys.exit('kit folder exists already: ' + kit)
    exes = []
    for build in (('cmake',) if profile else ('cmake', 'qmake')):
        for folder, exe in APPS + (QMAKE_ONLY if build == 'qmake' else []):
            p = os.path.join(out, build, folder, exe)
            if not os.path.isfile(p):
                sys.exit('missing ' + p)
            exes.append(('instr' if profile else build, p))
    chk = subprocess.run([sys.executable, '-I', os.path.join(REPO, 'tools', 'check-pe.py'), READOBJ, DEVDLLS]
                         + [p for _, p in exes], capture_output=True, text=True)
    print(chk.stdout, end='')
    if chk.returncode != 0 and not force:
        sys.exit('check-pe.py found problems; not packing (use --force to pack anyway)')
    for build, p in exes:
        d = os.path.join(kit, 'bin-instr') if profile else os.path.join(kit, 'bin', build)
        os.makedirs(d, exist_ok=True)
        shutil.copy2(p, d)
    templates = os.path.join(REPO, 'kit-profile' if profile else 'kit')
    for f in sorted(os.listdir(templates)):
        crlf_copy(os.path.join(templates, f), os.path.join(kit, f))
    with open(os.path.join(kit, 'check-pe.txt'), 'w', newline='\r\n') as f:
        f.write(chk.stdout)
    files = sorted(os.path.relpath(os.path.join(dp, fn), kit).replace('\\', '/')
                   for dp, _, fns in os.walk(kit) for fn in fns)
    with open(os.path.join(kit, 'SHA256SUMS.txt'), 'w', newline='\r\n') as f:
        for rel in files:
            f.write('%s  %s\n' % (sha256(os.path.join(kit, rel)), rel))
    os.makedirs('C:/handoff', exist_ok=True)
    zpath = os.path.join('C:/handoff', name + '.zip')
    if os.path.lexists(zpath):
        sys.exit('zip exists already: ' + zpath)
    with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for rel in files + ['SHA256SUMS.txt']:
            z.write(os.path.join(kit, rel), name + '/' + rel)
    with zipfile.ZipFile(zpath) as z:
        bad = z.testzip()
    print('kit %s, zip %s (%d bytes, sha256 %s, testzip %s)' % (kit, zpath, os.path.getsize(zpath), sha256(zpath),
                                                                'OK' if bad is None else 'BAD ' + bad))


main()
