# Qt RT SDK: packs the bench kit (tour ThinLTO-only vs ThinLTO+PGO, plus the PGO probe) into C:\handoff.
#   python -I make-bench-kit.py <name> [lto tests dir] [pgo tests dir]
import hashlib, os, shutil, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
name = sys.argv[1]
lto = sys.argv[2] if len(sys.argv) > 2 else 'F:/qt-rt/out/tests/lto'
pgo = sys.argv[3] if len(sys.argv) > 3 else 'F:/qt-rt/out/tests/pgo'
EXES = {'lto': [lto + '/cmake/tour/qtrt-tour.exe'],
        'pgo': [pgo + '/cmake/tour/qtrt-tour.exe', pgo + '/cmake/probe/qtrt-probe.exe']}
kit = 'F:/qt-rt/kits/' + name


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


if os.path.lexists(kit):
    sys.exit('exists: ' + kit)
allexes = [p for ps in EXES.values() for p in ps]
chk = subprocess.run([sys.executable, '-I', REPO + '/tools/check-pe.py', 'F:/cr/rt24-cr/bin/llvm-readobj.exe',
                      'F:/kodi-rt/results/stage0-run1/dlls'] + allexes, capture_output=True, text=True)
print('\n'.join(l for l in chk.stdout.splitlines() if l.startswith(('ok', 'FAIL', '   PROBLEM'))))
if chk.returncode:
    sys.exit('check-pe failed')
for sub, ps in EXES.items():
    os.makedirs(kit + '/bin/' + sub)
    for p in ps:
        shutil.copy2(p, kit + '/bin/' + sub)
for f in os.listdir(REPO + '/kit-bench'):
    b = open(REPO + '/kit-bench/' + f, 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    open(kit + '/' + f, 'wb').write(b)
with open(kit + '/check-pe.txt', 'w', newline='\r\n') as o:
    o.write(chk.stdout)
files = sorted(os.path.relpath(os.path.join(d, f), kit).replace('\\', '/') for d, _, fs in os.walk(kit) for f in fs)
with open(kit + '/SHA256SUMS.txt', 'w', newline='\r\n') as o:
    for r in files:
        o.write('%s  %s\n' % (sha(kit + '/' + r), r))
z = 'C:/handoff/' + name + '.zip'
if os.path.lexists(z):
    sys.exit('exists: ' + z)
with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for r in files + ['SHA256SUMS.txt']:
        zf.write(kit + '/' + r, name + '/' + r)
with zipfile.ZipFile(z) as zf:
    bad = zf.testzip()
print(z, os.path.getsize(z), sha(z), 'testzip', 'OK' if bad is None else bad)
