@echo off
rem builds the gl test apps (tests\qtrt-quick, tests\qtrt-glwidget) against a gl sdk with its qt-cmake.bat,
rem and copies the sdk's angle dlls (libEGL.dll, libGLESv2.dll) next to each exe.
rem usage: build-gl-tests.cmd arm32|x86 [out folder]   (JOBS=n in the environment: ninja jobs, default 8)
rem   arm32: F:\qt-rt\sdk\qt6-arm32-static-gl, clean environment -> default out F:\qt-rt\out\tests\gl-arm32
rem   x86:   F:\qt-rt\sdk\qt6-x86-static-gl-test (test only), VS x64_x86 environment -> F:\qt-rt\out\tests\gl-x86
setlocal
set MODE=%~1
set VS=D:\Program Files\vs22buildtools
set NINJADIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja
set CMAKEDIR=%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin
if "%MODE%"=="arm32" goto arm32
if "%MODE%"=="x86" goto x86
echo usage: build-gl-tests.cmd arm32^|x86 [out folder]
exit /b 2

:arm32
set "PATH=%CMAKEDIR%;%NINJADIR%;%SystemRoot%\System32;%SystemRoot%"
set INCLUDE=
set LIB=
set LIBPATH=
set SDK=F:\qt-rt\sdk\qt6-arm32-static-gl
set OUT=F:\qt-rt\out\tests\gl-arm32
set CMAKEEXTRA=
goto go

:x86
call "%VS%\VC\Auxiliary\Build\vcvarsall.bat" x64_x86 >nul
if errorlevel 1 exit /b 1
set SDK=F:\qt-rt\sdk\qt6-x86-static-gl-test
set OUT=F:\qt-rt\out\tests\gl-x86
set CMAKEEXTRA=-DQT_HOST_PATH=F:/qt-rt/sdk/host-x64

:go
if not "%~2"=="" set OUT=%~2
if "%JOBS%"=="" set JOBS=8
rem (not RC: CMake reads an RC environment variable as the resource compiler)
set ERRS=0
call :cmake quick D:\repo\qt-rt\tests\qtrt-quick
call :cmake glwidget D:\repo\qt-rt\tests\qtrt-glwidget
echo build-gl-tests rc=%ERRS%
exit /b %ERRS%

:cmake
echo === cmake %1
call "%SDK%\bin\qt-cmake.bat" -G Ninja -S "%~2" -B "%OUT%\%1" -DCMAKE_BUILD_TYPE=Release %CMAKEEXTRA%
if errorlevel 1 (set ERRS=1& exit /b 1)
"%NINJADIR%\ninja.exe" -C "%OUT%\%1" -j %JOBS%
if errorlevel 1 (set ERRS=1& exit /b 1)
copy /y "%SDK%\angle\libEGL.dll" "%OUT%\%1\" >nul
copy /y "%SDK%\angle\libGLESv2.dll" "%OUT%\%1\" >nul
exit /b 0
