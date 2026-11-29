@echo off
rem undo dumps-on.cmd. run as administrator.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "LD=HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps"
whoami /groups | find "S-1-16-12288" >nul
if errorlevel 1 goto noadmin

set KITPARENT=0
for %%e in (qtrt-probe.exe gallery.exe qtrt-tour.exe qtrt-vlcqt.exe) do (
  reg query "%LD%\%%e" /v KitMadeLocalDumpsKey >nul 2>&1 && set KITPARENT=1
  reg delete "%LD%\%%e" /f >nul 2>&1
)
rem the LocalDumps key alone turns on dumps for every program: remove it only if the kit made it and it is empty
if "%KITPARENT%"=="1" call :dropparent
echo crash dumps for the kit's programs are off again.
pause
exit /b 0

:dropparent
set ITEMS=0
for /f "delims=" %%l in ('reg query "%LD%" 2^>nul ^| find "HKEY_"') do set /a ITEMS+=1
for /f "delims=" %%l in ('reg query "%LD%" 2^>nul ^| find "REG_"') do set /a ITEMS+=1
rem an empty key prints no HKEY_ and no REG_ line at all; anything else belongs to someone else, keep it
if %ITEMS% EQU 0 reg delete "%LD%" /f >nul 2>&1
exit /b 0

:noadmin
echo please right-click this file and choose "run as administrator".
pause
exit /b 1
