@echo off
rem configures one more qt module (qtsvg, qtimageformats, qttranslations) against an installed arm32 sdk, with
rem that sdk's qt-cmake.bat, and installs into it later (cmake --install). thinlto, no pgo (the profiles have no
rem counts for these modules).
rem usage: module-configure.cmd widgets|gl <module>
rem   widgets: F:\qt-rt\sdk\qt6-arm32-static     -> build dir F:\qt-rt\build\arm32-static-<module>
rem   gl:      F:\qt-rt\sdk\qt6-arm32-static-gl  -> build dir F:\qt-rt\build\arm32-static-gl-<module>
rem sources: F:\qt-rt\src\<module> (the official 6.12.1 tarball, unpatched)
setlocal
set KIND=%~1
set MOD=%~2
if "%MOD%"=="" goto usage
set VS=D:\Program Files\vs22buildtools
set NINJADIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja
set CMAKEDIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin
set SRC=F:\qt-rt\src\%MOD%
if not exist "%SRC%\CMakeLists.txt" (echo no sources in %SRC% & exit /b 2)
if "%KIND%"=="widgets" (
  set SDK=F:/qt-rt/sdk/qt6-arm32-static
  set BDIR=F:\qt-rt\build\arm32-static-%MOD%
) else if "%KIND%"=="gl" (
  set SDK=F:/qt-rt/sdk/qt6-arm32-static-gl
  set BDIR=F:\qt-rt\build\arm32-static-gl-%MOD%
) else goto usage
rem clean environment: the sdk's toolchain file carries every path
set "PATH=%CMAKEDIR%;%NINJADIR%;%SystemRoot%\System32;%SystemRoot%"
set INCLUDE=
set LIB=
set LIBPATH=
call "%SDK%\bin\qt-cmake.bat" -G Ninja -S %SRC% -B %BDIR% ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=%SDK% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF -DQT_UNITY_BUILD=ON -DQTRT_PGO=off -DQTRT_LTO_CACHE=F:/qt-rt/ltocache
exit /b %errorlevel%

:usage
echo usage: module-configure.cmd widgets^|gl qtsvg^|qtimageformats^|qttranslations
exit /b 2
