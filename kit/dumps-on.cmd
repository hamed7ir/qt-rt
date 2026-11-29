@echo off
rem optional: full crash dumps for the kit's programs only (qtrt-probe.exe, gallery.exe, qtrt-tour.exe,
rem qtrt-vlcqt.exe), into results\dumps.
rem run as administrator. undo = dumps-off.cmd
setlocal enableextensions
set "PATH=%SystemRoot%\System32;%SystemRoot%;%SystemRoot%\System32\Wbem"
set "LD=HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps"
whoami /groups | find "S-1-16-12288" >nul
if errorlevel 1 goto noadmin

rem remember if the LocalDumps key is new: dumps-off.cmd then removes it again
set NEWPARENT=0
reg query "%LD%" >nul 2>&1
if errorlevel 1 set NEWPARENT=1

if not exist "%~dp0results\dumps" mkdir "%~dp0results\dumps"
for %%e in (qtrt-probe.exe gallery.exe qtrt-tour.exe qtrt-vlcqt.exe) do (
  reg add "%LD%\%%e" /v DumpFolder /t REG_EXPAND_SZ /d "%~dp0results\dumps" /f >nul || goto failed
  reg add "%LD%\%%e" /v DumpType /t REG_DWORD /d 2 /f >nul
  reg add "%LD%\%%e" /v DumpCount /t REG_DWORD /d 3 /f >nul
  if "%NEWPARENT%"=="1" reg add "%LD%\%%e" /v KitMadeLocalDumpsKey /t REG_DWORD /d 1 /f >nul
)
echo crash dumps are on for qtrt-probe.exe, gallery.exe, qtrt-tour.exe and qtrt-vlcqt.exe (results\dumps).
echo now run run-tests.cmd (not as administrator), then dumps-off.cmd as administrator.
pause
exit /b 0

:noadmin
echo please right-click this file and choose "run as administrator".
pause
exit /b 1

:failed
echo could not write the registry key.
pause
exit /b 1
