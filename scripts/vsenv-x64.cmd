@echo off
rem runs the given command inside the VS 2022 Build Tools x64 environment (host builds only)
call "D:\Program Files\vs22buildtools\VC\Auxiliary\Build\vcvarsall.bat" x64 >nul
if errorlevel 1 exit /b 1
%*
