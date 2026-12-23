/* launcher.cpp — scionw.exe: runs `scion.exe <args>` without a console window (what the Start menu shortcuts of
 * installed apps start). The program's output goes to %LOCALAPPDATA%\scion\logs\<App>.log. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shlobj.h>
#include <shellapi.h>
#include <string>
#include "explain.h"
#include "i18n.h"
using i18n::tr; using i18n::trf;

/* the "scion: ..." lines the host writes to the log when it cannot start (die() in host.cpp), as text for a message box */
static std::wstring startup_errors(const std::wstring &logfile) {
    HANDLE h = CreateFileW(logfile.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (h == INVALID_HANDLE_VALUE) return L"";
    char b[4096]; DWORD n = 0; ReadFile(h, b, sizeof b - 1, &n, nullptr); CloseHandle(h);
    std::string s(b, n), out;
    for (size_t i = 0; i < s.size();) {
        size_t e = s.find('\n', i); if (e == std::string::npos) e = s.size();
        std::string l = s.substr(i, e - i); if (!l.empty() && l.back() == '\r') l.pop_back();
        if (l.rfind("scion: ", 0) == 0 && l.rfind("scion: unpacking ", 0) != 0) out += l.substr(7) + "\n";
        i = e + 1;
    }
    int w = MultiByteToWideChar(CP_UTF8, 0, out.c_str(), -1, nullptr, 0);
    std::wstring r(w ? w - 1 : 0, L'\0');
    if (w) MultiByteToWideChar(CP_UTF8, 0, out.c_str(), -1, &r[0], w);
    return r;
}

/* a message box with buttons of our own: Windows only has its fixed sets, so theirs are renamed as the box opens */
static const wchar_t *g_labels[3];
static HHOOK g_hook;
static LRESULT CALLBACK rename_buttons(int code, WPARAM w, LPARAM l) {
    if (code == HCBT_ACTIVATE) {
        const int id[3] = {IDYES, IDNO, IDCANCEL};
        for (int i = 0; i < 3; i++) SetDlgItemTextW((HWND)w, id[i], g_labels[i]);
        UnhookWindowsHookEx(g_hook);
    }
    return CallNextHookEx(nullptr, code, w, l);
}
static int ask3(const std::wstring &text, const wchar_t *a, const wchar_t *b, const wchar_t *c) {
    std::wstring la = tr(a), lb = tr(b), lc = tr(c); g_labels[0] = la.c_str(); g_labels[1] = lb.c_str(); g_labels[2] = lc.c_str();
    g_hook = SetWindowsHookExW(WH_CBT, rename_buttons, nullptr, GetCurrentThreadId());
    return MessageBoxW(nullptr, text.c_str(), L"Scion", MB_YESNOCANCEL | MB_ICONWARNING | MB_SETFOREGROUND);
}
/* `scion report` (which copies it to the clipboard, the app's log included), then the page to tell what happened */
static void report(const std::wstring &dir, const std::wstring &app) {
    std::wstring cmd = L"\"" + dir + L"\\scion.exe\" report"; STARTUPINFOW si{sizeof si}; PROCESS_INFORMATION pi;
    if (!CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) return;
    WaitForSingleObject(pi.hProcess, 30000); CloseHandle(pi.hProcess); CloseHandle(pi.hThread);
    if (MessageBoxW(nullptr, tr(L"The report is copied to the clipboard. It includes folder paths (and so your user name): read it before you post it.\n\nOpen the page to tell what happened, and paste it there?").c_str(),
                    L"Scion", MB_YESNO | MB_ICONINFORMATION | MB_SETFOREGROUND) != IDYES) return;
    std::wstring url = L"https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml&title="; wchar_t x[4];
    for (unsigned char ch : w8(app.c_str())) { if (isalnum(ch)) url += (wchar_t)ch; else { swprintf(x, 4, L"%%%02X", ch); url += x; } }
    ShellExecuteW(nullptr, L"open", url.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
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
        MessageBoxW(nullptr, trf(L"Scion could not start: scion.exe should be next to scionw.exe, in %s\n\nIf you moved scionw.exe, put it back or install Scion again.", {dir}).c_str(), L"Scion", MB_ICONERROR);
        return 1;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD rc = 0; GetExitCodeProcess(pi.hProcess, &rc);
    if (log != INVALID_HANDLE_VALUE) CloseHandle(log);
    if (rc == 70) {   /* the host's own exit code when it cannot start the program (die() in host.cpp) */
        std::wstring why = startup_errors(logfile);
        if (why.empty()) why = tr(L"Scion stopped while starting.\n");
        MessageBoxW(nullptr, trf(L"Scion could not run %s:\n\n%s\nDetails: %s", {name, i18n::err(why), logfile}).c_str(), L"Scion", MB_ICONERROR);
    } else if (mw_crash_code(rc)) {   /* it was running, and died */
        int b = ask3(trf(L"%s stopped unexpectedly.\n\nIt probably needs something Scion does not have yet. A report helps to add it.", {name}), L"Open again", L"Report...", L"Close");
        if (b == IDYES) {   /* the same command line, in a launcher of its own */
            std::wstring again = GetCommandLineW(); STARTUPINFOW s2{sizeof s2}; PROCESS_INFORMATION p2;
            if (CreateProcessW(self, again.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &s2, &p2)) { CloseHandle(p2.hProcess); CloseHandle(p2.hThread); }
        } else if (b == IDNO) report(dir, name);
    }
    return (int)rc;
}
