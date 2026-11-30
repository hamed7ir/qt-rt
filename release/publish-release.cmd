@echo off
rem qt rt: double-click this to publish the release in this folder on github.com/hamed7ir/qt-rt (the repo, branch
rem main, the tag, the sdk zips). It runs publish-release.ps1 beside it, which checks everything first and asks once
rem before it starts. publish-release.cmd -DryRun only checks and prints what it would do.
title qt rt release
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0publish-release.ps1" %*
echo.
pause
