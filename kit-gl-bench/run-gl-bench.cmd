@echo off
rem qt rt gl speed check: the qt quick tour built two ways, gl thinlto only (bin\lto) and gl thinlto + pgo (bin\pgo,
rem from your profiling run), in turn, 3 rounds so heat and battery don't favour one. each build runs the tour on
rem the gpu and on the software renderer: on the gpu fps stays at 60 and pgo shows in the cpu use, the software
rem renderer is cpu-bound so pgo shows in its fps; js time and the time to the first frame come along. about 9
rem minutes. keep the tablet on power and leave it alone.
rem result: the results folder (gl-bench-summary.txt has one line per run). zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "KIT=%~dp0"
cd /d "%KIT%"
if not exist results mkdir results
set "LOG=%KIT%results\run-gl-bench.log"
set "SUM=%KIT%results\gl-bench-summary.txt"
echo qt rt gl bench %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1
wmic path Win32_VideoController get Name,DriverVersion /format:list >> "%LOG%" 2>&1
if exist "%SUM%" del "%SUM%"

set QTRT_TOUR=1
for %%r in (1 2 3) do (
  call :run lto gpu %%r
  call :run pgo gpu %%r
  call :run lto software %%r
  call :run pgo software %%r
)
type "%SUM%"
echo.
echo done. zip the results folder and send it back.
pause
exit /b 0

:run
rem %1 = lto|pgo, %2 = gpu|software, %3 = round
setlocal
set "RUN=%1-%2-%3"
set QTRT_SECONDS=30
if "%2"=="software" set QT_QUICK_BACKEND=software
del /q "results\%RUN%.*" 2>nul
echo [%TIME%] round %3, %1 build, %2
echo [%TIME%] %RUN% start >> "%LOG%"
start "" /wait "bin\%1\qtrt-quick.exe" --log "%KIT%results\%RUN%"
echo [%TIME%] %RUN% exit code %ERRORLEVEL% >> "%LOG%"
if not exist "results\%RUN%.result.txt" echo %RUN% NO RESULT>> "%SUM%"
if exist "results\%RUN%.result.txt" for /f "usebackq delims=" %%l in ("results\%RUN%.result.txt") do echo %RUN% %%l>> "%SUM%"
endlocal
exit /b 0
