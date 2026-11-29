# Qt RT SDK: packs the gpu kit (qtrt-quick + qtrt-glwidget against the gl sdk, with venetium's angle) into
# C:\handoff.  python -I make-gl-kit.py <name> [tests dir] [--kit kit-gl-cache]
# (tests dir: scripts\build-gl-tests.cmd arm32 output; --kit: the repo folder with the run script + readme,
# default kit-gl). bin\quick and bin\glwidget get libEGL.dll + libGLESv2.dll from the sdk's angle folder;
# kit-gl also gets bin\quick-noangle, the qt quick test alone (it must fall back to the software renderer).
# every exe and dll goes through check-pe.
import hashlib, os, shutil, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
args = sys.argv[1:]
KITSRC = 'kit-gl'
if '--kit' in args:
    i = args.index('--kit')
    KITSRC = args[i + 1]
    del args[i:i + 2]
name = args[0]
tests = args[1] if len(args) > 1 else 'F:/qt-rt/out/tests/gl-arm32'
ANGLE = 'F:/qt-rt/sdk/qt6-arm32-static-gl/angle'
DLLS = [ANGLE + '/libEGL.dll', ANGLE + '/libGLESv2.dll']
BIN = {'quick': [tests + '/quick/qtrt-quick.exe'] + DLLS,
       'glwidget': [tests + '/glwidget/qtrt-glwidget.exe'] + DLLS}
if KITSRC == 'kit-gl':
    BIN['quick-noangle'] = [tests + '/quick/qtrt-quick.exe']
kit = 'F:/qt-rt/kits/' + name


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


if os.path.lexists(kit):
    sys.exit('exists: ' + kit)
check = sorted({p for ps in BIN.values() for p in ps})
chk = subprocess.run([sys.executable, '-I', REPO + '/tools/check-pe.py', 'F:/cr/rt24-cr/bin/llvm-readobj.exe',
                      'F:/kodi-rt/results/stage0-run1/dlls'] + check, capture_output=True, text=True)
print('\n'.join(l for l in chk.stdout.splitlines() if l.startswith(('ok', 'FAIL', '   PROBLEM'))))
if chk.returncode:
    sys.exit('check-pe failed')
# a static qt app must not import angle: it is loaded at run time, so an app without the dlls still starts
for exe in (tests + '/quick/qtrt-quick.exe', tests + '/glwidget/qtrt-glwidget.exe'):
    imp = subprocess.run(['F:/cr/rt24-cr/bin/llvm-readobj.exe', '--coff-imports', exe], capture_output=True,
                         text=True).stdout.lower()
    if 'libegl' in imp or 'libglesv2' in imp:
        sys.exit('imports angle (must be LoadLibrary only): ' + exe)
for sub, ps in BIN.items():
    os.makedirs(kit + '/bin/' + sub)
    for p in ps:
        shutil.copy2(p, kit + '/bin/' + sub)
shutil.copy2(ANGLE + '/LICENSE-angle.txt', kit + '/LICENSE-angle.txt')
for f in os.listdir(REPO + '/' + KITSRC):
    b = open(REPO + '/' + KITSRC + '/' + f, 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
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
