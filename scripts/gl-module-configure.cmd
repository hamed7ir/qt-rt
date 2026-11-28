@echo off
rem configures one more qt module against an installed gl sdk, with that sdk's qt-cmake.bat
rem usage: gl-module-configure.cmd arm32|arm32-instr|arm32-pgo|x86 qtshadertools|qtdeclarative [profdata]
rem   arm32: F:\qt-rt\sdk\qt6-arm32-static-gl, clean environment (the toolchain file carries every path)
rem   arm32-instr: the counting build against sdk\qt6-arm32-static-gl-instr (-fprofile-generate)
rem   arm32-pgo <profdata>: the final build from the counts, against sdk\qt6-arm32-static-gl, in the arm32-instr
rem     build dirs (unity static functions are named by their path); qtshadertools without pgo either way
rem     (no app links it: qsb runs on the host)
rem   x86:   F:\qt-rt\sdk\qt6-x86-static-gl-test (test only), inside the VS x64_x86 environment
rem qtdeclarative comes from F:\qt-rt\src-gl (its qt rt patch), qtshadertools from F:\qt-rt\src.
rem build dirs: D:\qt-rt-build\<arm32-static-gl|arm32-static-gl-instr|x86-static-gl-test>-<module>
setlocal
set MODE=%~1
set MOD=%~2
set PROF=%~3
set VS=D:\Program Files\vs22buildtools
set NINJADIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja
set CMAKEDIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin
set SRC=F:\qt-rt\src\%MOD%
if "%MOD%"=="qtdeclarative" set SRC=F:\qt-rt\src-gl\qtdeclarative
if "%MODE%"=="x86" goto x86
if "%MODE%"=="arm32" goto arm32
if "%MODE%"=="arm32-instr" goto arm32
if "%MODE%"=="arm32-pgo" goto arm32
echo usage: gl-module-configure.cmd arm32^|arm32-instr^|arm32-pgo^|x86 qtshadertools^|qtdeclarative [profdata]
exit /b 2

:arm32
set "PATH=%CMAKEDIR%;%NINJADIR%;%SystemRoot%\System32;%SystemRoot%"
set INCLUDE=
set LIB=
set LIBPATH=
set SDK=F:/qt-rt/sdk/qt6-arm32-static-gl
set BDIR=D:\qt-rt-build\arm32-static-gl-%MOD%
set EXTRA=-DQTRT_LTO_CACHE=D:/qt-rt-build/ltocache
if "%MODE%"=="arm32" goto go
set BDIR=D:\qt-rt-build\arm32-static-gl-instr-%MOD%
set PGOARGS=-DQTRT_PGO=gen
if "%MODE%"=="arm32-instr" set SDK=F:/qt-rt/sdk/qt6-arm32-static-gl-instr
if "%MODE%"=="arm32-pgo" set PGOARGS=-DQTRT_PGO=use -DQTRT_PROFDATA=%PROF%
if "%MOD%"=="qtshadertools" set PGOARGS=-DQTRT_PGO=off
set EXTRA=%EXTRA% %PGOARGS%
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
