# CMake toolchain: ARM32 Windows desktop (thumbv7a-pc-windows-msvc) with llvm-rt2.4 clang-cl + lld-link.
# Used to build the Qt RT SDK and the apps that link against it.
#
#   cmake -G Ninja -DCMAKE_TOOLCHAIN_FILE=D:/repo/qt-rt/cmake/thumbv7a-windows-rt24.cmake ...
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
include_guard(GLOBAL)

set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR ARM)

set(QTRT_LLVM "F:/cr/rt24-cr" CACHE PATH "llvm-rt2.4 toolchain folder")
set(QTRT_MSVC "F:/qt-rt/tc/msvc" CACHE PATH "MSVC 14.44 tools folder (junction, no spaces)")
set(QTRT_WINSDK "F:/qt-rt/tc/winsdk" CACHE PATH "Windows Kits 10 folder (junction, no spaces)")
set(QTRT_WINSDK_VER "10.0.19041.0" CACHE STRING "Windows SDK with ARM32 libraries (26100 has none)")
set(QTRT_LTO ON CACHE BOOL "ThinLTO")
set(QTRT_PGO "off" CACHE STRING "off | gen | use")
set_property(CACHE QTRT_PGO PROPERTY STRINGS off gen use)
set(QTRT_PROFDATA "" CACHE FILEPATH "merged profile for QTRT_PGO=use")
set(QTRT_LTO_JOBS 4 CACHE STRING "lld-link /opt:lldltojobs")
set(QTRT_PDB ON CACHE BOOL "write PDBs for linked binaries")
set(QTRT_LTO_CACHE "F:/qt-rt/ltocache" CACHE PATH "ThinLTO cache for app links (empty = none)")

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
