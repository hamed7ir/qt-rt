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
| `F:\qt-rt\sdk\qt6-arm32-static` | static arm32 qtbase, /MT, thinlto + pgo (counts from the surface 2), use this one |
| `F:\qt-rt\sdk\qt6-arm32-static-lto` | the same without pgo (for comparing) |
| `F:\qt-rt\sdk\qt6-arm32-static-instr` | the counting build for profiling runs (apps linked with it write .profraw) |

static qt, static crt (/MT): rt 8.1 has no ucrt unless it was updated, so nothing needs
vcruntime, msvcp or ucrtbase. an app is one exe that only imports windows system dlls.

the static libs hold llvm bitcode (thinlto). link them with rt2.4 lld-link. msvc link.exe or another
llvm can't read them.

modules: core, gui, widgets, network (schannel tls), sql + sqlite, concurrent, xml, testlib.
styles: fusion, windows, windowsvista. no opengl, no vulkan, no icu, no odbc.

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

the spec carries every path itself, so no vcvars is needed (an x64 vcvars environment doesn't hurt).
pgo: `CONFIG+=qtrt_pgo_gen` for a counting build, `CONFIG+=qtrt_pgo_use QTRT_PROFDATA=<file>` for the
final one. cmake: `-DQTRT_PGO=gen` or `-DQTRT_PGO=use -DQTRT_PROFDATA=<file>`.

every exe and dll gets pe subsystem version 6.02, so rt 8.1 loads it.

app links share a thinlto cache in `F:\qt-rt\ltocache` (8 gb at most, two weeks), so after the first link
an app relinks in seconds instead of minutes.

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

qt quick: qt's d3d11 backend needs shader model 5, the tegras have feature level 9_1, and qt 6 has no
angle/egl path any more. so qt quick only works with its software renderer (`QT_QUICK_BACKEND=software`).

## build qt

```
scripts\host-configure.cmd                 x64 host qtbase -> F:\qt-rt\build\host-qtbase
scripts\host-configure.cmd qttools         host lrelease/lupdate
scripts\arm32-configure.cmd lto            arm32 static qtbase -> F:\qt-rt\build\arm32-static-lto
scripts\arm32-configure.cmd instr          counting build for pgo -> build\arm32-static-instr
scripts\arm32-configure.cmd pgo <file>     final pgo build -> build\arm32-static-pgo
scripts\ninja-chunk.ps1 -BuildDir <dir> -Log <log>     ninja in 25 minute chunks (rc 2 = run it again)
cmake --install <dir>
tools\finish-sdk.py <sdk> <build>          licence texts + QT-RT-SOURCE.txt into the sdk
tools\export-patches.py                    patches\qtbase\*.patch from F:\qt-rt\src\qtbase (git index = tarball)
scripts\build-tests.cmd [sdk] [out] [arm32|arm32-instr|x64]   gallery, qtrt-probe, qtrt-tour (cmake + qmake)
tools\check-pe.py                          arm32, subsystem 6.02, static crt, every import on rt 8.1
tools\make-kit.py <tests out> <name> [--profile]   device kit -> C:\handoff\<name>.zip
tools\merge-profiles.py <out> <prof dir>...        .profraw from the tablets -> .profdata
scripts\pgo-build.ps1 -Profdata <file> -Tag <t>    pgo build -> the sdk (the thinlto one -> sdk\qt6-arm32-static-lto)
scripts\rebuild-all.ps1 -Tag <t> [-Kits <n>]       everything again from fresh build dirs (after a flag change)
tools\make-bench-kit.py <name>                     tour thinlto vs pgo on the tablet
scripts\x64-test-configure.cmd + tests\run-x64-checks.ps1   the 8.1 paths on this server (x64, test only)
```

the patches go on the official tarball with `git -c core.autocrlf=false apply` in the order of
`patches\qtbase\series.txt`.

## licence

qt is lgpl-3 (and gpl). the sdk keeps qt's licence files (`LICENSES` in every module), and the patches
here are under the same terms as the qt files they change. the qt sources are the official 6.12.1
tarballs from download.qt.io; the patches in `patches` turn them into this sdk.
