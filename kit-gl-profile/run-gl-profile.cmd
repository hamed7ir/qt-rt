@echo off
rem qt rt gl profiling run. the counting builds in bin-instr count what qt's code does while qt quick runs (the
rem tour of controls, lists, text, animations and effects: on the gpu, with the qml interpreter, on the software
rem renderer; the demo scene with the basic and the threaded render loop), a QOpenGLWidget, the widgets tour and
rem the probe. the final gl qt is then built from those counts (pgo). about 10 minutes, every window runs and
rem closes by itself. keep the tablet on power and hands off.
rem result: prof\*.profraw and results\. zip both folders and send them back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "KIT=%~dp0"
cd /d "%KIT%"
if not exist "bin-instr\qtrt-quick.exe" (
  echo bin-instr\qtrt-quick.exe is missing.
  pause
  exit /b 1
)
if not exist prof mkdir prof
if not exist results mkdir results
set "LOG=%KIT%results\run-gl-profile.log"
rem %%m: one file per program, runs of the same program add up in it
set "LLVM_PROFILE_FILE=%KIT%prof\qtrt-%%m.profraw"

echo qt rt gl profiling run %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1
wmic path Win32_VideoController get Name,DriverVersion /format:list >> "%LOG%" 2>&1

call :quick quick-tour-gpu 120 "QTRT_TOUR=1"
call :quick quick-tour-interpreter 50 "QTRT_TOUR=1" "QV4_FORCE_INTERPRETER=1"
call :quick quick-tour-software 50 "QTRT_TOUR=1" "QT_QUICK_BACKEND=software"
call :quick quick-main-gpu 25
call :quick quick-main-threaded 25 "QSG_RENDER_LOOP=threaded"
call :exe glwidget 25 qtrt-glwidget.exe

echo [%TIME%] widgets tour, 2 rounds (it runs by itself)
start "" /wait "bin-instr\qtrt-tour.exe" --rounds 2 --log "%KIT%results\tour-instr.txt"
echo tour exit code %ERRORLEVEL% >> "%LOG%"

echo [%TIME%] probe (needs internet)
start "" /wait "bin-instr\qtrt-probe.exe" --auto
echo probe exit code %ERRORLEVEL% >> "%LOG%"
if exist "bin-instr\qtrt-probe-report.txt" move /y "bin-instr\qtrt-probe-report.txt" "results\probe-instr.txt" >nul
if exist "bin-instr\qtrt-probe-events.txt" move /y "bin-instr\qtrt-probe-events.txt" "results\probe-instr-events.txt" >nul

dir /-c prof >> "%LOG%"
echo.
echo done. zip the prof and results folders and send them back.
pause
exit /b 0

:quick
rem %1 = run name, %2 = seconds, then "NAME=VALUE" settings for this run only
setlocal
set "RUN=%~1"
set "QTRT_SECONDS=%~2"
shift
shift
:quickargs
if "%~1"=="" goto quickrun
set "%~1"
shift
goto quickargs
:quickrun
del /q "results\%RUN%.*" 2>nul
echo [%TIME%] %RUN%, %QTRT_SECONDS% s
echo [%TIME%] %RUN% start >> "%LOG%"
start "" /wait "bin-instr\qtrt-quick.exe" --log "%KIT%results\%RUN%"
echo [%TIME%] %RUN% exit code %ERRORLEVEL% >> "%LOG%"
endlocal
exit /b 0

:exe
rem %1 = run name, %2 = seconds, %3 = exe in bin-instr
setlocal
set "QTRT_SECONDS=%~2"
del /q "results\%~1.*" 2>nul
echo [%TIME%] %~1, %~2 s
echo [%TIME%] %~1 start >> "%LOG%"
start "" /wait "bin-instr\%~3" --log "%KIT%results\%~1"
echo [%TIME%] %~1 exit code %ERRORLEVEL% >> "%LOG%"
endlocal
exit /b 0
