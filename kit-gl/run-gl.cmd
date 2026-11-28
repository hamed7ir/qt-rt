@echo off
rem qt rt gpu check: qt quick and a QOpenGLWidget drawn by the gpu through angle (opengl es on d3d9 or d3d11),
rem next to the software renderer; a qt quick app without the angle dlls (must start on the software renderer);
rem the qml jit against the interpreter; qt quick's threaded render loop (the default on angle is the basic one,
rem rendering on the gui thread). 8 runs, about 15 seconds each, each one shows a window that closes
rem by itself. result: the results folder (gl-summary.txt has one line per run). zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "KIT=%~dp0"
cd /d "%KIT%"
if not exist results mkdir results
set "LOG=%KIT%results\run-gl.log"
echo qt rt gl %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1
wmic path Win32_VideoController get Name,DriverVersion,VideoModeDescription /format:list >> "%LOG%" 2>&1

set QTRT_SECONDS=10
rem (each app ends itself 60 s after QTRT_SECONDS if it hangs, and shows no error dialog on a crash)
rem the platform plugin says which angle backend it picked (feature level probe) in the events files
set "QT_LOGGING_RULES=qt.qpa.gl.debug=true"

call :run glwidget-auto bin\glwidget\qtrt-glwidget.exe
call :run glwidget-d3d9 bin\glwidget\qtrt-glwidget.exe "QT_ANGLE_PLATFORM=d3d9"
call :run quick-auto bin\quick\qtrt-quick.exe "QSG_INFO=1"
call :run quick-auto-interpreter bin\quick\qtrt-quick.exe "QV4_FORCE_INTERPRETER=1"
call :run quick-d3d9 bin\quick\qtrt-quick.exe "QT_ANGLE_PLATFORM=d3d9"
call :run quick-threaded-loop bin\quick\qtrt-quick.exe "QSG_RENDER_LOOP=threaded" "QSG_INFO=1"
call :run quick-software bin\quick\qtrt-quick.exe "QT_QUICK_BACKEND=software"
call :run quick-no-angle-dlls bin\quick-noangle\qtrt-quick.exe

if exist results\gl-summary.txt del results\gl-summary.txt
for %%f in (results\*.result.txt) do type "%%f" >> results\gl-summary.txt
type results\gl-summary.txt
echo.
echo done. zip the results folder and send it back.
pause
exit /b 0

:run
rem %1 = run name, %2 = exe, then "NAME=VALUE" settings for this run only
setlocal
set "RUN=%~1"
set "EXE=%~2"
shift
shift
:runargs
if "%~1"=="" goto runit
set "%~1"
shift
goto runargs
:runit
rem no leftovers from an earlier run of the kit pass as this run's result
del /q "results\%RUN%.*" 2>nul
echo [%TIME%] %RUN%
echo [%TIME%] %RUN% start >> "%LOG%"
start "" /wait "%EXE%" --log "%KIT%results\%RUN%"
echo [%TIME%] %RUN% exit code %ERRORLEVEL% >> "%LOG%"
if not exist "results\%RUN%.result.txt" echo %RUN% NO RESULT, see run-gl.log and %RUN%.events.txt> "results\%RUN%.result.txt"
endlocal
exit /b 0
