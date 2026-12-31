/* edge.cpp — src/web_cdp.cpp alone, with the browser of the machine: a page with a script that talks to the program, a picture of it, a key. It needs nothing
 * else of Scion, so that it can be tried where Scion is not built:  g++ -std=c++20 tests/web/edge.cpp src/web_cdp.cpp -Isrc (-lole32 on Windows) */
#include "uibridge.h"
#include "scion.h"
#include "web.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <thread>
#include <vector>
HCABI A hc_ui(A op, A a, A size, A c, A, A) { if (op != UI_IMAGE_DECODE) return 0; MwImage *m = (MwImage *)c; const uint8_t *b = (const uint8_t *)(uintptr_t)a; m->w = b[18] << 8 | b[19]; m->h = b[22] << 8 | b[23]; printf("size %d x %d\n", (int)m->w, (int)m->h); m->pixels = (uint8_t *)calloc(m->w * m->h, 4); printf("a picture of %d bytes\n", (int)size); return 1; }
#ifdef _WIN32
std::wstring darwin_to_win(const char *p, int) { std::string s = p; if (s.size() > 2 && s[0] == '/' && s[2] == '/') s = std::string(1, (char)toupper(s[1])) + ":" + s.substr(2); for (char &c : s) if (c == '/') c = '\\'; return std::wstring(s.begin(), s.end()); }
#endif
typedef std::vector<std::string> Msg;
static void tell(const Msg &m) { std::string b; for (auto &f : m) { uint32_t n = (uint32_t)f.size(); b.append((char *)&n, 4); b += f; } cdp_op(WEB_SEND, (uint64_t)(uintptr_t)b.data(), b.size()); }
#ifdef _WIN32
#define BASE "file:///c/x.html"
#define CSS "C:\\a b.css"
#else
#define BASE "file:///tmp/x.html"
#define CSS "/tmp/a b.css"
#endif
int main(void) {
    if (!cdp_op(WEB_OPEN, 0, 0)) { puts("no browser"); return 77; }
    std::thread([] { std::this_thread::sleep_for(std::chrono::seconds(20)); puts("EDGE FAILED: too slow"); fflush(stdout); _Exit(1); }).detach();
    { FILE *f = fopen(CSS, "w"); fputs("#i { width: 77px; padding: 0; border: 0 }", f); fclose(f); }
    tell({"new", "1", "375", "250", "1.25", "", "0", "", ""}); tell({"content", "1", "s", "window.early = 40", "0", "1", "", "h", "note", ""}); tell({"focus", "1", "1"});
    tell({"html", "1", "<title>T</title><link rel=stylesheet href=\"a%20b.css\"><body style=margin:0><input id=i><script>webkit.messageHandlers.note.postMessage(early + 2)</script>", BASE}); bool message = false, picture = false, typed = false;
    for (;;) {
        void *p = nullptr; int64_t n = cdp_op(WEB_NEXT, (uint64_t)(uintptr_t)&p, 0); if (n <= 0) { puts("EDGE FAILED: the browser has ended"); return 1; }
        Msg m; for (int64_t i = 0; i + 4 <= n;) { uint32_t k; memcpy(&k, (char *)p + i, 4); i += 4; m.emplace_back((char *)p + i, k); i += k; } free(p); for (auto &f : m) printf("%.60s | ", f.c_str()); puts(""); fflush(stdout);
        if (m[0] == "policy" || m[0] == "message") tell({"answer", m[2], "1"}); if (m[0] == "message") message = m[5] == "42"; if (m[0] == "frame") { picture = true; tell({"ack", "1"}); }
        if (m[0] == "load" && m[2] == "3") tell({"eval", "1", "6", "", "1"});
        if (m[0] == "result" && m[2] == "6") { tell({"button", "1", "1", "90", "10", "1", "0", "1"}); tell({"button", "1", "0", "90", "10", "1", "0", "1"}); tell({"key", "1", "1", "0", "97", "0"}); tell({"key", "1", "0", "0", "97", "0"}); tell({"eval", "1", "7", "", "document.activeElement.value + document.title + document.activeElement.offsetWidth + '/' + devicePixelRatio"}); }
        if (m[0] == "result" && m[2] == "7") { typed = m[4] == "\"aT77/1.25\""; }
        if (typed && picture) break;
    }
    bool ok = message && picture && typed; printf("message %d picture %d typed %d\n%s\n", message, picture, typed, ok ? "EDGE OK" : "EDGE FAILED"); fflush(stdout); _Exit(!ok);
}
