/* listen.h — the keys and clicks given to every program, for those that show them (UI_LISTEN; CGEventTapCreate, src/appkit/session.m, asks the
 * user first): low-level hooks on Windows, XInput 2's raw events on X11. They are only seen: nothing is kept, changed or held back.
 * Wayland gives no program another's keys: there the answer is 0. Included by both hosts, after their tables of keys. */
#pragma once
static std::atomic<uint32_t> g_listen{0};
static bool is_mod_key(uint32_t k) { return k >= 0x36 && k <= 0x3E; }
static void heard(uint32_t type, uint32_t key, uint32_t mods, uint32_t button = 0, float dx = 0, float dy = 0, bool again = false) {
    if (!(g_listen & 1u << type)) return;
    MwEvent e{}; e.type = type; e.window = UI_EVERYWHERE; e.keycode = key; e.modifiers = mods; e.button = button; e.clicks = 1; e.dx = dx; e.dy = dy; e.a = again; push(e);
}
#ifdef _WIN32
static A listen_all(uint32_t mask) {
    static std::mutex mu; std::lock_guard<std::mutex> l(mu); static DWORD tid = 0; g_listen = mask;
    if (!mask) { if (tid) PostThreadMessageW(tid, WM_QUIT, 0, 0); tid = 0; return 1; }
    if (tid) return 1;
    std::promise<DWORD> started; auto got = started.get_future();
    std::thread([started = std::move(started)]() mutable {
        static auto mods = [](UINT vk, bool down) {   /* what is held, with the key on its way, which Windows does not count yet */
            uint32_t m = GetKeyState(VK_CAPITAL) & 1 ? UI_MOD_CAPS : 0;
            static const struct { UINT vk; uint32_t m; } all[] = {{VK_LSHIFT, UI_MOD_SHIFT}, {VK_RSHIFT, UI_MOD_SHIFT}, {VK_LCONTROL, UI_MOD_CONTROL}, {VK_RCONTROL, UI_MOD_CONTROL},
                {VK_LMENU, UI_MOD_OPTION}, {VK_RMENU, UI_MOD_OPTION}, {VK_LWIN, UI_MOD_COMMAND}, {VK_RWIN, UI_MOD_COMMAND}};
            for (auto &k : all) if (k.vk == vk ? down : GetAsyncKeyState((int)k.vk) & 0x8000) m |= k.m;
            return m;
        };
        static bool held[256]; memset(held, 0, sizeof held);
        HHOOK keys = SetWindowsHookExW(WH_KEYBOARD_LL, [](int n, WPARAM w, LPARAM l) -> LRESULT {
            const KBDLLHOOKSTRUCT &k = *(KBDLLHOOKSTRUCT *)l; bool down = !(k.flags & LLKHF_UP); uint8_t c = n == HC_ACTION && k.vkCode != VK_PACKET ? mac_key(k.scanCode & 0xFF, k.flags & LLKHF_EXTENDED) : 0xFF;
            if (c != 0xFF) { bool again = down && held[c]; held[c] = down; if (!is_mod_key(c) || !again) heard(is_mod_key(c) ? UI_EV_FLAGS : down ? UI_EV_KEY_DOWN : UI_EV_KEY_UP, c, mods(k.vkCode, down), 0, 0, 0, again); }
            return CallNextHookEx(nullptr, n, w, l);
        }, GetModuleHandleW(nullptr), 0);
        HHOOK mouse = SetWindowsHookExW(WH_MOUSE_LL, [](int n, WPARAM w, LPARAM l) -> LRESULT {
            if (n == HC_ACTION) {
                int d = (short)HIWORD(((MSLLHOOKSTRUCT *)l)->mouseData); uint32_t b = w == WM_LBUTTONDOWN || w == WM_LBUTTONUP ? 0 : w == WM_RBUTTONDOWN || w == WM_RBUTTONUP ? 1 : w == WM_XBUTTONDOWN || w == WM_XBUTTONUP ? 2 + d : 2;
                if (w == WM_LBUTTONDOWN || w == WM_RBUTTONDOWN || w == WM_MBUTTONDOWN || w == WM_XBUTTONDOWN) heard(UI_EV_MOUSE_DOWN, 0, mods(0, false), b);
                else if (w == WM_LBUTTONUP || w == WM_RBUTTONUP || w == WM_MBUTTONUP || w == WM_XBUTTONUP) heard(UI_EV_MOUSE_UP, 0, mods(0, false), b);
                else if (w == WM_MOUSEMOVE) heard(UI_EV_MOUSE_MOVE, 0, 0);
                else if (w == WM_MOUSEWHEEL) heard(UI_EV_SCROLL, 0, mods(0, false), 0, 0, (float)d / WHEEL_DELTA);
                else if (w == WM_MOUSEHWHEEL) heard(UI_EV_SCROLL, 0, mods(0, false), 0, (float)-d / WHEEL_DELTA, 0);
            }
            return CallNextHookEx(nullptr, n, w, l);
        }, GetModuleHandleW(nullptr), 0);
        MSG m; PeekMessageW(&m, nullptr, WM_USER, WM_USER, PM_NOREMOVE); started.set_value(keys && mouse ? GetCurrentThreadId() : 0);
        if (keys && mouse) while (GetMessageW(&m, nullptr, 0, 0) > 0) {}
        if (keys) UnhookWindowsHookEx(keys); if (mouse) UnhookWindowsHookEx(mouse);
    }).detach();
    return (tid = got.get()) != 0;
}
#else
#include <X11/extensions/XInput2.h>
#include <dlfcn.h>
static A listen_all(uint32_t mask) {
    static std::mutex mu; std::lock_guard<std::mutex> l(mu); static Display *d = nullptr; static int op = 0; static int (*choose)(Display *, Window, XIEventMask *, int) = nullptr;
    if (!d) {
        if (!mask) return 1; int ev, err, major = 2, minor = 1; void *so = getenv("WAYLAND_DISPLAY") ? nullptr : dlopen("libXi.so.6", RTLD_NOW); if (!so) return 0;
        auto version = (int (*)(Display *, int *, int *))dlsym(so, "XIQueryVersion"); choose = (decltype(choose))dlsym(so, "XISelectEvents");
        Display *x = version && choose ? XOpenDisplay(nullptr) : nullptr; if (!x) return 0;
        if (!XQueryExtension(x, "XInputExtension", &op, &ev, &err) || version(x, &major, &minor)) { XCloseDisplay(x); return 0; }
        d = x;
        std::thread([] {
            bool held[256] = {}; uint32_t mods = 0;
            for (;;) {
                pollfd p{ConnectionNumber(d), POLLIN, 0}; poll(&p, 1, 100); std::lock_guard<std::mutex> l(mu);
                while (XPending(d)) {
                    XEvent e; XNextEvent(d, &e); if (e.type != GenericEvent || e.xcookie.extension != op || !XGetEventData(d, &e.xcookie)) continue;
                    int t = e.xcookie.evtype, n = ((XIRawEvent *)e.xcookie.data)->detail; XFreeEventData(d, &e.xcookie);
                    if (t == XI_RawKeyPress || t == XI_RawKeyRelease) {
                        /* X's codes are the kernel's plus 8, and those are the PC's scan codes as far as F12; the rest by name */
                        static const uint8_t more[] = {0x1C, 0x1D, 0x35, 0, 0x38, 0, 0x47, 0x48, 0x49, 0x4B, 0x4D, 0x4F, 0x50, 0x51, 0x52, 0x53}; int k = n - 8;
                        uint8_t c = k >= 96 && k < 112 ? mac_key_scan(more[k - 96], true) : k == 125 ? 0x37 : k == 126 ? 0x36 : k > 0 && k <= 88 ? mac_key_scan((unsigned)k, false) : 0xFF; if (c == 0xFF) continue;
                        bool down = t == XI_RawKeyPress, again = down && held[c]; held[c] = down; if (is_mod_key(c) && again) continue;
                        if (is_mod_key(c)) { XkbStateRec s = {}; XkbGetState(d, XkbUseCoreKbd, &s);
                            mods = (held[0x38] || held[0x3C] ? UI_MOD_SHIFT : 0) | (held[0x3B] || held[0x3E] ? UI_MOD_CONTROL : 0) | (held[0x3A] || held[0x3D] ? UI_MOD_OPTION : 0) | (held[0x37] || held[0x36] ? UI_MOD_COMMAND : 0) | (s.locked_mods & LockMask ? UI_MOD_CAPS : 0); }
                        heard(is_mod_key(c) ? UI_EV_FLAGS : down ? UI_EV_KEY_DOWN : UI_EV_KEY_UP, c, mods, 0, 0, 0, again);
                    } else if (t == XI_RawMotion) heard(UI_EV_MOUSE_MOVE, 0, mods);
                    else if (n >= 4 && n <= 7) { if (t == XI_RawButtonPress) heard(UI_EV_SCROLL, 0, mods, 0, n == 6 ? 1.f : n == 7 ? -1.f : 0, n == 4 ? 1.f : n == 5 ? -1.f : 0); }
                    else heard(t == XI_RawButtonPress ? UI_EV_MOUSE_DOWN : UI_EV_MOUSE_UP, 0, mods, n == 1 ? 0 : n == 3 ? 1 : n == 2 ? 2 : (uint32_t)n - 5);
                }
            }
        }).detach();
    }
    unsigned char bits[XIMaskLen(XI_LASTEVENT)] = {}; XIEventMask m = {XIAllMasterDevices, sizeof bits, bits}; g_listen = mask;
    if (mask & (1u << UI_EV_KEY_DOWN | 1u << UI_EV_KEY_UP | 1u << UI_EV_FLAGS)) { XISetMask(bits, XI_RawKeyPress); XISetMask(bits, XI_RawKeyRelease); }
    if (mask & (1u << UI_EV_MOUSE_DOWN | 1u << UI_EV_MOUSE_UP | 1u << UI_EV_SCROLL)) { XISetMask(bits, XI_RawButtonPress); XISetMask(bits, XI_RawButtonRelease); }
    if (mask & 1u << UI_EV_MOUSE_MOVE) XISetMask(bits, XI_RawMotion);
    choose(d, DefaultRootWindow(d), &m, 1); XFlush(d); return 1;
}
#endif
