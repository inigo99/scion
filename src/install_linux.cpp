/* install_linux.cpp — macOS apps as apps of a Linux desktop, for the native Linux host (install.cpp does Windows).
 *   scion install App.app      a .desktop entry (application menus, launchers) with the app's icon, and its document
 *                              types offered for the file types they name (freedesktop.org MIME), for the current user
 *   scion uninstall App.app    (or its bundle identifier) undoes it
 *   scion App.app [args]       runs the bundle's executable
 * Files: $XDG_DATA_HOME/applications/scion-<id>.desktop, $XDG_DATA_HOME/icons/hicolor/<n>x<n>/apps/scion-<id>.png and,
 * for extensions no installed MIME type knows, $XDG_DATA_HOME/mime/packages/scion-<id>.xml. */
#include "scion.h"
#include "mactools.h"
#include "bundle.h"
#include "makebundle.h"
#include "doctor.h"
#include "diagnose.h"
#include "unpack.h"
#include "appupdate.h"
#include "explain.h"
#if __has_include("version.h")
#include "version.h"
#endif
#ifndef SCION_VERSION
#define SCION_VERSION "dev"
#endif
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <dirent.h>
#include <algorithm>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <map>

static std::string g_bundle_path;   /* its App.app */
std::string g_bundle_id;   /* the bundle being run, if any */

static bool read_file(const std::string &p, std::string &out) {
    FILE *f = fopen(p.c_str(), "rb"); if (!f) return false;
    char b[65536]; size_t n; out.clear();
    while ((n = fread(b, 1, sizeof b, f)) > 0 && out.size() < (64u << 20)) out.append(b, n);
    fclose(f);
    return true;
}
static bool write_file(const std::string &p, const std::string &data) {
    FILE *f = fopen(p.c_str(), "wb"); if (!f) return false;
    bool ok = fwrite(data.data(), 1, data.size(), f) == data.size();
    return fclose(f) == 0 && ok;
}
static void mkdirs(const std::string &d) { for (size_t i = 1; i <= d.size(); i++) if (i == d.size() || d[i] == '/') mkdir(d.substr(0, i).c_str(), 0755); }
static bool exists(const std::string &p) { struct stat st; return !stat(p.c_str(), &st); }

/* Strict whitelist for CFBundleIdentifier: [A-Za-z0-9._-]+, no "..", no path separators or control chars */
static bool valid_bundle_id(const std::string &id) {
    if (id.empty() || id.size() > 256 || id.find("..") != std::string::npos) return false;
    for (unsigned char c : id) {
        if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '.' || c == '_' || c == '-'))
            return false;
    }
    return true;
}
static bool safe_rel_path(const std::string &rel) {
    if (rel.empty() || rel[0] == '/' || rel[0] == '\\') return false;
    for (unsigned char c : rel) if (c < 0x20 || c == 0x7f || c == '\\') return false;
    size_t p = 0;
    while (p < rel.size()) {
        size_t q = rel.find('/', p);
        if (q == std::string::npos) q = rel.size();
        if (q - p == 2 && rel[p] == '.' && rel[p + 1] == '.') return false;
        p = q + 1;
    }
    return true;
}
/* Resolve base_dir + "/" + rel and verify the canonical path stays strictly inside canonical base_dir */
static bool resolve_inside_dir(const std::string &base_dir, const std::string &rel, std::string &out) {
    if (!safe_rel_path(rel)) return false;
    char base_real[PATH_MAX], target_real[PATH_MAX];
    if (!realpath(base_dir.c_str(), base_real)) return false;
    std::string cand = std::string(base_real) + "/" + rel;
    if (!realpath(cand.c_str(), target_real)) return false;
    std::string br = base_real, tr = target_real;
    if (tr.size() <= br.size() || tr.compare(0, br.size(), br) != 0 || tr[br.size()] != '/') return false;
    out = tr;
    return true;
}
/* Strip CR, LF and control characters from .desktop values to prevent key injection */
static std::string desktop_sanitize(const std::string &s) {
    std::string r; r.reserve(s.size());
    for (unsigned char c : s) r += (c < 0x20 || c == 0x7f) ? ' ' : (char)c;
    return r;
}
static std::string xml_escape(const std::string &s) {
    std::string r; r.reserve(s.size());
    for (unsigned char c : s) {
        switch (c) {
        case '&': r += "&amp;"; break;
        case '<': r += "&lt;"; break;
        case '>': r += "&gt;"; break;
        case '"': r += "&quot;"; break;
        case '\'': r += "&apos;"; break;
        default: if (c >= 0x20 && c != 0x7f) r += (char)c; break;
        }
    }
    return r;
}

/* ======================================================================= the bundle */
struct App { std::string path; PVal info; std::string id, name, exe, version; };
static bool load_app(const std::string &arg, App &a) {
    char full[PATH_MAX];
    if (!realpath(arg.c_str(), full)) return false;
    a.path = full;
    std::string f;
    if (!read_file(a.path + "/Contents/Info.plist", f) || !parse_plist(f, a.info) || a.info.t != PVal::DICT) return false;
    std::string leaf = a.path.substr(a.path.find_last_of('/') + 1);
    if (leaf.size() > 4 && !strcasecmp(leaf.c_str() + leaf.size() - 4, ".app")) leaf.resize(leaf.size() - 4);
    a.id = a.info.str("CFBundleIdentifier"); if (a.id.empty()) a.id = leaf;
    a.name = a.info.str("CFBundleDisplayName"); if (a.name.empty()) a.name = a.info.str("CFBundleName"); if (a.name.empty()) a.name = leaf;
    a.exe = a.info.str("CFBundleExecutable"); if (a.exe.empty()) a.exe = leaf;
    a.version = a.info.str("CFBundleShortVersionString");
    return true;
}
/* scion App.app: the executable to run */
std::string mw_bundle_executable(const std::string &arg) {
    std::string a0 = arg; while (a0.size() > 1 && a0.back() == '/') a0.pop_back();
    if (a0.size() < 4 || strcasecmp(a0.c_str() + a0.size() - 4, ".app")) return "";
    App a;
    if (!load_app(a0, a)) return "";
    std::string exe;
    if (!resolve_inside_dir(a.path + "/Contents/MacOS", a.exe, exe) || !exists(exe)) return "";
    g_bundle_id = valid_bundle_id(a.id) ? a.id : ""; g_bundle_path = a.path;
    return exe;
}

/* ======================================================================= freedesktop.org */
/* inside a Flatpak, XDG_DATA_HOME is the sandbox's own: the menus are the desktop's, in ~/.local/share */
static bool in_flatpak() { return getenv("FLATPAK_ID") && *getenv("FLATPAK_ID"); }
static std::string data_home() {
    if (const char *x = getenv("XDG_DATA_HOME"); x && *x && !in_flatpak()) return x;
    const char *h = getenv("HOME");
    return std::string(h ? h : "/tmp") + "/.local/share";
}
static std::string safe_id(std::string s) { for (char &c : s) if (!isalnum((unsigned char)c) && c != '.' && c != '-' && c != '_') c = '_'; return s; }
static std::string desktop_path(const std::string &id) { return data_home() + "/applications/scion-" + safe_id(id) + ".desktop"; }
/* the program menu entries start: inside an AppImage, the AppImage itself (its mount goes away when it ends) */
static std::string exe_path() {
    if (const char *ai = getenv("APPIMAGE")) return ai;
    char b[PATH_MAX]; ssize_t n = readlink("/proc/self/exe", b, sizeof b - 1); return n > 0 ? std::string(b, (size_t)n) : "scion";
}
/* a value in a .desktop Exec line: quoted, with ", `, $ and \ escaped and control chars stripped */
static std::string exec_arg(const std::string &s) {
    std::string r = "\"";
    for (unsigned char uc : s) {
        if (uc < 0x20 || uc == 0x7f) continue;
        char c = (char)uc;
        if (c == '"' || c == '`' || c == '$' || c == '\\') r += '\\';
        if (c == '%') r += '%';
        r += c;
    }
    return r + "\"";
}
/* an Exec line: in a Flatpak, `flatpak run` on the desktop's side */
static std::string exec_line(const std::string &app) {   /* (`open`: once only, ui_linux.cpp's mw_open_running; %U: files and URLs) */
    if (in_flatpak()) return "flatpak run " + std::string(getenv("FLATPAK_ID")) + " open " + exec_arg(app) + " %U";
    return exec_arg(exe_path()) + " open " + exec_arg(app) + " %U";
}
/* opening at login: an entry of the desktop's autostart folder */
static std::string autostart_path(const std::string &id) {
    const char *x = getenv("XDG_CONFIG_HOME"), *h = getenv("HOME");
    return (x && *x ? std::string(x) : std::string(h ? h : "/tmp") + "/.config") + "/autostart/scion-" + safe_id(id) + ".desktop";
}
static bool write_autostart(const App &a) {
    std::string f = autostart_path(a.id), ex = exec_line(a.path); ex.resize(ex.size() - 3);   /* no " %U" */
    mkdirs(f.substr(0, f.find_last_of('/')));
    return write_file(f, "[Desktop Entry]\nType=Application\nName=" + desktop_sanitize(a.name) + "\nExec=" + ex + "\nTerminal=false\nX-Scion-Bundle=" + a.id + "\n");
}
int mw_login_item(int op) {
    if (g_bundle_id.empty() || g_bundle_path.empty() || in_flatpak()) return -1;   /* ponytail: a Flatpak has to ask the Background portal */
    std::string f = autostart_path(g_bundle_id), path = g_bundle_path; char *full = realpath(path.c_str(), nullptr); if (full) { path = full; free(full); }
    if (op == 1) {
        App a; if (!load_app(path, a)) a.path = path;
        a.id = g_bundle_id; if (!write_autostart(a)) return -1;
    } else if (op == 2) unlink(f.c_str());
    return exists(f) ? 1 : 0;
}
/* Execute helper tool directly via fork/execvp without invoking a shell */
static void run_quiet(const std::vector<std::string> &args) {
    if (args.empty()) return;
    pid_t pid = fork();
    if (pid < 0) return;
    if (pid == 0) {
        int fd = open("/dev/null", O_RDWR);
        if (fd >= 0) { dup2(fd, 0); dup2(fd, 1); dup2(fd, 2); if (fd > 2) close(fd); }
        std::vector<char *> argv;
        argv.reserve(args.size() + 1);
        for (const auto &s : args) argv.push_back(const_cast<char *>(s.c_str()));
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        _exit(127);
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
}

/* extension -> MIME type, from the shared MIME database's globs (system and user) */
static std::map<std::string, std::string> known_globs() {
    std::map<std::string, std::string> m;
    for (std::string f : {std::string("/usr/share/mime/globs2"), std::string("/usr/local/share/mime/globs2"), data_home() + "/mime/globs2"}) {
        std::string s; if (!read_file(f, s)) continue;
        size_t p = 0;
        while (p < s.size()) {   /* weight:type:glob */
            size_t e = s.find('\n', p); if (e == std::string::npos) e = s.size();
            std::string line = s.substr(p, e - p); p = e + 1;
            size_t a = line.find(':'), b = a == std::string::npos ? a : line.find(':', a + 1);
            if (line.empty() || line[0] == '#' || b == std::string::npos) continue;
            std::string type = line.substr(a + 1, b - a - 1), glob = line.substr(b + 1);
            if (size_t c = glob.find(':'); c != std::string::npos) glob.resize(c);
            if (glob.rfind("*.", 0) == 0 && glob.find_first_of("*?[", 2) == std::string::npos) {
                std::string ext = glob.substr(2); for (char &c : ext) c = (char)tolower((unsigned char)c);
                m.emplace(ext, type);
            }
        }
    }
    return m;
}
static std::vector<std::string> document_extensions(const App &a) {
    std::vector<std::string> out;
    const PVal *types = a.info.get("CFBundleDocumentTypes");
    if (!types || types->t != PVal::ARR) return out;
    for (auto &t : types->a) {
        const PVal *exts = t.get("CFBundleTypeExtensions");
        if (!exts || exts->t != PVal::ARR) continue;
        for (auto &e : exts->a) {
            if (e.t != PVal::STR || e.s.empty() || e.s == "*") continue;
            bool ok = true;
            for (unsigned char c : e.s) if (!isalnum(c) && c != '-' && c != '_' && c != '+') { ok = false; break; }
            if (!ok) continue;
            std::string x = e.s; for (char &c : x) c = (char)tolower((unsigned char)c);
            if (std::find(out.begin(), out.end(), x) == out.end()) out.push_back(x);
        }
    }
    return out;
}
static std::string desktop_value(const std::string &file, const char *key) {
    std::string s; if (!read_file(file, s)) return "";
    std::string k = std::string("\n") + key + "=";
    size_t p = s.find(k); if (p == std::string::npos) return "";
    p += k.size(); return s.substr(p, s.find('\n', p) - p);
}

static std::string apps_dir() { return data_home() + "/scion-apps"; }
/* scion Foo.dmg / Foo.zip / Foo.pkg: unpacked once into $XDG_DATA_HOME/scion-apps/<name>-<fingerprint> (unpack.h), and the first
 * App.app inside is what runs; all of them in *all. 0 when path is not an archive, 1 with app set, -1 with err set. */
int mw_unpack_archive(const std::string &path, std::string &app, std::string &err, std::vector<std::string> *all) {
    std::vector<std::string> apps;
    int u = unpack::open_archive(path, apps_dir(), apps, err);
    if (u > 0) { app = apps[0]; if (all) *all = apps; }
    return u;
}

static int install(const std::string &arg) {
    {   /* a .dmg, .zip or .pkg: the app inside, unpacked into Scion's data folder */
        std::string app, err; int u = mw_unpack_archive(arg, app, err);
        if (u < 0) { fprintf(stderr, "scion: %s\n", err.c_str()); return 1; }
        if (u > 0) return install(app);
    }
    App a;
    if (!load_app(arg, a)) { fprintf(stderr, "scion: %s is not a macOS app (Contents/Info.plist is missing)\n", arg.c_str()); return 1; }
    if (!valid_bundle_id(a.id)) { fprintf(stderr, "scion: invalid CFBundleIdentifier: %s\n", desktop_sanitize(a.id).c_str()); return 1; }
    std::string exe;
    if (!resolve_inside_dir(a.path + "/Contents/MacOS", a.exe, exe) || !exists(exe)) {
        fprintf(stderr, "scion: invalid or missing executable Contents/MacOS/%s\n", desktop_sanitize(a.exe).c_str()); return 1;
    }
    std::string id = a.id, home = data_home();
    /* icon: every PNG of the .icns, into the hicolor theme */
    std::vector<std::string> icons;
    std::string iname = a.info.str("CFBundleIconFile"); if (iname.empty()) iname = a.info.str("CFBundleIconName");
    if (!iname.empty()) {
        if (iname.size() < 5 || strcasecmp(iname.c_str() + iname.size() - 5, ".icns")) iname += ".icns";
        std::string icon_path, icns;
        if (resolve_inside_dir(a.path + "/Contents/Resources", iname, icon_path) && read_file(icon_path, icns))
            for (auto &i : icns_pngs(icns)) {
                std::string dir = home + "/icons/hicolor/" + std::to_string(i.w) + "x" + std::to_string(i.w) + "/apps";
                mkdirs(dir);
                if (write_file(dir + "/scion-" + id + ".png", i.png)) icons.push_back(dir + "/scion-" + id + ".png");
            }
    }
    /* document types: known MIME types for their extensions, new ones (in a package of the app's) for the rest */
    std::vector<std::string> exts = document_extensions(a), mimes;
    std::map<std::string, std::string> known = known_globs();
    std::string pkg;
    for (auto &e : exts) {
        auto it = known.find(e);
        std::string m = it != known.end() ? desktop_sanitize(it->second) : "application/x-scion-" + id + "-" + e;
        if (it == known.end())
            pkg += "  <mime-type type=\"" + xml_escape(m) + "\">\n    <comment>" + xml_escape(a.name) + " document (." + xml_escape(e) + ")</comment>\n    <glob pattern=\"*." + xml_escape(e) + "\"/>\n  </mime-type>\n";
        if (std::find(mimes.begin(), mimes.end(), m) == mimes.end()) mimes.push_back(m);
    }
    for (auto &u : url_schemes(a.info)) mimes.push_back("x-scheme-handler/" + u);
    std::string pkgfile = home + "/mime/packages/scion-" + id + ".xml";
    if (!pkg.empty()) {
        mkdirs(home + "/mime/packages");
        write_file(pkgfile, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<mime-info xmlns=\"http://www.freedesktop.org/standards/shared-mime-info\">\n" + pkg + "</mime-info>\n");
        run_quiet({"update-mime-database", home + "/mime"});
    }
    /* the .desktop entry */
    std::string sname = desktop_sanitize(a.name);
    std::string spath = desktop_sanitize(a.path);
    std::string sparent = desktop_sanitize(a.path.substr(0, a.path.find_last_of('/')));
    std::string desk = "[Desktop Entry]\nType=Application\nName=" + sname + "\nComment=macOS app, run by Scion\n"
                       "Exec=" + exec_line(a.path) + "\n"
                       "Path=" + sparent + "\nTerminal=false\nCategories=Utility;\n";
    if (!icons.empty()) desk += "Icon=scion-" + id + "\n";
    if (!mimes.empty()) { desk += "MimeType="; for (auto &m : mimes) desk += desktop_sanitize(m) + ";"; desk += "\n"; }
    desk += "X-Scion-Bundle=" + id + "\nX-Scion-Path=" + spath + "\n";
    if (!a.version.empty()) desk += "X-Scion-Version=" + desktop_sanitize(a.version) + "\n";
    mkdirs(home + "/applications");
    /* the version before stays, to go back to it (installing it does); the one before that goes */
    std::string df = desktop_path(id), was = desktop_value(df, "X-Scion-Path"), previous = desktop_value(df, "X-Scion-Previous"), old = unpack::own_folder(previous, apps_dir());
    if (App b; was != spath && load_app(was, b)) previous = was;
    if (previous == spath) previous = "";
    if (old == unpack::own_folder(a.path, apps_dir()) || old == unpack::own_folder(previous, apps_dir())) old = "";
    if (!previous.empty()) desk += "X-Scion-Previous=" + previous + "\n";
    if (!write_file(df, desk)) { fprintf(stderr, "scion: could not write %s\n", df.c_str()); return 1; }
    chmod(df.c_str(), 0755);
    unpack::drop_folder(old); if (exists(autostart_path(id))) write_autostart(a);
    run_quiet({"update-desktop-database", home + "/applications"});
    run_quiet({"gtk-update-icon-cache", "-q", "-t", home + "/icons/hicolor"});
    printf("%s installed (%s)\n  menu entry: %s\n  icon: %s\n", sname.c_str(), id.c_str(), df.c_str(),
           icons.empty() ? "(no .icns with PNG images)" : ("scion-" + id + " (" + std::to_string(icons.size()) + " sizes)").c_str());
    if (!exts.empty()) { printf("  opens: "); for (auto &e : exts) printf(".%s ", e.c_str()); printf("\n"); }
    return 0;
}
static int uninstall(const std::string &arg) {
    std::string id = arg;
    App a; if (load_app(arg, a)) id = a.id;
    if (!valid_bundle_id(id)) { fprintf(stderr, "scion: invalid CFBundleIdentifier: %s\n", desktop_sanitize(id).c_str()); return 1; }
    std::string df = desktop_path(id), home = data_home();
    if (!exists(df) || desktop_value(df, "X-Scion-Bundle").empty()) { fprintf(stderr, "scion: %s is not installed\n", id.c_str()); return 1; }
    std::string own = unpack::own_folder(desktop_value(df, "X-Scion-Path"), apps_dir());
    unpack::drop_folder(unpack::own_folder(desktop_value(df, "X-Scion-Previous"), apps_dir()));
    unlink(df.c_str()); unlink(autostart_path(id).c_str()); unpack::drop_folder(own);
    for (int s : {16, 24, 32, 48, 64, 128, 256, 512, 1024}) {
        std::string p = home + "/icons/hicolor/" + std::to_string(s) + "x" + std::to_string(s) + "/apps/scion-" + id + ".png";
        unlink(p.c_str());
    }
    std::string pkg = home + "/mime/packages/scion-" + id + ".xml";
    if (exists(pkg)) { unlink(pkg.c_str()); run_quiet({"update-mime-database", home + "/mime"}); }
    run_quiet({"update-desktop-database", home + "/applications"});
    run_quiet({"gtk-update-icon-cache", "-q", "-t", home + "/icons/hicolor"});
    printf("%s uninstalled (%s)\n", id.c_str(), own.empty() ? "the app itself stays in its folder" : "with Scion's copy of it");
    return 0;
}

/* the icon of an installed app, a PNG of the hicolor theme the entry names: the smallest one from 256 up, or else the largest */
static std::string theme_icon(const std::string &name) {
    if (name.empty()) return "";
    for (int sz : {256, 512, 1024, 128, 64, 48, 32, 24, 16}) {
        std::string p = data_home() + "/icons/hicolor/" + std::to_string(sz) + "x" + std::to_string(sz) + "/apps/" + name + ".png";
        if (exists(p)) return p;
    }
    return "";
}
/* the apps `scion install` made entries for, by name */
std::vector<MwLibApp> mw_lib_apps() {
    std::string dir = data_home() + "/applications";
    std::vector<MwLibApp> out;
    if (DIR *d = opendir(dir.c_str())) {
        while (dirent *e = readdir(d)) {
            std::string f = dir + "/" + e->d_name, id = desktop_value(f, "X-Scion-Bundle");
            if (id.empty()) continue;
            MwLibApp a; a.id = id; a.name = desktop_value(f, "Name"); if (a.name.empty()) a.name = id;
            a.path = desktop_value(f, "X-Scion-Path"); a.version = desktop_value(f, "X-Scion-Version");
            if (App b; load_app(desktop_value(f, "X-Scion-Previous"), b)) { a.previous = b.path; a.previous_version = b.version; }
            a.icon = theme_icon(desktop_value(f, "Icon"));
            out.push_back(a);
        }
        closedir(d);
    }
    std::sort(out.begin(), out.end(), [](const MwLibApp &x, const MwLibApp &y) {
        int c = strcasecmp(x.name.c_str(), y.name.c_str()); return c ? c < 0 : x.id < y.id; });
    return out;
}
/* scion library --list: "Name (bundle id)" per line (the window is library_linux.cpp) */
static int library_list() {
    for (auto &a : mw_lib_apps()) printf("%s (%s)\n", a.name.c_str(), a.id.c_str());
    return 0;
}
std::vector<std::string> mw_lib_split(const std::vector<std::string> &all) { return unpack::split(all, apps_dir()); }
std::string mw_lib_add(const std::string &path, std::string &id) {
    App a; std::string copy;
    if (!load_app(path, a)) return mw_why_not(path);
    if (valid_bundle_id(a.id) && unpack::own_folder(a.path, apps_dir()).empty() && !unpack::keep_copy(a.path, apps_dir(), a.id, copy)) copy.clear();
    if (install(copy.empty() ? path : copy)) return mw_why_not(path);
    id = a.id;
    return "";
}
bool mw_lib_source(const std::string &path, appupdate::App &s, std::string *minimum) {
    App a; if (!load_app(path, a)) return false;
    s = {a.id, a.name, a.version, a.info.str("CFBundleVersion"), a.info.str("SUFeedURL"), a.info.str("SUPublicEDKey")};
    if (minimum) *minimum = a.info.str("LSMinimumSystemVersion");
    return true;
}
void mw_lib_remove(const std::string &id) { uninstall(id); }
void mw_lib_drop(const std::string &path) {
    std::string own = unpack::own_folder(path, apps_dir());
    for (auto &a : mw_lib_apps()) if (own == unpack::own_folder(a.path, apps_dir()) || own == unpack::own_folder(a.previous, apps_dir())) return;
    unpack::drop_folder(own);
}
bool mw_lib_is_copy(const std::string &path) { return !unpack::own_folder(path, apps_dir()).empty(); }
std::string mw_self_exe() { return exe_path(); }
std::string mw_state_dir() {
    if (const char *x = getenv("XDG_STATE_HOME"); x && *x && !in_flatpak()) return std::string(x) + "/scion";
    const char *h = getenv("HOME");
    return std::string(h ? h : "/tmp") + "/.local/state/scion";
}

/* scion report: what a bug report needs (version, the checks of doctor, the installed apps), in a file */
/* returns the path of the report, "" if it could not be written */
std::string mw_report_file() {
    const char *t = getenv("TMPDIR"); std::string path = std::string(t && *t ? t : "/tmp") + "/scion-report.txt";
    char self[PATH_MAX]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); self[n > 0 ? n : 0] = 0;
    std::string s = self, dir = s.substr(0, s.find_last_of('/'));
    fflush(stdout);
    int saved = dup(1);
    if (!freopen(path.c_str(), "w", stdout)) { dup2(saved, 1); close(saved); return ""; }
    printf("Scion %s\n\n", SCION_VERSION);
    doctor::run(dir);
    printf("\n== Installed apps\n");
    library_list();
    fflush(stdout); dup2(saved, 1); close(saved);
    return path;
}
static int report() {
    std::string path = mw_report_file();
    if (path.empty()) { fprintf(stderr, "scion: could not write the report\n"); return 1; }
    printf("Report saved as %s. It includes folder paths (and your user name): read it before you post it.\n", path.c_str());
    return 0;
}

/* scion install|uninstall ...: handled before any guest is loaded */
/* ui_linux.cpp asks with a dialog and library_linux.cpp has the window; hosts without them (Android) have none */
__attribute__((weak)) std::string mw_choose_app() { return ""; }
__attribute__((weak)) int mw_library_window(const std::string &) { return -1; }
__attribute__((weak)) int mw_update_command() { fprintf(stderr, "scion: this copy of Scion cannot update itself\n"); return 1; }
__attribute__((weak)) int mw_apps_command(int, char **) { return mw_update_command(); }
__attribute__((weak)) int mw_get_command(int, char **) { return mw_update_command(); }
__attribute__((weak)) bool mw_open_running(const std::string &, const std::string &) { return false; }
bool mw_subcommand_linux(int argc, char **argv, int *rc) {
    if (!strcmp(argv[1], "doctor")) {   /* what Scion needs on this machine */
        char self[PATH_MAX]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); self[n > 0 ? n : 0] = 0;
        std::string s = self;
        *rc = doctor::run(s.substr(0, s.find_last_of('/')));
        return true;
    }
    if (!strcmp(argv[1], "open")) {   /* the desktop launcher: the app given, or one chosen in a dialog */
        if (argc > 2 && unpack::is_archive(argv[2]) && mw_library_window(argv[2]) >= 0) { *rc = 0; return true; }   /* a .dmg from the file manager: added, and opened */
        if (argc < 3 && mw_library_window() >= 0) { *rc = 0; return true; }   /* the menu entry: the window of apps */
        std::string app = argc > 2 ? argv[2] : mw_choose_app();
        if (app.empty()) { *rc = 0; return true; }
        char self[PATH_MAX]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); self[n > 0 ? n : 0] = 0;
        setenv("SCION_OPEN", "1", 1);
        std::vector<char *> args = {argv[0], (char *)app.c_str()};
        for (int i = 3; i < argc; i++) args.push_back(argv[i]);
        args.push_back(nullptr);
        execv(self, args.data());
        perror("scion"); *rc = 1; return true;
    }
    if (!strcmp(argv[1], "mac-tool")) {   /* a program of macOS, as an app starts it (mactools.h) */
        *rc = mactools::run(std::vector<std::string>(argv + 2, argv + argc), [](const std::string &what, const std::string &app) {
            if (what.find("://") == std::string::npos && what.compare(0, 7, "mailto:") && !what.empty() && access(what.c_str(), F_OK)) return false;
            pid_t p = fork(); if (p) return p > 0;
            setsid(); int n = open("/dev/null", O_RDWR); for (int i = 0; i < 3; i++) dup2(n, i);
            if (app.empty()) execlp("xdg-open", "xdg-open", what.c_str(), (char *)nullptr);
            else execl("/proc/self/exe", "scion", app.c_str(), what.empty() ? (char *)nullptr : what.c_str(), (char *)nullptr);
            _exit(127);
        });
        return true;
    }
    if (!strcmp(argv[1], "report")) { *rc = report(); return true; }
    if (!strcmp(argv[1], "diagnose")) {   /* run an app a while and list what it is missing (diagnose.h) */
        char self[PATH_MAX]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); self[n > 0 ? n : 0] = 0;
        *rc = diagnose::main_cmd(self, argc - 2, argv + 2); return true;
    }
    if (!strcmp(argv[1], "get")) { *rc = mw_get_command(argc - 2, argv + 2); return true; }
    if (!strcmp(argv[1], "update")) { *rc = argc > 2 && !strcmp(argv[2], "apps") ? mw_apps_command(argc - 3, argv + 3) : mw_update_command(); return true; }
    if (!strcmp(argv[1], "version") || !strcmp(argv[1], "--version")) { printf("scion %s\n", SCION_VERSION); *rc = 0; return true; }
    if (!strcmp(argv[1], "library")) {
        if (argc > 2 && !strcmp(argv[2], "--list")) { *rc = library_list(); return true; }
        *rc = mw_library_window(argc > 3 && !strcmp(argv[2], "--add") ? argv[3] : "");
        if (*rc < 0) { fprintf(stderr, "scion: this build has no window of apps; \"scion library --list\" prints them\n"); *rc = 1; }
        return true;
    }
    if (!strcmp(argv[1], "bundle")) { *rc = mw_make_bundle(std::vector<std::string>(argv + 2, argv + argc)); return true; }
    bool ins = !strcmp(argv[1], "install"), des = !strcmp(argv[1], "uninstall");
    if (!ins && !des) return false;
    if (argc < 3) { fprintf(stderr, "usage: scion %s <App.app>%s\n", ins ? "install" : "uninstall", ins ? "" : " | <bundle id>"); *rc = 2; return true; }
    *rc = ins ? install(argv[2]) : uninstall(argv[2]);
    return true;
}
