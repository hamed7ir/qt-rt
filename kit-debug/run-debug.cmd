@echo off
rem qt rt debug kit: finds why qtrt-tour stops at the start since the second build.
rem runs three tours one after another, with crash dumps on for qtrt-tour.exe only, then turns the dumps off.
rem   bin\kit1  = the tour from the first test kit (it ran fine on your surface 2)
rem   bin\cmake = the new tour, cmake build;  bin\qmake = the new tour, qmake build
rem run as administrator (right-click, run as administrator). about 3 minutes, hands off.
rem result: the results folder. zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
cd /d "%~dp0"
set "LD=HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps"
whoami /groups | find "S-1-16-12288" >nul
if errorlevel 1 goto noadmin

if not exist results\dumps mkdir results\dumps
set "LOG=%~dp0results\run-debug.log"
echo qt rt debug kit %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"

rem crash dumps for qtrt-tour.exe only. remember if the LocalDumps key is new, to remove it again at the end.
set NEWPARENT=0
reg query "%LD%" >nul 2>&1
if errorlevel 1 set NEWPARENT=1
reg add "%LD%\qtrt-tour.exe" /v DumpFolder /t REG_EXPAND_SZ /d "%~dp0results\dumps" /f >nul
reg add "%LD%\qtrt-tour.exe" /v DumpType /t REG_DWORD /d 2 /f >nul
reg add "%LD%\qtrt-tour.exe" /v DumpCount /t REG_DWORD /d 5 /f >nul

for %%b in (kit1 cmake qmake) do call :tour %%b

wevtutil qe Application /q:"*[System[Provider[@Name='Application Error' or @Name='Windows Error Reporting']]]" /c:12 /rd:true /f:text > "results\events.txt" 2>&1

rem dumps off again
reg delete "%LD%\qtrt-tour.exe" /f >nul 2>&1
if "%NEWPARENT%"=="1" call :dropparent
echo.
echo done, crash dumps are off again. zip the results folder and send it back.
pause
exit /b 0

:tour
echo [%TIME%] tour, %1 build
start "" /wait "bin\%1\qtrt-tour.exe" --rounds 1 --log "%~dp0results\tour-%1.txt"
echo tour %1 exit code %ERRORLEVEL% >> "%LOG%"
exit /b 0

:dropparent
rem the LocalDumps key alone turns on dumps for every program: remove it only if it is empty
set ITEMS=0
for /f "delims=" %%l in ('reg query "%LD%" 2^>nul ^| find "HKEY_"') do set /a ITEMS+=1
for /f "delims=" %%l in ('reg query "%LD%" 2^>nul ^| find "REG_"') do set /a ITEMS+=1
if %ITEMS% EQU 0 reg delete "%LD%" /f >nul 2>&1
exit /b 0

:noadmin
echo please right-click this file and choose "run as administrator".
pause
exit /b 1
