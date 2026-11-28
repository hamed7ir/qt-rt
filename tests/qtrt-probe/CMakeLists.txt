cmake_minimum_required(VERSION 3.25)
project(qtrt-probe LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Network Sql Concurrent Xml)
qt_standard_project_setup()

qt_add_executable(qtrt-probe WIN32 main.cpp)
target_link_libraries(qtrt-probe PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Network Qt6::Sql Qt6::Concurrent Qt6::Xml)
