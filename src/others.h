/* others.h — the windows of other programs, for the window managers of the Mac (UI_OTHERS): EnumWindows on Windows, the window
 * manager's own list (EWMH) on X11. Wayland lets no program see or move another's windows: there the answer is -1. */
#pragma once
#include <cstring>
#include <string>
#include <vector>
#ifdef _WIN32
#include <dwmapi.h>
/* the border that Windows 10 and 11 leave clear around a window: what is seen is smaller than GetWindowRect */
static RECT seen_rect(HWND h, RECT *all = nullptr) {
    RECT w = {}, s = {}; GetWindowRect(h, &w); if (all) *all = w;
    return !IsIconic(h) && !DwmGetWindowAttribute(h, 9 /* DWMWA_EXTENDED_FRAME_BOUNDS */, &s, sizeof s) && s.right > s.left ? s : w;
}
static bool is_other(HWND h) {
    if (!IsWindowVisible(h) || !GetWindowTextLengthW(h)) return false;
    LONG_PTR ex = GetWindowLongPtrW(h, GWL_EXSTYLE); if (ex & WS_EX_TOOLWINDOW || (GetWindow(h, GW_OWNER) && !(ex & WS_EX_APPWINDOW))) return false;
    DWORD cloaked = 0; DwmGetWindowAttribute(h, 14 /* DWMWA_CLOAKED */, &cloaked, sizeof cloaked); return !cloaked && h != GetShellWindow();
}
static A others(int op, uint64_t id, void *p, A n) {
    HWND h = (HWND)(uintptr_t)id;
    if (op == UI_O_LIST) {
        struct Ctx { MwOther *o; A n, k; HWND front; } c = {(MwOther *)p, n, 0, GetForegroundWindow()};
        EnumWindows([](HWND h, LPARAM l) -> BOOL {
            Ctx &c = *(Ctx *)l; if (!is_other(h)) return TRUE; if (c.k >= c.n) return FALSE;
            MwOther &o = c.o[c.k++]; o = {}; RECT r = seen_rect(h); DWORD pid = 0; GetWindowThreadProcessId(h, &pid);
            o.id = (uint64_t)(uintptr_t)h; o.pid = (int)pid; o.x = r.left; o.y = r.top; o.w = r.right - r.left; o.h = r.bottom - r.top;
            o.flags = (IsIconic(h) ? UI_OF_MINIMIZED : 0) | (GetWindowLongPtrW(h, GWL_STYLE) & WS_THICKFRAME ? UI_OF_RESIZES : 0) | (h == c.front ? UI_OF_FRONT : 0) | (IsZoomed(h) ? UI_OF_ZOOMED : 0);
            wchar_t t[256] = L"", e[MAX_PATH] = L""; GetWindowTextW(h, t, 256); WideCharToMultiByte(CP_UTF8, 0, t, -1, o.title, sizeof o.title - 1, nullptr, nullptr);
            if (HANDLE q = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) { DWORD k = MAX_PATH; QueryFullProcessImageNameW(q, 0, e, &k); CloseHandle(q); }
            std::wstring s = e; s = s.substr(s.find_last_of(L'\\') + 1); if (s.size() > 4) s.resize(s.size() - 4); WideCharToMultiByte(CP_UTF8, 0, s.c_str(), -1, o.app, sizeof o.app - 1, nullptr, nullptr);
            return TRUE;
        }, (LPARAM)&c);
        return c.k;
    }
    if (!IsWindow(h)) return 0;
    if (op == UI_O_FRAME) {
        const int32_t *f = (const int32_t *)p; if (IsZoomed(h) || IsIconic(h)) ShowWindow(h, SW_RESTORE);
        RECT all, s = seen_rect(h, &all); int l = s.left - all.left, t = s.top - all.top, r = all.right - s.right, b = all.bottom - s.bottom;
        return SetWindowPos(h, nullptr, f[0] - l, f[1] - t, f[2] + l + r, f[3] + t + b, SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS) != 0;
    }
    if (op == UI_O_FRONT) { if (IsIconic(h)) ShowWindow(h, SW_RESTORE); return SetForegroundWindow(h) != 0; }
    if (op == UI_O_MINIMIZE) { ShowWindowAsync(h, n ? SW_MINIMIZE : SW_RESTORE); return 1; }
    if (op == UI_O_CLOSE) return PostMessageW(h, WM_CLOSE, 0, 0) != 0;
    return 0;
}
#else
static A others(int op, uint64_t id, void *p, A n) {
    static std::mutex mu; std::lock_guard<std::mutex> l(mu); static Display *d = getenv("WAYLAND_DISPLAY") ? nullptr : XOpenDisplay(nullptr); if (!d) return -1;
    Window root = DefaultRootWindow(d), w = (Window)id; auto atom = [&](const char *s) { return XInternAtom(d, s, False); };
    auto read = [&](Window w, const char *name, int unit) {   /* a property's items of 32 bits (longs), or its bytes */
        std::vector<long> v; Atom t; int f; unsigned long k = 0, left; unsigned char *q = nullptr;
        if (!XGetWindowProperty(d, w, atom(name), 0, 4096, False, AnyPropertyType, &t, &f, &k, &left, &q) && q && f == unit)
            for (unsigned long i = 0; i < k; i++) v.push_back(f == 32 ? ((long *)q)[i] : q[i]);
        if (q) XFree(q); return v;
    };
    auto send = [&](const char *what, long a, long b = 0, long c = 0, long e = 0, long g = 0) {
        XEvent ev = {}; ev.xclient.type = ClientMessage; ev.xclient.window = w; ev.xclient.message_type = atom(what); ev.xclient.format = 32;
        long v[5] = {a, b, c, e, g}; memcpy(ev.xclient.data.l, v, sizeof v); XSendEvent(d, root, False, SubstructureRedirectMask | SubstructureNotifyMask, &ev); XSync(d, False); return (A)1;
    };
    auto put = [](char *to, size_t cap, const std::vector<long> &v) { size_t k = 0; for (long c : v) { if (!c || k + 1 >= cap) break; to[k++] = (char)c; } to[k] = 0; };
    /* what is around the program's own part: the window manager's frame, less the shadow that some draw themselves */
    auto around = [&](Window w, long e[4]) { auto f = read(w, "_NET_FRAME_EXTENTS", 32), g = read(w, "_GTK_FRAME_EXTENTS", 32); for (int i = 0; i < 4; i++) e[i] = (f.size() == 4 ? f[i] : 0) - (g.size() == 4 ? g[i] : 0); };
    if (op == UI_O_LIST) {
        MwOther *o = (MwOther *)p; auto all = read(root, "_NET_CLIENT_LIST_STACKING", 32), act = read(root, "_NET_ACTIVE_WINDOW", 32); A k = 0; if (all.empty()) all = read(root, "_NET_CLIENT_LIST", 32);
        for (size_t i = all.size(); i-- > 0 && k < n;) {
            Window w = (Window)all[i], c; XWindowAttributes a; if (!XGetWindowAttributes(d, w, &a)) continue; bool normal = true, gone = false, zoom = false; int zoomed = 0;
            auto type = read(w, "_NET_WM_WINDOW_TYPE", 32); if (!type.empty()) { normal = false; for (long t : type) if ((Atom)t == atom("_NET_WM_WINDOW_TYPE_NORMAL") || (Atom)t == atom("_NET_WM_WINDOW_TYPE_DIALOG")) normal = true; } if (!normal) continue;
            for (long s : read(w, "_NET_WM_STATE", 32)) { if ((Atom)s == atom("_NET_WM_STATE_HIDDEN")) gone = true; if ((Atom)s == atom("_NET_WM_STATE_MAXIMIZED_VERT") || (Atom)s == atom("_NET_WM_STATE_MAXIMIZED_HORZ")) zoomed++; } zoom = zoomed == 2;
            MwOther &x = o[k++]; x = {}; int px = 0, py = 0; XTranslateCoordinates(d, w, root, 0, 0, &px, &py, &c); long e[4]; around(w, e);
            x.id = w; auto pid = read(w, "_NET_WM_PID", 32); x.pid = pid.empty() ? 0 : (int)pid[0]; x.x = px - (int)e[0]; x.y = py - (int)e[2]; x.w = a.width + (int)(e[0] + e[1]); x.h = a.height + (int)(e[2] + e[3]);
            x.flags = (gone || a.map_state != IsViewable ? UI_OF_MINIMIZED : 0) | UI_OF_RESIZES | (!act.empty() && (Window)act[0] == w ? UI_OF_FRONT : 0) | (zoom ? UI_OF_ZOOMED : 0);
            XSizeHints h; long set; if (XGetWMNormalHints(d, w, &h, &set) && h.flags & PMinSize && h.flags & PMaxSize && h.min_width == h.max_width && h.min_height == h.max_height) x.flags &= ~UI_OF_RESIZES;
            auto t = read(w, "_NET_WM_NAME", 8); if (t.empty()) t = read(w, "WM_NAME", 8); put(x.title, sizeof x.title, t);
            auto cl = read(w, "WM_CLASS", 8); for (size_t z = 0; z + 1 < cl.size(); z++) if (!cl[z]) { cl.erase(cl.begin(), cl.begin() + (long)z + 1); break; } put(x.app, sizeof x.app, cl);
        }
        return k;
    }
    if (op == UI_O_FRAME) {
        const int32_t *f = (const int32_t *)p; long e[4]; send("_NET_WM_STATE", 0, (long)atom("_NET_WM_STATE_MAXIMIZED_VERT"), (long)atom("_NET_WM_STATE_MAXIMIZED_HORZ"), 2); around(w, e);
        auto g = read(w, "_GTK_FRAME_EXTENTS", 32); long gl = g.size() == 4 ? g[0] : 0, gt = g.size() == 4 ? g[2] : 0;
        return send("_NET_MOVERESIZE_WINDOW", 1 /* from its outer corner */ | 0xF << 8 | 2 << 12, f[0] - gl, f[1] - gt, std::max(1l, f[2] - e[0] - e[1]), std::max(1l, f[3] - e[2] - e[3]));
    }
    if (op == UI_O_FRONT) return send("_NET_ACTIVE_WINDOW", 2, CurrentTime);
    if (op == UI_O_MINIMIZE) return n ? send("WM_CHANGE_STATE", 3 /* IconicState */) : send("_NET_ACTIVE_WINDOW", 2, CurrentTime);
    if (op == UI_O_CLOSE) return send("_NET_CLOSE_WINDOW", CurrentTime, 2);
    return 0;
}
#endif
