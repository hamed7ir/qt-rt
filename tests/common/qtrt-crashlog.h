// qtrt-crashlog.h: writes what normally vanishes on a tablet into a side file, so a device run shows why
// a program stopped even without a crash dump:
//   - every Qt message (warnings, criticals, qFatal - the text that goes to the debugger otherwise)
//   - std::terminate, with the exception's what() when there is one
//   - SEH exceptions (first chance, with module + offset), CRT invalid parameter, pure virtual calls
// Install it first thing in main():  qtrtcrashlog::install(L"<path>");
// A fast fail (0xC0000409) skips every handler, but a qFatal/terminate writes its line first.
#pragma once

#include <QtCore/qbytearray.h>
#include <QtCore/qlogging.h>
#include <QtCore/qstring.h>

#include <cstdlib>
#include <cstring>
#include <exception>

#include <stdlib.h>
#include <windows.h>

namespace qtrtcrashlog {

inline HANDLE &file()
{
    static HANDLE h = INVALID_HANDLE_VALUE;
    return h;
}

inline void raw(const char *s)
{
    if (file() == INVALID_HANDLE_VALUE || !s)
        return;
    DWORD written = 0;
    WriteFile(file(), s, DWORD(std::strlen(s)), &written, nullptr);
    FlushFileBuffers(file());
}

inline void stamp(const char *what)
{
    SYSTEMTIME t;
    GetLocalTime(&t);
    char buf[64];
    wsprintfA(buf, "%02u:%02u:%02u.%03u t%lu ", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds,
              GetCurrentThreadId());
    raw(buf);
    raw(what);
}

inline void messageHandler(QtMsgType type, const QMessageLogContext &ctx, const QString &msg)
{
    static const char *const names[] = { "debug", "warning", "critical", "FATAL", "info" };
    QByteArray line = QByteArray("qt ") + names[int(type) < 5 ? int(type) : 0] + " ["
            + (ctx.category ? ctx.category : "") + "] " + msg.toUtf8() + "\r\n";
    stamp(line.constData());
}

inline bool readable(const void *p, size_t n)
{
    MEMORY_BASIC_INFORMATION mbi;
    if (!p || !VirtualQuery(p, &mbi, sizeof(mbi)) || mbi.State != MEM_COMMIT)
        return false;
    if (mbi.Protect & (PAGE_NOACCESS | PAGE_GUARD))
        return false;
    return static_cast<const char *>(p) + n <= static_cast<const char *>(mbi.BaseAddress) + mbi.RegionSize;
}

// a C++ throw: which module threw what. ARM32 and x64 (_EH_RELATIVE_TYPEINFO): parameter 3 is the thrower's
// image base and the ThrowInfo fields are offsets from it; x86 has absolute pointers and no base
inline void describeCxxThrow(const EXCEPTION_RECORD *r, char *out, size_t outSize)
{
    out[0] = 0;
#if defined(_M_ARM) || defined(_M_X64) || defined(_M_ARM64)
    if (r->NumberParameters < 4)
        return;
    char *base = reinterpret_cast<char *>(r->ExceptionInformation[3]);
    const int *ti = reinterpret_cast<const int *>(r->ExceptionInformation[2]);
    char mod[MAX_PATH] = "?";
    if (base)
        GetModuleFileNameA(reinterpret_cast<HMODULE>(base), mod, MAX_PATH);
    const char *m = std::strrchr(mod, '\\');
    const char *type = "?";
    // ThrowInfo { attributes, pmfnUnwind, pForwardCompat, pCatchableTypeArray }
    if (base && readable(ti, 16)) {
        const int *cta = reinterpret_cast<const int *>(base + ti[3]);
        // CatchableTypeArray { count, rva[] } -> CatchableType { properties, pType, ... }
        if (readable(cta, 8) && cta[0] > 0) {
            const int *ct = reinterpret_cast<const int *>(base + cta[1]);
            if (readable(ct, 8)) {
                // TypeDescriptor { pVFTable, spare, name[] }
                const char *name = base + ct[1] + 2 * sizeof(void *);
                if (readable(name, 1))
                    type = name;
            }
        }
    }
    wsprintfA(out, " by %s, type %.100s", m ? m + 1 : mod, type);
#else
    (void)r;
    (void)outSize;
#endif
}

inline LONG WINAPI vectoredHandler(EXCEPTION_POINTERS *e)
{
    const DWORD code = e->ExceptionRecord->ExceptionCode;
    // 0x406D1388 = the debugger's thread-name exception; plain status codes are no errors
    if (code == 0x406D1388 || code < 0x80000000)
        return EXCEPTION_CONTINUE_SEARCH;
    void *addr = e->ExceptionRecord->ExceptionAddress;
    HMODULE mod = nullptr;
    GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                       static_cast<LPCSTR>(addr), &mod);
    char name[MAX_PATH] = "?";
    if (mod)
        GetModuleFileNameA(mod, name, MAX_PATH);
    const char *base = std::strrchr(name, '\\');
    char cxx[MAX_PATH + 160] = "";
    if (code == 0xE06D7363)
        describeCxxThrow(e->ExceptionRecord, cxx, sizeof(cxx));
    char buf[2 * MAX_PATH + 320];
    wsprintfA(buf, "seh 0x%08lX%s at %s+0x%lX%s\r\n", code, code == 0xE06D7363 ? " (c++ throw)" : "",
              base ? base + 1 : name,
              mod ? static_cast<unsigned long>(static_cast<char *>(addr) - reinterpret_cast<char *>(mod)) : 0ul,
              cxx);
    stamp(buf);
    return EXCEPTION_CONTINUE_SEARCH;
}

inline void onTerminate()
{
    stamp("std::terminate\r\n");
    if (std::exception_ptr ep = std::current_exception()) {
        try {
            std::rethrow_exception(ep);
        } catch (const std::exception &x) {
            raw("  exception: ");
            raw(x.what());
            raw("\r\n");
        } catch (...) {
            raw("  exception of an unknown type\r\n");
        }
    }
    std::abort();
}

inline void install(const wchar_t *path)
{
    file() = CreateFileW(path, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_ALWAYS,
                         FILE_ATTRIBUTE_NORMAL, nullptr);
    char exe[MAX_PATH] = "?";
    GetModuleFileNameA(nullptr, exe, MAX_PATH);
    char buf[MAX_PATH + 64];
    wsprintfA(buf, "start %s pid %lu\r\n", exe, GetCurrentProcessId());
    stamp(buf);
    qInstallMessageHandler(messageHandler);
    std::set_terminate(onTerminate);
    AddVectoredExceptionHandler(1, vectoredHandler);
    _set_invalid_parameter_handler([](const wchar_t *, const wchar_t *, const wchar_t *, unsigned, uintptr_t) {
        stamp("crt invalid parameter\r\n");
    });
    _set_purecall_handler([] {
        stamp("pure virtual call\r\n");
        std::abort();
    });
}

inline void finish(int code)
{
    char buf[48];
    wsprintfA(buf, "exit %d\r\n", code);
    stamp(buf);
}

} // namespace qtrtcrashlog
