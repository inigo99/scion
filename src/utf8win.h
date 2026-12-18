/* The host keeps every path as UTF-8. The "A" Windows APIs and getenv() read a string in the ANSI code page, so a
   non-ASCII user name or install folder ("C:\Users\Íñigo\...") broke them: use these with the "W" APIs instead. */
#pragma once
#include <windows.h>
#include <string>

inline std::wstring u8w(const std::string &s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, nullptr, 0);
    std::wstring w(n ? n - 1 : 0, L'\0');
    if (n) MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, &w[0], n);
    return w;
}
inline std::string w8(const wchar_t *w) {
    int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr);
    std::string s(n ? n - 1 : 0, '\0');
    if (n) WideCharToMultiByte(CP_UTF8, 0, w, -1, &s[0], n, nullptr, nullptr);
    return s;
}
/* an environment variable as UTF-8 ("" when unset) */
inline std::string u8env(const wchar_t *name) {
    static thread_local wchar_t b[32768];
    DWORD n = GetEnvironmentVariableW(name, b, 32768);
    return n && n < 32768 ? w8(b) : std::string();
}
