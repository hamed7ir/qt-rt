@echo off
rem qt rt test kit: runs qtrt-probe (cmake and qmake builds), then opens the widgets gallery (both builds).
rem the probe needs internet for its dns and https checks. result: the results folder. zip it and send it back.
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
cd /d "%~dp0"
if not exist results mkdir results
set "LOG=%~dp0results\run-tests.log"
echo qt rt test kit %DATE% %TIME% > "%LOG%"
ver >> "%LOG%"
for %%v in (ProductName CurrentBuild BuildLabEx) do reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v %%v >> "%LOG%" 2>&1
rem two system dlls the qt programs import that the server has no copy of (for the import check)
if not exist results\dlls mkdir results\dlls
for %%d in (mscms.dll authz.dll odbc32.dll) do copy /y "%SystemRoot%\System32\%%d" results\dlls\ >nul 2>&1

for %%b in (cmake qmake) do call :probe %%b

echo [%TIME%] qtrt-vlcqt (the qt parts vlc needs: svg, image formats, style, private headers; a few seconds)
"bin\qmake\qtrt-vlcqt.exe" --log "%~dp0results\vlcqt" > "results\vlcqt-console.txt" 2>&1
echo vlcqt exit code %ERRORLEVEL% (= number of FAIL lines) >> "%LOG%"

echo [%TIME%] qtrt-tour (it clicks through styles, lists, text and dialogs by itself, hands off, about a minute)
start "" /wait "bin\cmake\qtrt-tour.exe" --rounds 1 --log "%~dp0results\tour-cmake.txt"
echo tour cmake exit code %ERRORLEVEL% >> "%LOG%"

echo.
echo the widgets gallery opens now (cmake build). try the tabs, the style box, sliders, menus, then close it.
start "" /wait "bin\cmake\gallery.exe"
echo gallery cmake exit code %ERRORLEVEL% >> "%LOG%"
echo now the same gallery from the qmake build. have a look, then close it.
start "" /wait "bin\qmake\gallery.exe"
echo gallery qmake exit code %ERRORLEVEL% >> "%LOG%"

rem crashes and other application errors of the last runs
wevtutil qe Application /q:"*[System[(Level=1 or Level=2)]]" /c:20 /rd:true /f:text > "results\app-errors.txt" 2>&1
echo.
echo done. zip the results folder and send it back.
pause
exit /b 0

:probe
echo [%TIME%] qtrt-probe, %1 build
start "" /wait "bin\%1\qtrt-probe.exe" --auto
echo probe %1 exit code %ERRORLEVEL% (= number of FAIL lines) >> "%LOG%"
if exist "bin\%1\qtrt-probe-report.txt" move /y "bin\%1\qtrt-probe-report.txt" "results\probe-%1.txt" >nul
if exist "bin\%1\qtrt-probe-events.txt" move /y "bin\%1\qtrt-probe-events.txt" "results\probe-%1-events.txt" >nul
exit /b 0
