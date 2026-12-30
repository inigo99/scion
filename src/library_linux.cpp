/* library_linux.cpp — `scion library` on the native Linux host: a window with your installed macOS apps (the same one
 * install.cpp has for Windows). It is what the application menu entry of Scion, `scion open` and a double click on the
 * AppImage open. What it shows is library.h's, drawn into the window's own pixels (SDL2, FreeType text, libpng icons), so
 * it needs nothing from the desktop but a window; its dialogs and menus are drawn here. Not in the Android host.
 * SCION_LIBRARY_SHOT=file.bmp draws one frame, saves it and exits (tests, screenshots). */
#include "scion.h"
#include "doctor.h"
#include "diagnose.h"
#include "explain.h"
#include "library.h"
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

using namespace view;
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
std::string E(const std::string &en) { return narrow(i18n::err(widen(en))); }   /* an error, in the window's language */
uint32_t next_cp(const char *&p) {
    unsigned char c = (unsigned char)*p++;
    if (c < 0x80) return c;
    int n = (c >> 5) == 6 ? 1 : (c >> 4) == 14 ? 2 : (c >> 3) == 30 ? 3 : 0;
    uint32_t cp = n == 1 ? c & 31 : n == 2 ? c & 15 : n == 3 ? c & 7 : 0xFFFD;
    for (int k = 0; k < n && ((unsigned char)*p & 0xC0) == 0x80; k++) cp = cp << 6 | ((unsigned char)*p++ & 63);
    return cp;
}

/* ------------------------------------------------------------------ text */
FT_Library g_ft;
FT_Face face(bool bold) {
    static FT_Face cache[2];
    if (cache[bold]) return cache[bold];
    if (!g_ft && FT_Init_FreeType(&g_ft)) return nullptr;
    FcPattern *p = FcPatternCreate();
    FcPatternAddString(p, FC_FAMILY, (const FcChar8 *)"sans-serif");
    FcPatternAddInteger(p, FC_WEIGHT, bold ? FC_WEIGHT_DEMIBOLD : FC_WEIGHT_REGULAR);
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
}  // namespace
int view::text_width(const std::string &s, int px, bool bold) {
    FT_Face f = face(bold); if (!f) return (int)s.size() * px / 2;
    FT_Set_Pixel_Sizes(f, 0, (FT_UInt)px);
    int wd = 0;
    for (const char *p = s.c_str(); *p;) if (!FT_Load_Char(f, next_cp(p), FT_LOAD_DEFAULT)) wd += (int)(f->glyph->advance.x >> 6);
    return wd;
}
void view::text(Pic &pic, int x, int y, const std::string &s, int px, uint32_t color, bool bold) {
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
namespace {

/* ------------------------------------------------------------------ icons */
bool load_png(const std::string &file, Icon &ic) {
    png_image im{}; im.version = PNG_IMAGE_VERSION;
    if (!png_image_begin_read_from_file(&im, file.c_str())) return false;
    im.format = PNG_FORMAT_BGRA;
    ic.w = (int)im.width; ic.h = (int)im.height; ic.px.assign((size_t)ic.w * ic.h, 0);
    if (!png_image_finish_read(&im, nullptr, ic.px.data(), 0, nullptr)) { png_image_free(&im); return false; }
    return ic.w > 0 && ic.h > 0;
}

/* ------------------------------------------------------------------ the window's state */
struct Dlg { std::string text; std::vector<std::string> btn; int def = 0, cancel = -1; std::function<void(int)> done; int mx = -1, my = 0; /* a menu at that point: its buttons are the items */ };
struct Child { pid_t pid; time_t start; std::string log, path; };

std::vector<MwLibApp> g_apps;   /* as view::G.apps */
int g_hover_btn = -1;   /* of a dialog or a menu */
std::unique_ptr<Dlg> g_dlg;
std::vector<Child> g_kids;

struct NewApp { appupdate::App app; appupdate::Found found; std::string path, why; };   /* path: where the new one is, to be added; else why not */
struct Update { std::atomic<int> state{0}, percent{0}, at{0}; MwUpdate u; std::string why; std::vector<NewApp> apps; std::vector<size_t> todo; bool self = false; };   /* 0 idle, 1 asking, 2 answered, 3 downloading, 4 done; todo: the apps ticked, at: which one; self: Scion too */
Update g_upd;
std::function<void()> g_upd_ok;   /* what the button of the updates page does */
struct Diag { std::atomic<int> state{0}; std::string report, app, path, id; diagnose::Result r; };   /* 0 idle, 1 running the app, 2 report ready */
Diag g_diag;

void ask(const std::string &t, std::vector<std::string> b, std::function<void(int)> done = nullptr, int def = 0, int cancel = -1) {
    g_dlg.reset(new Dlg{t, std::move(b), def, cancel, std::move(done)});
}
void note(const std::string &t) { ask(t, {T("OK")}, nullptr, 0, 0); }

void refresh(const std::string &select = "") {
    std::string keep = select.empty() && chosen() ? chosen()->id : select;
    std::vector<view::App> was = std::move(G.apps);
    g_apps = mw_lib_apps(); G.apps.clear(); G.sel = 0;
    for (auto &a : g_apps) {
        view::App v; v.id = a.id; v.name = a.name; v.version = a.version; v.fixes = diagnose::has_fixes(a.id);
#ifndef __aarch64__   /* (an ARM machine runs Apple Silicon programs only) */
        v.universal = mw_is_universal(mw_bundle_executable(a.path));
#endif
        if (!a.icon.empty() && !load_png(a.icon, v.icon)) v.icon = {};
        for (auto &w : was) if (w.id == v.id) v.arch = w.arch;
        v.color = tint(v.icon); if (a.id == keep) G.sel = (int)G.apps.size();
        G.apps.push_back(std::move(v));
    }
    if (!select.empty()) G.page = view::AN_APP;
}
MwLibApp *app() { return chosen() ? &g_apps[(size_t)G.sel] : nullptr; }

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
    if (!add_path(p) || !app()) return;
    MwLibApp a = *app();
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
void on_run() { if (app()) run_app(app()->path, chosen()->arch ? chosen()->arch == 1 ? "x86_64" : "arm64" : nullptr); }
void on_remove() {
    if (!app()) return;
    std::string id = app()->id, name = app()->name;
    ask(Tf(mw_lib_is_copy(app()->path) ? "Remove %s?\n\nScion's copy of the app is deleted. Its documents and settings stay."
                                                  : "Remove %s from your application menu?\n\nThe app itself stays in its folder.", {name}), {T("Remove"), T("Cancel")}, [id](int i) {
        if (i == 0) { mw_lib_remove(id); refresh(); }
    }, 1, 1);
}
void upd_page(const std::string &title, const std::string &text = "", const std::string &ok = "", const std::string &close = "") { G.page = view::NEW_VERSIONS; G.upd.title = title; G.upd.text = text; G.upd.ok = ok; G.upd.close = close; G.upd.percent = -1; G.upd.rows.clear(); g_upd_ok = nullptr; }
void on_update() {   /* only on the user's click: Scion and the apps. While it works, or with new versions listed, it shows how that is */
    G.page = view::NEW_VERSIONS; if (g_upd.state || !G.upd.rows.empty()) return;
    g_upd.state = 1; g_upd.apps.clear(); g_upd.todo.clear(); g_upd.self = false; g_upd.why.clear();
    for (auto &e : g_apps) { NewApp n; if (mw_lib_source(e.path, n.app)) g_upd.apps.push_back(n); }
    upd_page(T("Checking for updates..."));
    std::thread([] {
        std::vector<appupdate::App> apps; for (auto &n : g_upd.apps) apps.push_back(n.app);
        std::vector<appupdate::Found> found; std::thread t([&] { found = mw_apps_look(apps); });
        g_upd.u = mw_update_check(); t.join(); for (size_t i = 0; i < found.size(); i++) g_upd.apps[i].found = found[i];
        g_upd.state = 2;
    }).detach();
}
struct Getting { std::atomic<int> state{0}, percent{0}; std::string path, why; };   /* 0 idle, 1 on its way, 2 here */
Getting g_get;
void on_get(int i) {   /* an app of catalog.h: there it is opened, or else brought */
    const catalog::Item &o = catalog::all()[(size_t)i];
    for (int k = 0; k < (int)G.apps.size(); k++) if (G.apps[(size_t)k].id == o.id) { pick_app(k); run_app(g_apps[(size_t)k].path); return; }
    if (g_get.state) return;
    g_get.state = 1; g_get.percent = 0; G.getting = i; G.got = 0;
    std::thread([&o] { g_get.why = mw_app_fetch(catalog::app(o), catalog::found(o), [](int p) { g_get.percent = p; }, g_get.path); g_get.state = 2; }).detach();
}
void get_done() {
    std::string id; g_get.state = 0; G.getting = -1; if (g_get.why.empty()) g_get.why = mw_lib_add(g_get.path, id);
    if (g_get.why.empty()) refresh(id); else note(T("Scion could not add it:\n\n") + E(T(g_get.why.c_str())));
}
void open_releases() { SDL_OpenURL("https://github.com/inigo99/scion/releases/latest"); }
void update_start() {   /* the apps first, then Scion */
    g_upd.percent = 0; g_upd.at = 0; g_upd.state = 3; upd_page(T("Downloading...")); G.upd.percent = 0;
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
    G.page = view::NEW_VERSIONS;
    if (!g_upd.self || !g_upd.why.empty()) { upd_page(T(any ? "Updated" : "Nothing was updated"), said + (g_upd.why.empty() ? "" : (said.empty() ? "" : "\n\n") + T(g_upd.why.c_str())), "", T("Close")); return; }
    upd_page(T("Updated"), (said.empty() ? "" : said + "\n\n") + Tf("Scion is now %s. Apps that are open go on with the old one until you close them.\n\nOpen this window again with the new one?", {g_upd.u.version}), T("Open again"), T("Not now"));
    g_upd_ok = [] { if (const char *a = getenv("APPIMAGE")) { std::string p = a; execl(p.c_str(), p.c_str(), "library", (char *)nullptr); } G.page = view::AN_APP; };
}
void update_answer() {
    bool ended = g_upd.state == 4; g_upd.state = 0;
    if (ended) { update_done(); return; }
    const MwUpdate &u = g_upd.u; std::string unknown, lost, said; int current = 0; std::vector<Row> rows; std::vector<int> which;   /* -1: Scion */
    auto versions = [](const std::string &from, const std::string &to, const std::string &how) { return Tf("From %s to %s", {from, to}) + ", " + how; };
    if (u.newer && !u.url.empty()) { rows.push_back({"Scion", versions(SCION_VERSION, u.version, T("checked with GitHub")), true, true, ""}); which.push_back(-1); }
    for (size_t i = 0; i < g_upd.apps.size(); i++) {
        const NewApp &n = g_upd.apps[i]; auto to = [&](std::string &l) { l += (l.empty() ? "" : ", ") + n.app.name; };
        if (n.found.state == appupdate::CURRENT) current++; else if (n.found.state == appupdate::NO_SOURCE) to(unknown); else if (n.found.state == appupdate::UNREACHABLE) to(lost);
        else { rows.push_back({n.app.name, versions(n.app.version, n.found.version, T(appupdate::checked(n.found.how))), n.found.how == appupdate::SIGNED || n.found.how == appupdate::GITHUB, n.found.how != appupdate::REFUSED, n.app.id}); which.push_back((int)i); }
    }
    if (u.version.empty() && rows.empty() && !current) { upd_page(T("No answer"), T("Could not reach GitHub to look for a new version. Check your connection and try again."), "", T("Close")); return; }
    if (u.version.empty()) lost = "Scion" + (lost.empty() ? "" : ", " + lost);
    else if (!u.newer) said = Tf("Scion %s is up to date (the newest release is %s).", {SCION_VERSION, u.version});
    else if (u.url.empty()) said = Tf("Scion %s is out (you have %s).\n\nUpdate it the way you installed it (your package manager, or the download page).", {u.version, SCION_VERSION});
    auto line = [&](const std::string &t) { said += (said.empty() ? "" : "\n") + t; };
    if (current) line(Tf("Your apps that are up to date: %s.", {std::to_string(current)}));
    if (!lost.empty()) line(Tf("No answer about: %s.", {lost}));
    if (!unknown.empty()) line(Tf("These do not say where their updates are: %s.", {unknown}));
    if (rows.empty()) {
        bool page = u.newer && u.url.empty(); upd_page(T(page ? "New versions" : "Everything is up to date"), said, page ? T("Open the page") : "", T("Close"));
        if (page) g_upd_ok = [] { open_releases(); };
        return;
    }
    if (size_t p = said.find("\n\n"); p != std::string::npos) said.replace(p, 2, " ");   /* room for the rows */
    upd_page(T("New versions"), T("Your documents and settings stay, and the version of an app that you have is kept, to go back to it.") + (said.empty() ? "" : "\n" + said), T("Update"), T("Not now"));
    G.upd.rows = std::move(rows);
    g_upd_ok = [which] {
        for (size_t k = 0; k < which.size(); k++) if (const Row &r = G.upd.rows[k]; r.on && r.can) { if (which[k] < 0) g_upd.self = true; else g_upd.todo.push_back((size_t)which[k]); }
        if (g_upd.self || !g_upd.todo.empty()) update_start();
    };
}
void on_diagnose() { if (app()) report_app(app()->path); }
void report_app(const std::string &path) {   /* run the app for a while with the diagnosing switches on (scion diagnose) and show what it lacks */
    if (g_diag.state == 1) return;
    std::string name = path.substr(path.find_last_of('/') + 1), self = mw_self_exe();
    g_diag.id = ""; g_diag.path = path;
    for (auto &e : g_apps) if (e.path == path) { name = e.name; g_diag.id = e.id; }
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
                if (i == 0 && !diagnose::write_fixes(g_diag.id, g_diag.r).empty()) { run_app(g_diag.path); refresh(g_diag.id); }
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
    if (!app()) { on_report_system(); return; }
    ask(Tf("What do you want to report?\n\nIf %s does not work, Scion can run it for a few seconds and list what it is missing.", {app()->name}),
        {T("This app does not work"), T("Something else"), T("Cancel")}, [](int i) { if (i == 0) on_diagnose(); if (i == 1) on_report_system(); }, 0, 2);
}

/* the app's own menu: a right click on it, or the menu key */
void show_log(const std::string &path) {
    std::string l = mw_state_dir() + "/logs/" + slug(path.substr(path.find_last_of('/') + 1)) + ".log";
    if (access(l.c_str(), R_OK)) note(T("It has not been opened from Scion yet: there is no log.")); else SDL_OpenURL(("file://" + l).c_str());
}
void remove_fixes(const std::string &id) { remove(diagnose::fixes_path(id).c_str()); refresh(id); }
void app_menu(int x, int y) {
    if (!app()) return;
    MwLibApp a = *app();
    std::vector<std::string> items; std::vector<std::function<void()>> acts;
    auto add = [&](const char *t, std::function<void()> f) { items.push_back(T(t)); acts.push_back(std::move(f)); };
    add("Open", [a] { run_app(a.path); });
#ifndef __aarch64__   /* (an ARM machine runs Apple Silicon programs only) */
    if (mw_is_universal(mw_bundle_executable(a.path))) {
        add("Open the Intel version", [a] { run_app(a.path, "x86_64"); });
        add("Open the Apple Silicon version", [a] { run_app(a.path, "arm64"); });
    }
#endif
    if (diagnose::has_fixes(a.id)) add("Remove the fixes", [a] { remove_fixes(a.id); });
    add("Try with fixes...", [a] { report_app(a.path); });
    add(profile::glass_for(a.id) ? "Without the glass look" : "With the glass look", [a] { profile::set_glass(a.id, !profile::glass_for(a.id)); });
    add("Show its log", [a] { show_log(a.path); });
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

/* ------------------------------------------------------------------ dialogs and menus */
struct Btn { std::string label; int x, y, w, h; };
void dlg_geometry(int W, int H, int &x, int &y, int &w, int &h, std::vector<std::string> &lines) {
    int all = px_(24); for (auto &b : g_dlg->btn) all += std::max(px_(88), text_width(b, px_(14), true) + px_(32)) + px_(8);   /* its buttons fit, if the window lets them */
    w = std::min(W - px_(24), std::max(px_(460), all));
    lines = wrap(g_dlg->text, px_(14), w - px_(48));
    h = px_(48) + (int)lines.size() * px_(21) + (g_dlg->btn.empty() ? 0 : px_(64));
    x = (W - w) / 2; y = std::max(px_(12), (H - h) / 2);
}
std::vector<Btn> dlg_buttons(int W, int H) {
    std::vector<Btn> out; if (!g_dlg || g_dlg->btn.empty()) return out;
    if (g_dlg->mx >= 0) {   /* a menu: one item under the other, inside the window */
        int w = 0, bh = px_(32), n = (int)g_dlg->btn.size();
        for (auto &b : g_dlg->btn) w = std::max(w, text_width(b, px_(14)) + px_(32));
        int x = std::max(0, std::min(g_dlg->mx, W - w - px_(6))), y = std::max(0, std::min(g_dlg->my, H - n * bh - px_(6)));
        for (int i = 0; i < n; i++) out.push_back({g_dlg->btn[(size_t)i], x, y + i * bh, w, bh});
        return out;
    }
    int x, y, w, h; std::vector<std::string> l; dlg_geometry(W, H, x, y, w, h, l);
    int fs = px_(14), gap = px_(8), bh = px_(38), n = (int)g_dlg->btn.size(), tot = 0, nat[8];
    for (int i = 0; i < n && i < 8; i++) { nat[i] = std::max(px_(88), text_width(g_dlg->btn[i], fs, true) + px_(32)); tot += nat[i]; }
    tot += (n - 1) * gap;
    if (tot > w - px_(32)) { int k = (w - px_(32) - (n - 1) * gap); for (int i = 0; i < n; i++) nat[i] = nat[i] * k / (tot - (n - 1) * gap); tot = w - px_(32); }
    int bx = x + w - px_(16) - tot, by = y + h - px_(16) - bh;
    for (int i = 0; i < n && i < 8; i++) { out.push_back({g_dlg->btn[i], bx, by, nat[i], bh}); bx += nat[i] + gap; }
    return out;
}
bool inside(const Btn &b, int mx, int my) { return mx >= b.x && my >= b.y && mx < b.x + b.w && my < b.y + b.h; }
void button(Pic &pic, const Btn &b, bool hot, bool primary) {
    int fs = px_(14); std::string l = ellipsize(b.label, fs, b.w - px_(12), primary);
    if (GLASS) glass(pic, b.x, b.y, b.w, b.h, b.h / 2, primary ? (hot ? mix(C.primary, C.green, 0.45) : C.primary) : 0, hot && !primary);
    else pic.round(b.x, b.y, b.w, b.h, b.h / 2, primary ? (hot ? mix(C.primary, C.green, 0.45) : C.primary) : hot ? C.hover : C.bg, primary ? 0 : C.border);
    text(pic, b.x + (b.w - text_width(l, fs, primary)) / 2, b.y + b.h / 2, l, fs, primary ? C.on_primary : C.ink, primary);
}
void pane(Pic &pic, int x, int y, int w, int h, int r) {   /* of a menu or a question, over the window */
    if (GLASS) { pic.round(x, y, w, h, r, C.bg, 0, 150); glass(pic, x, y, w, h, r); } else pic.round(x, y, w, h, r, C.bg, C.border);
}
void draw_all(Pic &pic) {
    view::draw(pic); int W = pic.w, H = pic.h;
    if (g_dlg && g_dlg->mx >= 0) {
        auto db = dlg_buttons(W, H); if (db.empty()) return;
        pane(pic, db[0].x - px_(5), db[0].y - px_(5), db[0].w + px_(10), (int)db.size() * db[0].h + px_(10), px_(12));
        for (int i = 0; i < (int)db.size(); i++) {
            bool on = g_hover_btn >= 0 ? i == g_hover_btn : i == g_dlg->def;
            if (on) pic.round(db[i].x, db[i].y, db[i].w, db[i].h, px_(8), C.side, 0, GLASS ? 170 : 255);
            text(pic, db[i].x + px_(12), db[i].y + db[i].h / 2, db[i].label, px_(14), C.ink);
        }
    } else if (g_dlg) {
        for (size_t i = 0; i < (size_t)W * H; i++) { uint32_t &p = pic.px[i], r = (p >> 16 & 255) * 3 / 5, g = (p >> 8 & 255) * 3 / 5, b = (p & 255) * 3 / 5; p = 0xFF000000 | r << 16 | g << 8 | b; }
        int x, y, w, h; std::vector<std::string> lines; dlg_geometry(W, H, x, y, w, h, lines);
        pane(pic, x, y, w, h, px_(18));
        int ty = y + px_(34); for (auto &l : lines) { text(pic, x + px_(24), ty, l, px_(14), C.ink); ty += px_(21); }
        auto db = dlg_buttons(W, H);
        for (int i = 0; i < (int)db.size(); i++) button(pic, db[i], i == g_hover_btn, i == g_dlg->def);
    }
}

/* ------------------------------------------------------------------ the event loop */
void present(SDL_Window *win, Pic &pic) {
    SDL_Surface *s = SDL_GetWindowSurface(win); if (!s) return;
    if (s->w != pic.w || s->h != pic.h) pic.resize(s->w, s->h);
    draw_all(pic);
    SDL_ConvertPixels(pic.w, pic.h, SDL_PIXELFORMAT_ARGB8888, pic.px, pic.w * 4, s->format->format, s->pixels, s->pitch);
    SDL_UpdateWindowSurface(win);
}
void choose(int i) {   /* a dialog button */
    if (!g_dlg) return;
    auto done = std::move(g_dlg->done); g_dlg.reset();
    if (done) done(i);
}
void act(int a, int W, int H) {   /* a click on something of the window, or Enter with it focused */
    MwLibApp *e = app();
    if (a >= view::APP) { pick_app(a - view::APP); return; }
    if (a >= OFFER_) { on_get(a - OFFER_); return; }
    if (a >= ROW) { tick(a - ROW); return; }
    if (a >= ARCH && a <= ARCH_LAST) { if (chosen()) chosen()->arch = a - ARCH; return; }
    switch (a) {
    case OPEN: on_run(); break;
    case MORE: for (auto &h : hits(W, H)) if (h.act == MORE) { app_menu(h.x, h.y + h.h + px_(8)); break; } break;
    case FIX: if (e) { if (chosen()->fixes) remove_fixes(e->id); else report_app(e->path); } break;
    case LOG: if (e) show_log(e->path); break;
    case REPORT: on_report(); break;
    case GET: G.page = GET_APPS; break;
    case ADD: on_add(); break;
    case RUN_FILE: on_file(); break;
    case UPDATES: on_update(); break;
    case SETTINGS: G.page = SETTINGS_PAGE; break;
    case SET_GLASS: view::set_glass(); break;
    case UPD_OK: if (auto f = g_upd_ok) f(); break;
    case UPD_CLOSE: G.page = view::AN_APP; break;
    case COMPAT: SDL_OpenURL("https://github.com/inigo99/scion/blob/main/docs/compatibility.md"); break;
    }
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
    view::GLASS = profile::glass("*") == 1; if (mw_system_dark()) C = DARK;   /* ponytail: as it is when the window opens */
    refresh();
    std::string title = std::string("Scion ") + SCION_VERSION + T(" - your macOS apps");
    SDL_Window *win = SDL_CreateWindow(title.c_str(), SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, px_(1000), px_(640), SDL_WINDOW_RESIZABLE | (shot ? SDL_WINDOW_HIDDEN : 0));
    if (!win) { fprintf(stderr, "scion: cannot open a window (%s)\n", SDL_GetError()); SDL_Quit(); return 1; }
    SDL_SetWindowMinimumSize(win, px_(800), px_(460));
    Pic pic;
    if (shot) {
        if (!add.empty()) on_drop(add);
        int sw = 1000, sh = 640; if (const char *z = getenv("SCION_LIBRARY_SIZE")) sscanf(z, "%dx%d", &sw, &sh);
        pic.resize(px_(sw), px_(sh)); int rc = view::shot(pic, shot);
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
                case SDL_MOUSEWHEEL: {
                    int mx = 0; SDL_GetMouseState(&mx, nullptr);
                    if (!g_dlg) { (mx < geo(W, H).side ? G.top : G.page == GET_APPS ? G.get_top : G.upd.top) -= ev.wheel.y; dirty = true; }
                    break; }
                case SDL_MOUSEMOTION: {
                    int hb = -1, hot = g_dlg ? 0 : hit_at(W, H, ev.motion.x, ev.motion.y);
                    if (g_dlg) { auto bs = dlg_buttons(W, H); for (int i = 0; i < (int)bs.size(); i++) if (inside(bs[i], ev.motion.x, ev.motion.y)) hb = i; }
                    if (hb != g_hover_btn || hot != G.hover) { g_hover_btn = hb; G.hover = hot; dirty = true; }
                    break; }
                case SDL_MOUSEBUTTONDOWN:
                    if (g_dlg && g_dlg->mx >= 0) {   /* a menu: outside it, it closes */
                        auto bs = dlg_buttons(W, H); bool in = false;
                        for (int i = 0; i < (int)bs.size() && !in; i++) if (inside(bs[i], ev.button.x, ev.button.y)) { in = true; choose(i); }
                        if (!in) g_dlg.reset();
                        g_hover_btn = -1; dirty = true; break;
                    }
                    G.focus = 0;
                    if (ev.button.button == SDL_BUTTON_RIGHT && !g_dlg) {
                        int a = hit_at(W, H, ev.button.x, ev.button.y);
                        if (a >= view::APP) { act(a, W, H); app_menu(ev.button.x, ev.button.y); g_hover_btn = -1; dirty = true; }
                    }
                    if (ev.button.button != SDL_BUTTON_LEFT) break;
                    dirty = true;
                    if (g_dlg) {
                        auto bs = dlg_buttons(W, H);
                        for (int i = 0; i < (int)bs.size(); i++) if (inside(bs[i], ev.button.x, ev.button.y)) { choose(i); break; }
                    } else if (int a = hit_at(W, H, ev.button.x, ev.button.y)) {
                        act(a, W, H); if (a >= view::APP && ev.button.clicks >= 2) on_run();
                    }
                    break;
                case SDL_KEYDOWN: {
                    SDL_Keycode k = ev.key.keysym.sym; dirty = true;
                    if (g_dlg) {
                        int n = (int)g_dlg->btn.size();
                        if ((k == SDLK_RETURN || k == SDLK_KP_ENTER) && n) choose(g_dlg->def);
                        else if (k == SDLK_ESCAPE && g_dlg->cancel >= 0) choose(g_dlg->cancel);
                        else if (k == SDLK_ESCAPE && g_dlg->mx >= 0) g_dlg.reset();
                        else if (k == SDLK_UP && g_dlg->mx >= 0) { g_hover_btn = -1; g_dlg->def = (g_dlg->def + n - 1) % n; }
                        else if (k == SDLK_DOWN && g_dlg->mx >= 0) { g_hover_btn = -1; g_dlg->def = (g_dlg->def + 1) % n; }
                        else if ((k == SDLK_LEFT || k == SDLK_TAB) && n) g_dlg->def = (g_dlg->def + n - 1) % n;
                        else if (k == SDLK_RIGHT && n) g_dlg->def = (g_dlg->def + 1) % n;
                        break;
                    }
                    if ((ev.key.keysym.mod & KMOD_CTRL) && (k == SDLK_q || k == SDLK_w)) quit = true;
                    else if (k == SDLK_UP || k == SDLK_DOWN || k == SDLK_HOME || k == SDLK_END) {
                        G.focus = 0; pick_app(k == SDLK_HOME ? 0 : k == SDLK_END ? (int)G.apps.size() - 1 : G.sel + (k == SDLK_UP ? -1 : 1)); app_in_sight(H);
                    } else if (k == SDLK_TAB) {
                        auto hs = hits(W, H); int n = (int)hs.size(), d = ev.key.keysym.mod & KMOD_SHIFT ? n - 1 : 1, at = d == 1 ? -1 : 0;
                        for (int i = 0; i < n; i++) if (hs[(size_t)i].act == G.focus) at = i;
                        if (n) G.focus = hs[(size_t)((at + d) % n)].act;
                    } else if (k == SDLK_RETURN || k == SDLK_KP_ENTER || (k == SDLK_SPACE && G.focus)) act(G.focus ? G.focus : G.page == view::NEW_VERSIONS ? UPD_OK : OPEN, W, H);
                    else if (k == SDLK_ESCAPE) G.page = view::AN_APP;
                    else if (k == SDLK_DELETE && G.page == view::AN_APP) on_remove();
                    else if (k == SDLK_APPLICATION || k == SDLK_MENU || (k == SDLK_F10 && (ev.key.keysym.mod & KMOD_SHIFT))) act(MORE, W, H);
                    else if (k == SDLK_F5) refresh();
                    break; }
                }
            } while (SDL_PollEvent(&ev));
        }
        { bool had = (bool)g_dlg; reap(); if (!had && g_dlg) dirty = true; }
        if (g_upd.state == 2 || g_upd.state == 4) { update_answer(); dirty = true; }
        if (static int shown = -1; g_upd.state == 3 && shown != g_upd.at * 1000 + g_upd.percent) {
            int at = g_upd.at, p = g_upd.percent; shown = at * 1000 + p; G.upd.percent = p;
            if (at || g_upd.self) G.upd.title = at ? Tf("Downloading %s %s...", {g_upd.apps[(size_t)at - 1].app.name, g_upd.apps[(size_t)at - 1].found.version}) : Tf("Downloading Scion %s...", {g_upd.u.version});
            dirty = true;
        }
        if (g_get.state == 2) { get_done(); dirty = true; } else if (g_get.state == 1 && G.got != g_get.percent) { G.got = g_get.percent; dirty = true; }
        if (g_diag.state == 2) { diagnose_answer(); dirty = true; }
        if (dirty) { present(win, pic); dirty = false; }
    }
    SDL_DestroyWindow(win); SDL_Quit();
    return 0;
}
