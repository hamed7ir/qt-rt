# Qt RT SDK: packs the gl profiling kit (the counting apps against sdk\qt6-arm32-static-gl-instr: qtrt-quick,
# qtrt-glwidget, the widgets tour, the probe, with venetium's angle) into C:\handoff.
#   python -I make-gl-profile-kit.py <name> [tests dir]   (tests dir: scripts\build-gl-tests.cmd arm32-instr output)
# everything goes into bin-instr\ (the angle dlls next to the exes), every exe and dll through check-pe, and the
# gl apps must not import angle (it is loaded at run time).
import hashlib, os, shutil, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
name = sys.argv[1]
tests = sys.argv[2] if len(sys.argv) > 2 else 'F:/qt-rt/out/tests/gl-arm32-instr'
ANGLE = 'F:/qt-rt/sdk/qt6-arm32-static-gl-instr/angle'
FILES = [tests + '/quick/qtrt-quick.exe', tests + '/glwidget/qtrt-glwidget.exe',
         tests + '/tour/qtrt-tour.exe', tests + '/probe/qtrt-probe.exe',
         ANGLE + '/libEGL.dll', ANGLE + '/libGLESv2.dll']
kit = 'F:/qt-rt/kits/' + name


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


if os.path.lexists(kit):
    sys.exit('exists: ' + kit)
chk = subprocess.run([sys.executable, '-I', REPO + '/tools/check-pe.py', 'F:/cr/rt24-cr/bin/llvm-readobj.exe',
                      'F:/kodi-rt/results/stage0-run1/dlls'] + FILES, capture_output=True, text=True)
print('\n'.join(l for l in chk.stdout.splitlines() if l.startswith(('ok', 'FAIL', '   PROBLEM'))))
if chk.returncode:
    sys.exit('check-pe failed')
for exe in FILES[:2]:
    imp = subprocess.run(['F:/cr/rt24-cr/bin/llvm-readobj.exe', '--coff-imports', exe], capture_output=True,
                         text=True).stdout.lower()
    if 'libegl' in imp or 'libglesv2' in imp:
        sys.exit('imports angle (must be LoadLibrary only): ' + exe)
os.makedirs(kit + '/bin-instr')
for p in FILES:
    shutil.copy2(p, kit + '/bin-instr')
shutil.copy2(ANGLE + '/LICENSE-angle.txt', kit + '/LICENSE-angle.txt')
for f in os.listdir(REPO + '/kit-gl-profile'):
    b = open(REPO + '/kit-gl-profile/' + f, 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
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
