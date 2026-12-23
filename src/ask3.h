/* ask3.h — a message box with three buttons of our own: Windows only has its fixed sets, so theirs are renamed as the box
 * opens. IDYES, IDNO and IDCANCEL are the first, second and third. Used by scionw.exe and the library window. */
#pragma once
#include <windows.h>
#include <string>
#include "i18n.h"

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
static int ask3(HWND owner, const std::wstring &text, const wchar_t *a, const wchar_t *b, const wchar_t *c, UINT icon) {
    std::wstring la = i18n::tr(a), lb = i18n::tr(b), lc = i18n::tr(c); g_labels[0] = la.c_str(); g_labels[1] = lb.c_str(); g_labels[2] = lc.c_str();
    g_hook = SetWindowsHookExW(WH_CBT, rename_buttons, nullptr, GetCurrentThreadId());
    return MessageBoxW(owner, text.c_str(), L"Scion", MB_YESNOCANCEL | icon | MB_SETFOREGROUND);
}
