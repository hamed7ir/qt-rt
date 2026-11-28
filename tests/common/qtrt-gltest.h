// qtrt-gltest.h: helpers for the gl test apps (qtrt-quick, qtrt-glwidget).
// - watchdog: a hung app (driver stall, error dialog, message box) can't block the kit's `start /wait`: after
//   the given time the process logs it and ends itself. Windows error dialogs are switched off too.
// - process cpu time: how much cpu a run took (gpu vs software renderer at the same capped fps).
// - shot colours: a read-back frame that is all one colour (black, clear colour) shows up as such.
#pragma once

#include <QtGui/QImage>

#include <cstdlib>
#include <set>

#include <windows.h>

#include "qtrt-crashlog.h"

namespace qtrtgltest {

inline DWORD WINAPI watchdogThread(LPVOID param)
{
    const DWORD ms = DWORD(reinterpret_cast<UINT_PTR>(param));
    Sleep(ms);
    char buf[96];
    wsprintfA(buf, "watchdog: still running after %lu s, ending the process\r\n", ms / 1000);
    qtrtcrashlog::stamp(buf);
    TerminateProcess(GetCurrentProcess(), 3);
    return 0;
}

inline void startWatchdog(int seconds)
{
    // no "stopped working" / critical error dialogs: a crash ends the process (the crash log has it)
    SetErrorMode(GetErrorMode() | SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX | SEM_NOOPENFILEERRORBOX);
    _set_abort_behavior(0, _WRITE_ABORT_MSG | _CALL_REPORTFAULT);
    HANDLE h = CreateThread(nullptr, 0, watchdogThread,
                            reinterpret_cast<LPVOID>(UINT_PTR(seconds) * 1000u), 0, nullptr);
    if (h)
        CloseHandle(h);
}

// cpu time of the whole process (all threads), in milliseconds
inline qint64 processCpuMs()
{
    FILETIME created, exited, kernel, user;
    if (!GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user))
        return -1;
    const auto ticks = [](const FILETIME &f) {
        return (qint64(f.dwHighDateTime) << 32) | qint64(f.dwLowDateTime);
    };
    return (ticks(kernel) + ticks(user)) / 10000; // 100 ns units
}

// distinct colours on a 32x32 grid of the image (1 = blank)
inline int shotColours(const QImage &img)
{
    if (img.isNull())
        return 0;
    std::set<QRgb> seen;
    for (int y = 0; y < 32; ++y)
        for (int x = 0; x < 32; ++x)
            seen.insert(img.pixel(x * (img.width() - 1) / 31, y * (img.height() - 1) / 31));
    return int(seen.size());
}

} // namespace qtrtgltest
