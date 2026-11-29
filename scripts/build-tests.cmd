@echo off
rem builds the test apps (Qt's widgets gallery + qtrt-probe) against an installed Qt RT SDK,
rem with CMake (the SDK's qt-cmake.bat) and with qmake (+ nmake). qtrt-vlcqt (VLC 3.0.24's Qt 6 setup: svg,
rem static plugins, gui-private) is built with qmake only, like VLC's configure does.
rem usage: build-tests.cmd [sdk folder] [out folder] [arm32|arm32-instr|x64] [extra qmake args...]
rem   arm32 (default): clean environment, the target spec and the toolchain file carry every path
rem   arm32-instr: counting (PGO) apps against the instrumented SDK, CMake only (-DQTRT_PGO=gen)
rem   x64: the x64 test SDK (scripts\x64-test-configure.cmd), inside the VS x64 environment
setlocal
set SDK=%~1
if "%SDK%"=="" set SDK=F:\qt-rt\sdk\qt6-arm32-static
set OUT=%~2
if "%OUT%"=="" set OUT=F:\qt-rt\out\tests\lto
set MODE=%~3
if "%MODE%"=="" set MODE=arm32
set QMAKEEXTRA=%4 %5 %6
set VS=D:\Program Files\vs22buildtools
set NINJADIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja
set CMAKEDIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin
set NMAKE=%VS%\VC\Tools\MSVC\14.44.35207\bin\Hostx64\x64\nmake.exe
if "%MODE%"=="x64" (
  call "%VS%\VC\Auxiliary\Build\vcvarsall.bat" x64 >nul
) else (
  set "PATH=%CMAKEDIR%;%NINJADIR%;%SystemRoot%\System32;%SystemRoot%"
  set INCLUDE=
  set LIB=
  set LIBPATH=
)
set QMAKE=%SDK%\bin\qmake.bat
rem the x64 test SDK was built with QT_HOST_PATH, so its apps need it too (Qt6CoreTools is in host-x64)
set CMAKEEXTRA=
if "%MODE%"=="x64" set CMAKEEXTRA=-DQT_HOST_PATH=F:/qt-rt/sdk/host-x64
rem the counting build: apps link the profile runtime (and count their own code too)
if "%MODE%"=="arm32-instr" set CMAKEEXTRA=-DQTRT_PGO=gen
rem (not RC: CMake reads an RC environment variable as the resource compiler)
set ERRS=0

call :cmake gallery F:\qt-rt\src\qtbase\examples\widgets\gallery
call :cmake probe D:\repo\qt-rt\tests\qtrt-probe
call :cmake tour D:\repo\qt-rt\tests\qtrt-tour
rem the x64 test SDK (built with QT_HOST_PATH) has no qmake; qmake is checked on arm32.
rem the profiling kit uses the cmake builds only.
if "%MODE%"=="x64" goto done
if "%MODE%"=="arm32-instr" goto done
call :qmake gallery F:\qt-rt\src\qtbase\examples\widgets\gallery\gallery.pro
call :qmake probe D:\repo\qt-rt\tests\qtrt-probe\qtrt-probe.pro
call :qmake tour D:\repo\qt-rt\tests\qtrt-tour\qtrt-tour.pro
call :qmake vlcqt D:\repo\qt-rt\tests\qtrt-vlcqt\qtrt-vlcqt.pro
:done
echo build-tests rc=%ERRS%
exit /b %ERRS%

:cmake
echo === cmake %1
call "%SDK%\bin\qt-cmake.bat" -G Ninja -S "%~2" -B "%OUT%\cmake\%1" -DCMAKE_BUILD_TYPE=Release %CMAKEEXTRA%
if errorlevel 1 (set ERRS=1& exit /b 1)
"%NINJADIR%\ninja.exe" -C "%OUT%\cmake\%1" -j 8
if errorlevel 1 set ERRS=1
exit /b 0

:qmake
echo === qmake %1
if not exist "%OUT%\qmake\%1" mkdir "%OUT%\qmake\%1"
pushd "%OUT%\qmake\%1"
call "%QMAKE%" "%~2" "CONFIG-=debug_and_release" "CONFIG+=release" %QMAKEEXTRA%
if errorlevel 1 (set ERRS=1& popd & exit /b 1)
"%NMAKE%" /nologo
if errorlevel 1 set ERRS=1
popd
exit /b 0
