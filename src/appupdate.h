/* appupdate.h — newer versions of the Mac apps in Scion's window, from where their authors publish them. Only when the user asks.
 * An app says where: its Info.plist has the address of its appcast (Sparkle's list of versions, SUFeedURL). For a few that keep it
 * in their code or have none, homes() has their GitHub repository. What arrives is checked against the author's signature when the
 * app carries the key (SUPublicEDKey), or against the SHA-256 GitHub has of the file; with neither, the user is told.
 * The caller brings `get` (update.h) and unpacks, checks and installs what download() wrote. */
#pragma once
#include <mutex>
#include <thread>
#include <vector>
#include "ed25519.h"
#include "update.h"

namespace appupdate {
struct App { std::string id, name, version, build, feed, key; };   /* CFBundleIdentifier, the name, CFBundleShortVersionString, CFBundleVersion, SUFeedURL, SUPublicEDKey */
enum State { NO_SOURCE, UNREACHABLE, CURRENT, NEWER };
enum How { NOTHING, GITHUB, SIGNED, REFUSED };   /* what the file is checked against; REFUSED: the app's author signs, and this file has no signature */
struct Found { State state = NO_SOURCE; How how = NOTHING; std::string version, url, signature, sha256; uint64_t size = 0; };
static const char MACOS[] = "14.6";   /* what Scion says it is */

inline const char *home(const std::string &id) {   /* apps without SUFeedURL: owner/repository */
    static const char *const homes[][2] = {{"info.marcel-dierkes.KeepingYouAwake", "newmarcel/KeepingYouAwake"}, {"com.gaosun.eul", "gao-sun/eul"}, {"com.puremac.app", "momenbasel/PureMac"}};
    for (auto &h : homes) if (id == h[0]) return h[1];
    return nullptr;
}
/* https only; tests: https://host/path is <their server>/host/path */
inline std::string address(std::string url) {
    if (!url.compare(0, 7, "http://")) url = "https://" + url.substr(7);
    if (url.compare(0, 8, "https://") || url.find_first_of(" \"\\\r\n\t") != std::string::npos) return "";
    std::string s = update::server(); return s.empty() ? url : s + "/" + url.substr(8);
}
inline bool text(const update::Get &get, const std::string &url, std::string &out, size_t most) {
    std::string a = address(url); out.clear(); bool all = true;
    return !a.empty() && get(a, [&](const char *p, size_t n) { out.append(p, n); return all = out.size() <= most; }) && all;
}
inline std::string digits(const std::string &v) {   /* "v2.0.1-beta" -> "2.0.1" */
    size_t a = v.find_first_of("0123456789"); if (a == std::string::npos) return "";
    size_t b = v.find_first_not_of("0123456789.", a); std::string r = v.substr(a, b == std::string::npos ? b : b - a); while (!r.empty() && r.back() == '.') r.pop_back(); return r;
}
inline bool newer(const std::string &a, const std::string &b) { std::string x = digits(a), y = digits(b); return !x.empty() && !y.empty() && update::newer(x, y); }
inline bool runs(const std::string &minimum) { return !newer(minimum, MACOS); }
inline bool archive(std::string f) {
    for (char &c : f) c = (char)tolower((unsigned char)c);
    f = f.substr(0, f.find_first_of("?#")); for (const char *e : {".dmg", ".zip", ".pkg"}) if (f.size() > 4 && !f.compare(f.size() - 4, 4, e)) return true;
    return false;
}
inline std::string leaf(std::string url) {   /* the file's name, for the disk */
    url = url.substr(0, url.find_first_of("?#")); std::string f = url.substr(url.find_last_of('/') + 1);
    for (char &c : f) if (!isalnum((unsigned char)c) && c != '.' && c != '-' && c != '_') c = '_';
    return f.size() > 60 ? f.substr(f.size() - 60) : f;
}

/* ---- XML, as far as appcasts go: the first <name ...>text</name> in s, and an attribute of a tag */
inline std::string plain(std::string s) {
    if (size_t a = s.find("<![CDATA["); a != std::string::npos) if (size_t b = s.find("]]>", a); b != std::string::npos) s = s.substr(a + 9, b - a - 9);
    for (auto &e : {std::pair<const char *, const char *>{"&lt;", "<"}, {"&gt;", ">"}, {"&quot;", "\""}, {"&#38;", "&"}, {"&amp;", "&"}}) for (size_t p = 0; (p = s.find(e.first, p)) != std::string::npos; p++) s.replace(p, strlen(e.first), e.second);
    size_t a = s.find_first_not_of(" \t\r\n"), b = s.find_last_not_of(" \t\r\n"); return a == std::string::npos ? "" : s.substr(a, b - a + 1);
}
inline size_t tag(const std::string &s, const std::string &name, size_t p) {   /* where "<name" starts, "<names" not */
    while ((p = s.find("<" + name, p)) != std::string::npos) { size_t e = p + 1 + name.size(); if (e < s.size() && strchr(" \t\r\n/>", s[e])) return p; p = e; }
    return p;
}
inline std::string element(const std::string &s, const std::string &name) {
    size_t p = tag(s, name, 0), a = p == std::string::npos ? p : s.find('>', p), b = a == std::string::npos ? a : s.find("</" + name, a);
    return b == std::string::npos || s[a - 1] == '/' ? "" : plain(s.substr(a + 1, b - a - 1));
}
inline std::string attribute(const std::string &t, const std::string &name) {
    for (size_t p = 0; (p = t.find(name, p)) != std::string::npos; p += name.size()) {
        size_t q = p + name.size(); if (!p || !isspace((unsigned char)t[p - 1])) continue;
        while (q < t.size() && isspace((unsigned char)t[q])) q++;
        if (q >= t.size() || t[q++] != '=') continue;
        while (q < t.size() && isspace((unsigned char)t[q])) q++;
        if (q >= t.size() || (t[q] != '"' && t[q] != '\'')) continue;
        size_t e = t.find(t[q], q + 1); return e == std::string::npos ? "" : plain(t.substr(q + 1, e - q - 1));
    }
    return "";
}
inline void cut(std::string &s, const char *from, const char *to) {   /* every from...to, both included */
    for (size_t a; (a = s.find(from)) != std::string::npos;) { size_t b = s.find(to, a); s.erase(a, b == std::string::npos ? b : b + strlen(to) - a); }
}
/* the newest version of an appcast that this Mac could run */
inline Found appcast(std::string xml, const App &app) {
    Found best; best.state = xml.find("<rss") == std::string::npos ? UNREACHABLE : CURRENT; std::string build;
    cut(xml, "<!--", "-->"); cut(xml, "<description", "</description>"); cut(xml, "<sparkle:deltas", "</sparkle:deltas>");
    for (size_t p = 0; (p = tag(xml, "item", p)) != std::string::npos;) {
        size_t e = xml.find("</item>", p); std::string item = xml.substr(p, e == std::string::npos ? e : e - p); p += item.size();
        size_t t = tag(item, "enclosure", 0), u = t == std::string::npos ? t : item.find('>', t); if (u == std::string::npos) continue;
        const std::string file = item.substr(t, u - t), os = attribute(file, "sparkle:os"), url = attribute(file, "url");
        auto get = [&](const char *n) { std::string v = element(item, n); return v.empty() ? attribute(file, n) : v; };
        std::string v = get("sparkle:version"), s = get("sparkle:shortVersionString"); if (s.empty()) s = v; if (v.empty()) v = s;
        if (v.empty() || (!os.empty() && os != "macos") || !element(item, "sparkle:channel").empty() || !runs(element(item, "sparkle:minimumSystemVersion")) || !archive(url) || address(url).empty()) continue;
        if (!build.empty() && !newer(v, build)) continue;
        build = v; best.version = s; best.url = url; best.signature = attribute(file, "sparkle:edSignature"); best.size = strtoull(attribute(file, "length").c_str(), nullptr, 10);
        best.state = (app.build.empty() ? newer(s, app.version) : newer(v, app.build)) ? NEWER : CURRENT;
    }
    return best;
}

/* ---- GitHub: a release's files. (`value` is update.h's: a key's value within a part of the answer) */
struct File { std::string name, url, sha256; uint64_t size; };
inline std::vector<File> files(const std::string &json) {
    std::vector<File> out;
    for (size_t p = json.find("\"assets\""); p != std::string::npos && (p = json.find("\"name\"", p)) != std::string::npos; p += 6) {
        size_t end = json.find("\"name\"", p + 6); if (end == std::string::npos) end = json.size();
        std::string d = update::value(json, "digest", p, end), u = update::value(json, "browser_download_url", p, end); if (u.empty()) continue;
        out.push_back({update::value(json, "name", p, end), u, d.size() == 71 && !d.compare(0, 7, "sha256:") ? d.substr(7) : "", strtoull(update::value(json, "size", p, end).c_str(), nullptr, 10)});
    }
    return out;
}
inline int liking(std::string n) {   /* of a release's files, the one for this machine: 0 is none */
    if (!archive(n)) return 0;
    for (char &c : n) c = (char)tolower((unsigned char)c);
    auto has = [&](std::initializer_list<const char *> l) { for (const char *x : l) if (n.find(x) != std::string::npos) return true; return false; };
    if (has({"dsym", "symbols", "source", "cli", "linux", "windows"})) return 0;
    bool arm = has({"arm64", "aarch64", "apple-silicon", "applesilicon"}), intel = has({"x86_64", "x64", "intel", "amd64"});
#ifdef __aarch64__
    std::swap(arm, intel);
#endif
    return has({"universal"}) || arm == intel ? 3 : intel ? 2 : 1;
}
inline Found github(const update::Get &get, const char *repo, const App &app) {
    Found f; std::string json; f.state = UNREACHABLE;
    if (!text(get, std::string("https://api.github.com/repos/") + repo + "/releases/latest", json, 4u << 20)) return f;
    f.version = digits(update::value(json, "tag_name", 0, json.size())); if (f.version.empty()) return f;
    f.state = CURRENT; if (!newer(f.version, app.version)) return f;
    int best = 0; for (auto &a : files(json)) if (int k = liking(a.name); k > best) { best = k; f.url = a.url; f.sha256 = a.sha256; f.size = a.size; f.state = NEWER; }
    return f;
}
inline Found look(const update::Get &get, const App &app) {
    const char *repo = home(app.id); std::string xml; Found f;
    if (app.feed.empty()) { if (!repo) return f; f = github(get, repo, app); }
    else { f.state = UNREACHABLE; if (!text(get, app.feed, xml, 16u << 20)) return f; f = appcast(xml, app); }
    if (f.state != NEWER) return f;
    if (!app.key.empty()) { f.how = f.signature.empty() ? REFUSED : SIGNED; return f; }
    static const char gh[] = "https://github.com/"; const size_t n = sizeof gh - 1;   /* a file of a GitHub release: github.com/OWNER/REPO/releases/download/TAG/FILE */
    if (f.sha256.empty() && !f.url.compare(0, n, gh)) {
        size_t r = f.url.find("/releases/download/", n), t = r == std::string::npos ? r : f.url.find('/', r + 19); std::string json;
        if (t != std::string::npos && text(get, "https://api.github.com/repos/" + f.url.substr(n, r - n) + "/releases/tags/" + f.url.substr(r + 19, t - r - 19), json, 4u << 20))
            for (auto &a : files(json)) if (a.url.substr(a.url.find_last_of('/') + 1) == f.url.substr(t + 1)) { f.sha256 = a.sha256; f.size = a.size; }   /* (the repository may have moved) */
    }
    f.how = f.sha256.empty() ? NOTHING : GITHUB; return f;
}
/* all of them, a few at a time */
inline std::vector<Found> look(const update::Get &get, const std::vector<App> &apps) {
    std::vector<Found> out(apps.size()); std::mutex m; size_t next = 0; std::vector<std::thread> ts;
    for (size_t i = 0; i < 6 && i < apps.size(); i++) ts.emplace_back([&] { for (;;) { size_t k; { std::lock_guard<std::mutex> l(m); if (next == apps.size()) return; k = next++; } out[k] = look(get, apps[k]); } });
    for (auto &t : ts) t.join();
    return out;
}

inline std::string base64(const std::string &s) {
    std::string o; uint32_t v = 0; int n = 0;
    for (unsigned char c : s) {
        int d = c >= 'A' && c <= 'Z' ? c - 'A' : c >= 'a' && c <= 'z' ? c - 'a' + 26 : c >= '0' && c <= '9' ? c - '0' + 52 : c == '+' ? 62 : c == '/' ? 63 : -1;
        if (d < 0) { if (c == '=' || isspace(c)) continue; return ""; }
        v = v << 6 | (uint32_t)d; if ((n += 6) >= 8) o += (char)(v >> (n -= 8) & 255);
    }
    return o;
}
/* the file, written to `f`: "" when it is the one it should be, or why not */
inline std::string download(const update::Get &get, const App &app, const Found &d, FILE *f, const std::function<void(int)> &percent) {
    if (d.how == GITHUB) { update::Release r; r.url = address(d.url); r.sha256 = d.sha256; r.size = d.size; return update::download(get, r, f, percent); }
    const std::string key = base64(app.key), sig = base64(d.signature); const bool sign = d.how == SIGNED; const char *other = "The file that arrived is not signed by the app's author. Nothing was changed.";
    if (d.how == REFUSED || (sign && (key.size() != 32 || sig.size() != 64))) return other;
    ed25519::Verify v(sign ? key : std::string(32, 0), sign ? sig : std::string(64, 0)); uint64_t n = 0; bool wrote = true, big = false;
    bool ok = get(address(d.url), [&](const char *p, size_t k) {
        n += k; if (n > 4ull << 30) { big = true; return false; }   /* (an appcast's length is often wrong: only for the progress) */
        wrote = fwrite(p, 1, k, f) == k; if (sign) v.add(p, k);
        if (percent && d.size) percent((int)(n >= d.size ? 99 : n * 100 / d.size));
        return wrote;
    });
    if (fflush(f)) wrote = false;
    if (!wrote) return "The update could not be saved: is the disk full?";
    if (big) return "The update is too large.";
    if (!ok || !n) return "The download stopped half way. Check your connection and try again.";
    return sign && !v.ok() ? other : "";
}
/* what was unpacked: the same app, in a version that is not older and that runs here. "" with `app`, its path */
template <class Open, class Source> std::string unpacked(const App &a, const Found &d, Open open, Source source, std::string &app) {
    std::vector<std::string> all; std::string err, minimum; if (!open(all, err)) return err.empty() ? "The file that arrived has no app inside. Nothing was changed." : err;
    for (auto &p : all) {
        App b; if (!source(p, b, &minimum) || b.id != a.id) continue;
        if (newer(a.version, b.version)) return "The file that arrived has an older version. Nothing was changed.";
        if (!runs(minimum)) return "Version " + d.version + " asks for macOS " + minimum + ", and Scion is as macOS " + MACOS + ". Nothing was changed.";
        app = p; return "";
    }
    return "The file that arrived is another app. Nothing was changed.";
}
inline const char *checked(How h) { return h == SIGNED ? "signed by its author" : h == GITHUB ? "checked with GitHub" : h == REFUSED ? "not signed by its author, as it should be: it is left out" : "its author gives nothing to check the file with"; }

/* scion update apps [all | back <bundle id> | <bundle id>...]: without arguments it only says what there is */
template <class Apps, class Source, class Look, class Fetch, class Install> int command(int argc, char **argv, const Apps &apps, Source source, Look look, Fetch fetch, Install install) {
    const std::string first = argc ? argv[0] : ""; int rc = 0;
    if (first == "back") {
        for (auto &e : apps) if (argc > 1 && e.id == argv[1] && !e.previous.empty()) {
            std::string to = e.previous_version, why = install(e.previous); if (!why.empty()) { fprintf(stderr, "scion: %s\n", why.c_str()); return 1; }
            printf("%s is %s again.\n", e.name.c_str(), to.c_str()); return 0;
        }
        fprintf(stderr, "scion: there is no version before to go back to\n"); return 1;
    }
    std::vector<App> ask; for (auto &e : apps) { App a; if (source(e.path, a, nullptr)) ask.push_back(a); }
    std::vector<Found> found = look(ask);
    for (size_t i = 0; i < ask.size(); i++) {
        const App &a = ask[i]; const Found &f = found[i]; bool want = first == "all"; for (int k = 0; k < argc; k++) want |= a.id == argv[k];
        printf("%s %s: ", a.name.c_str(), a.version.c_str());
        if (f.state != NEWER) { puts(f.state == CURRENT ? "up to date" : f.state == UNREACHABLE ? "could not reach where its updates are" : "it does not say where its updates are"); continue; }
        printf("%s is out (%s)\n", f.version.c_str(), checked(f.how)); fflush(stdout); if (!want || f.how == REFUSED) continue;
        std::string app, why = fetch(a, f, app); if (why.empty()) why = install(app);
        if (why.empty()) printf("  updated. To go back: scion update apps back %s\n", a.id.c_str()); else { fprintf(stderr, "scion: %s: %s\n", a.name.c_str(), why.c_str()); rc = 1; }
        fflush(stdout);
    }
    return rc;
}
}   // namespace appupdate
