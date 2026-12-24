/* library_linux.cpp — `scion library` on the native Linux host: a window with your installed macOS apps (the same one
 * install.cpp has for Windows). It is what the application menu entry of Scion, `scion open` and a double click on the
 * AppImage open. Double click (or Enter) runs an app, **Add an app...** installs one (application menu entry, as
 * `scion install`), **Remove** undoes it, an app dropped on the window is added. Drawn with SDL2 into the window's own
 * pixels (FreeType text, libpng icons), so it needs nothing from the desktop but a window. Not in the Android host.
 * SCION_LIBRARY_SHOT=file.bmp draws one frame, saves it and exits (tests, screenshots). */
#include "scion.h"
#include "doctor.h"
#include "diagnose.h"
#include "explain.h"
#include "known.h"
#include "appupdate.h"
#include "i18n.h"
#if __has_include("version.h")
#include "version.h"
#endif
#ifndef SCION_VERSION
#define SCION_VERSION "dev"
#endif
#include <SDL2/SDL.h>
#include <ft2build.h>
#include FT_FREETYPE_H
#include <fontconfig/fontconfig.h>
#include <png.h>
#include <algorithm>
#include <cmath>
#include <cstring>
#include <ctime>
#include <atomic>
#include <fcntl.h>
#include <functional>
#include <memory>
#include <sys/stat.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>

namespace {

/* ------------------------------------------------------------------ text: UTF-8 <-> the wide strings of i18n.h */
std::wstring widen(const std::string &s) {
    std::wstring w;
    for (size_t i = 0; i < s.size();) {
        unsigned char c = (unsigned char)s[i]; uint32_t cp; int n;
        if (c < 0x80) { cp = c; n = 1; } else if ((c >> 5) == 6) { cp = c & 31; n = 2; } else if ((c >> 4) == 14) { cp = c & 15; n = 3; } else if ((c >> 3) == 30) { cp = c & 7; n = 4; } else { cp = 0xFFFD; n = 1; }
        for (int k = 1; k < n && i + k < s.size(); k++) cp = cp << 6 | ((unsigned char)s[i + k] & 63);
        w += (wchar_t)cp; i += n;
    }
    return w;
}
std::string narrow(const std::wstring &w) {
    std::string s;
    for (wchar_t c : w) {
        uint32_t cp = (uint32_t)c;
        if (cp < 0x80) s += (char)cp;
        else if (cp < 0x800) { s += (char)(0xC0 | cp >> 6); s += (char)(0x80 | (cp & 63)); }
        else if (cp < 0x10000) { s += (char)(0xE0 | cp >> 12); s += (char)(0x80 | (cp >> 6 & 63)); s += (char)(0x80 | (cp & 63)); }
        else { s += (char)(0xF0 | cp >> 18); s += (char)(0x80 | (cp >> 12 & 63)); s += (char)(0x80 | (cp >> 6 & 63)); s += (char)(0x80 | (cp & 63)); }
    }
    return s;
}
std::string T(const char *en) { return narrow(i18n::tr(widen(en))); }
std::string E(const std::string &en) { return narrow(i18n::err(widen(en))); }   /* an error, in the window's language */
std::string Tf(const char *en, std::initializer_list<std::string> args) {   /* each %s, in order */
    std::vector<std::wstring> w; for (auto &a : args) w.push_back(widen(a));
    std::wstring s = i18n::tr(widen(en)); size_t k = 0;
    for (size_t p; k < w.size() && (p = s.find(L"%s")) != std::wstring::npos; k++) s.replace(p, 2, w[k]);
    return narrow(s);
}
uint32_t next_cp(const char *&p) {
    unsigned char c = (unsigned char)*p++;
    if (c < 0x80) return c;
    int n = (c >> 5) == 6 ? 1 : (c >> 4) == 14 ? 2 : (c >> 3) == 30 ? 3 : 0;
    uint32_t cp = n == 1 ? c & 31 : n == 2 ? c & 15 : n == 3 ? c & 7 : 0xFFFD;
    for (int k = 0; k < n && ((unsigned char)*p & 0xC0) == 0x80; k++) cp = cp << 6 | ((unsigned char)*p++ & 63);
    return cp;
}

/* ------------------------------------------------------------------ the picture: one ARGB buffer, copied to the window */
uint32_t BG = 0xFFF2F6F3, INK = 0xFF1B2A24, SOFT = 0xFF5B6B63, GREEN = 0xFF1F9D6B, GREEN_LIGHT = 0xFFD3EFE0, HOVER = 0xFFE4EEE8,
         PAPER = 0xFFFFFFFF, LINE = 0xFFC3D1C8, GREY = 0xFFA9B6AF, OFF = 0xFFE8EDEA, AMBER = 0xFF9A6700, RED = 0xFFB3403A;
const uint32_t WHITE = 0xFFFFFFFF;
void dark_colors() {
    BG = 0xFF1E2321; INK = 0xFFE4EBE7; SOFT = 0xFF9DABA4; GREEN = 0xFF27A874; GREEN_LIGHT = 0xFF23443A; HOVER = 0xFF33403A;
    PAPER = 0xFF2A312E; LINE = 0xFF46534D; GREY = 0xFF6E7B75; OFF = 0xFF262C29; AMBER = 0xFFE0A93B; RED = 0xFFE5786F;
}

struct Pic {
    int w = 0, h = 0; std::vector<uint32_t> px;
    void resize(int W, int H) { w = W; h = H; px.assign((size_t)W * H, BG); }
    void blend(int x, int y, uint32_t c, int a) {   /* c's color at a/255 */
        if (x < 0 || y < 0 || x >= w || y >= h || a <= 0) return;
        uint32_t &d = px[(size_t)y * w + x];
        if (a >= 255) { d = c | 0xFF000000; return; }
        uint32_t r = ((c >> 16 & 255) * a + (d >> 16 & 255) * (255 - a)) / 255, g = ((c >> 8 & 255) * a + (d >> 8 & 255) * (255 - a)) / 255,
                 b = ((c & 255) * a + (d & 255) * (255 - a)) / 255;
        d = 0xFF000000 | r << 16 | g << 8 | b;
    }
    void rect(int x, int y, int W, int H, uint32_t c) { for (int j = std::max(0, y); j < std::min(h, y + H); j++) for (int i = std::max(0, x); i < std::min(w, x + W); i++) px[(size_t)j * w + i] = c; }
    /* a rounded rectangle, filled (and, with a border color, outlined 1 px wide), edges antialiased */
    void round(int x, int y, int W, int H, int r, uint32_t fill, uint32_t border = 0) {
        for (int pass = border ? 0 : 1; pass < 2; pass++) {
            int in = pass == 0 ? 0 : (border ? 1 : 0); uint32_t c = pass == 0 ? border : fill;
            for (int j = in; j < H - in; j++) for (int i = in; i < W - in; i++) {
                int rr = std::max(0, r - in);
                double dx = i < in + rr ? in + rr - i - 0.5 : i >= W - in - rr ? i - (W - in - rr) + 0.5 : 0;
                double dy = j < in + rr ? in + rr - j - 0.5 : j >= H - in - rr ? j - (H - in - rr) + 0.5 : 0;
                double cov = rr ? std::min(1.0, std::max(0.0, rr - std::sqrt(dx * dx + dy * dy) + 0.5)) : 1.0;
                blend(x + i, y + j, c, (int)(cov * 255));
            }
        }
    }
};

FT_Library g_ft;
FT_Face face(bool bold) {
    static FT_Face cache[2];
    if (cache[bold]) return cache[bold];
    if (!g_ft && FT_Init_FreeType(&g_ft)) return nullptr;
    FcPattern *p = FcPatternCreate();
    FcPatternAddString(p, FC_FAMILY, (const FcChar8 *)"sans-serif");
    FcPatternAddInteger(p, FC_WEIGHT, bold ? FC_WEIGHT_BOLD : FC_WEIGHT_REGULAR);
    FcConfigSubstitute(nullptr, p, FcMatchPattern); FcDefaultSubstitute(p);
    FcResult r; FcPattern *m = FcFontMatch(nullptr, p, &r);
    FcChar8 *file = nullptr; int index = 0;
    if (m && FcPatternGetString(m, FC_FILE, 0, &file) == FcResultMatch) {
        FcPatternGetInteger(m, FC_INDEX, 0, &index);
        if (FT_New_Face(g_ft, (const char *)file, index, &cache[bold])) cache[bold] = nullptr;
    }
    if (m) FcPatternDestroy(m);
    FcPatternDestroy(p);
    return cache[bold];
}
int text_width(const std::string &s, int px, bool bold = false) {
    FT_Face f = face(bold); if (!f) return (int)s.size() * px / 2;
    FT_Set_Pixel_Sizes(f, 0, (FT_UInt)px);
    int wd = 0;
    for (const char *p = s.c_str(); *p;) if (!FT_Load_Char(f, next_cp(p), FT_LOAD_DEFAULT)) wd += (int)(f->glyph->advance.x >> 6);
    return wd;
}
/* text with its left edge at x and its middle line at y */
void text(Pic &pic, int x, int y, const std::string &s, int px, uint32_t color, bool bold = false) {
    FT_Face f = face(bold); if (!f) return;
    FT_Set_Pixel_Sizes(f, 0, (FT_UInt)px);
    int base = y + px * 3 / 8;
    for (const char *p = s.c_str(); *p;) {
        if (FT_Load_Char(f, next_cp(p), FT_LOAD_RENDER)) continue;
        FT_Bitmap &b = f->glyph->bitmap;
        for (unsigned j = 0; j < b.rows; j++) for (unsigned i = 0; i < b.width; i++)
            pic.blend(x + f->glyph->bitmap_left + (int)i, base - f->glyph->bitmap_top + (int)j, color, b.buffer[j * b.pitch + i]);
        x += (int)(f->glyph->advance.x >> 6);
    }
}
std::string ellipsize(std::string s, int px, int maxw, bool bold = false) {
    if (text_width(s, px, bold) <= maxw) return s;
    while (!s.empty()) {
        do s.pop_back(); while (!s.empty() && ((unsigned char)s.back() & 0xC0) == 0x80);
        if (text_width(s + "...", px, bold) <= maxw) break;
    }
    return s + "...";
}
std::vector<std::string> wrap(const std::string &s, int px, int maxw) {
    std::vector<std::string> out; size_t p = 0;
    while (p <= s.size()) {
        size_t e = s.find('\n', p); if (e == std::string::npos) e = s.size();
        std::string para = s.substr(p, e - p), line;
        size_t q = 0;
        while (q < para.size()) {
            size_t sp = para.find(' ', q); if (sp == std::string::npos) sp = para.size();
            std::string word = para.substr(q, sp - q), cand = line.empty() ? word : line + " " + word;
            if (text_width(cand, px) <= maxw || line.empty()) {
                if (line.empty() && text_width(word, px) > maxw) {   /* one word wider than the box (a path): cut it */
                    std::string part;
                    for (const char *c = word.c_str(); *c;) { const char *b = c; next_cp(c); std::string ch(b, c); if (text_width(part + ch, px) > maxw && !part.empty()) { out.push_back(part); part.clear(); } part += ch; }
                    line = part;
                } else line = cand;
            } else { out.push_back(line); line = word; }
            q = sp + 1;
        }
        out.push_back(line);
        p = e + 1;
    }
    return out;
}

/* ------------------------------------------------------------------ icons */
struct Icon { int w = 0, h = 0; std::vector<uint32_t> px; };   /* straight ARGB */
bool load_png(const std::string &file, Icon &ic) {
    png_image im{}; im.version = PNG_IMAGE_VERSION;
    if (!png_image_begin_read_from_file(&im, file.c_str())) return false;
    im.format = PNG_FORMAT_BGRA;
    ic.w = (int)im.width; ic.h = (int)im.height; ic.px.assign((size_t)ic.w * ic.h, 0);
    if (!png_image_finish_read(&im, nullptr, ic.px.data(), 0, nullptr)) { png_image_free(&im); return false; }
    return ic.w > 0 && ic.h > 0;
}
void draw_icon(Pic &pic, const Icon &ic, int x, int y, int size) {   /* scaled to size x size, averaging the source pixels under each one */
    for (int j = 0; j < size; j++) for (int i = 0; i < size; i++) {
        int x0 = i * ic.w / size, x1 = std::max(x0 + 1, (i + 1) * ic.w / size), y0 = j * ic.h / size, y1 = std::max(y0 + 1, (j + 1) * ic.h / size);
        uint64_t a = 0, r = 0, g = 0, b = 0, n = 0;
        for (int sy = y0; sy < y1 && sy < ic.h; sy++) for (int sx = x0; sx < x1 && sx < ic.w; sx++) {
            uint32_t c = ic.px[(size_t)sy * ic.w + sx], ca = c >> 24;
            a += ca; r += (c >> 16 & 255) * ca; g += (c >> 8 & 255) * ca; b += (c & 255) * ca; n++;
        }
        if (!n || !a) continue;
        pic.blend(x + i, y + j, (uint32_t)(r / a) << 16 | (uint32_t)(g / a) << 8 | (uint32_t)(b / a), (int)(a / n));
    }
}

/* ------------------------------------------------------------------ the window's state */
struct Entry { MwLibApp app; Icon icon; bool has_icon = false; };
struct Row { std::string text, note; bool on, can; };   /* a line to tick in a dialog; can: false, it only says so */
struct Dlg { std::string text; std::vector<std::string> btn; int def = 0, cancel = -1; std::function<void(int)> done; int mx = -1, my = 0; /* a menu at that point: its buttons are the items */ std::vector<Row> rows; int row = 0, top = 0; /* the one the keys are on, the first in sight */ std::shared_ptr<std::vector<Row>> ticked; /* rows, for `done` */ };
struct Child { pid_t pid; time_t start; std::string log, path; };

std::vector<Entry> g_apps;
int g_sel = 0, g_scroll = 0, g_hover_btn = -1, g_hover_tile = -1;
std::unique_ptr<Dlg> g_dlg;
std::vector<Child> g_kids;
double S = 1;
int px_(double v) { return (int)(v * S + 0.5); }

struct NewApp { appupdate::App app; appupdate::Found found; std::string path, why; };   /* path: where the new one is, to be added; else why not */
struct Update { std::atomic<int> state{0}, percent{0}, at{0}; MwUpdate u; std::string why; std::vector<NewApp> apps; std::vector<size_t> todo; bool self = false; };   /* 0 idle, 1 asking, 2 answered, 3 downloading, 4 done; todo: the apps ticked, at: which one; self: Scion too */
Update g_upd;
struct Diag { std::atomic<int> state{0}; std::string report, app, path, id; diagnose::Result r; };   /* 0 idle, 1 running the app, 2 report ready */
Diag g_diag;

void ask(const std::string &t, std::vector<std::string> b, std::function<void(int)> done = nullptr, int def = 0, int cancel = -1) {
    g_dlg.reset(new Dlg{t, std::move(b), def, cancel, std::move(done)});
}
void note(const std::string &t) { ask(t, {T("OK")}, nullptr, 0, 0); }

void refresh(const std::string &select = "") {
    std::vector<MwLibApp> apps = mw_lib_apps();
    g_apps.clear(); g_sel = 0;
    for (auto &a : apps) {
        Entry e; e.app = a; e.has_icon = !a.icon.empty() && load_png(a.icon, e.icon);
        if (a.id == select) g_sel = (int)g_apps.size();
        g_apps.push_back(std::move(e));
    }
}

/* ------------------------------------------------------------------ running apps */
std::string slug(std::string s) { for (char &c : s) if (!isalnum((unsigned char)c) && c != '.' && c != '-') c = '_'; return s; }
void run_app(const std::string &path, const char *arch = nullptr) {
    std::string dir = mw_state_dir() + "/logs";
    for (size_t i = 1; i <= dir.size(); i++) if (i == dir.size() || dir[i] == '/') mkdir(dir.substr(0, i).c_str(), 0755);
    std::string leaf = path.substr(path.find_last_of('/') + 1), log = dir + "/" + slug(leaf) + ".log", self = mw_self_exe();
    pid_t pid = fork();
    if (pid < 0) { note(T("Scion could not start the app.")); return; }
    if (pid == 0) {   /* the app: its own session, its output in the log, no terminal */
        setsid();
        int l = open(log.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0644), n = open("/dev/null", O_RDONLY);
        if (n >= 0) dup2(n, 0);
        if (l >= 0) { dup2(l, 1); dup2(l, 2); }
        if (arch) setenv("SCION_ARCH", arch, 1); else setenv("SCION_OPEN", "1", 1);
        execl(self.c_str(), self.c_str(), path.c_str(), (char *)nullptr);
        _exit(127);
    }
    g_kids.push_back({pid, time(nullptr), log, path});
}
void report_app(const std::string &path);
void reap() {   /* an app that crashes can be opened again or reported, one that stops within seconds with an error says why; the others are just collected */
    for (size_t i = 0; i < g_kids.size();) {
        int st; pid_t r = waitpid(g_kids[i].pid, &st, WNOHANG);
        if (r == 0) { i++; continue; }
        Child k = g_kids[i]; g_kids.erase(g_kids.begin() + (long)i);
        bool failed = r < 0 || WIFSIGNALED(st) || (WIFEXITED(st) && WEXITSTATUS(st) != 0);
        if (!failed || g_dlg) continue;
        if (r > 0 && ((WIFSIGNALED(st) && WTERMSIG(st) != SIGTERM && WTERMSIG(st) != SIGKILL && WTERMSIG(st) != SIGINT) || (WIFEXITED(st) && mw_crash_code(WEXITSTATUS(st))))) {
            std::string leaf = k.path.substr(k.path.find_last_of('/') + 1);
            ask(Tf("%s stopped unexpectedly.\n\nIt probably needs something Scion does not have yet. A report helps to add it.", {leaf}),
                {T("Open again"), T("Report..."), T("Close")}, [k](int i) { if (i == 0) run_app(k.path); if (i == 1) report_app(k.path); }, 0, 2);
        } else if (time(nullptr) - k.start < 8) {
            std::string t; if (FILE *f = fopen(k.log.c_str(), "rb")) { char b[1500]; size_t n = fread(b, 1, sizeof b, f); t.assign(b, n); fclose(f); }
            while (!t.empty() && isspace((unsigned char)t.back())) t.pop_back();
            if (t.compare(0, 7, "scion: ") == 0) t = E(t.substr(7));
            note(Tf("The app stopped right after it started:\n\n%s", {t.empty() ? Tf("(no output; see %s)", {k.log}) : t}));
        }
    }
}

/* ------------------------------------------------------------------ the buttons' actions */
bool ends_with(const std::string &s, const char *e) { size_t n = strlen(e); return s.size() >= n && !strcasecmp(s.c_str() + s.size() - n, e); }
bool add_path(std::string p) {   /* an App.app, or those in a .dmg, .zip or .pkg; false when it could add none */
    if (p.empty()) return false;
    std::string app, err, added, whys; std::vector<std::string> all{p};
    if (mw_unpack_archive(p, app, err, &all) < 0) { whys = E(err); all.clear(); }
    for (auto &q : mw_lib_split(all)) {
        std::string id, why = mw_lib_add(q, id);
        if (!why.empty()) whys += (whys.empty() ? "" : "\n") + E(why); else added = id;
    }
    if (!whys.empty()) note(T("Scion could not add it:\n\n") + whys);
    if (!added.empty()) refresh(added);
    return !added.empty();
}
/* something dropped on the window: an app is added, any other program just runs */
void on_drop(const std::string &p, bool open = false) {   /* open: from the file manager, so it is not asked */
    if (!ends_with(p, ".app") && !ends_with(p, ".app/") && !ends_with(p, ".dmg") && !ends_with(p, ".zip") && !ends_with(p, ".pkg")) { run_app(p); return; }
    if (!add_path(p) || g_sel >= (int)g_apps.size()) return;
    MwLibApp a = g_apps[g_sel].app;
    const known::App *k = known::find(a.id);
    std::string about = k && *k->note ? "\n\n" + T(k->note) : "";
    if (open && about.empty()) { run_app(a.path); return; }
    ask(Tf("%s is in your apps now.\n\nOpen it?", {a.name}) + about, {T("Open"), T("Not now")}, [a](int i) { if (i == 0) run_app(a.path); }, 0, 1);
}
void on_add() {
    ask(T("What do you want to add?"), {T("An App.app folder"), T("A .dmg, .zip or .pkg file"), T("Cancel")}, [](int i) {
        if (i == 0) add_path(mw_choose_path(T("Choose an App.app folder to add to your apps").c_str(), true));
        if (i == 1) add_path(mw_choose_path(T("Choose a .dmg, .zip or .pkg that has an App.app, to add to your apps").c_str(), false));
    }, 0, 2);
}
void on_file() {
    ask(T("What do you want to run?"), {T("A program or a .dmg, .zip or .pkg file"), T("An App.app folder"), T("Cancel")}, [](int i) {
        std::string p;
        if (i == 0) p = mw_choose_path(T("Choose a macOS program, or a .dmg, .zip or .pkg that has an App.app, to run once").c_str(), false);
        if (i == 1) p = mw_choose_path(T("Choose an App.app folder to run once").c_str(), true);
        if (!p.empty()) run_app(p);
    }, 0, 2);
}
void on_run() { if (g_sel >= 0 && g_sel < (int)g_apps.size()) run_app(g_apps[g_sel].app.path); }
void on_remove() {
    if (g_sel < 0 || g_sel >= (int)g_apps.size()) return;
    std::string id = g_apps[g_sel].app.id, name = g_apps[g_sel].app.name;
    ask(Tf(mw_lib_is_copy(g_apps[g_sel].app.path) ? "Remove %s?\n\nScion's copy of the app is deleted. Its documents and settings stay."
                                                  : "Remove %s from your application menu?\n\nThe app itself stays in its folder.", {name}), {T("Remove"), T("Cancel")}, [id](int i) {
        if (i == 0) { mw_lib_remove(id); refresh(); }
    }, 1, 1);
}
void on_update() {   /* only on the user's click: Scion and the apps */
    if (g_upd.state) return;
    g_upd.state = 1; g_upd.apps.clear(); g_upd.todo.clear(); g_upd.self = false; g_upd.why.clear();
    for (auto &e : g_apps) { NewApp n; if (mw_lib_source(e.app.path, n.app)) g_upd.apps.push_back(n); }
    ask(T("Checking for updates..."), {});
    std::thread([] {
        std::vector<appupdate::App> apps; for (auto &n : g_upd.apps) apps.push_back(n.app);
        std::vector<appupdate::Found> found; std::thread t([&] { found = mw_apps_look(apps); });
        g_upd.u = mw_update_check(); t.join(); for (size_t i = 0; i < found.size(); i++) g_upd.apps[i].found = found[i];
        g_upd.state = 2;
    }).detach();
}
void open_releases() { SDL_OpenURL("https://github.com/inigo99/scion/releases/latest"); }
void update_start() {   /* the apps first, then Scion */
    g_upd.percent = 0; g_upd.at = 0; g_upd.state = 3; ask(T("Downloading..."), {});
    std::thread([] {
        for (size_t k : g_upd.todo) {
            NewApp &n = g_upd.apps[k]; g_upd.percent = 0; g_upd.at = (int)k + 1;
            n.why = mw_app_fetch(n.app, n.found, [](int p) { g_upd.percent = p; }, n.path);
        }
        g_upd.percent = 0; g_upd.at = 0; if (g_upd.self) g_upd.why = mw_update_install(g_upd.u, [](int p) { g_upd.percent = p; });
        g_upd.state = 4;
    }).detach();
}
void update_done() {
    std::string said; bool any = false;
    for (size_t k : g_upd.todo) {
        NewApp &n = g_upd.apps[k]; std::string id; if (n.why.empty()) n.why = mw_lib_add(n.path, id);
        any |= n.why.empty(); said += (said.empty() ? "" : "\n") + (n.why.empty() ? Tf("%s is now %s.", {n.app.name, n.found.version}) : n.app.name + ": " + E(T(n.why.c_str())));
    }
    if (any) said += "\n\n" + T("Apps that are open go on with the version before until you close them. If one does not work as it did, a right click on it goes back.");
    if (!g_upd.todo.empty()) refresh();
    if (!g_upd.self || !g_upd.why.empty()) { note(said + (g_upd.why.empty() ? "" : (said.empty() ? "" : "\n\n") + T(g_upd.why.c_str()))); return; }
    ask((said.empty() ? "" : said + "\n\n") + Tf("Scion is now %s. Apps that are open go on with the old one until you close them.\n\nOpen this window again with the new one?", {g_upd.u.version}), {T("Open again"), T("Not now")}, [](int i) {
        if (i == 0) if (const char *a = getenv("APPIMAGE")) { std::string p = a; execl(p.c_str(), p.c_str(), "library", (char *)nullptr); }
    }, 0, 1);
}
void update_answer() {
    bool ended = g_upd.state == 4; g_upd.state = 0; g_dlg.reset();
    if (ended) { update_done(); return; }
    const MwUpdate &u = g_upd.u; std::string unknown, lost, said; int current = 0; std::vector<Row> rows; std::vector<int> which;   /* -1: Scion */
    if (u.newer && !u.url.empty()) { rows.push_back({Tf("%s: %s, you have %s", {"Scion", u.version, SCION_VERSION}), T("checked with GitHub"), true, true}); which.push_back(-1); }
    for (size_t i = 0; i < g_upd.apps.size(); i++) {
        const NewApp &n = g_upd.apps[i]; auto to = [&](std::string &l) { l += (l.empty() ? "" : ", ") + n.app.name; };
        if (n.found.state == appupdate::CURRENT) current++; else if (n.found.state == appupdate::NO_SOURCE) to(unknown); else if (n.found.state == appupdate::UNREACHABLE) to(lost);
        else { rows.push_back({Tf("%s: %s, you have %s", {n.app.name, n.found.version, n.app.version}), T(appupdate::checked(n.found.how)), n.found.how == appupdate::SIGNED || n.found.how == appupdate::GITHUB, n.found.how != appupdate::REFUSED}); which.push_back((int)i); }
    }
    if (u.version.empty() && rows.empty() && !current) { note(T("Could not reach GitHub to look for a new version. Check your connection and try again.")); return; }
    if (u.version.empty()) lost = "Scion" + (lost.empty() ? "" : ", " + lost);
    else if (!u.newer) said = Tf("Scion %s is up to date (the newest release is %s).", {SCION_VERSION, u.version});
    else if (u.url.empty()) said = Tf("Scion %s is out (you have %s).\n\nUpdate it the way you installed it (your package manager, or the download page).", {u.version, SCION_VERSION});
    auto line = [&](const std::string &t) { said += (said.empty() ? "" : "\n") + t; };
    if (current) line(Tf("Your apps that are up to date: %s.", {std::to_string(current)}));
    if (!lost.empty()) line(Tf("No answer about: %s.", {lost}));
    if (!unknown.empty()) line(Tf("These do not say where their updates are: %s.", {unknown}));
    if (rows.empty()) {
        if (u.newer && u.url.empty()) ask(said, {T("Open the page"), T("Close")}, [](int i) { if (i == 0) open_releases(); }, 0, 1); else note(said);
        return;
    }
    if (size_t p = said.find("\n\n"); p != std::string::npos) said.replace(p, 2, " ");   /* room for the rows */
    auto ticked = std::make_shared<std::vector<Row>>();   /* (the dialog is gone when its answer comes) */
    ask(T("There are new versions. Your documents and settings stay, and the version of an app that you have is kept, to go back to it.") + (said.empty() ? "" : "\n\n" + said), {T("Update"), T("Close")}, [which, ticked](int i) {
        if (i) return;
        for (size_t k = 0; k < which.size(); k++) if ((*ticked)[k].on) { if (which[k] < 0) g_upd.self = true; else g_upd.todo.push_back((size_t)which[k]); }
        if (g_upd.self || !g_upd.todo.empty()) update_start();
    }, 0, 1);
    g_dlg->rows = std::move(rows); g_dlg->ticked = ticked;
}
void on_diagnose() { if (g_sel >= 0 && g_sel < (int)g_apps.size()) report_app(g_apps[g_sel].app.path); }
void report_app(const std::string &path) {   /* run the app for a while with the diagnosing switches on (scion diagnose) and show what it lacks */
    if (g_diag.state == 1) return;
    std::string name = path.substr(path.find_last_of('/') + 1), self = mw_self_exe();
    g_diag.id = ""; g_diag.path = path;
    for (auto &e : g_apps) if (e.app.path == path) { name = e.app.name; g_diag.id = e.app.id; }
    g_diag.state = 1; g_diag.app = name;
    ask(Tf("Running %s for 20 seconds to see what it is missing...\n\nThe app opens by itself and is closed afterwards.", {name}), {});
    std::thread([path, self] {
        g_diag.r = diagnose::run(self, {path}, 20, nullptr);
        g_diag.report = diagnose::report(g_diag.r, path);
        g_diag.state = 2;
    }).detach();
}
void diagnose_answer() {
    g_diag.state = 0; g_dlg.reset();
    std::string dir = mw_state_dir() + "/logs", p = dir + "/diagnose-" + slug(g_diag.app) + ".md", url = "https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml";
    size_t u = g_diag.report.rfind("Report how it went: ");
    if (u != std::string::npos) { url = g_diag.report.substr(u + 20); while (!url.empty() && isspace((unsigned char)url.back())) url.pop_back(); }
    for (size_t i = 1; i <= dir.size(); i++) if (i == dir.size() || dir[i] == '/') mkdir(dir.substr(0, i).c_str(), 0755);
    if (FILE *f = fopen(p.c_str(), "wb")) { fwrite(g_diag.report.data(), 1, g_diag.report.size(), f); fclose(f); }
    SDL_SetClipboardText(g_diag.report.c_str());
    if (!g_diag.r.sels.empty() && !g_diag.id.empty() && (!profile::readable(diagnose::fixes_path(g_diag.id)) || diagnose::has_fixes(g_diag.id))) {
        ask(Tf("%s asks for %s things Scion does not have.\n\nScion can start it telling it that they are not there, instead of stopping: it may work in part. Nothing in the app changes, and the fixes can be removed from this menu.\n\nThe report is copied to the clipboard and saved as\n%s",
               {g_diag.app, std::to_string(g_diag.r.sels.size()), p}),
            {T("Try with fixes"), T("Open the page"), T("Close")}, [url](int i) {
                if (i == 0 && !diagnose::write_fixes(g_diag.id, g_diag.r).empty()) run_app(g_diag.path);
                if (i == 1) SDL_OpenURL(url.c_str());
            }, 0, 2);
        return;
    }
    ask(Tf("The report is copied to the clipboard and saved as\n%s\n\nIt lists what the app asks for and Scion lacks, and a shims.conf to try (docs/shims.md). "
           "It includes folder paths: read it before you post it.\n\nOpen the page to tell how it went, to paste it there?", {p}),
        {T("Open the page"), T("Close")}, [url](int i) { if (i == 0) SDL_OpenURL(url.c_str()); }, 0, 1);
}
void on_report_system() {
    std::string p = mw_report_file(), all;
    if (p.empty()) { note(T("Could not write the report.")); return; }
    if (FILE *f = fopen(p.c_str(), "rb")) { char b[8192]; size_t n; while ((n = fread(b, 1, sizeof b, f)) > 0 && all.size() < (1u << 20)) all.append(b, n); fclose(f); }
    SDL_SetClipboardText(all.c_str());
    ask(Tf("A report with Scion's version, the checks of \"scion doctor\", your apps and the latest logs is copied to the clipboard and saved as\n%s"
           "\n\nIt includes folder paths (and so your user name): read it before you post it.\n\nOpen the page to report a problem, to paste it there?", {p}),
        {T("Open the page"), T("Close")}, [](int i) { if (i == 0) SDL_OpenURL("https://github.com/inigo99/scion/issues/new/choose"); }, 0, 1);
}
void on_report() {   /* with an app selected: that app, or the system */
    if (g_sel < 0 || g_sel >= (int)g_apps.size()) { on_report_system(); return; }
    ask(Tf("What do you want to report?\n\nIf %s does not work, Scion can run it for a few seconds and list what it is missing.", {g_apps[g_sel].app.name}),
        {T("This app does not work"), T("Something else"), T("Cancel")}, [](int i) { if (i == 0) on_diagnose(); if (i == 1) on_report_system(); }, 0, 2);
}

/* the app's own menu: a right click on it, or the menu key */
void app_menu(int x, int y) {
    if (g_sel < 0 || g_sel >= (int)g_apps.size()) return;
    MwLibApp a = g_apps[g_sel].app;
    std::vector<std::string> items; std::vector<std::function<void()>> acts;
    auto add = [&](const char *t, std::function<void()> f) { items.push_back(T(t)); acts.push_back(std::move(f)); };
    add("Run", [a] { run_app(a.path); });
#ifndef __aarch64__   /* (an ARM machine runs Apple Silicon programs only) */
    if (mw_is_universal(mw_bundle_executable(a.path))) {
        add("Open the Intel version", [a] { run_app(a.path, "x86_64"); });
        add("Open the Apple Silicon version", [a] { run_app(a.path, "arm64"); });
    }
#endif
    if (diagnose::has_fixes(a.id)) add("Remove the fixes", [a] { remove(diagnose::fixes_path(a.id).c_str()); });
    add("Try with fixes...", [a] { report_app(a.path); });
    add("Show its log", [a] {
        std::string l = mw_state_dir() + "/logs/" + slug(a.path.substr(a.path.find_last_of('/') + 1)) + ".log";
        if (access(l.c_str(), R_OK)) note(T("It has not been opened from Scion yet: there is no log.")); else SDL_OpenURL(("file://" + l).c_str());
    });
    add("Open its folder", [a] { SDL_OpenURL(("file://" + a.path.substr(0, a.path.find_last_of('/'))).c_str()); });
    if (const char *h = getenv("HOME")) if (std::string p = std::string(h) + "/Library/Preferences/" + a.id + ".plist"; !access(p.c_str(), W_OK))
        add("Reset its settings...", [a, p] {
            ask(Tf("Reset the settings of %s?\n\nIt starts as if it were new. Close it first. Its documents stay.", {a.name}), {T("Reset"), T("Cancel")}, [p](int i) { if (i == 0) remove(p.c_str()); }, 1, 1);
        });
    if (!a.previous.empty()) { std::string was = a.previous_version, p = a.previous; items.push_back(Tf("Go back to %s", {was})); acts.push_back([a, was, p] {
        ask(Tf("Go back to %s %s?\n\nYour documents and settings stay. The version you have now is kept too.", {a.name, was}), {T("Go back"), T("Cancel")}, [p](int i) { if (i) return; std::string id, why = mw_lib_add(p, id); if (!why.empty()) note(E(why)); refresh(id); }, 0, 1);
    }); }
    add("Remove...", [] { on_remove(); });
    ask("", items, [acts](int i) { if (i >= 0 && i < (int)acts.size()) acts[(size_t)i](); }, 0, -2);
    g_dlg->mx = x; g_dlg->my = y;
}

/* ------------------------------------------------------------------ layout and drawing */
struct Btn { std::string label; int x, y, w, h; bool enabled; };
const int NBTN = 6;
int tile_w() { return px_(152); }
int tile_h() { return px_(134); }
int cols(int W) { return std::max(1, (W - px_(24)) / tile_w()); }
int bar_h() { return px_(56); }
int content_h(int H) { return H - bar_h(); }
int max_scroll(int W, int H) {
    int rows = ((int)g_apps.size() + cols(W) - 1) / cols(W);
    return std::max(0, rows * tile_h() + px_(24) - content_h(H));
}
std::vector<Btn> buttons(int W, int H) {
    const char *labels[NBTN] = {"Run", "Add an app...", "Run a file once...", "Remove", "Check for updates", "Report a problem"};
    bool have = g_sel >= 0 && g_sel < (int)g_apps.size();
    bool en[NBTN] = {have, true, true, have, true, true};
    int m = px_(12), gap = px_(8), fs = px_(13), bh = px_(32), avail = W - 2 * m - (NBTN - 1) * gap;
    int nat[NBTN], total = 0;
    for (int i = 0; i < NBTN; i++) { nat[i] = text_width(T(labels[i]), fs, i == 0) + px_(28); total += nat[i]; }
    std::vector<Btn> out; int x = m, y = H - bar_h() + (bar_h() - bh) / 2;
    for (int i = 0; i < NBTN; i++) {
        int w = total <= avail ? nat[i] + (avail - total) / NBTN : nat[i] * avail / total;
        out.push_back({T(labels[i]), x, y, w, bh, en[i]});
        x += w + gap;
    }
    return out;
}
int row_h() { return px_(44); }
int rows_shown(int H, int lines) {   /* those that fit; the wheel and the keys bring the rest */
    int n = (int)g_dlg->rows.size(), room = (H - px_(24) - px_(112) - lines * px_(21)) / row_h(); return std::min(n, std::max(1, room));
}
void dlg_geometry(int W, int H, int &x, int &y, int &w, int &h, std::vector<std::string> &lines) {
    w = std::min(W - px_(24), px_(g_dlg->rows.empty() ? 460 : 560));
    lines = wrap(g_dlg->text, px_(14), w - px_(48));
    h = px_(48) + (int)lines.size() * px_(21) + (g_dlg->btn.empty() ? 0 : px_(64)) + (g_dlg->rows.empty() ? 0 : rows_shown(H, (int)lines.size()) * row_h());
    x = (W - w) / 2; y = std::max(px_(12), (H - h) / 2);
}
std::vector<Btn> dlg_buttons(int W, int H) {
    std::vector<Btn> out; if (!g_dlg || g_dlg->btn.empty()) return out;
    if (g_dlg->mx >= 0) {   /* a menu: one item under the other, inside the window */
        int w = 0, bh = px_(30), n = (int)g_dlg->btn.size();
        for (auto &b : g_dlg->btn) w = std::max(w, text_width(b, px_(13)) + px_(32));
        int x = std::max(0, std::min(g_dlg->mx, W - w - px_(6))), y = std::max(0, std::min(g_dlg->my, H - n * bh - px_(6)));
        for (int i = 0; i < n; i++) out.push_back({g_dlg->btn[(size_t)i], x, y + i * bh, w, bh, true});
        return out;
    }
    int x, y, w, h; std::vector<std::string> l; dlg_geometry(W, H, x, y, w, h, l);
    int fs = px_(13), gap = px_(8), bh = px_(32), n = (int)g_dlg->btn.size(), tot = 0, nat[8];
    for (int i = 0; i < n && i < 8; i++) { nat[i] = std::max(px_(88), text_width(g_dlg->btn[i], fs) + px_(32)); tot += nat[i]; }
    tot += (n - 1) * gap;
    if (tot > w - px_(32)) { int k = (w - px_(32) - (n - 1) * gap); for (int i = 0; i < n; i++) nat[i] = nat[i] * k / (tot - (n - 1) * gap); tot = w - px_(32); }
    int bx = x + w - px_(16) - tot, by = y + h - px_(16) - bh;
    for (int i = 0; i < n && i < 8; i++) { out.push_back({g_dlg->btn[i], bx, by, nat[i], bh, true}); bx += nat[i] + gap; }
    return out;
}
std::vector<Btn> dlg_rows(int W, int H) {   /* the ones in sight */
    std::vector<Btn> out; if (!g_dlg || g_dlg->rows.empty()) return out;
    int x, y, w, h; std::vector<std::string> l; dlg_geometry(W, H, x, y, w, h, l); int n = rows_shown(H, (int)l.size());
    g_dlg->top = std::max(0, std::min(g_dlg->top, (int)g_dlg->rows.size() - n));
    for (int i = 0; i < n; i++) out.push_back({"", x + px_(16), y + px_(24) + (int)l.size() * px_(21) + i * row_h(), w - px_(32), row_h(), g_dlg->rows[(size_t)(g_dlg->top + i)].can});
    return out;
}
void tick(int i) { if (Row &r = g_dlg->rows[(size_t)i]; r.can) r.on = !r.on; g_dlg->row = i; }
void row_move(int d, int W, int H) {
    int n = (int)dlg_rows(W, H).size(), &r = g_dlg->row; r = std::max(0, std::min(r + d, (int)g_dlg->rows.size() - 1));
    if (r < g_dlg->top) g_dlg->top = r; else if (r >= g_dlg->top + n) g_dlg->top = r - n + 1;
}
bool inside(const Btn &b, int mx, int my) { return mx >= b.x && my >= b.y && mx < b.x + b.w && my < b.y + b.h; }
int tile_at(int W, int H, int mx, int my) {
    if (my >= content_h(H)) return -1;
    int c = cols(W), tx = (mx - px_(12)) / tile_w(), ty = (my + g_scroll - px_(12)) / tile_h();
    if (mx < px_(12) || my + g_scroll < px_(12) || tx >= c) return -1;
    int i = ty * c + tx; return i >= 0 && i < (int)g_apps.size() ? i : -1;
}
void button(Pic &pic, const Btn &b, bool hot, bool primary) {
    uint32_t fill = !b.enabled ? OFF : primary ? (hot ? 0xFF178A5D : GREEN) : hot ? HOVER : PAPER;
    pic.round(b.x, b.y, b.w, b.h, px_(7), fill, primary && b.enabled ? GREEN : LINE);
    int fs = px_(13);
    std::string l = ellipsize(b.label, fs, b.w - px_(12), primary);
    text(pic, b.x + (b.w - text_width(l, fs, primary)) / 2, b.y + b.h / 2, l, fs, !b.enabled ? GREY : primary ? WHITE : INK, primary);
}
void draw(Pic &pic) {
    pic.resize(pic.w, pic.h);
    int W = pic.w, H = pic.h, c = cols(W), ch = content_h(H);
    g_scroll = std::max(0, std::min(g_scroll, max_scroll(W, H)));
    if (g_apps.empty()) {
        auto lines = wrap(T("No apps yet.\n\nDrop a Mac app here: an App.app folder, or the .dmg, .zip or .pkg you downloaded.\nOr choose \"Add an app...\". It gets an application menu entry and shows up here.\n\n\"Run a file once...\" runs a program without adding it."), px_(15), std::min(W - px_(48), px_(560)));
        int y = std::max(px_(24), (ch - (int)lines.size() * px_(24)) / 2);
        for (auto &l : lines) { text(pic, (W - text_width(l, px_(15))) / 2, y, l, px_(15), SOFT); y += px_(24); }
    }
    for (int i = 0; i < (int)g_apps.size(); i++) {
        int x = px_(12) + (i % c) * tile_w(), y = px_(12) + (i / c) * tile_h() - g_scroll;
        if (y + tile_h() < 0 || y > ch) continue;
        if (i == g_sel) pic.round(x + px_(4), y + px_(4), tile_w() - px_(8), tile_h() - px_(8), px_(10), GREEN_LIGHT, GREEN);
        else if (i == g_hover_tile) pic.round(x + px_(4), y + px_(4), tile_w() - px_(8), tile_h() - px_(8), px_(10), HOVER);
        Entry &e = g_apps[i];
        int is = px_(64), ix = x + (tile_w() - is) / 2, iy = y + px_(14);
        if (e.has_icon) draw_icon(pic, e.icon, ix, iy, is);
        else {   /* no icon in the bundle: a green square with the app's first letter */
            pic.round(ix, iy, is, is, px_(14), GREEN);
            std::string ini = e.app.name.empty() ? "?" : e.app.name.substr(0, 1);
            while (ini.size() < e.app.name.size() && ((unsigned char)e.app.name[ini.size()] & 0xC0) == 0x80) ini += e.app.name[ini.size()];
            text(pic, ix + (is - text_width(ini, px_(30), true)) / 2, iy + is / 2, ini, px_(30), WHITE, true);
        }
        std::string nm = ellipsize(e.app.name, px_(14), tile_w() - px_(24), true);
        text(pic, x + (tile_w() - text_width(nm, px_(14), true)) / 2, y + px_(98), nm, px_(14), INK, true);
        const known::App *k = known::find(e.app.id);   /* what is known of it, or its version */
        std::string v = ellipsize(k ? T(known::label(k->state)) : e.app.version, px_(12), tile_w() - px_(24));
        if (!v.empty()) text(pic, x + (tile_w() - text_width(v, px_(12))) / 2, y + px_(117), v, px_(12), !k ? SOFT : k->state == known::WORKS ? GREEN : k->state == known::PROBLEMS ? AMBER : RED);
    }
    if (int ms = max_scroll(W, H)) {   /* a slim scroll bar */
        int th = std::max(px_(30), ch * ch / (ch + ms)), ty = (ch - th) * g_scroll / ms;
        pic.round(W - px_(8), ty + px_(2), px_(5), th - px_(4), px_(2), GREY);
    }
    pic.rect(0, ch, W, 1, LINE);
    auto bs = buttons(W, H);
    for (int i = 0; i < NBTN; i++) button(pic, bs[i], i == g_hover_btn && !g_dlg, i == 0);
    if (g_dlg && g_dlg->mx >= 0) {
        auto db = dlg_buttons(W, H); if (db.empty()) return;
        pic.round(db[0].x - px_(5), db[0].y - px_(5), db[0].w + px_(10), (int)db.size() * db[0].h + px_(10), px_(8), PAPER, LINE);
        for (int i = 0; i < (int)db.size(); i++) {
            bool on = g_hover_btn >= 0 ? i == g_hover_btn : i == g_dlg->def;
            if (on) pic.round(db[i].x, db[i].y, db[i].w, db[i].h, px_(5), GREEN_LIGHT);
            text(pic, db[i].x + px_(12), db[i].y + db[i].h / 2, db[i].label, px_(13), INK);
        }
    } else if (g_dlg) {
        for (auto &p : pic.px) { uint32_t r = (p >> 16 & 255) * 3 / 5, g = (p >> 8 & 255) * 3 / 5, b = (p & 255) * 3 / 5; p = 0xFF000000 | r << 16 | g << 8 | b; }
        int x, y, w, h; std::vector<std::string> lines; dlg_geometry(W, H, x, y, w, h, lines);
        pic.round(x, y, w, h, px_(12), PAPER, LINE);
        int ty = y + px_(34); for (auto &l : lines) { text(pic, x + px_(24), ty, l, px_(14), INK); ty += px_(21); }
        auto rs = dlg_rows(W, H);
        for (int i = 0; i < (int)rs.size(); i++) {
            const Btn &b = rs[(size_t)i]; const Row &r = g_dlg->rows[(size_t)(g_dlg->top + i)]; int s = px_(18), bx = b.x + px_(8), by = b.y + (b.h - s) / 2, tx = bx + s + px_(12), room = b.x + b.w - px_(8) - tx;
            if (g_dlg->top + i == g_dlg->row) pic.round(b.x, b.y + px_(2), b.w, b.h - px_(4), px_(7), HOVER);
            pic.round(bx, by, s, s, px_(4), !r.can ? OFF : r.on ? GREEN : PAPER, r.on ? GREEN : GREY);
            if (r.on) for (int k = 0; k <= px_(9); k++) { int cx = bx + px_(4) + k, cy = by + px_(9) + (k <= px_(3) ? k : 2 * px_(3) - k); pic.rect(cx, cy, 1, std::max(2, px_(2)), WHITE); }
            text(pic, tx, b.y + px_(14), ellipsize(r.text, px_(14), room, true), px_(14), r.can ? INK : GREY, true); text(pic, tx, b.y + px_(31), ellipsize(r.note, px_(12), room), px_(12), r.on || !r.can ? SOFT : AMBER);
        }
        if (int n = (int)g_dlg->rows.size(), v = (int)rs.size(); v && v < n) { int all = v * row_h(); pic.round(x + w - px_(12), rs[0].y + all * g_dlg->top / n, px_(5), all * v / n, px_(2), GREY); }
        auto db = dlg_buttons(W, H);
        for (int i = 0; i < (int)db.size(); i++) button(pic, db[i], i == g_hover_btn, i == g_dlg->def);
    }
}

/* ------------------------------------------------------------------ the event loop */
void present(SDL_Window *win, Pic &pic) {
    SDL_Surface *s = SDL_GetWindowSurface(win); if (!s) return;
    if (s->w != pic.w || s->h != pic.h) pic.resize(s->w, s->h);
    draw(pic);
    SDL_ConvertPixels(pic.w, pic.h, SDL_PIXELFORMAT_ARGB8888, pic.px.data(), pic.w * 4, s->format->format, s->pixels, s->pitch);
    SDL_UpdateWindowSurface(win);
}
void choose(int i) {   /* a dialog button */
    if (!g_dlg) return;
    if (g_dlg->ticked) *g_dlg->ticked = g_dlg->rows;
    auto done = std::move(g_dlg->done); g_dlg.reset();
    if (done) done(i);
}
void move_sel(int dx, int dy, int W) {
    if (g_apps.empty()) return;
    int c = cols(W), n = (int)g_apps.size(), i = std::max(0, std::min(n - 1, g_sel + dx + dy * c));
    g_sel = i;
}
void scroll_to_sel(int W, int H) {
    int c = cols(W), y = px_(12) + (g_sel / c) * tile_h();
    if (y < g_scroll) g_scroll = y - px_(12);
    else if (y + tile_h() > g_scroll + content_h(H)) g_scroll = y + tile_h() + px_(12) - content_h(H);
}
int save_and_check(Pic &pic, const char *file) {   /* SCION_LIBRARY_SHOT: draw once, save as BMP, say whether it looks drawn */
    draw(pic);
    SDL_Surface *s = SDL_CreateRGBSurfaceWithFormatFrom(pic.px.data(), pic.w, pic.h, 32, pic.w * 4, SDL_PIXELFORMAT_ARGB8888);
    bool saved = s && SDL_SaveBMP(s, file) == 0;
    if (s) SDL_FreeSurface(s);
    size_t ink = 0; for (uint32_t p : pic.px) if (p != BG) ink++;
    if (!saved || ink < 1000) { fprintf(stderr, "scion: the library window was not drawn (saved %d, %zu pixels)\n", (int)saved, ink); return 1; }
    printf("LIBRARY WINDOW OK %zu app%s, %dx%d\n", g_apps.size(), g_apps.size() == 1 ? "" : "s", pic.w, pic.h);
    return 0;
}

}  // namespace

int mw_library_window(const std::string &add) {
    setenv("SDL_VIDEO_X11_WMCLASS", "scion", 0); setenv("SDL_VIDEO_WAYLAND_WMCLASS", "scion", 0);   /* the desktop groups the window under Scion */
    SDL_SetHint(SDL_HINT_VIDEO_ALLOW_SCREENSAVER, "1");
    if (SDL_Init(SDL_INIT_VIDEO)) {
        fprintf(stderr, "scion: cannot open a window (%s). Is there a desktop? \"scion library --list\" prints your apps.\n", SDL_GetError());
        return 1;
    }
    float ddpi = 96;
    if (SDL_GetDisplayDPI(0, &ddpi, nullptr, nullptr)) ddpi = 96;
    S = std::max(1.0, std::min(3.0, std::round((double)ddpi / 96 * 4) / 4));
    if (const char *e = getenv("SCION_SCALE"); e && atof(e) >= 1 && atof(e) <= 4) S = atof(e);
    const char *shot = getenv("SCION_LIBRARY_SHOT");
    if (mw_system_dark()) dark_colors();   /* ponytail: as it is when the window opens */
    refresh();
    std::string title = std::string("Scion ") + SCION_VERSION + T(" - your macOS apps");
    SDL_Window *win = SDL_CreateWindow(title.c_str(), SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, px_(860), px_(480), SDL_WINDOW_RESIZABLE | (shot ? SDL_WINDOW_HIDDEN : 0));
    if (!win) { fprintf(stderr, "scion: cannot open a window (%s)\n", SDL_GetError()); SDL_Quit(); return 1; }
    SDL_SetWindowMinimumSize(win, px_(640), px_(300));
    Pic pic;
    if (shot) {
        if (!add.empty()) on_drop(add);
        pic.resize(px_(860), px_(480)); int rc = save_and_check(pic, shot);
        SDL_DestroyWindow(win); SDL_Quit(); return rc;
    }
    {   /* the first words a new user hears: what is missing, and (once) what only Metal apps need */
        char self[4096]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); self[n > 0 ? n : 0] = 0;
        std::string s = self, dir = s.substr(0, s.find_last_of('/')), p = doctor::first_run_problem(dir), flag = mw_state_dir() + "/vulkan-noticed";
        if (!p.empty()) note(T(p.c_str()));
        else if (access(flag.c_str(), F_OK)) {
            std::string v = doctor::first_run_vulkan_note();
            if (!v.empty()) note(T(v.c_str()));
            for (size_t i = 1; i < mw_state_dir().size(); i++) if (mw_state_dir()[i] == '/') mkdir(mw_state_dir().substr(0, i).c_str(), 0755);
            mkdir(mw_state_dir().c_str(), 0755);
            if (FILE *f = fopen(flag.c_str(), "w")) fclose(f);
        }
    }
    if (!add.empty()) on_drop(add, true);
    bool quit = false, dirty = true;
    SDL_Surface *s0 = SDL_GetWindowSurface(win); if (s0) pic.resize(s0->w, s0->h);
    while (!quit) {
        SDL_Event ev;
        if (SDL_WaitEventTimeout(&ev, 150)) {
            do {
                int W = pic.w, H = pic.h;
                switch (ev.type) {
                case SDL_QUIT: quit = true; break;
                case SDL_WINDOWEVENT: dirty = true; break;
                case SDL_DROPFILE: if (ev.drop.file) { on_drop(ev.drop.file); SDL_free(ev.drop.file); } dirty = true; break;
                case SDL_MOUSEWHEEL: if (g_dlg && !g_dlg->rows.empty()) { g_dlg->top -= ev.wheel.y; dirty = true; } if (!g_dlg) { g_scroll -= ev.wheel.y * px_(60); dirty = true; } break;
                case SDL_MOUSEMOTION: {
                    int hb = -1, ht = -1;
                    auto bs = g_dlg ? dlg_buttons(W, H) : buttons(W, H);
                    for (int i = 0; i < (int)bs.size(); i++) if (inside(bs[i], ev.motion.x, ev.motion.y) && bs[i].enabled) hb = i;
                    if (!g_dlg) ht = tile_at(W, H, ev.motion.x, ev.motion.y);
                    if (hb != g_hover_btn || ht != g_hover_tile) { g_hover_btn = hb; g_hover_tile = ht; dirty = true; }
                    break; }
                case SDL_MOUSEBUTTONDOWN:
                    if (g_dlg && g_dlg->mx >= 0) {   /* a menu: outside it, it closes */
                        auto bs = dlg_buttons(W, H); bool in = false;
                        for (int i = 0; i < (int)bs.size() && !in; i++) if (inside(bs[i], ev.button.x, ev.button.y)) { in = true; choose(i); }
                        if (!in) g_dlg.reset();
                        g_hover_btn = -1; dirty = true; break;
                    }
                    if (ev.button.button == SDL_BUTTON_RIGHT && !g_dlg) {
                        int t = tile_at(W, H, ev.button.x, ev.button.y);
                        if (t >= 0) { g_sel = t; app_menu(ev.button.x, ev.button.y); g_hover_btn = -1; dirty = true; }
                    }
                    if (ev.button.button != SDL_BUTTON_LEFT) break;
                    dirty = true;
                    if (g_dlg) {
                        auto rs = dlg_rows(W, H); bool row = false;
                        for (int i = 0; i < (int)rs.size() && !row; i++) if ((row = inside(rs[(size_t)i], ev.button.x, ev.button.y))) tick(g_dlg->top + i);
                        if (row) break;
                        auto bs = dlg_buttons(W, H);
                        for (int i = 0; i < (int)bs.size(); i++) if (inside(bs[i], ev.button.x, ev.button.y)) { choose(i); break; }
                    } else {
                        auto bs = buttons(W, H); bool hit = false;
                        for (int i = 0; i < NBTN; i++) if (bs[i].enabled && inside(bs[i], ev.button.x, ev.button.y)) {
                            hit = true;
                            switch (i) { case 0: on_run(); break; case 1: on_add(); break; case 2: on_file(); break; case 3: on_remove(); break; case 4: on_update(); break; case 5: on_report(); break; }
                        }
                        int t = tile_at(W, H, ev.button.x, ev.button.y);
                        if (!hit && t >= 0) { g_sel = t; if (ev.button.clicks >= 2) on_run(); }
                    }
                    break;
                case SDL_KEYDOWN: {
                    SDL_Keycode k = ev.key.keysym.sym; dirty = true;
                    if (g_dlg) {
                        int n = (int)g_dlg->btn.size();
                        if (!g_dlg->rows.empty() && (k == SDLK_UP || k == SDLK_DOWN)) row_move(k == SDLK_UP ? -1 : 1, W, H);
                        else if (!g_dlg->rows.empty() && k == SDLK_SPACE) tick(g_dlg->row);
                        else if ((k == SDLK_RETURN || k == SDLK_KP_ENTER) && n) choose(g_dlg->def);
                        else if (k == SDLK_ESCAPE && g_dlg->cancel >= 0) choose(g_dlg->cancel);
                        else if (k == SDLK_ESCAPE && g_dlg->mx >= 0) g_dlg.reset();
                        else if (k == SDLK_UP && g_dlg->mx >= 0) { g_hover_btn = -1; g_dlg->def = (g_dlg->def + n - 1) % n; }
                        else if (k == SDLK_DOWN && g_dlg->mx >= 0) { g_hover_btn = -1; g_dlg->def = (g_dlg->def + 1) % n; }
                        else if ((k == SDLK_LEFT || k == SDLK_TAB) && n) g_dlg->def = (g_dlg->def + n - 1) % n;
                        else if (k == SDLK_RIGHT && n) g_dlg->def = (g_dlg->def + 1) % n;
                        break;
                    }
                    if ((ev.key.keysym.mod & KMOD_CTRL) && (k == SDLK_q || k == SDLK_w)) quit = true;
                    else if (k == SDLK_LEFT) move_sel(-1, 0, W); else if (k == SDLK_RIGHT) move_sel(1, 0, W);
                    else if (k == SDLK_UP) move_sel(0, -1, W); else if (k == SDLK_DOWN) move_sel(0, 1, W);
                    else if (k == SDLK_HOME) g_sel = 0; else if (k == SDLK_END) g_sel = std::max(0, (int)g_apps.size() - 1);
                    else if (k == SDLK_RETURN || k == SDLK_KP_ENTER) on_run();
                    else if (k == SDLK_DELETE) on_remove();
                    else if (k == SDLK_APPLICATION || k == SDLK_MENU || (k == SDLK_F10 && (ev.key.keysym.mod & KMOD_SHIFT))) app_menu(px_(12) + (g_sel % cols(W)) * tile_w() + tile_w() / 2, px_(12) + (g_sel / cols(W)) * tile_h() - g_scroll + tile_h() / 2);
                    else if (k == SDLK_F5) refresh();
                    scroll_to_sel(W, H);
                    break; }
                }
            } while (SDL_PollEvent(&ev));
        }
        { bool had = (bool)g_dlg; reap(); if (!had && g_dlg) dirty = true; }
        if (g_upd.state == 2 || g_upd.state == 4) { update_answer(); dirty = true; }
        if (static int shown = -1; g_upd.state == 3 && g_dlg && shown != g_upd.at * 1000 + g_upd.percent) {
            int at = g_upd.at, p = g_upd.percent; shown = at * 1000 + p;
            if (at || g_upd.self) g_dlg->text = at ? Tf("Downloading %s %s... %s%", {g_upd.apps[(size_t)at - 1].app.name, g_upd.apps[(size_t)at - 1].found.version, std::to_string(p)}) : Tf("Downloading Scion %s... %s%", {g_upd.u.version, std::to_string(p)});
            dirty = true;
        }
        if (g_diag.state == 2) { diagnose_answer(); dirty = true; }
        if (dirty) { present(win, pic); dirty = false; }
    }
    SDL_DestroyWindow(win); SDL_Quit();
    return 0;
}
