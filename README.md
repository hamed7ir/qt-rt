# qt rt

qt 6.12.1 for 32-bit arm windows: surface rt (tegra 3) and surface 2 (tegra 4) on windows rt 8.1,
and windows 10 arm32 build 15035. qt 6 never had this target, and it needs windows 10 1809. this repo
has the toolchain file, the qmake spec, the patches that bring windows 8.1 back, the build scripts and
the device kit.

it builds with llvm rt2.4 (clang-cl and lld-link), msvc 14.44 arm libraries and the windows sdk
10.0.19041 (the last sdk with arm32 libraries). thinlto first, then pgo.

## the sdk

on the build server:

| folder | what |
|---|---|
| `F:\qt-rt\sdk\host-x64` | x64 host qt: moc, rcc, uic, qmake, lrelease, lupdate, ... (msvc) |
| `F:\qt-rt\sdk\qt6-arm32-static` | static arm32 qtbase + qtsvg, /MT, thinlto + pgo (counts from the surface 2), use this one |
| `F:\qt-rt\sdk\qt6-arm32-static-lto` | the same without pgo (for comparing; from 11-28, without the later fixes) |
| `F:\qt-rt\sdk\qt6-arm32-static-instr` | the counting build for profiling runs (apps linked with it write .profraw) |
| `F:\qt-rt\sdk\qt6-arm32-static-gl` | the gl sdk: arm32 qtbase with opengl es through angle, qtshadertools, qtdeclarative (qml, qt quick, controls, qml jit), qtsvg, thinlto + pgo (counts from the gl profiling run on the surface 2) |
| `F:\qt-rt\sdk\qt6-arm32-static-gl-instr` | the counting gl build for profiling runs |
| `F:\qt-rt\sdk\qt6-x86-static-gl-test` | the gl sdk as x86, to run the gl tests on this server with venetium's x86 angle (test only) |

static qt, static crt (/MT): rt 8.1 has no ucrt unless it was updated, so nothing needs
vcruntime, msvcp or ucrtbase. an app is one exe that only imports windows system dlls.

the static libs hold llvm bitcode (thinlto). link them with rt2.4 lld-link. msvc link.exe or another
llvm can't read them.

modules: core, gui, widgets, network (schannel tls), sql + sqlite, concurrent, xml, testlib, svg (with the
svg image format and icon engine). image formats: svg, jpeg, ico, gif.
styles: fusion, windows, windowsvista. no opengl, no vulkan, no icu, no odbc.

for vlc: the widgets sdk has what vlc 3.0.24's qt 6 interface asks for (its `modules/gui/qt/qt6.pro`:
`QT = core gui svg widgets`, the static plugins qsvgicon, qsvg, qjpeg, qico, qwindows and qmodernwindowsstyle,
plus gui-private for its private-gui.pro check). vlc finds qt 6 through qmake, and the sdk's qmake builds that
setup: `tests\qtrt-vlcqt` (a copy of vlc's .pro) builds with it and checks every piece. vlc itself comes later.

## build an app

cmake, with the sdk's wrapper (it loads `cmake\thumbv7a-windows-rt24.cmake` for you):

```
F:\qt-rt\sdk\qt6-arm32-static\bin\qt-cmake.bat -G Ninja -S <src> -B <build> -DCMAKE_BUILD_TYPE=Release
ninja -C <build>
```

qmake, with the sdk's wrapper (target spec `win32-arm-clang-rt24`) and nmake:

```
F:\qt-rt\sdk\qt6-arm32-static\bin\qmake.bat <app>.pro "CONFIG-=debug_and_release" "CONFIG+=release"
nmake
```

the spec and the toolchain file carry every path, so no vcvars is needed (an x64 vcvars environment doesn't
hurt). the tool folders come from `QTRT_LLVM` (llvm rt2.4), `QTRT_MSVC` (msvc 14.44 with its arm libraries),
`QTRT_WINSDK` (windows sdk 10.0.19041) and `QTRT_LTO_CACHE`: environment variables, or `-D` options for cmake
and `NAME=value` arguments for qmake. without them it uses this server's folders, and stops with a message
when a tool is missing. msvc and the windows sdk need paths without spaces (junctions).
pgo: `CONFIG+=qtrt_pgo_gen` for a counting build, `CONFIG+=qtrt_pgo_use QTRT_PROFDATA=<file>` for the
final one. cmake: `-DQTRT_PGO=gen` or `-DQTRT_PGO=use -DQTRT_PROFDATA=<file>`.

every exe and dll gets pe subsystem version 6.02, so rt 8.1 loads it.

the sdks move: each one carries the toolchain file (`lib\cmake\Qt6\qtrt`) and finds the host tools in a
sibling folder named `host-x64`. keep `qt6-arm32-static`, `qt6-arm32-static-gl` and `host-x64` side by side.

app links share a thinlto cache in `F:\qt-rt\ltocache` (8 gb at most, two weeks), so after the first link
an app relinks in seconds instead of minutes. elsewhere there is no cache unless `QTRT_LTO_CACHE` names one.

## pgo

the counts come from the profiling kit (the tour, the probe and the widgets gallery on the surface 2,
windows 10 15035): `tools\merge-profiles.py` merges the .profraw files, `scripts\pgo-build.ps1` builds
qt with them and installs it as the sdk. with pgo the test apps came out 9-11% smaller, and on the
surface 2 the tour's widget work got 14% faster (table scroll -20%, sort -28%, text editing -19%; plain
painting stays the same, its neon loops were already fast).

the pgo build has to run in the same folder as the counting build (`F:\qt-rt\build\arm32-static-instr`):
the profile names the static functions of the generated unity files by their full path, so another folder
loses those counts without a warning. pgo-build.ps1 takes care of it.

## windows 8.1

qt 6.12 calls windows 10 functions directly. patch 0002 puts `QWin81Compat` in between
(`src/corelib/platform/windows/qwin81compat_p.h`): it uses the real function when windows has it, else
what 8.1 has. on top of that: per monitor dpi v1 when v2 is missing, the gdi font database below windows
10 1803 (the directwrite one has no fonts there), d3d12.dll looked up at run time, and qt's own
`QT_WIN_SERVER_2016_COMPAT` switch (schannel falls back to the old credentials, so https works on 8.1).

test switch: `QT_RT_FORCE_WIN81_FALLBACKS=1` makes a qt app take the 8.1 paths on a windows 10/11 pc.

on the surface rt (windows rt 8.1, 9600.20778) the widgets sdk passed its kit (qtrt-test-3, 11-29): the probe's
40 checks with no fail in both builds (cmake and qmake: per monitor dpi, 192 fonts through the gdi font
database, styles, sqlite, xml, threads, c++ exceptions, images with svg, https with tls 1.2 through schannel's
8.1 fallback), the tour's 47 steps, the gallery, and qtrt-vlcqt's 10 checks. the tablet's own authz.dll and
mscms.dll have every function the apps import. left: every window logs "unable to set light window border" (a
windows 10 1809+ dwm setting), harmless; the https line shows no cipher name on 8.1.

qt quick: qt's d3d11 backend needs shader model 5, and the tegras have feature level 9_1. in
`qt6-arm32-static` qt quick only has its software renderer; the gl sdk below draws it on the gpu.

## gpu (the gl sdk)

`F:\qt-rt\sdk\qt6-arm32-static-gl` draws qt quick and QOpenGLWidget on the gpu. qt 6 dropped angle in 2020.
patch 0004 brings it back into the windows platform plugin (ported from krita's qt 6 fork), and
`patches\qtdeclarative` makes qt quick use it on arm32. the plan, the research and the device results:
`docs\gpu-plan.md`. on the surface rt (tegra 3, rt 8.1) qt quick draws 58-59 fps on the gpu against 15 on the
software renderer. on the surface 2 it holds 60 fps at less than half the cpu.

- angle comes from venetium (the v1.4 rt 8.x package): `angle\libEGL.dll` and `angle\libGLESv2.dll` in the
  sdk. put both next to the app's exe. qt loads them at run time, so the exe doesn't import them, and an app
  without them still starts (qt quick then uses its software renderer). d3dcompiler_47.dll comes with windows.
- the backend: a d3d11 device at feature level 9_3 or better (adreno) -> angle on d3d11, else (the tegras
  stop at 9_1) angle on d3d9, opengl es 2.0 with shader model 2. `QT_ANGLE_PLATFORM=d3d9|d3d11|warp` picks one.
- qt quick on arm32 asks for opengl es instead of d3d11. `QT_QUICK_BACKEND=software` still works.
- angle on d3d9 can have no depth or stencil renderbuffers. then qt quick layers (layer.enabled,
  ShaderEffectSource) and QQuickWidget render without one (still right, a bit more overdraw), and the log says
  `Qt RT: layers render without a depth-stencil buffer here`.
- the qml jit runs on arm32 windows now. qt's jit writes thumb-2 code anyway, it was only switched off for
  windows. `QV4_FORCE_INTERPRETER=1` turns it off.
- on rt 8.1 a qml window with `visible: true` is shown and its scene graph starts while the qml loads, before
  `engine.load()` returns. connect to QQuickWindow signals like sceneGraphInitialized before loading, or create
  the window hidden and show it after connecting (on windows 10 it happens later, from the event loop).
- qt keeps compiled shaders between starts on opengl es 2.0 too (angle on d3d9, the tegras). before, every start
  of a qt quick app compiled all of them again. on the surface rt the shader setup went from about 510 ms to 35 ms
  and the first frame comes 0.4 s sooner (1150 -> 730 ms). the first start of an app fills
  `%LOCALAPPDATA%\<app>\cache\qtpipelinecache-*` (QOpenGLShaderProgram: `qtshadercache-*`), the next ones load
  from it. `QT_DISABLE_SHADER_DISK_CACHE=1` turns it off. after an angle or driver update the old binaries are
  refused and compiled again. a cache file damaged on disk is not checked, so if an app ever fails at start
  after a disk problem, delete its cache folder.
- plain widgets still paint on the cpu, like in every qt 6 build. widgets apps (fort) stay on
  `qt6-arm32-static`: it's smaller and has pgo.
- test switch: `QT_RT_FORCE_ARM32_GL=1` makes an x86 or x64 qt take the arm32 paths. with it the x86 test sdk
  runs the gl tests on this server (d3d11, warp, d3d9 with es 2.0, no angle dlls, software).

apps: link `Qt6::Quick`, `Qt6::QuickControls2`, `Qt6::OpenGLWidgets` and so on as usual. `qt_add_shaders` needs
`find_package(Qt6 COMPONENTS ShaderTools)` (qsb runs on the host).

## build qt

```
scripts\host-configure.cmd                 x64 host qtbase -> F:\qt-rt\build\host-qtbase
scripts\host-configure.cmd qttools         host lrelease/lupdate
scripts\arm32-configure.cmd lto            arm32 static qtbase -> F:\qt-rt\build\arm32-static-lto
scripts\arm32-configure.cmd instr          counting build for pgo -> build\arm32-static-instr
scripts\arm32-configure.cmd pgo <file>     final pgo build -> build\arm32-static-pgo
scripts\ninja-chunk.ps1 -BuildDir <dir> -Log <log>     ninja in 25 minute chunks (rc 2 = run it again)
cmake --install <dir>
tools\finish-sdk.py <sdk> <build> [module...]   licence texts + QT-RT-SOURCE.txt into the sdk (modules
                                           default qtbase; existing licence folders are kept)
scripts\module-configure.cmd widgets|gl <module>   one more module (qtsvg) against an installed sdk, build dir
                                           F:\qt-rt\build\arm32-static[-gl]-<module>; then ninja-chunk + install
tools\export-patches.py                    patches\qtbase\*.patch from F:\qt-rt\src\qtbase (git index = tarball)
scripts\build-tests.cmd [sdk] [out] [arm32|arm32-instr|x64]   gallery, qtrt-probe, qtrt-tour (cmake + qmake),
                                           qtrt-vlcqt (qmake only, like vlc)
tools\check-pe.py                          arm32, subsystem 6.02, static crt, every import on rt 8.1
tools\make-kit.py <tests out> <name> [--profile]   device kit -> C:\handoff\<name>.zip
tools\merge-profiles.py <out> <prof dir>...        .profraw from the tablets -> .profdata
scripts\pgo-build.ps1 -Profdata <file> -Tag <t>    pgo build -> the sdk (the thinlto one -> sdk\qt6-arm32-static-lto)
scripts\rebuild-all.ps1 -Tag <t> [-Kits <n>]       everything again from fresh build dirs (after a flag change)
tools\make-bench-kit.py <name>                     tour thinlto vs pgo on the tablet
scripts\x64-test-configure.cmd + tests\run-x64-checks.ps1   the 8.1 paths on this server (x64, test only)
scripts\gl-host-build.ps1                  host qtshadertools + qtdeclarative (qsb, qmlcachegen, ...) into host-x64
scripts\gl-build.ps1 -Mode arm32|x86       the gl sdk: qtbase (F:\qt-rt\src-gl, with 0004), qtshadertools,
                                           qtdeclarative, the angle dlls; build dirs on D:\qt-rt-build
scripts\gl-build.ps1 -Mode arm32-instr     the counting gl sdk (sdk\qt6-arm32-static-gl-instr) for pgo
scripts\gl-build.ps1 -Mode arm32-pgo -Profdata <file> -Tag <t>   the gl sdk from the counts, in the counting dirs
scripts\gl-build.ps1 -Mode arm32-pgo -Profdata <file> -Tag <t> -Incremental   after a source change: rebuild it there
scripts\gl-build.ps1 -Mode arm32           the thinlto gl sdk (installs into sdk\qt6-arm32-static-gl-lto once that exists;
                                           the pgo sdk has QT-RT-PGO.txt, and no mode installs over it or renames it)
F:\qt-rt\cleanup\cleanup-qtrt.ps1 [-Tier 1-4] [-Go]   what can go to free disk space (dry run unless -Go)
scripts\build-gl-tests.cmd arm32|arm32-instr|x86   tests\qtrt-quick + tests\qtrt-glwidget against a gl sdk
                                           (arm32-instr: counting apps + the widgets tour and the probe)
tools\make-gl-profile-kit.py <name>        gl profiling kit -> C:\handoff\<name>.zip
tests\run-gl-checks.ps1                    the x86 gl tests on this server
tests\run-gl-cache-checks.ps1              the shader cache on this server (x86, angle d3d9 = es 2.0, and es 3.0)
tools\make-gl-kit.py <name>                gpu kit -> C:\handoff\<name>.zip
tools\make-gl-kit.py <name> [tests] --kit kit-gl-cache   shader cache kit (cold / warm starts, no cache)
tools\make-release.py <tag>                release zips (both sdks, host-x64, source) + notes + sha256 ->
                                           C:\handoff\qt-rt-<tag> (notes: docs\release-notes-<tag>.md)
tests\run-release-check.py <release> <work>   unpacks the zips into <work> and builds from them alone
release\publish-release.cmd                in the release folder (make-release copies it there): double-click to
                                           publish on github.com/hamed7ir/qt-rt; checks first, asks once, every
                                           step skips what is done; -DryRun works in a copy and changes nothing
```

the patches go on the official tarball with `git -c core.autocrlf=false apply` in the order of
`patches\qtbase\series.txt` (0004 only for the gl sdk), and `patches\qtdeclarative\series.txt` on the
qtdeclarative tarball.

## licence

qt is lgpl-3 (and gpl). the sdk keeps qt's licence files (`LICENSES` in every module), and the patches
here are under the same terms as the qt files they change. the qt sources are the official 6.12.1
tarballs from download.qt.io; the patches in `patches` turn them into this sdk.
