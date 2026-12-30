/* profile.h — what the user and the project can tell Scion about an app without rebuilding anything.
 *
 * Before a program starts, `profile::apply` reads, in this order (the first to set a variable wins):
 *   <config>/profiles/<bundle id>.conf   the user's profile of this app
 *   <config>/shims.conf                  the user's shims for every program
 *   <scion>/profiles/<bundle id>.conf    profiles shipped with Scion (also <scion>/../share/scion/profiles/)
 * where <config> is $SCION_CONFIG_DIR, else %APPDATA%\scion on Windows and $XDG_CONFIG_HOME/scion (~/.config/scion) elsewhere.
 * <config>/glass says who gets the glass look: lines `<bundle id> 1` or `0`, and `* 1` for every app without one (`glass`, `set_glass`).
 * A file holds lines (blank lines and # comments are ignored):
 *   env SCION_NAME=value                 sets that variable unless the environment already has it (SCION_* only)
 *   shim -[Class selector] = value       what an Objective-C message nothing implements returns (the runtime reads these)
 *   plugin path/to/plugin.dylib          a library loaded before the program starts (relative to the file)
 * docs/shims.md and docs/plugins.md describe them. The shim and plugin lists reach the runtime and the loader in
 * SCION_SHIMS and SCION_PLUGINS, separated by '|'. */
#pragma once
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#ifdef _WIN32
#include <direct.h>
#else
#include <sys/stat.h>
#endif

namespace profile {

inline bool readable(const std::string &p) { FILE *f = fopen(p.c_str(), "rb"); if (f) fclose(f); return f != nullptr; }
inline std::string config_dir() {
    if (const char *c = getenv("SCION_CONFIG_DIR"); c && *c) return c;
#ifdef _WIN32
    const char *a = getenv("APPDATA"); return a && *a ? std::string(a) + "/scion" : "";
#else
    if (const char *x = getenv("XDG_CONFIG_HOME"); x && *x) return std::string(x) + "/scion";
    const char *h = getenv("HOME"); return h && *h ? std::string(h) + "/.config/scion" : "";
#endif
}
inline std::string safe_id(std::string s) {   /* the bundle id as a file name */
    for (char &c : s) if (!isalnum((unsigned char)c) && c != '.' && c != '-' && c != '_') c = '_';
    return s;
}
inline void set_default(const std::string &k, const std::string &v) {
    if (getenv(k.c_str())) return;
#ifdef _WIN32
    _putenv_s(k.c_str(), v.c_str());
#else
    setenv(k.c_str(), v.c_str(), 0);
#endif
}
inline void set_list(const char *name, const std::vector<std::string> &add) {
    std::string v = getenv(name) ? getenv(name) : "";
    for (auto &a : add) v += (v.empty() ? "" : "|") + a;
    if (v.empty()) return;
#ifdef _WIN32
    _putenv_s(name, v.c_str());
#else
    setenv(name, v.c_str(), 1);
#endif
}
inline bool absolute(const std::string &p) {
    return !p.empty() && (p[0] == '/' || p[0] == '\\' || (p.size() > 2 && p[1] == ':'));
}

/* reads one file: the env lines are applied, the shim file and the plugins are added to the lists */
inline void read_file(const std::string &path, std::vector<std::string> &shim_files, std::vector<std::string> &plugins) {
    FILE *f = fopen(path.c_str(), "rb");
    if (!f) return;
    std::string dir = path.substr(0, path.find_last_of("/\\") == std::string::npos ? 0 : path.find_last_of("/\\"));
    bool has_shim = false;
    char buf[2048];
    while (fgets(buf, sizeof buf, f)) {
        std::string l = buf;
        while (!l.empty() && (l.back() == '\n' || l.back() == '\r' || l.back() == ' ' || l.back() == '\t')) l.pop_back();
        size_t a = l.find_first_not_of(" \t");
        if (a == std::string::npos || l[a] == '#') continue;
        l = l.substr(a);
        auto word = [&](const char *w) { size_t n = strlen(w); return l.compare(0, n, w) == 0 && l.size() > n && (l[n] == ' ' || l[n] == '\t'); };
        auto rest = [&](size_t n) { size_t b = l.find_first_not_of(" \t", n); return b == std::string::npos ? std::string() : l.substr(b); };
        if (word("shim")) has_shim = true;
        else if (word("env")) {
            std::string kv = rest(3); size_t eq = kv.find('=');
            if (eq != std::string::npos && eq > 0 && kv.compare(0, 6, "SCION_") == 0) set_default(kv.substr(0, eq), kv.substr(eq + 1));
            else fprintf(stderr, "[scion] %s: only `env SCION_NAME=value` lines are allowed: %s\n", path.c_str(), l.c_str());
        } else if (word("plugin")) {
            std::string p = rest(6);
            plugins.push_back(absolute(p) || dir.empty() ? p : dir + "/" + p);
        } else fprintf(stderr, "[scion] %s: not understood: %s\n", path.c_str(), l.c_str());
    }
    fclose(f);
    if (has_shim) shim_files.push_back(path);
}

inline void make_dirs(const std::string &p) {   /* those that lead to the file p */
    for (size_t i = 1; i < p.size(); i++) if (p[i] == '/' || p[i] == '\\') {
#ifdef _WIN32
        _mkdir(p.substr(0, i).c_str());
#else
        mkdir(p.substr(0, i).c_str(), 0755);
#endif
    }
}
/* the glass look of an app (id) or of all ("*"): 1, 0, or -1 when nothing has been said of it */
inline int glass(const std::string &id) {
    int v = -1, n; char name[512]; FILE *f = fopen((config_dir() + "/glass").c_str(), "rb"); if (!f) return v;
    while (fscanf(f, "%511s %d", name, &n) == 2) if (id == name) v = n != 0;
    fclose(f); return v;
}
inline bool glass_for(const std::string &id) { int v = id.empty() ? -1 : glass(id); return (v < 0 ? glass("*") : v) == 1; }
inline bool set_glass(const std::string &id, bool on) {
    std::string all, path = config_dir() + "/glass"; int n; char name[512];
    if (FILE *f = fopen(path.c_str(), "rb")) { while (fscanf(f, "%511s %d", name, &n) == 2) if (id != name) all += std::string(name) + (n ? " 1\n" : " 0\n"); fclose(f); }
    if (id == "*" || on != (glass("*") == 1)) all += id + (on ? " 1\n" : " 0\n");   /* an app that is as all the others needs no line */
    make_dirs(path);
    FILE *f = fopen(path.c_str(), "wb"); if (!f) return false;
    bool ok = fwrite(all.data(), 1, all.size(), f) == all.size(); return fclose(f) == 0 && ok;
}

/* id: the bundle identifier of the program being run ("" for a plain executable); exe_dir: where scion lives */
inline void apply(const std::string &id, const std::string &exe_dir) {
    std::vector<std::string> files;
    std::string cfg = config_dir(), sid = safe_id(id);
    if (!id.empty() && !cfg.empty()) files.push_back(cfg + "/profiles/" + sid + ".conf");
    if (!cfg.empty()) files.push_back(cfg + "/shims.conf");
    if (!id.empty()) {
        files.push_back(exe_dir + "/profiles/" + sid + ".conf");
        files.push_back(exe_dir + "/../share/scion/profiles/" + sid + ".conf");
    }
    std::vector<std::string> shim_files, plugins;
    for (auto &f : files) if (readable(f)) {
        if (getenv("SCION_TRACE")) fprintf(stderr, "[scion] profile: %s\n", f.c_str());
        read_file(f, shim_files, plugins);
    }
    if (glass_for(id)) set_default("SCION_GLASS", "1");
    set_list("SCION_SHIMS", shim_files);
    set_list("SCION_PLUGINS", plugins);
}

}   // namespace profile
