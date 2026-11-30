# qt rt 6.12.1-rt1

qt 6.12.1 for 32-bit arm windows: the surface rt (tegra 3) and the surface 2 (tegra 4), on windows rt 8.1 and
windows 10 arm32 build 15035. qt 6 never supported this target. static libraries, static crt (/MT), thinlto +
pgo, built with llvm rt2.4.

## what's in it

- `qt6-arm32-static`: qtbase + qtsvg. widgets, network (https through schannel, also on 8.1), sql + sqlite,
  xml, concurrent, svg. use this one for widgets apps.
- `qt6-arm32-static-gl`: the same qtbase with opengl es through angle, plus qt quick, qml (with the qml jit),
  qt quick controls, qtshadertools and qtsvg. qt quick draws on the gpu: on the surface rt about 4x faster than
  the software renderer. angle's dlls are in its `angle` folder.
- `host-x64`: the tools that run on your pc: moc, rcc, uic, qmake, qsb, qmlcachegen, lrelease and the rest.
  x64 windows, needs the visual c++ 2015-2022 runtime.
- `qt-rt-6.12.1-rt1-source.zip`: the patches, the build scripts, the toolchain file, the test apps and kits.

## tested on the tablets

- surface rt, windows rt 8.1: the widgets kit (the probe's 40 checks in a cmake and a qmake build, the tour,
  the widgets gallery, a check of the qt parts vlc's interface needs) and the gpu kits (qt quick, a
  QOpenGLWidget, the qml jit, the shader cache).
- surface 2, windows 10 15035: the widgets kits, the gpu kits, and the profiling runs the pgo comes from.

## what you need

- llvm rt2.4 (clang-cl and lld-link): github.com/hamed7ir/llvm-rt1, release rt2.4-23.1.1. the libraries hold
  llvm bitcode (thinlto), so only rt2.4's lld-link can link them.
- msvc 14.44 with the arm (32-bit) libraries, and the windows 10 sdk 10.0.19041 (the last one with arm32
  libraries).
- cmake 3.25 or newer with ninja, or nmake for qmake.

## setup

1. unpack the three sdk zips into one folder, for example `C:\qt-rt`. keep the folder names:
   `qt6-arm32-static`, `qt6-arm32-static-gl` and `host-x64` have to sit side by side.
2. make junctions without spaces for msvc and the windows sdk, for example:

   ```
   mklink /J C:\tc\msvc "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\14.44.35207"
   mklink /J C:\tc\winsdk "C:\Program Files (x86)\Windows Kits\10"
   ```

3. tell the sdk where the tools are (environment variables, or the same names as `-D` options for cmake and
   `NAME=value` arguments for qmake):

   ```
   set QTRT_LLVM=C:\rt24
   set QTRT_MSVC=C:\tc\msvc
   set QTRT_WINSDK=C:\tc\winsdk
   ```

   optional: `QTRT_LTO_CACHE=<folder>` keeps a thinlto cache, then the next links take seconds. without the
   three, the sdk stops with a message that says which one is missing.

## build an app

cmake:

```
C:\qt-rt\qt6-arm32-static\bin\qt-cmake.bat -G Ninja -S <src> -B <build> -DCMAKE_BUILD_TYPE=Release
ninja -C <build>
```

qmake:

```
C:\qt-rt\qt6-arm32-static\bin\qmake.bat <app>.pro "CONFIG-=debug_and_release" "CONFIG+=release"
nmake
```

the exe imports only windows system dlls, and gets subsystem version 6.02, so rt 8.1 runs it. with the gl
sdk, put `angle\libEGL.dll` and `angle\libGLESv2.dll` next to your exe (without them qt quick falls back to
its software renderer).

## good to know

- qt keeps compiled shaders between starts, also on opengl es 2.0. on the surface rt qt quick reaches its first
  frame 0.4 s sooner from the second start on. `QT_DISABLE_SHADER_DISK_CACHE=1` turns it off.
- on rt 8.1 a qml window with `visible: true` starts its scene graph while the qml loads, before
  `engine.load()` returns. connect to its signals before loading, or show the window yourself afterwards.
- plain widgets paint on the cpu, like in every qt 6 build.
- not tested yet: qt quick shapes and multieffect on shader model 2, lumia / adreno gpus.

## licence

qt is lgpl-3 (and gpl). each sdk has qt's licence texts in `LICENSES`, and `QT-RT-SOURCE.txt` says what it was
built from: the official 6.12.1 tarballs from download.qt.io plus the patches in the source zip. if you ship an
app linked with this static qt, follow the lgpl: ship the licence texts and let people relink (your object
files, or the sources plus these patches). angle (in the gl sdk) is bsd licensed, see `angle\LICENSE-angle.txt`.
