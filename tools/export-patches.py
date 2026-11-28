# Qt RT SDK: writes the qtbase patch series from the working tree in F:/qt-rt/src/qtbase.
# That tree's git index holds the pristine 6.12.1 tarball (git add -A, never committed), so
# `git diff` shows our changes. New files are added with `git add -N` first.
#   python -I export-patches.py [qtbase dir] [patches dir]
# Apply to a fresh tarball:  git -c core.autocrlf=false apply --whitespace=nowarn <patch>   (in qtbase)
import os, subprocess, sys

SRC = sys.argv[1] if len(sys.argv) > 1 else 'F:/qt-rt/src/qtbase'
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'patches', 'qtbase')

SERIES = [
    ('0001-qmake-spec-win32-arm-clang-rt24.patch',
     'qmake target spec for ARM32 Windows with llvm-rt2.4 + the PGO feature files',
     ['mkspecs/win32-arm-clang-rt24', 'mkspecs/features/qtrt_pgo_gen.prf', 'mkspecs/features/qtrt_pgo_use.prf']),
    ('0002-windows-8.1-support.patch',
     'Windows 8.1 / RT 8.1 and pre-1809 Windows 10: run-time lookups with fallbacks (QWin81Compat), per-monitor V1 '
     'when V2 is missing, GDI font database without IDWriteFactory6, d3d12.dll at run time, Schannel falls back '
     'to SCHANNEL_CRED for the default ciphers + CA certificates in a memory store; Core links '
     'clang_rt.builtins-arm on 32-bit ARM',
     ['src/corelib/platform/windows/qwin81compat_p.h', 'src/corelib/CMakeLists.txt',
      'src/corelib/global/qlogging.cpp', 'src/gui/text/windows/qwindowsfontdatabasebase.cpp',
      'src/gui/rhi/qrhid3d12.cpp', 'src/plugins/platforms/windows', 'src/widgets/styles/qwindowsstyle.cpp',
      'src/plugins/tls/schannel/qtls_schannel.cpp']),
    ('0003-sdk-19041-windows-11-style.patch',
     'build with Windows SDK 10.0.19041 (the last one with ARM32 libraries): Windows 11 DWM values',
     ['src/plugins/styles/modernwindows/qwindows11style.cpp']),
]


def git(*args):
    return subprocess.run(['git', '-c', 'core.autocrlf=false', *args], cwd=SRC, check=True,
                          capture_output=True).stdout


untracked = [p for p in git('ls-files', '--others', '--exclude-standard').decode().splitlines() if p]
if untracked:
    git('add', '-N', '--', *untracked)
changed = set(git('diff', '--name-only').decode().splitlines())
covered = set()
os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, 'series.txt'), 'w', newline='\n') as series:
    for name, what, paths in SERIES:
        diff = git('diff', '--binary', '--', *paths)
        files = git('diff', '--name-only', '--', *paths).decode().splitlines()
        covered.update(files)
        with open(os.path.join(OUT, name), 'wb') as f:
            f.write(('Qt RT SDK: %s\n\n' % what).encode() + diff)
        series.write('%s\t%s\n' % (name, what))
        print('%-45s %2d files %7d bytes' % (name, len(files), len(diff)))
left = sorted(changed - covered)
if left:
    sys.exit('changed files in no patch: ' + ', '.join(left))
