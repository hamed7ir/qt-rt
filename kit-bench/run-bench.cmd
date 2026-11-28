@echo off
rem qt rt speed check: the tour (it clicks through qt by itself) built two ways, thinlto only (bin\lto) and
rem thinlto + pgo (bin\pgo), in turn, 3 rounds each so heat and battery don't favour one. first the pgo probe
rem checks that the pgo build works. about 10 minutes. keep the tablet on power and leave it alone.
rem result: the results folder (bench-summary.txt has the totals). zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
cd /d "%~dp0"
if not exist results mkdir results
set "LOG=%~dp0results\run-bench.log"
echo qt rt bench %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1

echo [%TIME%] probe, pgo build (needs internet)
start "" /wait "bin\pgo\qtrt-probe.exe" --auto
echo probe pgo exit code %ERRORLEVEL% (= number of FAIL lines) >> "%LOG%"
if exist "bin\pgo\qtrt-probe-report.txt" move /y "bin\pgo\qtrt-probe-report.txt" "results\probe-pgo.txt" >nul
if exist "bin\pgo\qtrt-probe-events.txt" move /y "bin\pgo\qtrt-probe-events.txt" "results\probe-pgo-events.txt" >nul

for %%r in (1 2 3) do (
  call :tour lto %%r
  call :tour pgo %%r
)
findstr /b /c:"total" results\bench-*.txt > results\bench-summary.txt
type results\bench-summary.txt
echo.
echo done. zip the results folder and send it back.
pause
exit /b 0

:tour
echo [%TIME%] round %2, %1 build
start "" /wait "bin\%1\qtrt-tour.exe" --rounds 1 --log "%~dp0results\bench-%1-%2.txt"
echo round %2 %1 exit code %ERRORLEVEL% >> "%LOG%"
exit /b 0
