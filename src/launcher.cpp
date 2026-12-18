/* launcher.cpp — scionw.exe: runs `scion.exe <args>` without a console window (what the Start menu shortcuts of
 * installed apps start). The program's output goes to %LOCALAPPDATA%\scion\logs\<App>.log. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shlobj.h>
#include <shellapi.h>
#include <string>

/* the "scion: ..." lines the host writes to the log when it cannot start (die() in host.cpp), as text for a message box */
static std::wstring startup_errors(const std::wstring &logfile) {
    HANDLE h = CreateFileW(logfile.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (h == INVALID_HANDLE_VALUE) return L"";
    char b[4096]; DWORD n = 0; ReadFile(h, b, sizeof b - 1, &n, nullptr); CloseHandle(h);
    std::string s(b, n), out;
    for (size_t i = 0; i < s.size();) {
        size_t e = s.find('\n', i); if (e == std::string::npos) e = s.size();
        std::string l = s.substr(i, e - i); if (!l.empty() && l.back() == '\r') l.pop_back();
        if (l.rfind("scion: ", 0) == 0) out += l.substr(7) + "\n";
        i = e + 1;
    }
    int w = MultiByteToWideChar(CP_UTF8, 0, out.c_str(), -1, nullptr, 0);
    std::wstring r(w ? w - 1 : 0, L'\0');
    if (w) MultiByteToWideChar(CP_UTF8, 0, out.c_str(), -1, &r[0], w);
    return r;
}

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    wchar_t self[MAX_PATH * 2]; GetModuleFileNameW(nullptr, self, MAX_PATH * 2);
    std::wstring dir = self; dir = dir.substr(0, dir.find_last_of(L'\\'));
    /* the command line after our own program name, passed on as it is */
    const wchar_t *cl = GetCommandLineW();
    if (*cl == L'"') { cl++; while (*cl && *cl != L'"') cl++; if (*cl) cl++; } else while (*cl && *cl != L' ') cl++;
    std::wstring cmd = L"\"" + dir + L"\\scion.exe\"" + cl;
    /* log named after the app: the first argument's last path component */
    int argc; wchar_t **argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    std::wstring name = argc > 1 ? argv[1] : L"scion";
    while (!name.empty() && (name.back() == L'\\' || name.back() == L'/')) name.pop_back();
    name = name.substr(name.find_last_of(L"\\/") + 1);
    LocalFree(argv);
    wchar_t *la = nullptr; std::wstring logs;
    if (SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &la) == S_OK) logs = la;
    CoTaskMemFree(la);
    logs += L"\\scion"; CreateDirectoryW(logs.c_str(), nullptr);
    logs += L"\\logs"; CreateDirectoryW(logs.c_str(), nullptr);
    SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE};
    const std::wstring logfile = logs + L"\\" + name + L".log";
    HANDLE log = CreateFileW(logfile.c_str(), GENERIC_WRITE, FILE_SHARE_READ, &sa, CREATE_ALWAYS, 0, nullptr);
    STARTUPINFOW si{sizeof si}; PROCESS_INFORMATION pi;
    if (log != INVALID_HANDLE_VALUE) { si.dwFlags = STARTF_USESTDHANDLES; si.hStdOutput = si.hStdError = log; si.hStdInput = nullptr; }
    if (!CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
        MessageBoxW(nullptr, (L"Scion could not start: scion.exe should be next to scionw.exe, in " + dir + L"\n\nIf you moved scionw.exe, put it back or unzip Scion again.").c_str(), L"Scion", MB_ICONERROR);
        return 1;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD rc = 0; GetExitCodeProcess(pi.hProcess, &rc);
    if (log != INVALID_HANDLE_VALUE) CloseHandle(log);
    if (rc == 70) {   /* the host's own exit code when it cannot start the program (die() in host.cpp) */
        std::wstring why = startup_errors(logfile);
        if (why.empty()) why = L"Scion stopped while starting.\n";
        MessageBoxW(nullptr, (L"Scion could not run " + name + L":\n\n" + why + L"\nDetails: " + logfile + L"\nTo check your setup, run \"scion doctor\" in a terminal.").c_str(), L"Scion", MB_ICONERROR);
    }
    return (int)rc;
}
