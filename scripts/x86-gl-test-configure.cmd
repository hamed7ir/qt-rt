@echo off
rem TEST ONLY: the gl qtbase (F:\qt-rt\src-gl, patch 0004) as a static x86 build (MSVC, /MT), so qt quick and
rem QOpenGLWidget run on this server through venetium's x86 angle (F:\cr\src\out\x86-rt21, copied to
rem F:\qt-rt\work\angle-x86). Not part of the SDK.
rem   -> build D:\qt-rt-build\x86-static-gl-test, install F:\qt-rt\sdk\qt6-x86-static-gl-test
rem x86 angle exports stdcall functions under plain names, so the import lib made from its exports can't pass
rem FindEGL's link test: HAVE_EGL is preset. nothing may link EGL directly anyway (it is all LoadLibrary), so a
rem direct reference shows up as an unresolved _egl...@N, which is the point.
setlocal
call "D:\Program Files\vs22buildtools\VC\Auxiliary\Build\vcvarsall.bat" x64_x86 >nul
if errorlevel 1 exit /b 1
cmake -G Ninja -S F:\qt-rt\src-gl\qtbase -B D:\qt-rt-build\x86-static-gl-test ^
  -DQT_HOST_PATH=F:/qt-rt/sdk/host-x64 ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_INSTALL_PREFIX=F:/qt-rt/sdk/qt6-x86-static-gl-test ^
  -DBUILD_SHARED_LIBS=OFF -DBUILD_WITH_PCH=OFF ^
  -DFEATURE_static_runtime=ON -DFEATURE_relocatable=ON -DFEATURE_optimize_size=OFF -DFEATURE_ltcg=OFF -DFEATURE_intelcet=OFF ^
  -DFEATURE_cxx20=ON ^
  -DFEATURE_opengl=ON -DFEATURE_egl=ON -DHAVE_EGL=ON ^
  -DEGL_INCLUDE_DIR=F:/qt-rt/work/angle-v14/include -DEGL_LIBRARY=F:/qt-rt/work/angle-x86/lib/libEGL.lib ^
  -DFEATURE_vulkan=OFF -DFEATURE_dbus=OFF ^
  -DFEATURE_ssl=ON -DFEATURE_schannel=ON -DFEATURE_openssl=OFF ^
  -DFEATURE_icu=OFF -DFEATURE_winsdkicu=OFF -DFEATURE_windows_ioring=OFF -DFEATURE_cpp_winrt=OFF ^
  -DFEATURE_sql_odbc=OFF ^
  -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DQT_BUILD_BENCHMARKS=OFF ^
  -DQT_GENERATE_SBOM=OFF ^
  -DQT_EXTRA_DEFINES=QT_WIN_SERVER_2016_COMPAT ^
  -DQT_UNITY_BUILD=ON
exit /b %errorlevel%
