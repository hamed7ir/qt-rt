@echo off
rem qt rt profiling run. the counting builds in bin-instr count what qt's code does while the tour, the probe
rem and the gallery run; the final qt is then built from those counts (pgo). about 15 minutes. keep the
rem tablet on power and hands off while the tour runs.
rem result: prof\*.profraw and results\. zip both folders and send them back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
cd /d "%~dp0"
if not exist "bin-instr\qtrt-tour.exe" (
  echo bin-instr\qtrt-tour.exe is missing.
  pause
  exit /b 1
)
if not exist prof mkdir prof
if not exist results mkdir results
set "LOG=%~dp0results\run-profile.log"
rem %%m: one file per program, runs of the same program add up in it
set "LLVM_PROFILE_FILE=%~dp0prof\qtrt-%%m.profraw"

echo qt rt profiling run %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1

echo [%TIME%] tour, 3 rounds (it runs by itself)
start "" /wait "bin-instr\qtrt-tour.exe" --rounds 3 --log "%~dp0results\tour-instr.txt"
echo tour exit code %ERRORLEVEL% >> "%LOG%"

echo [%TIME%] probe (needs internet)
start "" /wait "bin-instr\qtrt-probe.exe" --auto
echo probe exit code %ERRORLEVEL% >> "%LOG%"
if exist "bin-instr\qtrt-probe-report.txt" move /y "bin-instr\qtrt-probe-report.txt" "results\probe-instr.txt" >nul
if exist "bin-instr\qtrt-probe-events.txt" move /y "bin-instr\qtrt-probe-events.txt" "results\probe-instr-events.txt" >nul

echo.
echo [%TIME%] now the widgets gallery opens. use it for two or three minutes like a normal app:
echo every tab, the style box, the sliders, type in the text boxes, open the menus. then close it.
start "" /wait "bin-instr\gallery.exe"
echo gallery exit code %ERRORLEVEL% >> "%LOG%"

dir /-c prof >> "%LOG%"
echo.
echo done. zip the prof and results folders and send them back.
pause
exit /b 0
