/* A person's mouse and keyboard on a real Windows (tests/input.ps1): input.exe dblclick: a double click on the first app of Scion's
 * window opens it, in front. input.exe hotkey: presses Win+Shift+C, hotkey2: Ctrl+Alt+Shift+C, take: has the first
 * one for 20 seconds. input.exe windows: the visible windows. */
#include <windows.h>
#include <commctrl.h>
#include <stdio.h>
#include <string.h>
static BOOL CALLBACK text(HWND h, LPARAM l) { wchar_t t[600]; if (GetWindowTextW(h, t, 600)) printf("    | %ls\n", t); return TRUE; }
static BOOL CALLBACK show(HWND h, LPARAM l) {
    wchar_t c[80], t[160]; RECT r;
    if (IsWindowVisible(h)) { GetClassNameW(h, c, 80); GetWindowTextW(h, t, 160); GetWindowRect(h, &r); printf("  %ls \"%ls\" %ld,%ld %ldx%ld%s\n", c, t, r.left, r.top, r.right - r.left, r.bottom - r.top, h == GetForegroundWindow() ? " (in front)" : ""); if (!wcscmp(c, L"#32770")) EnumChildWindows(h, text, 0); }
    return TRUE;
}
static void key(WORD k, int up) { INPUT i = {0}; i.type = INPUT_KEYBOARD; i.ki.wVk = k; i.ki.wScan = MapVirtualKeyW(k, 0); i.ki.dwFlags = (up ? KEYEVENTF_KEYUP : 0) | (k == VK_LWIN ? KEYEVENTF_EXTENDEDKEY : 0); if (!SendInput(1, &i, sizeof i)) printf("SendInput: %lu\n", GetLastError()); Sleep(40); }
static void button(void) { INPUT i[2] = {0}; i[0].type = i[1].type = INPUT_MOUSE; i[0].mi.dwFlags = MOUSEEVENTF_LEFTDOWN; i[1].mi.dwFlags = MOUSEEVENTF_LEFTUP; if (SendInput(2, i, sizeof *i) != 2) printf("SendInput: %lu\n", GetLastError()); }
int main(int argc, char **argv) {
    if (argc > 1 && !strcmp(argv[1], "hotkey")) { key(VK_LWIN, 0); key(VK_LSHIFT, 0); key('C', 0); key('C', 1); key(VK_LSHIFT, 1); key(VK_LWIN, 1); return 0; }
    if (argc > 1 && !strcmp(argv[1], "take")) { printf("taken: %d\n", RegisterHotKey(0, 1, MOD_WIN | MOD_SHIFT, 'C')); Sleep(20000); return 0; }
    if (argc > 1 && !strcmp(argv[1], "hotkey2")) { key(VK_CONTROL, 0); key(VK_MENU, 0); key(VK_LSHIFT, 0); key('C', 0); key('C', 1); key(VK_LSHIFT, 1); key(VK_MENU, 1); key(VK_CONTROL, 1); return 0; }
    if (argc > 1 && !strcmp(argv[1], "dblclick")) {
        HWND w = 0, l, app = 0; int i; DWORD pid; HANDLE p; void *mem; RECT r = {LVIR_ICON}; SIZE_T n; POINT at; wchar_t c[80] = L"";
        for (i = 0; i < 100 && !w; i++) { w = FindWindowW(L"ScionLibrary", 0); Sleep(200); }
        if (!w || !(l = FindWindowExW(w, 0, WC_LISTVIEWW, 0))) { printf("FAIL no library window\n"); return 1; }
        Sleep(1500); printf("icon of the window: %s\n", GetClassLongPtrW(w, GCLP_HICON) ? "OK" : "FAIL none"); if (!GetClassLongPtrW(w, GCLP_HICON)) return 1;
        GetWindowThreadProcessId(l, &pid); p = OpenProcess(PROCESS_VM_OPERATION | PROCESS_VM_READ | PROCESS_VM_WRITE, 0, pid);   /* its item's place, asked in its own memory */
        mem = VirtualAllocEx(p, 0, 4096, MEM_COMMIT, PAGE_READWRITE); WriteProcessMemory(p, mem, &r, sizeof r, &n);
        SendMessageW(l, LVM_GETITEMRECT, 0, (LPARAM)mem); ReadProcessMemory(p, mem, &r, sizeof r, &n);
        at.x = (r.left + r.right) / 2; at.y = (r.top + r.bottom) / 2; ClientToScreen(l, &at); printf("double click at %ld,%ld\n", at.x, at.y);
        SetCursorPos(at.x, at.y); Sleep(300); button(); Sleep(90); button();
        for (i = 0; i < 150 && !app; i++) { app = FindWindowW(L"scion-window", 0); if (app && !IsWindowVisible(app)) app = 0; Sleep(200); }
        Sleep(1500); GetClassNameW(GetForegroundWindow(), c, 80); EnumWindows(show, 0);
        printf("%s it opens\n%s in front (%ls)\n", app ? "OK  " : "FAIL", wcscmp(c, L"scion-window") ? "FAIL" : "OK  ", c);
        if (!app || wcscmp(c, L"scion-window")) return 1;
        /* again, with its window behind the others: the one that runs comes to the front */
        SetWindowPos(app, HWND_BOTTOM, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE); Sleep(1000);
        SetCursorPos(at.x, at.y); Sleep(300); button(); Sleep(90); button();
        for (i = 0; i < 75; i++) { Sleep(200); if (GetForegroundWindow() == app) break; }
        GetClassNameW(GetForegroundWindow(), c, 80); printf("%s opened again, it comes to the front (%ls)\n", i < 75 ? "OK  " : "FAIL", c);
        return i == 75;
    }
    EnumWindows(show, 0); return 0;
}
