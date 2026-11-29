cmake_minimum_required(VERSION 3.25)
project(qtrt-quick LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# GuiPrivate: <rhi/qrhi.h> (QRhi::statistics() for pipeline_ms)
find_package(Qt6 REQUIRED COMPONENTS Core Gui GuiPrivate OpenGL Qml Quick QuickControls2 ShaderTools)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_executable(qtrt-quick WIN32 main.cpp)
qt_add_qml_module(qtrt-quick URI QtRtQuick QML_FILES Main.qml Tour.qml)
qt_add_shaders(qtrt-quick "qtrt-quick-shaders" PREFIX "/shaders" FILES wobble.frag)
target_link_libraries(qtrt-quick PRIVATE Qt6::Core Qt6::Gui Qt6::GuiPrivate Qt6::OpenGL Qt6::Qml Qt6::Quick
                      Qt6::QuickControls2)
