@echo off
rem configures one more qt module against an installed gl sdk, with that sdk's qt-cmake.bat
rem usage: gl-module-configure.cmd arm32|x86 qtshadertools|qtdeclarative
rem   arm32: F:\qt-rt\sdk\qt6-arm32-static-gl, clean environment (the toolchain file carries every path)
rem   x86:   F:\qt-rt\sdk\qt6-x86-static-gl-test (test only), inside the VS x64_x86 environment
rem qtdeclarative comes from F:\qt-rt\src-gl (its qt rt patch), qtshadertools from F:\qt-rt\src.
rem build dirs: D:\qt-rt-build\<arm32-static-gl|x86-static-gl-test>-<module>
setlocal
set MODE=%~1
set MOD=%~2
set VS=D:\Program Files\vs22buildtools
set NINJADIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja
set CMAKEDIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin
set SRC=F:\qt-rt\src\%MOD%
if "%MOD%"=="qtdeclarative" set SRC=F:\qt-rt\src-gl\qtdeclarative
if "%MODE%"=="x86" goto x86
if "%MODE%"=="arm32" goto arm32
echo usage: gl-module-configure.cmd arm32^|x86 qtshadertools^|qtdeclarative
exit /b 2

:arm32
set "PATH=%CMAKEDIR%;%NINJADIR%;%SystemRoot%\System32;%SystemRoot%"
set INCLUDE=
set LIB=
set LIBPATH=
set SDK=F:/qt-rt/sdk/qt6-arm32-static-gl
set BDIR=D:\qt-rt-build\arm32-static-gl-%MOD%
set EXTRA=-DQTRT_LTO_CACHE=D:/qt-rt-build/ltocache
goto go

:x86
call "%VS%\VC\Auxiliary\Build\vcvarsall.bat" x64_x86 >nul
if errorlevel 1 exit /b 1
set SDK=F:/qt-rt/sdk/qt6-x86-static-gl-test
set BDIR=D:\qt-rt-build\x86-static-gl-test-%MOD%
set EXTRA=-DQT_HOST_PATH=F:/qt-rt/sdk/host-x64 -DBUILD_WITH_PCH=OFF

:go
call "%SDK%\bin\qt-cmake.bat" -G Ninja -S %SRC% -B %BDIR% ^
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=%SDK% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF -DQT_UNITY_BUILD=ON %EXTRA%
exit /b %errorlevel%
