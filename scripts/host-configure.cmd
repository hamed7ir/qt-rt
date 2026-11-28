@echo off
rem x64 host Qt (moc, rcc, uic, qmake, ...) for the ARM32 cross build, MSVC 14.44.
rem usage: host-configure.cmd                 (qtbase)
rem        host-configure.cmd qttools         (lrelease/lupdate/lconvert, after qtbase is installed)
rem        host-configure.cmd qtshadertools   (qsb, for the qt quick shaders of the gl sdk)
rem        host-configure.cmd qtdeclarative   (qmlcachegen, qmltyperegistrar, ..., after qtshadertools)
rem the gl sdk host builds go to D:\qt-rt-build (F: is short of space)
setlocal
set SRC=F:\qt-rt\src
set BLD=F:\qt-rt\build
set HOST=F:\qt-rt\sdk\host-x64
call "D:\Program Files\vs22buildtools\VC\Auxiliary\Build\vcvarsall.bat" x64 >nul
if errorlevel 1 exit /b 1

if "%1"=="qttools" goto qttools
if "%1"=="qtshadertools" goto qtshadertools
if "%1"=="qtdeclarative" goto qtdeclarative

cmake -G Ninja -S %SRC%\qtbase -B %BLD%\host-qtbase ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_INSTALL_PREFIX=%HOST% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DQT_UNITY_BUILD=ON ^
  -DFEATURE_sql=OFF -DFEATURE_testlib=ON
exit /b %errorlevel%

:qttools
rem only the linguist host tools: everything else in qttools is off
cmake -G Ninja -S %SRC%\qttools -B %BLD%\host-qttools ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_PREFIX_PATH=%HOST% ^
  -DCMAKE_INSTALL_PREFIX=%HOST% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DFEATURE_linguist=ON -DFEATURE_designer=OFF -DFEATURE_assistant=OFF ^
  -DFEATURE_qdoc=OFF -DFEATURE_clang=OFF -DFEATURE_distancefieldgenerator=OFF ^
  -DFEATURE_pixeltool=OFF -DFEATURE_qtdiag=OFF -DFEATURE_qtplugininfo=OFF ^
  -DFEATURE_qdbus=OFF -DFEATURE_qev=OFF -DFEATURE_qtattributionsscanner=ON ^
  -DFEATURE_windeployqt=OFF
exit /b %errorlevel%

:qtshadertools
cmake -G Ninja -S %SRC%\qtshadertools -B D:\qt-rt-build\host-qtshadertools ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_PREFIX_PATH=%HOST% ^
  -DCMAKE_INSTALL_PREFIX=%HOST% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF ^
  -DQT_GENERATE_SBOM=OFF
exit /b %errorlevel%

:qtdeclarative
cmake -G Ninja -S %SRC%\qtdeclarative -B D:\qt-rt-build\host-qtdeclarative ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_PREFIX_PATH=%HOST% ^
  -DCMAKE_INSTALL_PREFIX=%HOST% ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DQT_UNITY_BUILD=ON
exit /b %errorlevel%
