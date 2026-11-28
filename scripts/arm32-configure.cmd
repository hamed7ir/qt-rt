@echo off
rem static ARM32 qtbase (thumbv7a-pc-windows-msvc, rt2.4, /MT) for RT 8.1 and Windows 10 ARM32 15035.
rem usage: arm32-configure.cmd lto              ThinLTO          -> F:\qt-rt\sdk\qt6-arm32-static
rem        arm32-configure.cmd instr            + -fprofile-generate -> F:\qt-rt\sdk\qt6-arm32-static-instr
rem        arm32-configure.cmd pgo <profdata>   + -fprofile-use  -> F:\qt-rt\sdk\qt6-arm32-static (scripts\pgo-build.ps1)
rem the pgo build MUST run in the instr build's folder (arm32-static-instr): the profile names static functions
rem of the generated unity files by their full path, so another folder silently loses those counts. The pgo
rem variant uses that folder by default; move the old instr build dir away first (scripts\pgo-build.ps1 does).
rem optional 3rd argument: another build folder name under F:\qt-rt\build
rem        arm32-configure.cmd gl               ThinLTO + opengl (angle through egl, loaded at run time)
rem                                             -> F:\qt-rt\sdk\qt6-arm32-static-gl; sources F:\qt-rt\src-gl
rem                                             (qtbase + patch 0004), build dir D:\qt-rt-build (F: is short of space)
setlocal
set SRC=F:\qt-rt\src
set BLD=F:\qt-rt\build
set VS=D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake
set VARIANT=%1
set PGO=off
set PROF=
set PREFIX=F:/qt-rt/sdk/qt6-arm32-static
set GLARGS=-DFEATURE_opengl=OFF -DINPUT_opengl=no
set ANGLE=F:/qt-rt/work/angle-v14
if "%VARIANT%"=="lto" goto go
if "%VARIANT%"=="gl" (set SRC=F:\qt-rt\src-gl& set BLD=D:\qt-rt-build& set PREFIX=F:/qt-rt/sdk/qt6-arm32-static-gl& goto glargs)
rem gl-instr: the counting gl build (-> sdk\qt6-arm32-static-gl-instr); gl-pgo <profdata>: the final gl build from
rem those counts, in the SAME folder (arm32-static-gl-instr: unity static functions are named by their path)
if "%VARIANT%"=="gl-instr" (set SRC=F:\qt-rt\src-gl& set BLD=D:\qt-rt-build& set PGO=gen& set PREFIX=F:/qt-rt/sdk/qt6-arm32-static-gl-instr& goto glargs)
if "%VARIANT%"=="gl-pgo" (set SRC=F:\qt-rt\src-gl& set BLD=D:\qt-rt-build& set PGO=use& set PROF=%~2& set PREFIX=F:/qt-rt/sdk/qt6-arm32-static-gl& goto glargs)
if "%VARIANT%"=="instr" (set PGO=gen& set PREFIX=F:/qt-rt/sdk/qt6-arm32-static-instr& goto go)
rem the pgo build installs as THE sdk (target_qt.conf keeps HostData relative to the prefix: no renaming later)
if "%VARIANT%"=="pgo" (set PGO=use& set PROF=%~2& set PREFIX=F:/qt-rt/sdk/qt6-arm32-static& goto go)
echo usage: arm32-configure.cmd lto^|instr^|pgo^|gl [profdata] [build folder name]
exit /b 2

:glargs
rem opengl stays "dynamic" (nothing links opengl32 or libEGL); egl = the headers of venetium's angle, the import
rem lib only satisfies FindEGL's link test. lto cache next to the build dir.
set GLARGS=-DFEATURE_opengl=ON -DFEATURE_egl=ON -DEGL_INCLUDE_DIR=%ANGLE%/include -DEGL_LIBRARY=%ANGLE%/lib-arm32/libEGL.lib -DQTRT_LTO_CACHE=D:/qt-rt-build/ltocache

:go
set BDIR=arm32-static-%VARIANT%
if "%VARIANT%"=="pgo" set BDIR=arm32-static-instr
if "%VARIANT%"=="gl-pgo" set BDIR=arm32-static-gl-instr
if not "%~3"=="" set BDIR=%~3
"%VS%\CMake\bin\cmake.exe" -G Ninja -DCMAKE_MAKE_PROGRAM="%VS%\Ninja\ninja.exe" ^
  -S %SRC%\qtbase -B %BLD%\%BDIR% ^
  -DCMAKE_TOOLCHAIN_FILE=D:/repo/qt-rt/cmake/thumbv7a-windows-rt24.cmake ^
  -DQTRT_PGO=%PGO% -DQTRT_PROFDATA=%PROF% ^
  -DQT_HOST_PATH=F:/qt-rt/sdk/host-x64 ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_INSTALL_PREFIX=%PREFIX% ^
  -DBUILD_SHARED_LIBS=OFF ^
  -DQT_QMAKE_TARGET_MKSPEC=win32-arm-clang-rt24 ^
  -DFEATURE_static_runtime=ON -DFEATURE_relocatable=ON -DFEATURE_optimize_size=OFF -DFEATURE_ltcg=OFF -DFEATURE_intelcet=OFF ^
  -DFEATURE_cxx20=ON ^
  %GLARGS% -DFEATURE_vulkan=OFF -DFEATURE_dbus=OFF ^
  -DFEATURE_ssl=ON -DFEATURE_schannel=ON -DFEATURE_openssl=OFF ^
  -DFEATURE_icu=OFF -DFEATURE_winsdkicu=OFF -DFEATURE_windows_ioring=OFF -DFEATURE_cpp_winrt=OFF ^
  -DFEATURE_sql_odbc=OFF ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DQT_EXTRA_DEFINES=QT_WIN_SERVER_2016_COMPAT ^
  -DQT_UNITY_BUILD=ON
exit /b %errorlevel%
