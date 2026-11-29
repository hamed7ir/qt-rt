@echo off
rem qt rt shader cache check: does qt keep its compiled shaders between starts on angle's opengl es 2.0 (d3d9)?
rem qt quick starts 3 times with no shader cache (like the builds before), then 4 times with it: the first of
rem those fills the cache, the next ones should load the shaders from it and reach the first frame sooner.
rem then qt's per-program cache alone, the qml tour, the QOpenGLWidget and the software renderer. 14 runs,
rem about 15 seconds each, each one shows a window that closes by itself. about 4 minutes.
rem result: the results folder (gl-cache-summary.txt has one line per run). zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "KIT=%~dp0"
cd /d "%KIT%"
if not exist results mkdir results
set "LOG=%KIT%results\run-gl-cache.log"
set "SUM=%KIT%results\gl-cache-summary.txt"
echo qt rt gl shader cache %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1
wmic path Win32_VideoController get Name,DriverVersion /format:list >> "%LOG%" 2>&1
if exist "%SUM%" del "%SUM%"

set QTRT_SECONDS=10
rem (each app ends itself 60 s after QTRT_SECONDS if it hangs, and shows no error dialog on a crash)
rem the events files get the angle backend, qt's shader cache lines and qt quick's pipeline cache lines
set "QT_LOGGING_RULES=qt.qpa.gl.debug=true;qt.opengl.diskcache.debug=true;qt.scenegraph.general.debug=true;qt.rhi.general.debug=true"
rem every start of the kit gets new, empty cache folders: %LOCALAPPDATA%\qtrt-cache-<number> (and -legacy,
rem -tour, -glw: the tour and the QOpenGLWidget start cold too, not from the main scene's cache)
set "QTRT_APP_NAME=qtrt-cache-%RANDOM%%RANDOM%"
echo cache folders %LOCALAPPDATA%\%QTRT_APP_NAME% (and -legacy, -tour, -glw) >> "%LOG%"

rem no shader cache at all, as before (the first start also reads angle from the flash once)
call :run quick-nocache-1 bin\quick\qtrt-quick.exe "QT_DISABLE_SHADER_DISK_CACHE=1"
call :run quick-nocache-2 bin\quick\qtrt-quick.exe "QT_DISABLE_SHADER_DISK_CACHE=1"
call :run quick-nocache-3 bin\quick\qtrt-quick.exe "QT_DISABLE_SHADER_DISK_CACHE=1"
rem with the cache: the first start fills it, the next ones load from it
call :run quick-cache-1 bin\quick\qtrt-quick.exe
call :run quick-cache-2 bin\quick\qtrt-quick.exe
call :run quick-cache-3 bin\quick\qtrt-quick.exe
call :run quick-cache-4 bin\quick\qtrt-quick.exe
rem only qt's per-program disk cache (qt quick's own pipeline cache off), in its own folder
call :run quick-legacy-1 bin\quick\qtrt-quick.exe "QSG_RHI_DISABLE_DISK_CACHE=1" "QTRT_APP_NAME=%QTRT_APP_NAME%-legacy"
call :run quick-legacy-2 bin\quick\qtrt-quick.exe "QSG_RHI_DISABLE_DISK_CACHE=1" "QTRT_APP_NAME=%QTRT_APP_NAME%-legacy"
rem the qml tour: more shaders as its pages change
call :run tour-cache-1 bin\quick\qtrt-quick.exe "QTRT_TOUR=1" "QTRT_APP_NAME=%QTRT_APP_NAME%-tour"
call :run tour-cache-2 bin\quick\qtrt-quick.exe "QTRT_TOUR=1" "QTRT_APP_NAME=%QTRT_APP_NAME%-tour"
rem a QOpenGLWidget with cacheable shaders
call :run glwidget-cache-1 bin\glwidget\qtrt-glwidget.exe "QTRT_APP_NAME=%QTRT_APP_NAME%-glw"
call :run glwidget-cache-2 bin\glwidget\qtrt-glwidget.exe "QTRT_APP_NAME=%QTRT_APP_NAME%-glw"
rem the software renderer still works
call :run quick-software bin\quick\qtrt-quick.exe "QT_QUICK_BACKEND=software"

rem what landed in the cache folders
dir /s /a-d "%LOCALAPPDATA%\%QTRT_APP_NAME%" > results\cache-files.txt 2>&1
for %%s in (legacy tour glw) do dir /s /a-d "%LOCALAPPDATA%\%QTRT_APP_NAME%-%%s" >> results\cache-files.txt 2>&1
type "%SUM%"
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
if not exist "results\%RUN%.result.txt" echo %RUN% NO RESULT, see run-gl-cache.log and %RUN%.events.txt>> "%SUM%"
if exist "results\%RUN%.result.txt" for /f "usebackq delims=" %%l in ("results\%RUN%.result.txt") do echo %RUN% %%l>> "%SUM%"
endlocal
exit /b 0
