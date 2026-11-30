# CMake toolchain: ARM32 Windows desktop (thumbv7a-pc-windows-msvc) with llvm-rt2.4 clang-cl + lld-link.
# Used to build the Qt RT SDK and the apps that link against it.
#
#   cmake -G Ninja -DCMAKE_TOOLCHAIN_FILE=D:/repo/qt-rt/cmake/thumbv7a-windows-rt24.cmake ...   (Qt itself)
#   <sdk>\bin\qt-cmake.bat -G Ninja ...                                                      (apps)
#
# Cache options:
#   QTRT_LTO        ON    ThinLTO (-flto=thin). Static Qt libs then hold LLVM bitcode, so link them with
#                         rt2.4 lld-link (MSVC link.exe or another LLVM can't read them).
#   QTRT_PGO        off   off | gen (instrumented, -fprofile-generate) | use (needs QTRT_PROFDATA)
#   QTRT_PROFDATA         merged .profdata for QTRT_PGO=use
#   QTRT_LTO_JOBS   4     lld ThinLTO backend threads (shared server: keep it small)
#   QTRT_PDB        ON    exes/DLLs get a PDB (/debug); objects carry line tables (-gline-tables-only)
#
# Targets RT 8.1 (NT 6.3) and Windows 10 ARM32 15035: every PE gets subsystem version 6.02,
# the CRT is linked statically (/MT) by default.
#
# Tool locations: QTRT_LLVM (llvm rt2.4), QTRT_MSVC (MSVC 14.44 with its ARM libraries), QTRT_WINSDK +
# QTRT_WINSDK_VER (Windows SDK 10.0.19041, the last one with ARM32 libraries), QTRT_LTO_CACHE: as -D options or
# environment variables of the same names. Without either: the build server's folders. QTRT_MSVC and
# QTRT_WINSDK must have no spaces (make junctions: mklink /J C:\tc\msvc "C:\Program Files\...\MSVC\14.44.35207").
# A copy of this file and qtrt-rules-override.cmake sits in every Qt RT SDK (lib/cmake/Qt6/qtrt), which the
# SDK's qt-cmake.bat loads.
include_guard(GLOBAL)

set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR ARM)

# the environment variable if set, else the given default
function(_qtrt_default var dflt)
    if(DEFINED ENV{${var}} AND NOT "$ENV{${var}}" STREQUAL "")
        file(TO_CMAKE_PATH "$ENV{${var}}" dflt)
    endif()
    set(_qtrt_dflt_${var} "${dflt}" PARENT_SCOPE)
endfunction()
_qtrt_default(QTRT_LLVM "F:/cr/rt24-cr")
_qtrt_default(QTRT_MSVC "F:/qt-rt/tc/msvc")
_qtrt_default(QTRT_WINSDK "F:/qt-rt/tc/winsdk")
_qtrt_default(QTRT_WINSDK_VER "10.0.19041.0")
# the app links' ThinLTO cache: the build server's folder when it is there, else none
set(_qtrt_cache "")
if(EXISTS "F:/qt-rt/ltocache")
    set(_qtrt_cache "F:/qt-rt/ltocache")
endif()
_qtrt_default(QTRT_LTO_CACHE "${_qtrt_cache}")

set(QTRT_LLVM "${_qtrt_dflt_QTRT_LLVM}" CACHE PATH "llvm-rt2.4 toolchain folder")
set(QTRT_MSVC "${_qtrt_dflt_QTRT_MSVC}" CACHE PATH "MSVC 14.44 tools folder (junction, no spaces)")
set(QTRT_WINSDK "${_qtrt_dflt_QTRT_WINSDK}" CACHE PATH "Windows Kits 10 folder (junction, no spaces)")
set(QTRT_WINSDK_VER "${_qtrt_dflt_QTRT_WINSDK_VER}" CACHE STRING "Windows SDK with ARM32 libraries (26100 has none)")
if(NOT EXISTS "${QTRT_LLVM}/bin/clang-cl.exe")
    message(FATAL_ERROR "thumbv7a-windows-rt24: no llvm rt2.4 in '${QTRT_LLVM}' (bin/clang-cl.exe). "
                        "Set QTRT_LLVM (environment variable or -DQTRT_LLVM=).")
endif()
if(NOT EXISTS "${QTRT_MSVC}/lib/arm/libcmt.lib")
    message(FATAL_ERROR "thumbv7a-windows-rt24: no MSVC ARM32 libraries in '${QTRT_MSVC}' (lib/arm/libcmt.lib). "
                        "Set QTRT_MSVC (environment variable or -DQTRT_MSVC=).")
endif()
if(NOT EXISTS "${QTRT_WINSDK}/Lib/${QTRT_WINSDK_VER}/um/arm/kernel32.lib")
    message(FATAL_ERROR "thumbv7a-windows-rt24: no Windows SDK ${QTRT_WINSDK_VER} ARM32 libraries in '${QTRT_WINSDK}'. "
                        "Set QTRT_WINSDK / QTRT_WINSDK_VER (environment variables or -D).")
endif()
set(QTRT_LTO ON CACHE BOOL "ThinLTO")
set(QTRT_PGO "off" CACHE STRING "off | gen | use")
set_property(CACHE QTRT_PGO PROPERTY STRINGS off gen use)
set(QTRT_PROFDATA "" CACHE FILEPATH "merged profile for QTRT_PGO=use")
set(QTRT_LTO_JOBS 4 CACHE STRING "lld-link /opt:lldltojobs")
set(QTRT_PDB ON CACHE BOOL "write PDBs for linked binaries")
set(QTRT_LTO_CACHE "${_qtrt_dflt_QTRT_LTO_CACHE}" CACHE PATH "ThinLTO cache for app links (empty = none)")

# try_compile() projects get the same settings
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES
    QTRT_LLVM QTRT_MSVC QTRT_WINSDK QTRT_WINSDK_VER QTRT_LTO QTRT_PGO QTRT_PROFDATA QTRT_LTO_JOBS QTRT_PDB
    QTRT_LTO_CACHE)

set(CMAKE_C_COMPILER "${QTRT_LLVM}/bin/clang-cl.exe")
set(CMAKE_CXX_COMPILER "${QTRT_LLVM}/bin/clang-cl.exe")
# CMake passes --target= to every compile, also to its compiler identification; without it the id
# test runs for x86_64 and every link gets /machine:x64
set(CMAKE_C_COMPILER_TARGET thumbv7a-pc-windows-msvc)
set(CMAKE_CXX_COMPILER_TARGET thumbv7a-pc-windows-msvc)
set(CMAKE_LINKER "${QTRT_LLVM}/bin/lld-link.exe")
set(CMAKE_AR "${QTRT_LLVM}/bin/llvm-lib.exe")
set(CMAKE_RC_COMPILER "${QTRT_LLVM}/bin/llvm-rc.exe")
set(CMAKE_MT "${QTRT_LLVM}/bin/llvm-mt.exe")

set(_qtrt_sdkinc "${QTRT_WINSDK}/Include/${QTRT_WINSDK_VER}")
set(_qtrt_sdklib "${QTRT_WINSDK}/Lib/${QTRT_WINSDK_VER}")

set(_qtrt_cflags "-vctoolsdir ${QTRT_MSVC} -winsdkdir ${QTRT_WINSDK} -winsdkversion ${QTRT_WINSDK_VER} -gline-tables-only")
if(QTRT_LTO)
    string(APPEND _qtrt_cflags " -flto=thin")
endif()
# rt2.4 (LLVM 23.1.1) bug, found 11-27 on the Surface 2: LoopIdiomRecognize turns a strlen/wcslen
# loop inside a catch handler into a call without the "funclet" bundle; WinEHPrepare then makes the
# rest of the handler unreachable = a trap. ThinLTO runs the pass again at link time, so the linker
# needs the switch too. Repro: F:\qt-rt\pgo-eh-repro.
set(_qtrt_idiom_off "-disable-loop-idiom-strlen;-disable-loop-idiom-wcslen")
foreach(_o IN LISTS _qtrt_idiom_off)
    string(APPEND _qtrt_cflags " -mllvm ${_o}")
endforeach()

set(_qtrt_ldflags "/libpath:${QTRT_MSVC}/lib/arm /libpath:${_qtrt_sdklib}/ucrt/arm /libpath:${_qtrt_sdklib}/um/arm /opt:lldltojobs=${QTRT_LTO_JOBS}")
foreach(_o IN LISTS _qtrt_idiom_off)
    string(APPEND _qtrt_ldflags " /mllvm:${_o}")
endforeach()
if(QTRT_LTO AND QTRT_LTO_CACHE)
    # shared by every app link: the Qt parts mostly come out of it
    string(APPEND _qtrt_ldflags " /lldltocache:${QTRT_LTO_CACHE} /lldltocachepolicy:cache_size_bytes=8g:prune_after=336h")
endif()
if(QTRT_PDB)
    string(APPEND _qtrt_ldflags " /debug /opt:ref /opt:icf")
endif()

if(QTRT_PGO STREQUAL "gen")
    string(APPEND _qtrt_cflags " -fprofile-generate")
    # clang asks for clang_rt.profile.lib with a thumbv7 triple; rt2.4 ships it as clang_rt.profile-arm.lib
    string(APPEND _qtrt_ldflags " /nodefaultlib:clang_rt.profile.lib ${QTRT_LLVM}/lib/clang/23/lib/windows/clang_rt.profile-arm.lib")
elseif(QTRT_PGO STREQUAL "use")
    if(NOT QTRT_PROFDATA)
        message(FATAL_ERROR "QTRT_PGO=use needs QTRT_PROFDATA")
    endif()
    string(APPEND _qtrt_cflags " -fprofile-use=${QTRT_PROFDATA} -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-backend-plugin")
elseif(NOT QTRT_PGO STREQUAL "off")
    message(FATAL_ERROR "QTRT_PGO must be off, gen or use")
endif()

set(CMAKE_C_FLAGS_INIT "${_qtrt_cflags}")
set(CMAKE_CXX_FLAGS_INIT "${_qtrt_cflags}")
set(CMAKE_EXE_LINKER_FLAGS_INIT "${_qtrt_ldflags}")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "${_qtrt_ldflags} /subsystem:windows,6.02")
set(CMAKE_MODULE_LINKER_FLAGS_INIT "${_qtrt_ldflags} /subsystem:windows,6.02")
# llvm-rc preprocesses with clang: give it the SDK headers
set(CMAKE_RC_FLAGS_INIT "-I ${_qtrt_sdkinc}/um -I ${_qtrt_sdkinc}/shared -I ${_qtrt_sdkinc}/ucrt -I ${QTRT_MSVC}/include")

# exes: CMake's MSVC rules write a bare /subsystem:windows|console; the override file adds ",6.02"
set(CMAKE_USER_MAKE_RULES_OVERRIDE "${CMAKE_CURRENT_LIST_DIR}/qtrt-rules-override.cmake")

# static CRT by default (RT 8.1 has no UCRT unless updated); needs policy CMP0091 NEW (cmake_minimum_required >= 3.15)
if(NOT DEFINED CMAKE_MSVC_RUNTIME_LIBRARY)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
