# Qt RT SDK: packs the gl bench kit (qtrt-quick built against the gl sdk with thinlto only and with thinlto + pgo)
# into C:\handoff.  python -I make-gl-bench-kit.py <name> [lto tests dir] [pgo tests dir]
# the tests dirs are scripts\build-gl-tests.cmd arm32 outputs, made against sdk\qt6-arm32-static-gl before and after
# the pgo swap (the thinlto one is sdk\qt6-arm32-static-gl-lto now). each bin\<build> gets the angle dlls.
import hashlib, os, shutil, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
name = sys.argv[1]
lto = sys.argv[2] if len(sys.argv) > 2 else 'F:/qt-rt/out/tests/gl-bench-lto'
pgo = sys.argv[3] if len(sys.argv) > 3 else 'F:/qt-rt/out/tests/gl-bench-pgo'
ANGLE = 'F:/qt-rt/sdk/qt6-arm32-static-gl/angle'
DLLS = [ANGLE + '/libEGL.dll', ANGLE + '/libGLESv2.dll']
BIN = {'lto': [lto + '/quick/qtrt-quick.exe'] + DLLS, 'pgo': [pgo + '/quick/qtrt-quick.exe'] + DLLS}
kit = 'F:/qt-rt/kits/' + name


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


if os.path.lexists(kit):
    sys.exit('exists: ' + kit)
if sha(BIN['lto'][0]) == sha(BIN['pgo'][0]):
    sys.exit('the lto and pgo exes are the same file')
check = sorted({p for ps in BIN.values() for p in ps})
chk = subprocess.run([sys.executable, '-I', REPO + '/tools/check-pe.py', 'F:/cr/rt24-cr/bin/llvm-readobj.exe',
                      'F:/kodi-rt/results/stage0-run1/dlls'] + check, capture_output=True, text=True)
print('\n'.join(l for l in chk.stdout.splitlines() if l.startswith(('ok', 'FAIL', '   PROBLEM'))))
if chk.returncode:
    sys.exit('check-pe failed')
for sub in ('lto', 'pgo'):
    imp = subprocess.run(['F:/cr/rt24-cr/bin/llvm-readobj.exe', '--coff-imports', BIN[sub][0]], capture_output=True,
                         text=True).stdout.lower()
    if 'libegl' in imp or 'libglesv2' in imp:
        sys.exit('imports angle (must be LoadLibrary only): ' + BIN[sub][0])
for sub, ps in BIN.items():
    os.makedirs(kit + '/bin/' + sub)
    for p in ps:
        shutil.copy2(p, kit + '/bin/' + sub)
shutil.copy2(ANGLE + '/LICENSE-angle.txt', kit + '/LICENSE-angle.txt')
for f in os.listdir(REPO + '/kit-gl-bench'):
    b = open(REPO + '/kit-gl-bench/' + f, 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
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
