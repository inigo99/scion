/* appupdate.h — newer versions of the Mac apps in Scion's window, from where their authors publish them. Only when the user asks.
 * An app says where: its Info.plist has the address of its appcast (Sparkle's list of versions, SUFeedURL). For a few that keep it
 * in their code or have none, homes() has their GitHub repository. What arrives is checked against the author's signature when the
 * app carries the key (SUPublicEDKey), or against the SHA-256 GitHub has of the file; with neither, the user is told.
 * The lists, the numbers and the checks are read in Rust (readers.h, src/readers/src/updates.rs).
 * The caller brings `get` (update.h) and unpacks, checks and installs what download() wrote. */
#pragma once
#include <mutex>
#include <thread>
#include <vector>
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
inline std::string address(const std::string &url) {
    std::string a, s = update::server(); if (!scion_https(url.c_str(), &a, update::text)) return "";
    return s.empty() ? a : s + "/" + a.substr(8);
}
inline bool text(const update::Get &get, const std::string &url, std::string &out, size_t most) {
    std::string a = address(url); out.clear(); bool all = true;
    return !a.empty() && get(a, [&](const char *p, size_t n) { out.append(p, n); return all = out.size() <= most; }) && all;
}
using update::newer;
inline bool runs(const std::string &minimum) { return scion_runs(minimum.c_str()); }
inline std::string leaf(const std::string &url) { std::string f; scion_leaf(url.c_str(), &f, update::text); return f; }   /* the file's name, for the disk */
inline Found found(const update::Release &r) { Found f; f.state = (State)r.state; f.version = r.version; f.url = r.url; f.signature = r.signature; f.sha256 = r.sha256; f.size = r.size; return f; }
static_assert(UNREACHABLE == (int)SCION_UNREACHABLE && CURRENT == (int)SCION_CURRENT && NEWER == (int)SCION_NEWER);
/* the newest version of an appcast that this Mac could run */
inline Found appcast(const std::string &xml, const App &app) {
    update::Release r; scion_appcast((const uint8_t *)xml.data(), xml.size(), app.version.c_str(), app.build.c_str(), &r, update::told); return found(r);
}
inline Found github(const update::Get &get, const char *repo, const App &app) {
    Found f; std::string json; f.state = UNREACHABLE; update::Release r;
    if (!text(get, std::string("https://api.github.com/repos/") + repo + "/releases/latest", json, 4u << 20)) return f;
    scion_github((const uint8_t *)json.data(), json.size(), app.version.c_str(), &r, update::told); return found(r);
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
            { update::Release a; scion_asset((const uint8_t *)json.data(), json.size(), f.url.substr(t + 1).c_str(), &a, update::told); if (!a.url.empty()) { f.sha256 = a.sha256; f.size = a.size; } }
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

/* the file, written to `f`: "" when it is the one it should be, or why not */
inline std::string download(const update::Get &get, const App &app, const Found &d, FILE *f, const std::function<void(int)> &percent) {
    if (d.how == GITHUB) { update::Release r; r.url = address(d.url); r.sha256 = d.sha256; r.size = d.size; return update::download(get, r, f, percent); }
    const bool sign = d.how == SIGNED; const char *other = "The file that arrived is not signed by the app's author. Nothing was changed.";
    ScionCheck *c = sign ? scion_check_new(app.key.c_str(), d.signature.c_str()) : nullptr;
    if (d.how == REFUSED || (sign && !c)) return other;
    uint64_t n = 0; bool wrote = true, big = false;
    bool ok = get(address(d.url), [&](const char *p, size_t k) {
        n += k; if (n > 4ull << 30) { big = true; return false; }   /* (an appcast's length is often wrong: only for the progress) */
        wrote = fwrite(p, 1, k, f) == k; if (c) scion_check_add(c, (const uint8_t *)p, k);
        if (percent && d.size) percent((int)(n >= d.size ? 99 : n * 100 / d.size));
        return wrote;
    });
    const bool good = !c || scion_check_end(c, nullptr);
    if (fflush(f)) wrote = false;
    if (!wrote) return "The update could not be saved: is the disk full?";
    if (big) return "The update is too large.";
    if (!ok || !n) return "The download stopped half way. Check your connection and try again.";
    return good ? "" : other;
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
