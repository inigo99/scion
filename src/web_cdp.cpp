/* web_cdp.cpp — WKWebView's pages (web.h) with the browser that is there: Edge on Windows, which comes with it, or Chrome; on Linux Chromium, where there is no
 * WebKitGTK. It runs with no window ("headless") and scion talks to it through two pipes with the Chrome DevTools Protocol, which is documented: JSON, each message
 * ends with a zero. The messages of the program's side are those of web_linux.cpp.
 * What Chromium has no way to do, and how it is done: a page of a scheme of the program's lives at https://HOST.SCHEME.scion.invalid/, and one with no address at
 * http://blank.scion.invalid/ (".invalid" is reserved: nobody can have it); the program is told its own address, but the page's `location` says the other.
 * ponytail: user scripts do not reach frames of other sites (they are other processes); each picture is a PNG of the whole page, 60 a second here, 15 at other scales */
#include "web.h"
#include "uibridge.h"
#include "scion.h"
#include <condition_variable>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#else
#include <dirent.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif
typedef std::string Str; typedef std::vector<Str> Msg;
static A ui_web_call(int op, uint64_t a, uint64_t b, uint64_t c) { return hc_ui((A)op, a, b, c, 0, 0); }   /* the clipboard and the pictures */

/* ======================================================================= JSON */
struct J {
    enum T { NONE, BOOL, NUM, STR, ARR, OBJ } t = NONE; double n = 0; Str s, raw; std::vector<std::pair<Str, J>> o;   /* raw: a "value" as it came */
    const J &operator[](const char *k) const { static const J no; for (auto &x : o) if (x.first == k) return x.second; return no; }
};
static void utf(Str &o, uint32_t c) { if (c < 0x80) o += (char)c; else if (c < 0x800) { o += (char)(0xC0 | c >> 6); o += (char)(0x80 | (c & 63)); } else if (c < 0x10000) { o += (char)(0xE0 | c >> 12); o += (char)(0x80 | (c >> 6 & 63)); o += (char)(0x80 | (c & 63)); } else { o += (char)(0xF0 | c >> 18); o += (char)(0x80 | (c >> 12 & 63)); o += (char)(0x80 | (c >> 6 & 63)); o += (char)(0x80 | (c & 63)); } }
struct Reader {
    const char *p, *e; int deep = 0;
    void gap() { while (p < e && (*p == ' ' || *p == '\n' || *p == '\r' || *p == '\t' || *p == ',' || *p == ':')) p++; }
    uint32_t hex() { uint32_t v = 0; for (int i = 0; i < 4 && p < e; i++, p++) v = v << 4 | (uint32_t)(*p <= '9' ? *p - '0' : (*p | 32) - 'a' + 10); return v; }
    Str text() {
        Str o; if (p < e) p++;
        while (p < e && *p != '"') {
            const char *q = p; while (q < e && *q != '"' && *q != '\\') q++;
            o.append(p, q); p = q; if (p >= e || *p == '"') break;
            if (++p >= e) break;
            char c = *p++;
            if (c == 'u') { uint32_t u = hex(); if (u >= 0xD800 && u < 0xDC00 && e - p > 6 && p[0] == '\\' && p[1] == 'u') { p += 2; u = 0x10000 + ((u - 0xD800) << 10) + (hex() - 0xDC00); } utf(o, u); }
            else o += c == 'n' ? '\n' : c == 't' ? '\t' : c == 'r' ? '\r' : c == 'b' ? '\b' : c == 'f' ? '\f' : c;
        }
        if (p < e) p++;
        return o;
    }
    void skip() { if (p < e && *p == '"') { p++; while (p < e && *p != '"') p += *p == '\\' ? 2 : 1; p++; return; } if (p < e && (*p == '{' || *p == '[')) { int d = 0; while (p < e) { if (*p == '"') { skip(); continue; } if (*p == '{' || *p == '[') d++; else if ((*p == '}' || *p == ']') && !--d) { p++; return; } p++; } return; } while (p < e && !strchr(",}]", *p)) p++; }
    J value() {
        J j; gap(); if (p >= e || deep > 60) { p = e; return j; }
        if (*p == '"') { j.t = J::STR; j.s = text(); }
        else if (*p == '{' || *p == '[') {
            bool ob = *p++ == '{'; j.t = ob ? J::OBJ : J::ARR; deep++;
            while (gap(), p < e && *p != '}' && *p != ']') { Str k; if (ob) { if (*p != '"') { p = e; break; } k = text(); gap(); } if (k == "value") { const char *q = p; skip(); J v; Reader r{q, p}; if (*q != '{' && *q != '[') v = r.value(); v.raw.assign(q, std::min(p, e)); j.o.push_back({k, v}); } else j.o.push_back({k, value()}); }
            deep--; if (p < e) p++;
        } else { const char *q = p; skip(); Str w(q, std::min(p, e)); if (w == "true" || w == "false") { j.t = J::BOOL; j.n = w == "true"; } else if (w != "null") { j.t = J::NUM; j.n = atof(w.c_str()); } }
        return j;
    }
};
static Str q(const Str &s) { Str o = "\""; char b[8]; for (unsigned char c : s) if (c == '"' || c == '\\') { o += '\\'; o += (char)c; } else if (c < 32) { snprintf(b, sizeof b, "\\u%04x", c); o += b; } else o += (char)c; return o + "\""; }
static Str num(double v) { char b[40]; snprintf(b, sizeof b, "%.15g", v); return b; }
static const char B64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static Str b64(const Str &s) { Str o; o.reserve(s.size() * 4 / 3 + 4); for (size_t i = 0; i < s.size(); i += 3) { uint32_t v = (uint32_t)(unsigned char)s[i] << 16 | (i + 1 < s.size() ? (uint32_t)(unsigned char)s[i + 1] << 8 : 0) | (i + 2 < s.size() ? (uint32_t)(unsigned char)s[i + 2] : 0); o += B64[v >> 18]; o += B64[v >> 12 & 63]; o += i + 1 < s.size() ? B64[v >> 6 & 63] : '='; o += i + 2 < s.size() ? B64[v & 63] : '='; } return o; }
static Str unb64(const Str &s) { static const std::vector<int> t = [] { std::vector<int> v(256, -1); for (int i = 0; i < 64; i++) v[(unsigned char)B64[i]] = i; return v; }(); Str o; o.reserve(s.size() * 3 / 4); uint32_t v = 0; int n = 0; for (unsigned char c : s) { if (t[c] < 0) continue; v = v << 6 | (uint32_t)t[c]; if ((n += 6) >= 8) { n -= 8; o += (char)(v >> n & 255); } } return o; }

/* ======================================================================= the browser's process */
#ifdef _WIN32
static HANDLE g_in, g_out;
static bool put(const char *p, size_t n) { while (n) { DWORD k = 0; if (!WriteFile(g_in, p, (DWORD)std::min<size_t>(n, 1 << 20), &k, nullptr) || !k) return false; p += k; n -= k; } return true; }
static long get(char *p, size_t n) { DWORD k = 0; return ReadFile(g_out, p, (DWORD)n, &k, nullptr) ? (long)k : 0; }
static std::wstring wide(const Str &s) { int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0); std::wstring w((size_t)n, 0); MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &w[0], n); return w; }
static Str thin(const wchar_t *w) { int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr); Str s((size_t)std::max(n, 1), 0); WideCharToMultiByte(CP_UTF8, 0, w, -1, &s[0], n, nullptr, nullptr); s.resize(strlen(s.c_str())); return s; }
static bool is_file(const Str &p) { DWORD a = GetFileAttributesW(wide(p).c_str()); return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY); }
static const char WEBVIEW2[] = "webview2";   /* web_view2.h: not a program */
namespace wv2 { static std::wstring runtime(void); }
static Str browser(void) {   /* Edge, and those made of the same (not Vivaldi: its pages never come to be seen) */
    if (const char *e = getenv("SCION_WEB_BROWSER")) return !strcmp(e, WEBVIEW2) ? (wv2::runtime().empty() ? "" : WEBVIEW2) : is_file(e) ? e : "";
    static const struct { const wchar_t *exe; const char *dir; } B[] = {{L"msedge.exe", "\\Microsoft\\Edge\\Application\\"}, {L"chrome.exe", "\\Google\\Chrome\\Application\\"}, {L"brave.exe", "\\BraveSoftware\\Brave-Browser\\Application\\"}, {L"opera.exe", "\\Programs\\Opera\\"}, {L"opera.exe", "\\Opera\\"}, {L"chrome.exe", "\\Chromium\\Application\\"}};
    for (auto &b : B) {
        for (HKEY root : {HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE}) { wchar_t v[MAX_PATH] = L""; DWORD n = sizeof v; if (!RegGetValueW(root, (std::wstring(L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\") + b.exe).c_str(), nullptr, RRF_RT_REG_SZ, nullptr, v, &n)) { Str p = thin(v); if (p.size() > 1 && p[0] == '"') p = p.substr(1, p.find('"', 1) - 1); if (is_file(p)) return p; } }
        for (const wchar_t *e : {L"ProgramFiles(x86)", L"ProgramFiles", L"LOCALAPPDATA"}) { const wchar_t *d = _wgetenv(e); Str p = d ? thin(d) + b.dir + thin(b.exe) : ""; if (d && is_file(p)) return p; }
    }
    return wv2::runtime().empty() ? "" : WEBVIEW2;
}
/* a folder of this process alone, for pages that keep nothing: those of processes that are gone go too */
static void erase(const std::wstring &d) { WIN32_FIND_DATAW f; HANDLE h = FindFirstFileW((d + L"\\*").c_str(), &f); if (h != INVALID_HANDLE_VALUE) { do { std::wstring n = f.cFileName; if (n == L"." || n == L"..") continue; if (f.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) continue; if (f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) erase(d + L"\\" + n); else DeleteFileW((d + L"\\" + n).c_str()); } while (FindNextFileW(h, &f)); FindClose(h); } RemoveDirectoryW(d.c_str()); }
static Str own_dir(void) {
    wchar_t t[MAX_PATH]; GetTempPathW(MAX_PATH, t); WIN32_FIND_DATAW f; HANDLE h = FindFirstFileW((std::wstring(t) + L"scion-web-*").c_str(), &f);
    if (h != INVALID_HANDLE_VALUE) { do { DWORD id = (DWORD)_wtoi(f.cFileName + 10); HANDLE p = id ? OpenProcess(SYNCHRONIZE, FALSE, id) : nullptr; bool there = p && WaitForSingleObject(p, 0) == WAIT_TIMEOUT; if (p) CloseHandle(p); if (id && !there) erase(std::wstring(t) + f.cFileName); } while (FindNextFileW(h, &f)); FindClose(h); }
    return thin(t) + "scion-web-" + std::to_string(GetCurrentProcessId());
}
static Str native(const Str &p) { return thin(darwin_to_win(p.c_str(), -1).c_str()); }
static bool start(const Str &exe, const Msg &args) {
    SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE}; HANDLE r0, w0, r1, w1; if (!CreatePipe(&r0, &w0, &sa, 1 << 20) || !CreatePipe(&r1, &w1, &sa, 1 << 20)) return false;
    SetHandleInformation(w0, HANDLE_FLAG_INHERIT, 0); SetHandleInformation(r1, HANDLE_FLAG_INHERIT, 0);
    Str c = "\"" + exe + "\""; for (auto &a : args) c += " \"" + a + "\""; c += " --remote-debugging-pipe --remote-debugging-io-pipes=" + std::to_string((uint32_t)(uintptr_t)r0) + "," + std::to_string((uint32_t)(uintptr_t)w1);
    /* only those two handles go to it */
    SIZE_T n = 0; InitializeProcThreadAttributeList(nullptr, 1, 0, &n); std::vector<char> al(n); STARTUPINFOEXW si{}; si.StartupInfo.cb = sizeof si; si.lpAttributeList = (LPPROC_THREAD_ATTRIBUTE_LIST)al.data(); HANDLE both[2] = {r0, w1};
    InitializeProcThreadAttributeList(si.lpAttributeList, 1, 0, &n); UpdateProcThreadAttribute(si.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, both, sizeof both, nullptr, nullptr);
    PROCESS_INFORMATION pi{}; std::wstring w = wide(c); BOOL ok = CreateProcessW(nullptr, &w[0], nullptr, nullptr, TRUE, EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW | CREATE_SUSPENDED | CREATE_BREAKAWAY_FROM_JOB, nullptr, nullptr, &si.StartupInfo, &pi);
    if (!ok) { w = wide(c); ok = CreateProcessW(nullptr, &w[0], nullptr, nullptr, TRUE, EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW | CREATE_SUSPENDED, nullptr, nullptr, &si.StartupInfo, &pi); }
    CloseHandle(r0); CloseHandle(w1); if (!ok) { CloseHandle(w0); CloseHandle(r1); return false; }
    HANDLE job = CreateJobObjectW(nullptr, nullptr); JOBOBJECT_EXTENDED_LIMIT_INFORMATION li{}; li.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE; SetInformationJobObject(job, JobObjectExtendedLimitInformation, &li, sizeof li); AssignProcessToJobObject(job, pi.hProcess);   /* it ends with this process */
    ResumeThread(pi.hThread); CloseHandle(pi.hThread); CloseHandle(pi.hProcess); g_in = w0; g_out = r1; return true;
}
#else
static int g_in = -1, g_out = -1;
static bool put(const char *p, size_t n) { while (n) { ssize_t k = write(g_in, p, n); if (k < 0 && errno == EINTR) continue; if (k <= 0) return false; p += k; n -= (size_t)k; } return true; }
static long get(char *p, size_t n) { for (;;) { ssize_t k = read(g_out, p, n); if (k < 0 && errno == EINTR) continue; return (long)k; } }
static Str browser(void) {
    const char *path = getenv("PATH"), *own = getenv("SCION_WEB_BROWSER"); Str all = path ? path : "/usr/bin:/bin"; if (own && strchr(own, '/')) return access(own, X_OK) ? "" : own;
    for (const char *x : own ? std::vector<const char *>{own} : std::vector<const char *>{"chromium", "chromium-browser", "google-chrome", "google-chrome-stable", "microsoft-edge", "microsoft-edge-stable", "brave-browser", "opera"}) for (size_t i = 0; i <= all.size();) { size_t e = std::min(all.find(':', i), all.size()); Str f = all.substr(i, e - i) + "/" + x; if (!access(f.c_str(), X_OK)) return f; i = e + 1; }
    return "";
}
static void erase(const Str &d) { if (DIR *h = opendir(d.c_str())) { while (dirent *e = readdir(h)) { Str n = e->d_name; if (n == "." || n == "..") continue; struct stat st; Str f = d + "/" + n; if (!lstat(f.c_str(), &st) && S_ISDIR(st.st_mode)) erase(f); else unlink(f.c_str()); } closedir(h); } rmdir(d.c_str()); }
static Str own_dir(void) {
    const char *e = getenv("TMPDIR"); Str t = e && *e ? e : "/tmp"; if (DIR *h = opendir(t.c_str())) { while (dirent *d = readdir(h)) if (!strncmp(d->d_name, "scion-web-", 10)) { int id = atoi(d->d_name + 10); struct stat st; Str f = t + "/" + d->d_name; if (id > 0 && kill(id, 0) && errno == ESRCH && !lstat(f.c_str(), &st) && S_ISDIR(st.st_mode) && st.st_uid == getuid()) erase(f); } closedir(h); }
    return t + "/scion-web-" + std::to_string(getpid());
}
static Str native(const Str &p) { return p; }
static bool start(const Str &exe, const Msg &args) {
    int a[2], b[2]; if (pipe2(a, O_CLOEXEC) || pipe2(b, O_CLOEXEC)) return false;
    std::vector<char *> v{(char *)exe.c_str()}; for (auto &x : args) v.push_back((char *)x.c_str()); v.push_back((char *)"--remote-debugging-pipe"); v.push_back(nullptr); pid_t mine = getpid(), p = fork(); if (p < 0) return false;
    if (!p) { setpgid(0, 0); prctl(PR_SET_PDEATHSIG, SIGTERM); if (getppid() != mine) _exit(1); int r = fcntl(a[0], F_DUPFD, 10), w = fcntl(b[1], F_DUPFD, 10); dup2(r, 3); dup2(w, 4); close(r); close(w); int z = open("/dev/null", O_RDWR); if (!getenv("SCION_WEB_LOG")) { dup2(z, 1); dup2(z, 2); } dup2(z, 0); sigset_t none; sigemptyset(&none); sigprocmask(SIG_SETMASK, &none, nullptr); execv(exe.c_str(), v.data()); _exit(127); }
    close(a[0]); close(b[1]); signal(SIGPIPE, SIG_IGN); g_in = a[1]; g_out = b[0]; return true;
}
#endif

#ifdef _WIN32
#include "web_view2.h"
#endif
static bool g_view2;   /* WebView2 and not a browser */

/* ======================================================================= the messages */
struct View {
    int id = 0, w = 1, h = 1; double zoom = 1; Str target, session, agent, app, title, url; bool ready = false, clear = false, dark = false, started = false, broken = false, busy = false, wide = false, shot = false, again = false, resized = false; double progress = 0; bool back = false, forward = false;
    std::vector<Msg> wait; Msg content; std::vector<Str> scripts; int gen = 0, setting = 0; std::map<Str, int> worlds; Msg schemes;
    Str servedAt, served, servedAs; Msg headers; Str next, why, cast; std::vector<uint8_t> px; int pw = 0, ph = 0, cursor = -1;
};
typedef std::function<void(const J &result, const J &error)> Then;
static std::recursive_mutex g_mu;   /* all that follows */
static std::mutex g_putmu, g_outmu; static std::condition_variable g_outcv; static std::deque<Str> g_sent; static bool g_up, g_ended;
static int g_n, g_ask; static std::map<int, Then> g_then; static std::map<int, std::pair<int, std::function<void(const Msg &)>>> g_asks; static std::map<int, std::unique_ptr<View>> g_views; static Str g_agent;
static void say(const Msg &m) { Str b; for (auto &f : m) { uint32_t k = (uint32_t)f.size(); b.append((char *)&k, 4); b += f; } { std::lock_guard<std::mutex> l(g_outmu); g_sent.push_back(std::move(b)); } g_outcv.notify_one(); }
static void trace(const char *way, const char *p, size_t n) { static const bool on = getenv("SCION_WEB_LOG") != nullptr; if (on) fprintf(stderr, "[web] %s %.*s\n", way, (int)std::min<size_t>(n, 400), p); }
static void call(const Str &session, const char *method, const Str &params, Then t = nullptr) {
    int n = ++g_n; if (t) g_then[n] = std::move(t); Str m = "{\"id\":" + std::to_string(n) + ",\"method\":\"" + method + "\",\"params\":{" + params + "}" + (session.empty() ? "" : ",\"sessionId\":" + q(session)) + "}"; trace(">>", m.data(), m.size());
#ifdef _WIN32
    if (g_view2) { wv2::call(n, session, method, "{" + params + "}"); return; }
#endif
    m += '\0'; std::lock_guard<std::mutex> l(g_putmu); put(m.data(), m.size());
}
static void call(View *v, const char *method, const Str &params = "", Then t = nullptr) { call(v->session, method, params, std::move(t)); }
static int ask(View *v, std::function<void(const Msg &)> f) { g_asks[++g_ask] = {v->id, std::move(f)}; return g_ask; }
static void drain(View *v);
static View *view(int id) { auto i = g_views.find(id); return i == g_views.end() ? nullptr : i->second.get(); }

/* the program's addresses, and those that Chromium takes */
static Str there(View *v, const Str &u) { if (u.empty() || u == "about:blank") return "http://blank.scion.invalid/"; size_t c = u.find(':'); Str s = u.substr(0, c); bool ours = false; for (auto &x : v->schemes) ours |= x == s; if (!ours) return u; Str r = u.substr(c + 1), h; if (r.compare(0, 2, "//") == 0) { size_t e = std::min(r.find_first_of("/?#", 2), r.size()); h = r.substr(2, e - 2); r = r.substr(e); } if (r.empty() || r[0] != '/') r = "/" + r; return "https://" + (h.empty() ? Str("_") : h) + "." + s + ".scion.invalid" + r; }
static Str here(const Str &u) { static const Str END = ".scion.invalid"; if (u.compare(0, 4, "http")) return u; size_t a = u.find("//"), e = a == Str::npos ? a : std::min(u.find('/', a + 2), u.size()); if (e == Str::npos) return u; Str h = u.substr(a + 2, e - a - 2); if (h.size() <= END.size() || h.compare(h.size() - END.size(), Str::npos, END)) return u; h.resize(h.size() - END.size()); if (h == "blank") return "about:blank"; size_t d = h.rfind('.'); if (d == Str::npos) return u; Str host = h.substr(0, d); return h.substr(d + 1) + "://" + (host == "_" ? "" : host) + u.substr(e); }

/* ---------------- what is put in each page */
static const char PRELUDE[] = R"JS(((world, names, schemes) => {
  const post = globalThis.__scion, W = globalThis; let n = 0; const wait = {};
  const def = (o, k, value) => Object.defineProperty(o, k, {value, configurable: true, writable: true, enumerable: false});
  def(W, '__scionDone', (k, ok, r) => { const p = wait[k]; delete wait[k]; if (p) ok ? p[0](r) : p[1](new Error(r)); });
  if (names.length) { const H = {}; for (const name of names) H[name] = {postMessage: m => new Promise((y, no) => { wait[++n] = [y, no]; const b = JSON.stringify(m); post(JSON.stringify(['message', world, name, String(n), b === undefined ? 'null' : b])); })};
    const kit = W.webkit || {}; def(kit, 'messageHandlers', H); def(W, 'webkit', kit); }
  if (world || W.__scionHere) return; def(W, '__scionHere', 1);
  const to = u => { u = String(u instanceof Request ? u.url : u); const m = /^([a-z][a-z0-9+.-]*):(?:\/\/([^\/?#]*))?(.*)$/i.exec(u); return m && schemes.includes(m[1]) ? 'https://' + (m[2] || '_') + '.' + m[1] + '.scion.invalid' + (m[3][0] === '/' ? '' : '/') + m[3] : null; };
  if (schemes.length) { const f = W.fetch; W.fetch = function (u, o) { const t = to(u); return f.call(this, t ? (u instanceof Request ? new Request(t, u) : t) : u, o); }; const x = XMLHttpRequest.prototype, open = x.open; x.open = function (m, u, ...r) { return open.call(this, m, to(u) || u, ...r); }; }
  const clip = t => post(JSON.stringify(['clip', '', '', '', String(t)])); try { const c = navigator.clipboard; if (c) c.writeText = async t => clip(t); } catch (e) {}
}))JS";
/* in a world of its own: what a browser's window does and a page with no window does not (the menu, a <select>'s list, the pointer, the clipboard) */
static const char WINDOW[] = R"JS((() => { if (globalThis.__scionOn) return; globalThis.__scionOn = 1; const say = (...a) => __scion(JSON.stringify(a));
  /* the Mac's own font, by the names that only Safari knows */
  for (const f of ['-apple-system', 'BlinkMacSystemFont', '.AppleSystemUIFont', 'SF Pro Text', 'SF Pro']) for (const [weight, k] of [['100 500', ''], ['600', ' Semibold'], ['700 900', ' Bold']]) try { document.fonts.add(new FontFace(f, ['Segoe UI', 'Inter', 'Noto Sans', 'DejaVu Sans', 'Liberation Sans'].map(n => `local('${n}${k}'), local('${n}')`).join(), {weight})); } catch (e) {}
  let open = null, last = -1;
  const editable = e => e && (e.isContentEditable || e.tagName === 'TEXTAREA' || (e.tagName === 'INPUT' && !/^(button|submit|reset|checkbox|radio|range|color|file|image)$/.test(e.type)));
  const chosen = () => { const a = document.activeElement; if (a && editable(a) && a.selectionStart != null) return a.value.substring(a.selectionStart, a.selectionEnd); return String(getSelection()); };
  addEventListener('contextmenu', e => { if (e.defaultPrevented) return; const t = e.composedPath()[0], el = t.closest ? t : t.parentElement, a = el && el.closest('a[href]'), i = el && el.closest('img'); say('context', editable(el) ? '1' : '0', chosen() ? '1' : '0', a ? a.href : '', i ? i.src : ''); });
  addEventListener('mousedown', e => { const s = e.composedPath()[0].closest && e.composedPath()[0].closest('select'); if (e.button || !s || s.multiple || s.size > 1 || s.disabled || e.defaultPrevented) return; e.preventDefault(); s.focus(); open = s; const r = s.getBoundingClientRect(), o = []; for (const c of s.querySelectorAll('option,optgroup')) o.push(c.label, c.tagName === 'OPTGROUP' ? 'g' : c.disabled || (c.parentElement.tagName === 'OPTGROUP' && c.parentElement.disabled) ? 'd' : c.selected ? 's' : '-'); say('options', String(r.left), String(r.bottom), ...o); });
  globalThis.__scionPick = k => { const s = open; open = null; if (!s) return; const c = s.querySelectorAll('option,optgroup')[k]; if (!c || c.tagName !== 'OPTION' || c.selected) return; c.selected = true; s.dispatchEvent(new Event('input', {bubbles: true, composed: true})); s.dispatchEvent(new Event('change', {bubbles: true})); };
  addEventListener('mouseover', e => { const t = e.composedPath()[0]; if (!t.closest) return; const c = getComputedStyle(t).cursor, k = c === 'pointer' ? 1 : c === 'text' || c === 'vertical-text' || (c === 'auto' && editable(t)) ? 2 : 0; if (k !== last) say('cursor', String(last = k)); }, {passive: true, capture: true});
  for (const k of ['copy', 'cut']) addEventListener(k, e => { const t = e.defaultPrevented ? e.clipboardData && e.clipboardData.getData('text/plain') : chosen(); if (t) say('clip', '', '', '', t); });
  globalThis.__scionPaste = t => { const a = document.activeElement || document.body, d = new DataTransfer(); d.setData('text/plain', t); if (a.dispatchEvent(new ClipboardEvent('paste', {clipboardData: d, bubbles: true, cancelable: true, composed: true}))) document.execCommand('insertText', false, t); };
})())JS";
static Str prelude(View *v, const Str &world) { Str n, s; for (size_t i = 2; i < v->content.size();) { if (v->content[i] == "s") i += 5; else { if (i + 2 < v->content.size() && v->content[i + 2] == world) n += (n.empty() ? "" : ",") + q(v->content[i + 1]); i += 3; } } for (auto &x : v->schemes) s += (s.empty() ? "" : ",") + q(x); return Str(PRELUDE) + "(" + q(world) + ",[" + n + "],[" + s + "])"; }
static void inject(View *v, const Str &source, const Str &world, bool now) {
    int g = v->gen, id = v->id; v->setting++; call(v, "Page.addScriptToEvaluateOnNewDocument", "\"source\":" + q(source) + (world.empty() ? "" : ",\"worldName\":" + q(world)) + (now ? ",\"runImmediately\":true" : ""), [id, g](const J &r, const J &) { View *v = view(id); if (!v) return; if (g == v->gen) v->scripts.push_back(r["identifier"].s); else call(v, "Page.removeScriptToEvaluateOnNewDocument", "\"identifier\":" + q(r["identifier"].s)); v->setting--; drain(v); });
}
/* "content" id, then "s" source at-the-end only-the-main-frame world for a script, and "h" name world for a handler: all there are, each time */
static void content(View *v, const Msg &m) {
    v->content = m; v->gen++; for (auto &s : v->scripts) call(v, "Page.removeScriptToEvaluateOnNewDocument", "\"identifier\":" + q(s)); v->scripts.clear();
    Msg worlds = {""}; for (size_t i = 2; i < m.size(); i += m[i] == "s" ? 5 : 3) { size_t k = i + (m[i] == "s" ? 4 : 2); if (k >= m.size()) break; bool had = false; for (auto &w : worlds) had |= w == m[k]; if (!had) worlds.push_back(m[k]); }
    for (auto &w : worlds) inject(v, prelude(v, w), w, true); inject(v, WINDOW, "scion", true);
    for (size_t i = 2; i + 4 < m.size();) if (m[i] == "s") { Str s = m[i + 1]; if (m[i + 2] == "1") s = "{const f=()=>{(0,eval)(" + q(s) + ")};document.readyState==='loading'?document.addEventListener('DOMContentLoaded',f,{once:true}):f()}"; if (m[i + 3] == "1") s = "if(window===top)" + (m[i + 2] == "1" ? s : "(0,eval)(" + q(s) + ")"); inject(v, s, m[i + 4], false); i += 5; } else i += 3;
}

/* ---------------- pictures: "frame" id W H x y w h pixels (RGBA, premultiplied) */
static void shown(View *v) {
    if (v->busy || v->next.empty()) return; Str png = unb64(v->next); v->next.clear(); MwImage im{}; if (!ui_web_call(UI_IMAGE_DECODE, (uint64_t)(uintptr_t)png.data(), png.size(), (uint64_t)(uintptr_t)&im)) return;
    int w = v->w, h = v->h, iw = (int)im.w, ih = (int)im.h; const uint8_t *s = (const uint8_t *)im.pixels; if (abs(iw - w) > 2 || abs(ih - h) > 2) { free(im.pixels); return; }   /* of before the size changed: there is another on its way */
    std::vector<uint8_t> px((size_t)w * (size_t)h * 4); for (int y = 0; y < h; y++) { const uint8_t *a = s + (size_t)std::min(y, ih - 1) * (size_t)iw * 4; uint8_t *o = &px[(size_t)y * (size_t)w * 4]; for (int x = 0; x < w; x++, o += 4) { const uint8_t *b = a + (size_t)std::min(x, iw - 1) * 4; o[0] = b[2]; o[1] = b[1]; o[2] = b[0]; o[3] = b[3]; } } free(im.pixels);
    int x0 = 0, y0 = 0, x1 = w, y1 = h; size_t row = (size_t)w * 4;
    if (v->pw == w && v->ph == h) { while (y0 < y1 && !memcmp(&px[(size_t)y0 * row], &v->px[(size_t)y0 * row], row)) y0++; while (y1 > y0 && !memcmp(&px[(size_t)(y1 - 1) * row], &v->px[(size_t)(y1 - 1) * row], row)) y1--; if (y0 >= y1) return; x0 = w; x1 = 0; for (int y = y0; y < y1; y++) { const uint32_t *a = (const uint32_t *)&px[(size_t)y * row], *b = (const uint32_t *)&v->px[(size_t)y * row]; for (int x = 0; x < x0; x++) if (a[x] != b[x]) { x0 = x; break; } for (int x = w; x > x1; x--) if (a[x - 1] != b[x - 1]) { x1 = x; break; } } }
    Str out((size_t)(x1 - x0) * (size_t)(y1 - y0) * 4, 0); for (int y = y0; y < y1; y++) memcpy(&out[(size_t)(y - y0) * (size_t)(x1 - x0) * 4], &px[(size_t)y * row + (size_t)x0 * 4], (size_t)(x1 - x0) * 4);
    v->px = std::move(px); v->pw = w; v->ph = h; v->busy = true; say({"frame", num(v->id), num(w), num(h), num(x0), num(y0), num(x1 - x0), num(y1 - y0), out});
}
static void metrics(View *v);
static void shoot(View *v) {   /* a screencast's pictures have one pixel for each of the page's: at other scales they only tell that something has changed */
    if (v->shot) { v->again = true; return; } v->shot = true; int id = v->id; call(v, "Page.captureScreenshot", "\"format\":\"png\",\"optimizeForSpeed\":true", [id](const J &r, const J &) { View *v = view(id); if (!v) return; v->shot = false; if (v->resized) { v->resized = false; metrics(v); if (v->zoom != 1) shoot(v); return; } if (!r["data"].s.empty()) v->next = r["data"].s; shown(v); if (v->again) { v->again = false; shoot(v); } });
}
static void metrics(View *v) {
    v->px.clear(); v->pw = 0; if (v->shot) { v->resized = true; return; }   /* a screenshot puts back the size that there was when it began */
    call(v, "Emulation.setDeviceMetricsOverride", "\"width\":" + num(std::max(1, (int)(v->w / v->zoom + .5))) + ",\"height\":" + num(std::max(1, (int)(v->h / v->zoom + .5))) + ",\"deviceScaleFactor\":" + num(v->zoom) + ",\"mobile\":false"); }
static void look(View *v) { call(v, "Emulation.setEmulatedMedia", Str("\"features\":[{\"name\":\"prefers-color-scheme\",\"value\":\"") + (v->dark ? "dark" : "light") + "\"}]"); call(v, "Emulation.setDefaultBackgroundColorOverride", v->clear ? "\"color\":{\"r\":0,\"g\":0,\"b\":0,\"a\":0}" : ""); }
static void agent(View *v) { Str a = v->agent.empty() ? g_agent + (v->app.empty() ? "" : " " + v->app) : v->agent; if (!a.empty()) call(v, "Emulation.setUserAgentOverride", "\"userAgent\":" + q(a)); }

/* ---------------- loading */
static void state(View *v, std::function<void(View *)> then = nullptr) {
    int id = v->id; call(v, "Page.getNavigationHistory", "", [id, then](const J &r, const J &) {
        View *v = view(id); if (!v) return; auto &e = r["entries"].o; int i = (int)r["currentIndex"].n, first = !e.empty() && e[0].second["url"].s == "about:blank" ? 1 : 0;   /* the page that each view starts with is not one of the program's */
        if (i >= 0 && i < (int)e.size()) { v->url = here(e[(size_t)i].second["url"].s); v->title = e[(size_t)i].second["title"].s; if (v->title.find("scion.invalid") != Str::npos) v->title.clear(); v->back = i > first; v->forward = i + 1 < (int)e.size(); }
        say({"state", num(v->id), v->url, v->title, num(v->progress), v->back ? "1" : "0", v->forward ? "1" : "0"}); if (then) then(v);
    });
}
static void begin(View *v) { if (v->started) return; v->started = true; v->broken = false; v->progress = .1; say({"load", num(v->id), "0"}); say({"state", num(v->id), v->url, v->title, "0.1", v->back ? "1" : "0", v->forward ? "1" : "0"}); }
static void failed(View *v, const Str &url, const Str &why) { v->broken = true; v->started = false; v->progress = 1; bool off = why.find("ERR_ABORTED") != Str::npos; say({"fail", num(v->id), "0", here(url), off ? "302" : "1", why.empty() ? "it could not be loaded" : why}); say({"load", num(v->id), "3"}); }
static void go(View *v, const Str &url) { int id = v->id; v->started = false; v->why.clear(); call(v, "Page.navigate", "\"url\":" + q(there(v, url)), [id, url](const J &r, const J &e) { View *v = view(id); Str w = e["message"].s; if (v && !w.empty()) failed(v, url, w); (void)r; }); }
static void serve(View *v, const Str &body, const Str &type, const Str &base) { v->headers.clear(); v->served = body; v->servedAs = type; v->servedAt = there(v, base); v->servedAt = v->servedAt.substr(0, v->servedAt.find('#')); go(v, base); }
static void fulfil(View *v, const Str &rid, int status, const Str &type, const Str &body, const Msg &more = {}, size_t from = 0) {
    Str h = "{\"name\":\"Access-Control-Allow-Origin\",\"value\":\"*\"},{\"name\":\"Access-Control-Allow-Headers\",\"value\":\"*\"},{\"name\":\"Access-Control-Allow-Methods\",\"value\":\"*\"},{\"name\":\"Access-Control-Expose-Headers\",\"value\":\"*\"}"; bool typed = false;
    for (size_t i = from; i + 1 < more.size(); i += 2) { Str k = more[i]; for (char &c : k) c = (char)tolower((unsigned char)c); if (k.compare(0, 21, "access-control-allow-") == 0 || k == "content-length" || k == "content-encoding" || k == "transfer-encoding") continue; typed |= k == "content-type"; h += ",{\"name\":" + q(more[i]) + ",\"value\":" + q(more[i + 1]) + "}"; }
    if (!typed && !type.empty()) h += ",{\"name\":\"Content-Type\",\"value\":" + q(type) + "}";
    call(v, "Fetch.fulfillRequest", "\"requestId\":" + q(rid) + ",\"responseCode\":" + num(status < 100 || status > 599 ? 200 : status) + ",\"responseHeaders\":[" + h + "],\"body\":" + q(b64(body)));
}
static void refuse(View *v, const Str &rid, const char *why) { call(v, "Fetch.failRequest", "\"requestId\":" + q(rid) + ",\"errorReason\":\"" + why + "\""); }
#ifdef _WIN32
/* a file as the program names it (file:///c/Users/x%20y) -> as Windows does (file:///C:/Users/x%20y) */
static Str file_url(const Str &u) {
    Str p, r = "file:///"; for (size_t i = 7; i < u.size() && u[i] != '?'; i++) if (u[i] == '%' && i + 2 < u.size()) { p += (char)strtol(u.substr(i + 1, 2).c_str(), nullptr, 16); i += 2; } else p += u[i];
    for (unsigned char c : native(p)) { char x[4]; if (c == '\\') c = '/'; if (isalnum(c) || strchr("/:-._~", c)) r += (char)c; else { snprintf(x, sizeof x, "%%%02X", c); r += x; } }
    return r;
}
#endif
/* "scheme" id ask uri method; a page that is the program's own text; or the network's */
static void answer_request(View *v, const Str &rid, const Str &url, const Str &method, bool page) {
    Str plain = url.substr(0, url.find('#')), at = here(url), scheme = at.substr(0, at.find(':')); bool ours = false; for (auto &s : v->schemes) ours |= s == scheme;
    if (page && !v->servedAt.empty() && plain == v->servedAt) { fulfil(v, rid, 200, v->servedAs, v->served); return; }
    if (ours && method == "OPTIONS") { fulfil(v, rid, 204, "", ""); return; }
    if (ours) { int id = v->id; Str r = rid; say({"scheme", num(v->id), num(ask(v, [id, r](const Msg &m) { View *v = view(id); if (!v) return; if (m[2] == "1" && m.size() > 5) fulfil(v, r, atoi(m[3].c_str()), m[4], m[5], m, 6); else refuse(v, r, "Failed"); })), at, method}); return; }
    if (at == "about:blank") { fulfil(v, rid, 200, "text/html", ""); return; }
    Str h; if (page && !v->headers.empty()) { h = ",\"headers\":["; for (size_t i = 0; i + 1 < v->headers.size(); i += 2) h += Str(i ? "," : "") + "{\"name\":" + q(v->headers[i]) + ",\"value\":" + q(v->headers[i + 1]) + "}"; h += "]"; v->headers.clear(); }
#ifdef _WIN32
    if (plain.compare(0, 8, "file:///") == 0) h += ",\"url\":" + q(file_url(plain));   /* the page goes on seeing the Mac's address */
#endif
    call(v, "Fetch.continueRequest", "\"requestId\":" + q(rid) + h);
}
static void paused(View *v, const J &p) {
    Str rid = p["requestId"].s, url = p["request"]["url"].s, method = p["request"]["method"].s; bool page = p["resourceType"].s == "Document" && p["frameId"].s == v->target, answered = p["responseStatusCode"].t == J::NUM, broke = p["responseErrorReason"].t == J::STR; int id = v->id;
    if (page && url.compare(0, 4, "http") == 0 && p["request"]["urlFragment"].t == J::STR) url += p["request"]["urlFragment"].s;
    if (answered || broke) {   /* "policy" id ask 2 uri method -1 0 0 mime status shown */
        Str type; bool attached = false; for (auto &h : p["responseHeaders"].o) { Str k = h.second["name"].s; for (char &c : k) c = (char)tolower((unsigned char)c); const Str &x = h.second["value"].s; if (k == "content-type") type = x.substr(0, x.find(';')); if (k == "content-disposition") attached = x.compare(0, 10, "attachment") == 0; }
        int st = (int)p["responseStatusCode"].n; if (!page || broke || (st >= 300 && st < 400)) { call(v, "Fetch.continueRequest", "\"requestId\":" + q(rid)); return; }
        bool can = !attached && (type.empty() || type.compare(0, 5, "text/") == 0 || type.compare(0, 6, "image/") == 0 || type.compare(0, 6, "video/") == 0 || type.compare(0, 6, "audio/") == 0 || type == "application/pdf" || type.find("xml") != Str::npos || type.find("json") != Str::npos || type.find("javascript") != Str::npos);
        say({"policy", num(v->id), num(ask(v, [id, rid](const Msg &m) { View *v = view(id); if (!v) return; if (m[2] == "1") call(v, "Fetch.continueRequest", "\"requestId\":" + q(rid)); else refuse(v, rid, "Aborted"); })), "2", url, "GET", "-1", "0", "0", type, num(st), can ? "1" : "0"}); return;
    }
    if (!page) { answer_request(v, rid, url, method, false); return; }
    int t = v->why == "anchorClick" ? 0 : v->why.compare(0, 14, "formSubmission") == 0 ? 1 : v->why == "back" ? 2 : v->why == "reload" ? 3 : -1; v->why.clear();
    say({"policy", num(v->id), num(ask(v, [id, rid, url, method](const Msg &m) { View *v = view(id); if (!v) return; if (m[2] != "1") { refuse(v, rid, "Aborted"); return; } begin(v); answer_request(v, rid, url, method, true); })), "0", here(url), method, num(t), "0", "0", "", "0", "1"});
}

/* ---------------- what the browser tells */
static void bound(View *v, const J &p) {
    Reader r{p["payload"].s.data(), p["payload"].s.data() + p["payload"].s.size()}; J a = r.value(); auto s = [&](size_t i) -> const Str & { static const Str e; return i < a.o.size() ? a.o[i].second.s : e; }; int id = v->id, cx = (int)p["executionContextId"].n;
    if (s(0) == "message") { Str k = s(3); say({"message", num(v->id), num(ask(v, [id, cx, k](const Msg &m) { View *v = view(id); if (!v) return; bool ok = m[2] == "1"; Str b = m.size() > 3 ? m[3] : ""; call(v, "Runtime.evaluate", "\"contextId\":" + num(cx) + ",\"expression\":" + q("__scionDone(" + k + "," + (ok ? "1," : "0,") + (ok ? (b.empty() ? "undefined" : b) : q(b)) + ")")); })), s(2), s(1), s(4)}); }
    else if (s(0) == "clip") { Str t = s(4); ui_web_call(UI_CLIPBOARD, 1, (uint64_t)(uintptr_t)t.c_str(), 0); }
    else if (s(0) == "cursor") { int k = atoi(s(1).c_str()); if (k != v->cursor) say({"cursor", num(v->id), num(v->cursor = k)}); }
    else if (s(0) == "context") say({"context", num(v->id), s(1), s(2), s(3), s(4)});
    else if (s(0) == "options") { Msg m = {"options", num(v->id), num(ask(v, [id, cx](const Msg &m) { View *v = view(id); if (v) call(v, "Runtime.evaluate", "\"contextId\":" + num(cx) + ",\"userGesture\":true,\"expression\":\"__scionPick(" + (m[2] == "1" && m.size() > 3 ? num(atoi(m[3].c_str())) : "-1") + ")\""); })), num(atof(s(1).c_str()) * v->zoom), num(atof(s(2).c_str()) * v->zoom)}; for (size_t i = 3; i < a.o.size(); i++) m.push_back(s(i)); say(m); }
}
static void event(const J &j) {
    const Str &m = j["method"].s, &ss = j["sessionId"].s; const J &p = j["params"]; View *v = nullptr; if (!ss.empty()) for (auto &x : g_views) if (x.second->session == ss) v = x.second.get();
    if (m == "Target.targetInfoChanged" || m == "Target.targetCreated" || m == "Target.targetDestroyed") {
        const J &t = p["targetInfo"]; const Str &id = m == "Target.targetDestroyed" ? p["targetId"].s : t["targetId"].s; for (auto &x : g_views) if (x.second->target == id) v = x.second.get();
        if (m == "Target.targetCreated") { if (t["type"].s == "page" && !t["openerId"].s.empty()) call("", "Target.closeTarget", "\"targetId\":" + q(id)); }   /* a page's new window: the program makes it, or nobody */
        else if (v && m == "Target.targetDestroyed") { v->ready = false; say({"closed", num(v->id)}); } else if (v && v->ready && t["title"].s != v->title) state(v); return;
    }
    if (!v) return; const J &f = p["frame"]; int id = v->id;
    if (m == "Page.screencastFrame") { call(v, "Page.screencastFrameAck", "\"sessionId\":" + num(p["sessionId"].n)); if (v->zoom == 1) { v->next = p["data"].s; shown(v); } else if (p["data"].s != v->cast) { v->cast = p["data"].s; shoot(v); } }   /* (a screenshot makes the browser send the same picture again) */
    else if (m == "Fetch.requestPaused") paused(v, p);
    else if (m == "Runtime.bindingCalled") bound(v, p);
    else if (m == "Runtime.executionContextCreated") { const J &c = p["context"], &x = c["auxData"]; if (x["frameId"].s == v->target && !x["isDefault"].n) v->worlds[c["name"].s] = (int)c["id"].n; }
    else if (m == "Runtime.executionContextDestroyed") { int k = (int)p["executionContextId"].n; for (auto i = v->worlds.begin(); i != v->worlds.end();) if (i->second == k) i = v->worlds.erase(i); else ++i; }
    else if (m == "Runtime.executionContextsCleared") v->worlds.clear();
    else if (m == "Page.frameRequestedNavigation") { if (p["frameId"].s == v->target) v->why = p["reason"].s; }
    else if (m == "Page.windowOpen") say({"policy", num(v->id), num(ask(v, [](const Msg &) {})), "1", here(p["url"].s), "GET", "0", "0", "0", "", "0", "1"});
    else if (m == "Page.frameNavigated") {
        if (!f["parentId"].s.empty()) return; if (!f["unreachableUrl"].s.empty()) { if (!v->broken) failed(v, f["unreachableUrl"].s, "the server cannot be reached"); return; }
        begin(v); v->url = here(f["url"].s + f["urlFragment"].s); v->title.clear(); v->progress = .5; v->cursor = -1; state(v, [](View *v) { say({"load", num(v->id), "2"}); });
    }
    else if (m == "Page.navigatedWithinDocument") { if (p["frameId"].s == v->target) state(v); }
    else if (m == "Page.loadEventFired") { if (v->broken || !v->started) return; v->started = false; v->progress = 1; state(v, [](View *v) { say({"load", num(v->id), "3"}); }); }
    else if (m == "Page.javascriptDialogOpening") { const Str &t = p["type"].s; say({"dialog", num(v->id), num(ask(v, [id](const Msg &m) { View *v = view(id); if (v) call(v, "Page.handleJavaScriptDialog", Str("\"accept\":") + (m[2] == "1" ? "true" : "false") + (m.size() > 3 ? ",\"promptText\":" + q(m[3]) : "")); })), t == "alert" ? "0" : t == "confirm" ? "1" : t == "prompt" ? "2" : "3", p["message"].s, p["defaultPrompt"].s}); }
    else if (m == "Inspector.targetCrashed") say({"crashed", num(v->id)});
}

/* ---------------- what the program asks */
static void run(View *v, const Str &k, const Str &world, const Str &source, bool async) {
    int id = v->id; auto then = [id, k](const J &r, const J &e) {   /* "result" id ask ok json-or-message */
        const J &x = r["exceptionDetails"], &o = r["result"]; Str w = e["message"].s; if (x.t == J::OBJ) { w = x["exception"]["description"].s; w = w.substr(0, w.find("\n    at ")); if (w.empty()) w = x["exception"]["value"].t == J::STR ? x["exception"]["value"].s : x["exception"]["value"].raw; if (w.empty()) w = x["text"].s; }
        if (!w.empty()) say({"result", num(id), k, "0", w}); else say({"result", num(id), k, "1", o["value"].raw});
    };
    Str p = "\"returnByValue\":true,\"userGesture\":true,\"allowUnsafeEvalBlockedByCSP\":true,\"expression\":" + q(async ? "(async()=>{" + source + "\n})()" : source) + (async ? ",\"awaitPromise\":true" : "");
    if (world.empty()) { call(v, "Runtime.evaluate", p, then); return; } auto i = v->worlds.find(world); if (i != v->worlds.end()) { call(v, "Runtime.evaluate", p + ",\"contextId\":" + num(i->second), then); return; }
    call(v, "Page.createIsolatedWorld", "\"frameId\":" + q(v->target) + ",\"worldName\":" + q(world), [id, p, then](const J &r, const J &e) { View *v = view(id); if (v && r["executionContextId"].n) call(v, "Runtime.evaluate", p + ",\"contextId\":" + num(r["executionContextId"].n), then); else then(r, e); });
}
static void in_window(View *v, const Str &js) { auto i = v->worlds.find("scion"); if (i != v->worlds.end()) call(v, "Runtime.evaluate", "\"userGesture\":true,\"contextId\":" + num(i->second) + ",\"expression\":" + q(js)); }
static void edit(View *v, const Str &c) {
    if (c == "Paste" || c == "PasteAsPlainText") { char *t = (char *)(uintptr_t)ui_web_call(UI_CLIPBOARD, 0, 0, 0); if (t) { in_window(v, "__scionPaste(" + q(t) + ")"); free(t); } }
    else in_window(v, "document.execCommand(" + q(c) + ")");
}
static int modifiers(unsigned s) { return (s & 8 ? 1 : 0) | (s & 4 ? 2 : 0) | (s & 1 ? 8 : 0); }
static Str mouse(View *v, const char *type, double x, double y, unsigned s) { return Str("\"type\":\"") + type + "\",\"x\":" + num(x / v->zoom) + ",\"y\":" + num(y / v->zoom) + ",\"modifiers\":" + num(modifiers(s)) + ",\"buttons\":" + num((s & 256 ? 1 : 0) | (s & 1024 ? 2 : 0) | (s & 512 ? 4 : 0)); }
static void key(View *v, bool down, unsigned sym, uint32_t c, unsigned s) {
    static const struct { unsigned sym; int vk; const char *key, *code, *text; } K[] = {{0xff0d, 13, "Enter", "Enter", "\r"}, {0xff8d, 13, "Enter", "NumpadEnter", "\r"}, {0xff09, 9, "Tab", "Tab", ""}, {0xfe20, 9, "Tab", "Tab", ""}, {0xff08, 8, "Backspace", "Backspace", ""}, {0xffff, 46, "Delete", "Delete", ""}, {0xff1b, 27, "Escape", "Escape", ""}, {0xff51, 37, "ArrowLeft", "ArrowLeft", ""}, {0xff52, 38, "ArrowUp", "ArrowUp", ""}, {0xff53, 39, "ArrowRight", "ArrowRight", ""}, {0xff54, 40, "ArrowDown", "ArrowDown", ""}, {0xff50, 36, "Home", "Home", ""}, {0xff57, 35, "End", "End", ""}, {0xff55, 33, "PageUp", "PageUp", ""}, {0xff56, 34, "PageDown", "PageDown", ""}};
    int vk = 0; Str name, code, text; for (auto &k : K) if (k.sym == sym) { vk = k.vk; name = k.key; code = k.code; text = k.text; }
    if (sym >= 0xffbe && sym <= 0xffc9) { vk = 112 + (int)(sym - 0xffbe); name = code = "F" + std::to_string(sym - 0xffbd); }
    if (!sym) { utf(name, c); text = s & 4 ? "" : name; uint32_t u = c >= 'a' && c <= 'z' ? c - 32 : c; if (u >= 'A' && u <= 'Z') { vk = (int)u; code = Str("Key") + (char)u; } else if (u >= '0' && u <= '9') { vk = (int)u; code = Str("Digit") + (char)u; } else if (u == ' ') { vk = 32; code = "Space"; } }
    if (s & 4 && !(s & 8)) { char l = vk >= 'A' && vk <= 'Z' ? (char)vk : 0; if (l == 'C' || l == 'X' || l == 'V') { if (down) edit(v, l == 'C' ? "Copy" : l == 'X' ? "Cut" : "Paste"); return; } }   /* its own clipboard is not the computer's */
    call(v, "Input.dispatchKeyEvent", Str("\"type\":\"") + (!down ? "keyUp" : text.empty() ? "rawKeyDown" : "keyDown") + "\",\"modifiers\":" + num(modifiers(s)) + ",\"windowsVirtualKeyCode\":" + num(vk) + ",\"key\":" + q(name) + ",\"code\":" + q(code) + (down && !text.empty() ? ",\"text\":" + q(text) : ""));
}
/* "new" id w h zoom directory("": nothing is kept) look(1 clear, 2 dark) agent appname, then the schemes that the program answers */
static bool launch(const Str &dir); static void command(const Msg &m);
static void attach(View *v, const Str &context) {
    int id = v->id; call("", "Target.createTarget", "\"url\":\"about:blank\",\"newWindow\":true" + Str(context.empty() ? "" : ",\"browserContextId\":" + q(context)), [id](const J &r, const J &) {
        View *v = view(id); Str t = r["targetId"].s; if (!v) { call("", "Target.closeTarget", "\"targetId\":" + q(t)); return; } v->target = t; if (t.empty()) { failed(v, v->url, "the browser gives no page"); return; }
        call("", "Target.attachToTarget", "\"flatten\":true,\"targetId\":" + q(t), [id](const J &r, const J &) {
            View *v = view(id); if (!v) return; v->session = r["sessionId"].s; Str pat = "{\"urlPattern\":\"*\",\"resourceType\":\"Document\"},{\"urlPattern\":\"*\",\"resourceType\":\"Document\",\"requestStage\":\"Response\"},{\"urlPattern\":\"*.scion.invalid/*\"},{\"urlPattern\":\"file:*\"}"; for (auto &s : v->schemes) pat += ",{\"urlPattern\":" + q(s + ":*") + "}";
            call(v, "Page.enable"); call(v, "Runtime.enable"); call(v, "Runtime.addBinding", "\"name\":\"__scion\""); call(v, "Fetch.enable", "\"patterns\":[" + pat + "]"); metrics(v); look(v); agent(v); call(v, "Page.startScreencast", "\"format\":\"png\"");
            v->ready = true; if (v->content.empty()) content(v, {"content", num(id)}); drain(v);
        });
    });
}
static void make(const Msg &m) {
    if (m.size() < 9) return; auto p = std::make_unique<View>(); View *v = p.get(); v->id = atoi(m[1].c_str()); v->w = std::max(1, atoi(m[2].c_str())); v->h = std::max(1, atoi(m[3].c_str())); v->zoom = std::max(.05, atof(m[4].c_str())); int k = atoi(m[6].c_str()); v->clear = k & 1; v->dark = k & 2; v->agent = m[7]; v->app = m[8]; v->schemes.assign(m.begin() + 9, m.end()); for (auto &x : v->schemes) for (char &c : x) c = (char)tolower((unsigned char)c); int id = v->id; g_views[id] = std::move(p);
    if (!g_up && !launch(m[5])) return;
    if (m[5].empty()) call("", "Target.createBrowserContext", "\"disposeOnDetach\":true", [id](const J &r, const J &) { if (View *v = view(id)) attach(v, r["browserContextId"].s); }); else attach(v, "");
}
/* what waits for the view, or for its scripts: a page that is asked for before they are in place would not have them */
static void drain(View *v) { int id = v->id; while ((v = view(id)) && v->ready && !v->setting && !v->wait.empty()) { Msg m = std::move(v->wait.front()); v->wait.erase(v->wait.begin()); command(m); } }
static void command(const Msg &m) {
    if (m.empty()) return; const Str &op = m[0]; if (op == "new") { make(m); return; }
    if (op == "answer") { auto i = m.size() > 2 ? g_asks.find(atoi(m[1].c_str())) : g_asks.end(); if (i == g_asks.end()) return; auto f = std::move(i->second.second); g_asks.erase(i); f(m); return; }
    View *v = m.size() < 2 ? nullptr : view(atoi(m[1].c_str())); if (!v) return; auto s = [&](size_t i) -> const Str & { static const Str e; return i < m.size() ? m[i] : e; }; auto d = [&](size_t i) { return atof(s(i).c_str()); };
    if (op == "end") { for (auto i = g_asks.begin(); i != g_asks.end();) if (i->second.first == v->id) i = g_asks.erase(i); else ++i; if (!v->target.empty()) call("", "Target.closeTarget", "\"targetId\":" + q(v->target)); g_views.erase(v->id); return; }
    if (op == "ack") { v->busy = false; shown(v); return; }
    if (!v->ready || v->setting) { v->wait.push_back(m); return; }
    if (op == "move") call(v, "Input.dispatchMouseEvent", mouse(v, "mouseMoved", d(2), d(3), (unsigned)d(4)) + (d(4) >= 256 ? ",\"button\":\"left\"" : ""));
    else if (op == "button") { int b = (int)d(5); unsigned st = (unsigned)d(6), own = b == 1 ? 256 : b == 2 ? 512 : 1024; bool down = d(2) != 0; call(v, "Input.dispatchMouseEvent", mouse(v, down ? "mousePressed" : "mouseReleased", d(3), d(4), down ? st | own : st & ~own) + ",\"button\":\"" + (b == 1 ? "left" : b == 2 ? "middle" : "right") + "\",\"clickCount\":" + num(std::max(1., d(7)))); }
    else if (op == "scroll") call(v, "Input.dispatchMouseEvent", mouse(v, "mouseWheel", d(2), d(3), (unsigned)d(6)) + ",\"deltaX\":" + num(d(4) * 53) + ",\"deltaY\":" + num(d(5) * 53));
    else if (op == "leave") call(v, "Input.dispatchMouseEvent", mouse(v, "mouseMoved", -1, -1, 0));
    else if (op == "key") key(v, d(2) != 0, (unsigned)d(3), (uint32_t)d(4), (unsigned)d(5));
    else if (op == "focus") call(v, "Emulation.setFocusEmulationEnabled", Str("\"enabled\":") + (d(2) != 0 ? "true" : "false"));
    else if (op == "size") { int w = std::max(1, (int)d(2)), h = std::max(1, (int)d(3)); double z = d(4) > 0 ? std::max(.05, d(4)) : v->zoom; if (w == v->w && h == v->h && z == v->zoom) return; v->w = w; v->h = h; v->zoom = z; metrics(v); if (z != 1) shoot(v); }
    else if (op == "content") content(v, m);
    else if (op == "html") serve(v, s(2), "text/html; charset=utf-8", s(3));
    else if (op == "bytes") serve(v, s(2), (s(3).empty() ? "text/html" : s(3)) + (s(4).empty() ? "" : "; charset=" + s(4)), s(5));
    else if (op == "request") { v->servedAt.clear(); v->served.clear(); v->headers.assign(m.begin() + std::min<ptrdiff_t>(3, (ptrdiff_t)m.size()), m.end()); go(v, s(2)); }
    else if (op == "eval" || op == "call") run(v, s(2), s(3), s(4), op == "call");
    else if (op == "go") {
        const Str &w = s(2); int id = v->id; v->started = false; if (w == "reload" || w == "origin") { v->why = "reload"; call(v, "Page.reload", w == "origin" ? "\"ignoreCache\":true" : ""); } else if (w == "stop") { call(v, "Page.stopLoading"); }
        else { int by = w == "back" ? -1 : 1; call(v, "Page.getNavigationHistory", "", [id, by](const J &r, const J &) { View *v = view(id); int i = (int)r["currentIndex"].n + by; if (!v || i < 0 || i >= (int)r["entries"].o.size()) return; v->why = "back"; call(v, "Page.navigateToHistoryEntry", "\"entryId\":" + num(r["entries"].o[(size_t)i].second["id"].n)); }); }
    }
    else if (op == "edit") edit(v, s(2));
    else if (op == "agent") { v->agent = s(2); agent(v); }
    else if (op == "clear") { v->clear = d(2) != 0; look(v); }
    else if (op == "dark") { v->dark = d(2) != 0; look(v); }
    else if (op == "find") { int id = v->id, f = (int)d(3); if (s(2).empty()) { in_window(v, "getSelection().removeAllRanges()"); return; } call(v, "Runtime.evaluate", "\"returnByValue\":true,\"expression\":" + q("window.find(" + q(s(2)) + "," + (f & 1 ? "false" : "true") + "," + (f & 8 ? "true" : "false") + "," + (f & 16 ? "true" : "false") + ")"), [id](const J &r, const J &) { say({"found", num(id), r["result"]["value"].n ? "1" : "0"}); }); }
}

/* ======================================================================= the two ends */
static void take(const char *p, size_t n) {   /* a message of the browser's */
    trace("<<", p, n); Reader r{p, p + n}; J j = r.value(); std::lock_guard<std::recursive_mutex> l(g_mu);
    if (j["id"].t == J::NUM) { auto i = g_then.find((int)j["id"].n); if (i != g_then.end()) { Then t = std::move(i->second); g_then.erase(i); t(j["result"], j["error"]); } } else event(j);
}
static void hear(void) {
    Str b; std::vector<char> in(1 << 20); size_t seen = 0; long n;
    while ((n = get(in.data(), in.size())) > 0) {
        b.append(in.data(), (size_t)n); size_t at = 0, z; while ((z = b.find('\0', std::max(at, seen))) != Str::npos) {
            take(b.data() + at, z - at); at = z + 1; seen = 0;
        }
        b.erase(0, at); seen = b.size();
    }
    { std::lock_guard<std::recursive_mutex> l(g_mu); for (auto &x : g_views) { if (x.second->started || !x.second->wait.empty()) failed(x.second.get(), x.second->url, "the browser has ended"); say({"crashed", num(x.first)}); } }
    { std::lock_guard<std::mutex> l(g_outmu); g_ended = true; } g_outcv.notify_all();
}
static bool launch(const Str &dir) {
    Str home = dir.empty() ? own_dir() : native(dir) + "/Chromium";
    Msg a = {"--headless=new", "--user-data-dir=" + home, "--host-resolver-rules=MAP *.scion.invalid ~NOTFOUND", "--no-first-run", "--no-default-browser-check", "--disable-extensions", "--disable-sync", "--disable-background-networking", "--disable-component-update", "--disable-default-apps", "--allow-file-access-from-files", "--autoplay-policy=no-user-gesture-required", "--force-color-profile=srgb", "--disable-features=Translate,AutoupgradeMixedContent,msEdgeSidebarV2", "--allow-running-insecure-content", "about:blank"};
#ifndef _WIN32   /* (on Windows it takes the system's language itself) */
    if (const char *l = getenv("LANG")) { Str c = l; c = c.substr(0, c.find('.')); for (char &x : c) if (x == '_') x = '-'; if (c.size() > 1 && c != "POSIX") a.insert(a.begin(), "--lang=" + c); }
    if (!getuid()) a.insert(a.begin(), "--no-sandbox");   /* it does not start as root with it */
#endif
    Str exe = browser();
#ifdef _WIN32
    if (exe == WEBVIEW2) {
        Str args = "--disable-features=CalculateNativeWinOcclusion,AutoupgradeMixedContent"; for (auto &x : a) if (x.compare(0, 6, "--host") == 0) args += " \"" + x + "\""; else if (x.compare(0, 8, "--allow-") == 0 || x.compare(0, 8, "--force-") == 0 || x.compare(0, 10, "--autoplay") == 0) args += " " + x;   /* a window out of sight goes on being painted */
        g_view2 = g_up = wv2::start(home, own_dir(), args, take);
    } else
#endif
    if (!start(exe, a)) { std::lock_guard<std::mutex> l(g_outmu); g_ended = true; g_outcv.notify_all(); return false; }
    if (!g_view2) { g_up = true; std::thread(hear).detach(); }
    call("", "Target.setDiscoverTargets", "\"discover\":true"); call("", "Browser.setDownloadBehavior", "\"behavior\":\"deny\"");
    call("", "Browser.getVersion", "", [](const J &r, const J &) { g_agent = r["userAgent"].s; size_t i = g_agent.find("Headless"); if (i != Str::npos) g_agent.erase(i, 8); for (auto &x : g_views) if (x.second->ready) agent(x.second.get()); }); return true;
}
int64_t cdp_op(int op, uint64_t a, uint64_t b) {
    if (op == WEB_OPEN) { static const bool there = !browser().empty();
#ifdef _WIN32
        if (!there) return -1;   /* the page's place says what to install */
#endif
        return there; }
    if (op == WEB_SEND) { const char *p = (const char *)(uintptr_t)a; Msg m; for (uint64_t i = 0; i + 4 <= b;) { uint32_t k; memcpy(&k, p + i, 4); i += 4; if (k > b - i) break; m.emplace_back(p + i, k); i += k; } std::lock_guard<std::recursive_mutex> l(g_mu); command(m); return 1; }
    if (op == WEB_NEXT) { std::unique_lock<std::mutex> l(g_outmu); g_outcv.wait(l, [] { return !g_sent.empty() || g_ended; }); if (g_sent.empty()) return 0; Str s = std::move(g_sent.front()); g_sent.pop_front(); l.unlock(); void *p = malloc(s.size()); if (!p) return 0; memcpy(p, s.data(), s.size()); *(void **)(uintptr_t)a = p; return (int64_t)s.size(); }
    return 0;
}
#ifdef _WIN32
int64_t web_op(int op, uint64_t a, uint64_t b) { return cdp_op(op, a, b); }
#endif
