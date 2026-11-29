# Qt RT SDK: writes the patch series from the working trees.
#   qtbase 0001-0003: F:/qt-rt/src/qtbase. Its git index holds the pristine 6.12.1 tarball (git add -A, never
#     committed), so `git diff` shows our changes. New files are added with `git add -N` first.
#   qtbase 0004 (the gl sdk): F:/qt-rt/src-gl/qtbase, whose index holds the tarball WITH 0001-0003 applied, so its
#     whole diff is 0004.
#   qtdeclarative 0001 (the gl sdk): F:/qt-rt/src-gl/qtdeclarative (index = pristine tarball).
#   python -I export-patches.py [qtbase dir] [patches dir]      (the gl trees are exported when they exist)
# Apply to a fresh tarball:  git -c core.autocrlf=false apply --whitespace=nowarn <patch>   (in qtbase, in order)
import os, subprocess, sys

SRC = sys.argv[1] if len(sys.argv) > 1 else 'F:/qt-rt/src/qtbase'
PATCHES = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'patches')
OUT = os.path.join(PATCHES, 'qtbase')
GL_QTBASE = 'F:/qt-rt/src-gl/qtbase'
GL_QTDECLARATIVE = 'F:/qt-rt/src-gl/qtdeclarative'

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

GL_SERIES = [
    ('0004-angle-egl-windows.patch',
     'the gl sdk, on top of 0001-0003: ANGLE (OpenGL ES through EGL) back in the Windows platform plugin. '
     'Krita\'s Qt 6.11.3 fork (github.com/dimula73/qtbase, branch for-krita/6.11.3: 927cee712e 731ab8bba8 '
     '8ec599f593 f5a65b7761 7ad4a8bc17 95bb9c74f1 72a68d87fd 02216d26ba 1efb3f6434 261c23275e 14ebe92549 '
     '7f50d93a7f 1a543f2832 77d2b02daf 70086804f9) ported to 6.12.1. libEGL / libGLESv2 / opengl32 are loaded at '
     'run time (nothing in Qt calls GL or EGL directly on Windows any more); plus: EGL headers '
     'only (a static Qt puts no libEGL.lib on the link line of apps), on 32-bit ARM the ANGLE backend is picked by '
     'a Direct3D 11 feature level probe (9_3 or better -> D3D11, else D3D9; Venetium 0045) with no retry through '
     'ANGLE\'s default display, QT_ANGLE_PLATFORM works without QT_OPENGL=angle there, the ANGLE extension names '
     'for ES 2 contexts in getProcAddress, null checks for the optional debug hook, no INFO lines on stdout, '
     'QRhiWidget and QT_WIDGETS_RHI default to OpenGL on 32-bit ARM, QRhiGles2 drops a separate stencil '
     'renderbuffer that cannot be attached (ANGLE on D3D9 has no packed depth-stencil), shader program binaries '
     'on OpenGL ES 2.0 through GL_OES_get_program_binary (Qt\'s shader disk cache had that path only in opengles2 '
     'builds and QRhiGles2 used program binaries only from ES 3.0, so ANGLE on D3D9 never kept a compiled shader '
     'and every Qt Quick start compiled them all again); fixes in the Krita code '
     'from a review: adopted native contexts (sharing, ownership), lost contexts destroyed not leaked, a surface '
     'failure no longer kills the context, a failed static context is not tried again, null checks (swapchain, '
     'EGL helpers, RenderDoc helper); QT_RT_FORCE_ARM32_GL=1 takes the 32-bit ARM paths on x86 / x64 for tests',
     ['.']),
]

QTDECLARATIVE_SERIES = [
    ('0001-quick-opengl-es-and-qml-jit-on-arm32.patch',
     'the gl sdk: on 32-bit ARM Windows Qt Quick defaults to OpenGL ES (ANGLE) instead of Direct3D 11 (Qt\'s D3D11 '
     'backend needs shader model 5, the GPUs stop at feature level 9_x), and uses the software renderer when no '
     'OpenGL ES context can be made (no ANGLE dlls next to the exe) instead of stopping (QT_RT_FORCE_ARM32_GL=1 '
     'takes these paths on x86 / x64 for tests). Layers (layer.enabled, ShaderEffectSource) and QQuickWidget render '
     'without a depth-stencil buffer when one can\'t be attached (ANGLE on D3D9 can have no depth or stencil '
     'renderbuffers), in the no-depth 2D mode, instead of not at all. The antialiasing vertex shaders '
     '(smoothcolor.vert, smoothtexture.vert) are NaN-free for shader model 2, which has no real branches (the '
     'Tegras: vs_2_0; antialiased round shapes drew streaks to the middle of the window). The QML JIT on 32-bit ARM '
     'Windows: it already '
     'emits Thumb-2 (MacroAssemblerARMv7); configure allows WIN32, cacheFlush() gets FlushInstructionCache, and '
     'canAllocateExecutableMemory() really tries it on Windows (no JIT instead of a crash where dynamic code is '
     'forbidden)',
     ['.']),
]


def git(tree, *args):
    return subprocess.run(['git', '-c', 'core.autocrlf=false', *args], cwd=tree, check=True,
                          capture_output=True).stdout


def export(tree, out, series_list, series_file, append=False):
    untracked = [p for p in git(tree, 'ls-files', '--others', '--exclude-standard').decode().splitlines() if p]
    if untracked:
        git(tree, 'add', '-N', '--', *untracked)
    changed = set(git(tree, 'diff', '--name-only').decode().splitlines())
    covered = set()
    os.makedirs(out, exist_ok=True)
    with open(series_file, 'a' if append else 'w', newline='\n') as series:
        for name, what, paths in series_list:
            diff = git(tree, 'diff', '--binary', '--', *paths)
            files = git(tree, 'diff', '--name-only', '--', *paths).decode().splitlines()
            covered.update(files)
            with open(os.path.join(out, name), 'wb') as f:
                f.write(('Qt RT SDK: %s\n\n' % what).encode() + diff)
            series.write('%s\t%s\n' % (name, what))
            print('%-45s %2d files %7d bytes' % (name, len(files), len(diff)))
    left = sorted(changed - covered)
    if left:
        sys.exit('changed files in no patch: ' + ', '.join(left))


qtbase_series = os.path.join(OUT, 'series.txt')
export(SRC, OUT, SERIES, qtbase_series)
if os.path.isdir(os.path.join(GL_QTBASE, '.git')):
    export(GL_QTBASE, OUT, GL_SERIES, qtbase_series, append=True)
if os.path.isdir(os.path.join(GL_QTDECLARATIVE, '.git')):
    out = os.path.join(PATCHES, 'qtdeclarative')
    export(GL_QTDECLARATIVE, out, QTDECLARATIVE_SERIES, os.path.join(out, 'series.txt'))
