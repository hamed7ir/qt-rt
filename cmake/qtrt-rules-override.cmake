# loaded by CMake after its Windows-MSVC platform rules (CMAKE_USER_MAKE_RULES_OVERRIDE), once per language.
# For 32-bit ARM those rules take an old Windows CE branch: no /GR /EHsc and only kernel32 + user32 by
# default. This restores what x86/x64 builds get, and gives exes subsystem version 6.02 (RT 8.1 = NT 6.3).
foreach(_lang C CXX)
    set(CMAKE_${_lang}_CREATE_WIN32_EXE "/subsystem:windows,6.02")
    set(CMAKE_${_lang}_CREATE_CONSOLE_EXE "/subsystem:console,6.02")
    set(CMAKE_${_lang}_STANDARD_LIBRARIES_INIT
        "kernel32.lib user32.lib gdi32.lib winspool.lib shell32.lib ole32.lib oleaut32.lib uuid.lib comdlg32.lib advapi32.lib")
endforeach()
if(NOT CMAKE_CXX_FLAGS_INIT MATCHES "/EHsc")
    string(APPEND CMAKE_CXX_FLAGS_INIT " /GR /EHsc")
endif()
unset(_lang)
