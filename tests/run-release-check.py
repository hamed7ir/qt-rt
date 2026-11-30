# Qt RT SDK: checks a release from its zips, away from the build server's sdk folders.
#   python -I run-release-check.py <release dir> <empty work dir>
# It unpacks the three sdk zips into <work>, then builds with the unpacked copies only: qtrt-probe with cmake
# (widgets sdk), qtrt-vlcqt with qmake + nmake (widgets sdk, vlc's qt 6 setup) and qtrt-glwidget with cmake
# (gl sdk). The tools come from QTRT_LLVM / QTRT_MSVC / QTRT_WINSDK in the environment, as a user would set them.
# Then: every build must name <work> (not F:\qt-rt\sdk) for qt and the host tools, every exe must pass
# check-pe, and a wrong QTRT_LLVM must stop cmake and qmake with the sdk's message.
import os, re, subprocess, sys, zipfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VS = r'D:\Program Files\vs22buildtools'
CMAKEDIR = VS + r'\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin'
NINJADIR = VS + r'\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja'
NMAKE = VS + r'\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64\nmake.exe'
TOOLS = {'QTRT_LLVM': r'F:\cr\rt24-cr', 'QTRT_MSVC': r'F:\qt-rt\tc\msvc', 'QTRT_WINSDK': r'F:\qt-rt\tc\winsdk'}
results = []


def note(ok, what):
    results.append((ok, what))
    print(('ok   ' if ok else 'FAIL ') + what, flush=True)


def env(**over):
    e = {k: v for k, v in os.environ.items() if not k.upper().startswith(('QTRT_', 'QT_HOST_PATH', 'INCLUDE', 'LIB'))}
    e['PATH'] = ';'.join([CMAKEDIR, NINJADIR, os.environ['SystemRoot'] + r'\System32', os.environ['SystemRoot']])
    e.update(TOOLS)
    e.update(over)
    return e


def run(cmd, cwd=None, e=None, log=None):
    r = subprocess.run(cmd, cwd=cwd, env=e or env(), capture_output=True, text=True, shell=isinstance(cmd, str))
    if log:
        with open(log, 'w', encoding='utf-8') as f:
            f.write(r.stdout + '\n' + r.stderr)
    return r


def main():
    rel, work = sys.argv[1], sys.argv[2]
    if os.path.exists(work) and os.listdir(work):
        sys.exit('work dir is not empty: ' + work)
    os.makedirs(work, exist_ok=True)
    for z in sorted(os.listdir(rel)):
        if z.endswith('.zip') and not z.startswith('qt-rt-'):
            with zipfile.ZipFile(os.path.join(rel, z)) as zf:
                zf.extractall(work)
            print('unpacked', z, flush=True)
    w = os.path.abspath(work)
    widgets, gl = os.path.join(w, 'qt6-arm32-static'), os.path.join(w, 'qt6-arm32-static-gl')
    wfw = w.replace('\\', '/').lower()

    # 1 cmake, widgets sdk: qtrt-probe
    b = os.path.join(w, 'b-probe')
    r = run('"%s\\bin\\qt-cmake.bat" -G Ninja -S "%s\\tests\\qtrt-probe" -B "%s" -DCMAKE_BUILD_TYPE=Release'
            % (widgets, REPO, b), log=os.path.join(w, 'probe-configure.log'))
    note(r.returncode == 0, 'cmake configure qtrt-probe (widgets sdk)')
    cache = open(os.path.join(b, 'CMakeCache.txt'), encoding='utf-8', errors='replace').read().lower() if r.returncode == 0 else ''
    qt6dir = re.search(r'^qt6_dir:[^=]*=(.*)$', cache, re.M)
    host = re.search(r'^qt_host_path:[^=]*=(.*)$', cache, re.M)
    note(bool(qt6dir) and qt6dir.group(1).startswith(wfw), 'Qt6_DIR is the unpacked sdk (%s)' % (qt6dir.group(1) if qt6dir else '-'))
    note(bool(host) and host.group(1).startswith(wfw), 'QT_HOST_PATH is the unpacked host-x64 (%s)' % (host.group(1) if host else '-'))
    note('f:/qt-rt/sdk' not in cache, 'the probe build cache never names F:/qt-rt/sdk')
    r = run('ninja -C "%s" -j 8' % b, log=os.path.join(w, 'probe-build.log'))
    note(r.returncode == 0, 'ninja qtrt-probe')

    # 2 qmake + nmake, widgets sdk: qtrt-vlcqt (vlc's qt6.pro setup)
    qb = os.path.join(w, 'b-vlcqt')
    os.makedirs(qb)
    r = run('"%s\\bin\\qmake.bat" "%s\\tests\\qtrt-vlcqt\\qtrt-vlcqt.pro" "CONFIG-=debug_and_release" "CONFIG+=release"'
            % (widgets, REPO), cwd=qb, log=os.path.join(w, 'vlcqt-qmake.log'))
    note(r.returncode == 0, 'qmake qtrt-vlcqt (widgets sdk, vlc setup)')
    mk = open(os.path.join(qb, 'Makefile'), encoding='utf-8', errors='replace').read().lower() if r.returncode == 0 else ''
    note(w.lower() in mk and 'f:\\qt-rt\\sdk' not in mk and 'f:/qt-rt/sdk' not in mk,
         'the qmake makefile names the unpacked sdk only')
    r = run('"%s" /nologo' % NMAKE, cwd=qb, log=os.path.join(w, 'vlcqt-nmake.log'))
    note(r.returncode == 0, 'nmake qtrt-vlcqt')

    # 3 cmake, gl sdk: qtrt-glwidget
    g = os.path.join(w, 'b-glwidget')
    r = run('"%s\\bin\\qt-cmake.bat" -G Ninja -S "%s\\tests\\qtrt-glwidget" -B "%s" -DCMAKE_BUILD_TYPE=Release'
            % (gl, REPO, g), log=os.path.join(w, 'glwidget-configure.log'))
    note(r.returncode == 0, 'cmake configure qtrt-glwidget (gl sdk)')
    gcache = open(os.path.join(g, 'CMakeCache.txt'), encoding='utf-8', errors='replace').read().lower() if r.returncode == 0 else ''
    note('f:/qt-rt/sdk' not in gcache, 'the glwidget build cache never names F:/qt-rt/sdk')
    r = run('ninja -C "%s" -j 8' % g, log=os.path.join(w, 'glwidget-build.log'))
    note(r.returncode == 0, 'ninja qtrt-glwidget')

    # 4 check-pe on the three exes
    exes = [os.path.join(b, 'qtrt-probe.exe'), os.path.join(qb, 'qtrt-vlcqt.exe'), os.path.join(g, 'qtrt-glwidget.exe')]
    chk = run([sys.executable, '-I', os.path.join(REPO, 'tools', 'check-pe.py'), r'F:\cr\rt24-cr\bin\llvm-readobj.exe',
               r'F:\kodi-rt\results\stage0-run1\dlls'] + exes, e=os.environ.copy())
    for line in chk.stdout.splitlines():
        if line.startswith(('ok ', 'FAIL')):
            print('    ' + line)
    note(chk.returncode == 0 and all(os.path.isfile(x) for x in exes), 'check-pe on the 3 exes')

    # 5 a wrong QTRT_LLVM stops both build systems with the sdk's message
    bad = env(QTRT_LLVM=r'F:\no-such-llvm')
    r = run('"%s\\bin\\qt-cmake.bat" -G Ninja -S "%s\\tests\\qtrt-probe" -B "%s"' % (widgets, REPO, os.path.join(w, 'b-bad')), e=bad)
    note(r.returncode != 0 and 'no llvm rt2.4' in (r.stdout + r.stderr), 'cmake stops on a wrong QTRT_LLVM, with the message')
    os.makedirs(os.path.join(w, 'b-bad-qmake'))
    r = run('"%s\\bin\\qmake.bat" "%s\\tests\\qtrt-vlcqt\\qtrt-vlcqt.pro"' % (widgets, REPO), cwd=os.path.join(w, 'b-bad-qmake'), e=bad)
    note(r.returncode != 0 and 'no llvm rt2.4' in (r.stdout + r.stderr), 'qmake stops on a wrong QTRT_LLVM, with the message')

    fails = sum(1 for ok, _ in results if not ok)
    print('release check: %d checks, %d fail' % (len(results), fails))
    sys.exit(1 if fails else 0)


main()
