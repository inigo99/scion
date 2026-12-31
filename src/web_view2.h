/* web_view2.h — part of web_cdp.cpp: the same protocol with WebView2, the engine that stays in Windows where Edge has been taken out and there is no other
 * browser. It is COM and wants a window and a thread with messages; a window out of sight does. Its loader is a DLL that Scion does not carry: what it does is to
 * find the runtime in the registry and to call its DLL. The numbers are the places of the methods in Microsoft's public interfaces (WebView2.h). */
#include <objbase.h>
namespace wv2 {
template <class... A> static HRESULT at(void *o, int slot, A... a) { return ((HRESULT(STDMETHODCALLTYPE *)(void *, A...))(*(void ***)o)[slot])(o, a...); }
static void drop(void *o) { if (o) ((ULONG(STDMETHODCALLTYPE *)(void *))(*(void ***)o)[2])(o); }
static void keep(void *o) { ((ULONG(STDMETHODCALLTYPE *)(void *))(*(void ***)o)[1])(o); }
static const GUID UNKNOWN = {0, 0, 0, {0xC0, 0, 0, 0, 0, 0, 0, 0x46}}, OPTIONS = {0x2fde08a8, 0x1e9a, 0x4766, {0x8c, 0x05, 0x95, 0xa9, 0xce, 0xb9, 0xd1, 0xc5}};
/* a handler: each one of WebView2's has one method, Invoke, with two arguments */
typedef std::function<void(uintptr_t, uintptr_t)> Do;
static const GUID HANDLERS[] = {
    {0x4e8a3389, 0xc9d8, 0x4bd2, {0xb6, 0xb5, 0x12, 0x4f, 0xee, 0x6c, 0xc1, 0x4d}},   /* CreateCoreWebView2EnvironmentCompletedHandler */
    {0x6c4819f3, 0xc9b7, 0x4260, {0x81, 0x27, 0xc9, 0xf5, 0xbd, 0xe7, 0xf6, 0x8c}},   /* CreateCoreWebView2ControllerCompletedHandler */
    {0x5c4889f0, 0x5ef6, 0x4c5a, {0x95, 0x2c, 0xd8, 0xf1, 0xb9, 0x2d, 0x05, 0x74}},   /* CallDevToolsProtocolMethodCompletedHandler */
    {0xe2fda4be, 0x5456, 0x406c, {0xa2, 0x61, 0x3d, 0x45, 0x21, 0x38, 0x36, 0x2c}},   /* DevToolsProtocolEventReceivedEventHandler */
    {0xef381bf9, 0xafa8, 0x4e37, {0x91, 0xc4, 0x8a, 0xc4, 0x85, 0x24, 0xbd, 0xfb}},   /* ScriptDialogOpeningEventHandler */
    {0xd4c185fe, 0xc81c, 0x4989, {0x97, 0xaf, 0x2d, 0x3f, 0xa7, 0xab, 0x56, 0x51}},   /* NewWindowRequestedEventHandler */
    {0xf5f2b923, 0x953e, 0x4042, {0x9f, 0x95, 0xf3, 0xa1, 0x18, 0xe1, 0xaf, 0xd4}},   /* DocumentTitleChangedEventHandler */
    {0x5c19e9e0, 0x092f, 0x486b, {0xaf, 0xfa, 0xca, 0x82, 0x31, 0x91, 0x30, 0x39}},   /* WindowCloseRequestedEventHandler */
    {0x79e0aea4, 0x990b, 0x42d9, {0xaa, 0x1d, 0x0f, 0xcc, 0x2e, 0x5b, 0xc7, 0xf1}},   /* ProcessFailedEventHandler */
};
struct Hook { void **vt; LONG refs; Do f; };
static HRESULT STDMETHODCALLTYPE hook_query(Hook *h, const GUID *g, void **o) { bool ok = !memcmp(g, &UNKNOWN, sizeof *g); for (auto &x : HANDLERS) ok |= !memcmp(g, &x, sizeof *g); if (!ok) { *o = nullptr; return E_NOINTERFACE; } InterlockedIncrement(&h->refs); *o = h; return S_OK; }
static ULONG STDMETHODCALLTYPE hook_keep(Hook *h) { return (ULONG)InterlockedIncrement(&h->refs); }
static ULONG STDMETHODCALLTYPE hook_drop(Hook *h) { LONG n = InterlockedDecrement(&h->refs); if (!n) delete h; return (ULONG)n; }
static HRESULT STDMETHODCALLTYPE hook_invoke(Hook *h, uintptr_t a, uintptr_t b) { h->f(a, b); return S_OK; }
static void *HOOK[] = {(void *)hook_query, (void *)hook_keep, (void *)hook_drop, (void *)hook_invoke};
struct Held { Hook *h; explicit Held(Do f) : h(new Hook{HOOK, 1, std::move(f)}) {} ~Held() { hook_drop(h); } };   /* ours, for as long as a call takes */
/* ICoreWebView2EnvironmentOptions */
static wchar_t *copy(const wchar_t *s) { size_t n = (wcslen(s) + 1) * sizeof *s; wchar_t *p = (wchar_t *)CoTaskMemAlloc(n); if (p) memcpy(p, s, n); return p; }
static std::wstring g_args, g_version;
static HRESULT STDMETHODCALLTYPE opt_query(void *t, const GUID *g, void **o) { bool ok = !memcmp(g, &UNKNOWN, sizeof *g) || !memcmp(g, &OPTIONS, sizeof *g); *o = ok ? t : nullptr; return ok ? S_OK : E_NOINTERFACE; }
static ULONG STDMETHODCALLTYPE opt_one(void *) { return 1; }
static HRESULT STDMETHODCALLTYPE opt_args(void *, wchar_t **v) { *v = copy(g_args.c_str()); return S_OK; }
static HRESULT STDMETHODCALLTYPE opt_none(void *, wchar_t **v) { *v = nullptr; return S_OK; }
static HRESULT STDMETHODCALLTYPE opt_version(void *, wchar_t **v) { *v = copy(g_version.c_str()); return S_OK; }
static HRESULT STDMETHODCALLTYPE opt_no(void *, BOOL *v) { *v = FALSE; return S_OK; }
static HRESULT STDMETHODCALLTYPE opt_set(void *, void *) { return S_OK; }
static void *OPT[] = {(void *)opt_query, (void *)opt_one, (void *)opt_one, (void *)opt_args, (void *)opt_set, (void *)opt_none, (void *)opt_set, (void *)opt_version, (void *)opt_set, (void *)opt_no, (void *)opt_set}, *g_opt = OPT;

struct Tab { HWND win = nullptr; void *controller = nullptr, *web = nullptr, *dialog = nullptr, *wait = nullptr; };
static std::map<Str, Tab> g_tabs; static std::map<Str, void *> g_envs; static std::map<Str, std::vector<std::function<void(void *)>>> g_coming;   /* the thread's own */
static Str g_home, g_own; static void (*g_tell)(const char *, size_t); static DWORD g_thread; static std::mutex g_mutex; static std::deque<std::function<void()>> g_todo; static std::vector<int> g_ask_version;
static void post(std::function<void()> f) { { std::lock_guard<std::mutex> l(g_mutex); g_todo.push_back(std::move(f)); } PostThreadMessageW(g_thread, WM_APP, 0, 0); }
static void why(const char *what, long hr) { if (getenv("SCION_WEB_LOG")) fprintf(stderr, "[web] WebView2: %s (%08lx)\n", what, (unsigned long)hr); }
static void tell(const Str &s) { g_tell(s.data(), s.size()); }
static void reply(int id, const Str &session, const Str &result) { tell("{\"id\":" + std::to_string(id) + ",\"result\":" + (result.empty() ? "{}" : result) + (session.empty() ? "" : ",\"sessionId\":" + q(session)) + "}"); }
static void refuse(int id, const Str &session, const Str &why) { tell("{\"id\":" + std::to_string(id) + ",\"error\":{\"message\":" + q(why) + "}" + (session.empty() ? "" : ",\"sessionId\":" + q(session)) + "}"); }
static Str take(void *o, int slot) { wchar_t *w = nullptr; Str s; if (at(o, slot, &w) == S_OK && w) s = thin(w); CoTaskMemFree(w); return s; }

/* the runtime: its DLL's path */
static std::wstring runtime(void) {
    static const wchar_t *K[] = {L"SOFTWARE\\WOW6432Node\\Microsoft\\EdgeUpdate\\Clients\\", L"SOFTWARE\\Microsoft\\EdgeUpdate\\Clients\\"}; static const wchar_t ID[] = L"{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}";
    for (HKEY root : {HKEY_LOCAL_MACHINE, HKEY_CURRENT_USER}) for (const wchar_t *k : K) {
        wchar_t v[64] = L"", d[MAX_PATH] = L""; DWORD n = sizeof v, m = sizeof d; std::wstring key = std::wstring(k) + ID; if (RegGetValueW(root, key.c_str(), L"pv", RRF_RT_REG_SZ, nullptr, v, &n) || RegGetValueW(root, key.c_str(), L"location", RRF_RT_REG_SZ, nullptr, d, &m)) continue;
        std::wstring p = std::wstring(d) + L"\\" + v + L"\\EBWebView\\x64\\EmbeddedBrowserWebView.dll"; if (is_file(thin(p.c_str()))) { g_version = v; return p; }
    }
    return L"";
}
static void environment(const Str &dir, std::function<void(void *)> then) {
    auto i = g_envs.find(dir); if (i != g_envs.end()) { then(i->second); return; } auto &w = g_coming[dir]; w.push_back(std::move(then)); if (w.size() > 1) return;
    auto done = [dir](void *env) { if (env) { keep(env); g_envs[dir] = env; } auto w = std::move(g_coming[dir]); g_coming.erase(dir); for (auto &f : w) f(env); };
    HMODULE m = LoadLibraryExW(runtime().c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH); auto f = m ? (HRESULT(STDAPICALLTYPE *)(bool, int, const wchar_t *, void *, void *))GetProcAddress(m, "CreateWebViewEnvironmentWithOptionsInternal") : nullptr;
    Held h([done](uintptr_t hr, uintptr_t env) { why("the environment", (long)hr); done((HRESULT)hr == S_OK ? (void *)env : nullptr); }); HRESULT r = f ? f(true, 0, wide(dir).c_str(), &g_opt, h.h) : (HRESULT)GetLastError(); if (!f || FAILED(r)) { why(!m ? "its DLL" : !f ? "its function" : "its start", r); done(nullptr); }
}
static void protocol(void *web, const char *method, const Str &params, std::function<void(HRESULT, const Str &)> then) { Held h([then](uintptr_t hr, uintptr_t s) { then((HRESULT)hr, s ? thin((const wchar_t *)s) : ""); }); HRESULT r = at(web, 36, wide(method).c_str(), wide(params).c_str(), (void *)h.h); if (FAILED(r)) then(r, ""); }
static void listen_to(void *web, const Str &session) {
    for (const char *e : {"Page.screencastFrame", "Fetch.requestPaused", "Runtime.bindingCalled", "Runtime.executionContextCreated", "Runtime.executionContextDestroyed", "Runtime.executionContextsCleared", "Page.frameRequestedNavigation", "Page.windowOpen", "Page.frameNavigated", "Page.navigatedWithinDocument", "Page.loadEventFired"}) {
        void *r = nullptr; if (at(web, 42, wide(e).c_str(), &r) != S_OK) continue; int64_t token; Str name = e; Held h([name, session](uintptr_t, uintptr_t a) { tell("{\"method\":\"" + name + "\",\"params\":" + take((void *)a, 3) + ",\"sessionId\":" + q(session) + "}"); }); at(r, 3, (void *)h.h, &token); drop(r);
    }
    int64_t t; Held dialog([session](uintptr_t, uintptr_t a) {
        void *o = (void *)a, *d = nullptr; auto i = g_tabs.find(session); int kind = 0; if (i == g_tabs.end() || at(o, 10, &d) != S_OK) return; at(o, 4, &kind); keep(o); i->second.dialog = o; i->second.wait = d; static const char *K[] = {"alert", "confirm", "prompt", "beforeunload"};
        tell("{\"method\":\"Page.javascriptDialogOpening\",\"params\":{\"type\":\"" + Str(K[kind & 3]) + "\",\"message\":" + q(take(o, 5)) + ",\"defaultPrompt\":" + q(take(o, 7)) + "},\"sessionId\":" + q(session) + "}"); }); at(web, 21, (void *)dialog.h, &t);
    Held window([](uintptr_t, uintptr_t a) { at((void *)a, 6, (BOOL)TRUE); }); at(web, 44, (void *)window.h, &t);   /* (Page.windowOpen has told of it) */
    Held title([session](uintptr_t w, uintptr_t) { tell("{\"method\":\"Target.targetInfoChanged\",\"params\":{\"targetInfo\":{\"targetId\":" + q(session) + ",\"type\":\"page\",\"title\":" + q(take((void *)w, 48)) + "}}}"); }); at(web, 46, (void *)title.h, &t);
    Held closed([session](uintptr_t, uintptr_t) { tell("{\"method\":\"Target.targetDestroyed\",\"params\":{\"targetId\":" + q(session) + "}}"); }); at(web, 59, (void *)closed.h, &t);
    Held gone([session](uintptr_t, uintptr_t) { tell("{\"method\":\"Inspector.targetCrashed\",\"params\":{},\"sessionId\":" + q(session) + "}"); }); at(web, 25, (void *)gone.h, &t);
}
static void create(int id, const Str &dir) {
    environment(dir, [id](void *env) {
        if (!env) { refuse(id, "", "WebView2 does not start"); return; }
        static const wchar_t *C = [] { WNDCLASSW c{}; c.lpfnWndProc = DefWindowProcW; c.hInstance = GetModuleHandleW(nullptr); c.lpszClassName = L"ScionWeb"; RegisterClassW(&c); return L"ScionWeb"; }();
        HWND win = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, C, L"", WS_POPUP, -32000, -32000, 1600, 1200, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr); ShowWindow(win, SW_SHOWNOACTIVATE);
        Held h([id, win](uintptr_t hr, uintptr_t c) {
            why("the page", (long)hr); void *co = (void *)c, *web = nullptr, *set = nullptr; if ((HRESULT)hr != S_OK || !co || at(co, 25, &web) != S_OK) { DestroyWindow(win); refuse(id, "", "WebView2 gives no page"); return; }
            keep(co); if (at(web, 3, &set) == S_OK) { at(set, 8, (BOOL)FALSE); at(set, 10, (BOOL)FALSE); at(set, 14, (BOOL)FALSE); at(set, 18, (BOOL)FALSE); drop(set); }   /* dialogs, status bar, menus, zoom: the program's */
            at(co, 6, RECT{0, 0, 1600, 1200}); at(co, 4, (BOOL)TRUE);
            for (int v : g_ask_version) protocol(web, "Browser.getVersion", "{}", [v](HRESULT, const Str &r) { reply(v, "", r); }); g_ask_version.clear();
            protocol(web, "Page.getFrameTree", "{}", [id, win, co, web](HRESULT, const Str &r) { Reader rd{r.data(), r.data() + r.size()}; J j = rd.value(); Str f = j["frameTree"]["frame"]["id"].s; Tab t; t.win = win; t.controller = co; t.web = web; g_tabs[f] = t; listen_to(web, f); reply(id, "", "{\"targetId\":" + q(f) + "}"); });
        });
        HRESULT r = at(env, 3, win, (void *)h.h); if (FAILED(r)) { DestroyWindow(win); refuse(id, "", "WebView2 gives no page"); }
    });
}
static void call(int id, const Str &session, const Str &method, const Str &params) {
    post([=] {
        Reader rd{params.data(), params.data() + params.size()}; J p = rd.value();
        if (method == "Target.createBrowserContext") reply(id, "", "{\"browserContextId\":\"own\"}");
        else if (method == "Target.createTarget") create(id, p["browserContextId"].s.empty() ? g_home : g_own);
        else if (method == "Target.attachToTarget") reply(id, "", "{\"sessionId\":" + q(p["targetId"].s) + "}");
        else if (method == "Target.closeTarget") { auto i = g_tabs.find(p["targetId"].s); if (i == g_tabs.end()) return; Tab t = i->second; g_tabs.erase(i); drop(t.dialog); drop(t.wait); at(t.controller, 24); drop(t.web); drop(t.controller); DestroyWindow(t.win); }
        else if (method == "Browser.getVersion") g_ask_version.push_back(id);
        else if (session.empty()) reply(id, "", "");
        else {
            auto i = g_tabs.find(session); if (i == g_tabs.end()) { refuse(id, session, "the page is closed"); return; }
            if (method == "Page.handleJavaScriptDialog") { Tab &t = i->second; if (t.dialog) { if (p["accept"].n) { if (p["promptText"].t == J::STR) at(t.dialog, 9, wide(p["promptText"].s).c_str()); at(t.dialog, 6); } void *d = t.dialog, *w = t.wait; t.dialog = t.wait = nullptr; at(w, 3); drop(w); drop(d); } reply(id, session, ""); return; }
            protocol(i->second.web, method.c_str(), params, [id, session](HRESULT hr, const Str &r) { if (SUCCEEDED(hr)) reply(id, session, r); else tell("{\"id\":" + std::to_string(id) + ",\"error\":" + (r.empty() || r[0] != '{' ? "{\"message\":\"it failed\"}" : r) + ",\"sessionId\":" + q(session) + "}"); });
        }
    });
}
static bool start(const Str &home, const Str &own, const Str &args, void (*t)(const char *, size_t)) {
    g_home = home; g_own = own; g_args = wide(args); g_tell = t; HANDLE up = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    std::thread([up] {
        CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED); MSG m; PeekMessageW(&m, nullptr, 0, 0, PM_NOREMOVE); g_thread = GetCurrentThreadId(); SetEvent(up);
        while (GetMessageW(&m, nullptr, 0, 0) > 0) { DispatchMessageW(&m); for (;;) { std::function<void()> f; { std::lock_guard<std::mutex> l(g_mutex); if (g_todo.empty()) break; f = std::move(g_todo.front()); g_todo.pop_front(); } f(); } }
    }).detach();
    WaitForSingleObject(up, INFINITE); CloseHandle(up); return true;
}
}   /* namespace wv2 */
