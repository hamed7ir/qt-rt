// qtrt-eventspath.h: where qtrt-crashlog writes: "<value of --log>.events.txt", else <exe folder>\<fallback>
#pragma once

#include <string>

#include <windows.h>
#include <shellapi.h>

namespace qtrtcrashlog {

inline std::wstring eventsPath(const wchar_t *fallbackName)
{
    std::wstring path;
    int n = 0;
    if (LPWSTR *args = CommandLineToArgvW(GetCommandLineW(), &n)) {
        for (int i = 1; i + 1 < n; ++i) {
            if (wcscmp(args[i], L"--log") == 0) {
                path = std::wstring(args[i + 1]) + L".events.txt";
                break;
            }
        }
        LocalFree(args);
    }
    if (path.empty()) {
        wchar_t exe[MAX_PATH] = L"";
        GetModuleFileNameW(nullptr, exe, MAX_PATH);
        path = exe;
        path = path.substr(0, path.find_last_of(L'\\') + 1) + fallbackName;
    }
    return path;
}

} // namespace qtrtcrashlog
