@echo off
rem TEST ONLY: the patched qtbase as a static x64 build (MSVC, /MT) so qtrt-probe and the gallery run on this
rem server. With QT_RT_FORCE_WIN81_FALLBACKS=1 the Windows 8.1 code paths (DPI stand-ins, GDI font database)
rem run here too. Not part of the SDK.  -> F:\qt-rt\build\x64-static-test, install F:\qt-rt\sdk\qt6-x64-static-test
setlocal
call "D:\Program Files\vs22buildtools\VC\Auxiliary\Build\vcvarsall.bat" x64 >nul
if errorlevel 1 exit /b 1
cmake -G Ninja -S F:\qt-rt\src\qtbase -B F:\qt-rt\build\x64-static-test ^
  -DQT_HOST_PATH=F:/qt-rt/sdk/host-x64 ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_INSTALL_PREFIX=F:/qt-rt/sdk/qt6-x64-static-test ^
  -DBUILD_SHARED_LIBS=OFF ^
  -DFEATURE_static_runtime=ON -DFEATURE_relocatable=ON -DFEATURE_optimize_size=OFF -DFEATURE_ltcg=OFF -DFEATURE_intelcet=OFF ^
  -DFEATURE_cxx20=ON ^
  -DFEATURE_opengl=OFF -DINPUT_opengl=no -DFEATURE_vulkan=OFF -DFEATURE_dbus=OFF ^
  -DFEATURE_ssl=ON -DFEATURE_schannel=ON -DFEATURE_openssl=OFF ^
  -DFEATURE_icu=OFF -DFEATURE_winsdkicu=OFF -DFEATURE_windows_ioring=OFF -DFEATURE_cpp_winrt=OFF ^
  -DFEATURE_sql_odbc=OFF ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DQT_EXTRA_DEFINES=QT_WIN_SERVER_2016_COMPAT ^
  -DQT_UNITY_BUILD=ON
exit /b %errorlevel%
