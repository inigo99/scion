/* unpack.h — App.app out of a .dmg, a .zip or a .pkg, so `scion Foo.dmg` (and "Add an app" in the library) work
 * without another program. Shared by the Windows and Linux hosts. The archives are read in Rust (readers.h, src/readers/src/archive.rs
 * and dmg.rs), which also says where an entry may go; what is here writes the files and finds the apps.
 *   .zip   stored and deflate entries (the usual way an app is shipped); symlinks and, on Linux, permissions are kept.
 *   .pkg   xar archive whose Payload files are cpio (odc or newc) packed with gzip or xz ("pbzx"), also nested ones.
 *   .dmg   disk images with an HFS+ or APFS volume, read by scion-readers (src/readers/src/dmg.rs); the .pkg inside when
 *          there is no app.
 * Names that would leave the destination (.., absolute, drive letters, Windows device names) are refused; a symlink
 * whose target is absolute or leads out of the destination (a .dmg's "Applications -> /Applications") is left out.
 * The format is told by the file's first bytes, so a renamed archive opens too; the extension is the fallback.
 * open_archive() is what the hosts call: it keeps one unpacked copy per archive content and lists every App.app in it. */
#pragma once
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <ctype.h>
#include <string>
#include <vector>
#include <map>
#include <algorithm>
#include <functional>
#include <fstream>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif
#include <filesystem>
#include <system_error>
#include "readers.h"

namespace unpack {
namespace fs = std::filesystem;
struct Err { std::string what; };
[[noreturn]] inline void fail(const std::string &m) { throw Err{m}; }
/* the most one compressed stream may inflate to, and the most an archive may write in all (files and the copies that
   stand for symlinks on Windows): a "bomb" stops here instead of filling the memory or the disk. Tests lower them. */
inline uint64_t max_inflate = (uint64_t)4 << 30;
inline uint64_t max_total = (uint64_t)16 << 30;
/* what extraction reports as it goes: bytes written so far and the total when the archive says it (0 when it does not) */
using Progress = std::function<void(uint64_t done, uint64_t total)>;

/* ---------------------------------------------------------------- writing files under dest */
inline fs::path upath(const std::string &s) { return fs::path(std::u8string(s.begin(), s.end())); }
/* the size of what is at p: a file, or everything in a folder */
inline uint64_t tree_size(const fs::path &p) {
    std::error_code ec; uint64_t n = 0;
    if (!fs::is_directory(p, ec)) { uint64_t s = fs::file_size(p, ec); return ec ? 0 : s; }
    for (auto it = fs::recursive_directory_iterator(p, ec); !ec && it != fs::recursive_directory_iterator(); it.increment(ec))
        if (it->is_regular_file(ec)) { uint64_t s = it->file_size(ec); if (!ec) n += s; }
    return n;
}
inline void text(void *to, const uint8_t *s, size_t n) { ((std::string *)to)->assign((const char *)s, n); }
/* an entry's name made relative and checked: "a/b/c", or a failure for one that would leave the destination */
inline std::string norm_name(const std::string &name) {
    std::string r; if (!scion_entry_name((const uint8_t *)name.data(), name.size(), &r, text)) fail(r); return r;
}
/* where the symlink `name` -> `to` lands, relative to the destination; "" when it is left out */
inline std::string link_target(const std::string &name, const std::string &to) {
    std::string r; scion_link_target((const uint8_t *)name.data(), name.size(), (const uint8_t *)to.data(), to.size(), &r, text); return r;
}
struct Sink {
    fs::path root; uint64_t total = 0, expected = 0;
    bool dry;              /* names are checked and sizes counted, nothing is written (the fuzzer) */
    Progress progress;
    std::vector<std::pair<std::string, std::string>> links;   /* name -> target inside the destination, made at the end */
    int links_left_out = 0;
    explicit Sink(const std::string &dest, bool dry_run = false) : root(upath(dest)), dry(dry_run) { if (!dry) fs::create_directories(root); }
    fs::path target(const std::string &name) { return root / upath(norm_name(name)); }
    void count(uint64_t n) {
        total += n; if (total > max_total) fail("the archive is too large");
        if (progress && n) progress(total, expected);
    }
    void dir(const std::string &name) { fs::path t = target(name); if (!dry) fs::create_directories(t); }
    void file(const std::string &name, const std::string &data, unsigned mode) {
        fs::path t = target(name);
        count(data.size());
        if (dry) return;
        fs::create_directories(t.parent_path());
        { std::ofstream o(t, std::ios::binary | std::ios::trunc); if (!o) fail("cannot write " + name); o.write(data.data(), (std::streamsize)data.size()); if (!o) fail("cannot write " + name); }
#ifndef _WIN32
        if (mode) fs::permissions(t, (fs::perms)(mode & 0777), fs::perm_options::replace);
#else
        (void)mode;
#endif
    }
    /* a file in pieces: open_file, then write until the next entry */
    std::ofstream cur; std::string cur_name;
    void open_file(const std::string &name, unsigned mode) {
        close_file(); file(name, "", mode); cur_name = name;
        if (dry) return;
        cur.open(target(name), std::ios::binary | std::ios::app);
        if (!cur) fail("cannot write " + name);
    }
    void write(const uint8_t *d, size_t n) {
        count(n);
        if (dry) return;
        cur.write((const char *)d, (std::streamsize)n); if (!cur) fail("cannot write " + cur_name + " (is the disk full?)");
    }
    void close_file() { if (cur.is_open()) { cur.close(); if (!cur) fail("cannot write " + cur_name + " (is the disk full?)"); cur.clear(); } }
    void link(const std::string &name, const std::string &to) {
        std::string n = norm_name(name), r = link_target(n, to);
        if (r.empty()) { links_left_out++; return; }   /* out of the destination: left out, the app does not need it */
        links.push_back({n, r});
    }
    /* a symlink becomes a real one on Linux (relative, to where it was checked to land); on Windows (no right to make
       them) a copy of what it points at, counted against max_total like any file */
    void finish() {
        if (dry) return;
        const fs::path real = fs::canonical(root);
        for (int round = 0; round < 3; round++)   /* links to links */
            for (auto &[name, to] : links) {
                fs::path t = root / upath(name), src = root / upath(to);
                std::error_code ec;
                if (fs::exists(t, ec) || fs::is_symlink(t, ec)) continue;
                if (!fs::exists(src, ec)) continue;
                /* a link whose folder is itself a link would be made somewhere else than where its target was checked: left out */
                if (fs::weakly_canonical(t.parent_path(), ec) != (real / upath(name)).parent_path().lexically_normal() || ec) continue;
                fs::create_directories(t.parent_path(), ec);
#ifdef _WIN32
                count(tree_size(src));
                if (fs::is_directory(src, ec)) fs::copy(src, t, fs::copy_options::recursive, ec); else fs::copy_file(src, t, ec);
#else
                fs::create_symlink(upath(to).lexically_relative(upath(name).parent_path()), t, ec);
#endif
            }
    }
};

inline std::string slurp(const std::string &path) {
    std::ifstream f(upath(path), std::ios::binary); if (!f) fail("cannot read " + path);
    return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
}
/* what the readers (readers.h) find, given to a Sink; why it stopped is in err */
struct Taker {
    Sink &out; std::string err;
    template <class F> static bool step(void *x, F f) {
        Taker &t = *(Taker *)x;
        try { f(t.out); return true; } catch (const Err &e) { t.err = e.what; } catch (const std::exception &e) { t.err = e.what(); }
        return false;
    }
    ScionOut calls() {
        return {this,
            [](void *x, uint32_t kind, const uint8_t *p, size_t n, const uint8_t *l, size_t ln) {
                return step(x, [&](Sink &o) {
                    const std::string name((const char *)p, n); o.close_file();
                    if (kind == SCION_OUT_DIR) o.dir(name);
                    else if (kind == SCION_OUT_LINK) o.link(name, std::string((const char *)l, ln));
                    else o.open_file(name, kind == SCION_OUT_EXEC ? 0755 : 0644);
                });
            },
            [](void *x, const uint8_t *d, size_t n) { return step(x, [&](Sink &o) { o.write(d, n); }); },
            [](void *x, uint64_t n) { ((Taker *)x)->out.expected += n; }};
    }
};
/* a .zip or a .pkg */
inline void unarchive(const std::string &data, Sink &out) {
    Taker t{out, ""}; const ScionOut calls = t.calls(); std::string why;
    if (!scion_archive_extract((const uint8_t *)data.data(), data.size(), max_inflate, &calls, &why, text)) fail(t.err.empty() ? why : t.err);
    out.close_file();
}

/* ---------------------------------------------------------------- the entry points */
inline bool ends(const std::string &s, const char *e) {
    size_t n = strlen(e); if (s.size() < n) return false;
    for (size_t i = 0; i < n; i++) if (tolower((unsigned char)s[s.size() - n + i]) != e[i]) return false;
    return true;
}
/* a path as UTF-8 */
inline std::string u8(const fs::path &p) { auto s = p.u8string(); return std::string(s.begin(), s.end()); }

enum Format { NONE, ZIP, XAR, DMG };
/* what path holds, by its first bytes ("PK\3\4" a zip, "xar!" a .pkg) or its last 512 ("koly" a .dmg), else by its extension;
   NONE for a folder, a missing file or anything else (a Mach-O program) */
inline Format detect(const std::string &path) {
    std::error_code ec;
    if (!fs::is_regular_file(upath(path), ec)) return NONE;
    char m[4] = {};
    char k[4] = {};
    { std::ifstream f(upath(path), std::ios::binary); f.read(m, 4); f.clear(); f.seekg(-512, std::ios::end); if (f) f.read(k, 4); }
    if (!memcmp(m, "PK\3\4", 4) || !memcmp(m, "PK\5\6", 4)) return ZIP;
    if (!memcmp(m, "xar!", 4)) return XAR;
    if (!memcmp(k, "koly", 4)) return DMG;
    if (ends(path, ".zip")) return ZIP;   /* named as one: its reader says what is wrong with it */
    if (ends(path, ".pkg")) return XAR;
    if (ends(path, ".dmg")) return DMG;
    return NONE;
}
inline bool is_archive(const std::string &path) { return detect(path) != NONE; }

/* every X.app (with Contents/Info.plist) up to five folders deep under dir: the shallowest first, by name within a
   level. An app's own insides are not searched (the helper apps in it are its own), nor symlinked folders.
   Beside another app, an uninstaller is not one of them. */
inline std::vector<std::string> find_apps(const std::string &dir) {
    std::vector<std::string> out;
    std::vector<fs::path> level{upath(dir)};
    for (int depth = 0; depth < 5 && !level.empty(); depth++) {
        std::vector<fs::path> next; std::vector<std::string> found;
        for (auto &p : level) {
            std::error_code ec;
            for (auto it = fs::directory_iterator(p, ec); !ec && it != fs::directory_iterator(); it.increment(ec)) {
                std::error_code e2;
                if (it->is_symlink(e2) || !it->is_directory(e2)) continue;
                if (ends(u8(it->path().filename()), ".app") && fs::exists(it->path() / "Contents" / "Info.plist", e2)) found.push_back(u8(it->path()));
                else next.push_back(it->path());
            }
        }
        std::sort(found.begin(), found.end());
        out.insert(out.end(), found.begin(), found.end());
        std::sort(next.begin(), next.end());
        level = next;
    }
    std::vector<std::string> kept;
    for (auto &a : out) {
        std::string low = u8(upath(a).filename()); for (char &c : low) c = (char)tolower((unsigned char)c);
        if (low.find("uninstall") == std::string::npos) kept.push_back(a);
    }
    return kept.empty() ? out : kept;
}
/* the first of them; "" if none */
inline std::string find_app(const std::string &dir) { auto v = find_apps(dir); return v.empty() ? "" : v[0]; }

/* the apps of a disk image; without any, what its installer packages hold */
inline void undmg(const std::string &data, const std::string &dest, Sink &out) {
    Taker t{out, ""}; const ScionOut calls = t.calls();
    if (const char *e = scion_dmg_extract((const uint8_t *)data.data(), data.size(), &calls)) fail(t.err.empty() ? e : t.err);
    out.close_file();
    if (!find_app(dest).empty()) return;
    std::vector<fs::path> pkgs;
    for (auto &f : fs::recursive_directory_iterator(upath(dest))) if (f.is_regular_file() && ends(std::string((const char *)f.path().u8string().c_str()), ".pkg")) pkgs.push_back(f.path());
    for (auto &p : pkgs) { unarchive(slurp(std::string((const char *)p.u8string().c_str())), out); fs::remove(p); }
}
/* extracts archive into dest (made if needed) and lists the App.apps inside; false with err set on failure */
inline bool extract(const std::string &archive, const std::string &dest, std::vector<std::string> &apps, std::string &err,
                    const Progress &progress = nullptr) {
    try {
        Format f = detect(archive);
        if (f == NONE) fail("not a .dmg, .zip or .pkg");
        std::string data = slurp(archive);
        Sink out(dest);
        out.progress = progress;
        if (f == DMG) undmg(data, dest, out); else unarchive(data, out);
        out.finish();
        apps = find_apps(dest);
        if (apps.empty()) fail("there is no App.app inside");
        return true;
    } catch (const Err &e) { err = e.what; }
    catch (const std::exception &e) { err = e.what(); }
    return false;
}
inline bool extract(const std::string &archive, const std::string &dest, std::string &app, std::string &err) {
    std::vector<std::string> apps;
    if (!extract(archive, dest, apps, err)) return false;
    app = apps[0];
    return true;
}

/* the folder name of an archive's unpacked copy: its file name and a fingerprint of its size and its first and last MiB.
   A zip's directory, with every entry's CRC, and a .dmg's checksums are at its end, a .pkg's table of contents at its start,
   so another archive by the same name (a new version, even of the same size) is unpacked again, and a copy is not. */
inline std::string cache_name(const std::string &path) {
    std::error_code ec;
    const uint64_t size = fs::file_size(upath(path), ec);
    if (ec) fail("cannot read " + path);
    uint64_t h = 1469598103934665603ull;   /* FNV-1a */
    auto mix = [&](const char *p, size_t n) { for (size_t i = 0; i < n; i++) { h ^= (uint8_t)p[i]; h *= 1099511628211ull; } };
    for (int i = 0; i < 8; i++) { char c = (char)(size >> (8 * i)); mix(&c, 1); }
    std::ifstream f(upath(path), std::ios::binary);
    if (!f) fail("cannot read " + path);
    const uint64_t chunk = 1 << 20;
    std::string buf(chunk, '\0');
    f.read(&buf[0], (std::streamsize)chunk); mix(buf.data(), (size_t)f.gcount());
    if (size > chunk) {
        f.clear(); f.seekg((std::streamoff)(std::max)(chunk, size - chunk));
        f.read(&buf[0], (std::streamsize)chunk); mix(buf.data(), (size_t)f.gcount());
    }
    std::string leaf = u8(upath(path).filename());
    for (char &c : leaf) if ((unsigned char)c < 0x20 || c == 0x7f || strchr("<>:\"/\\|?*", c)) c = '_';
    if (leaf.size() > 64) {   /* short enough for Windows' paths; cut between UTF-8 characters */
        size_t k = 64; while (k && ((unsigned char)leaf[k] & 0xc0) == 0x80) k--;
        leaf.resize(k);
    }
    char hex[17]; snprintf(hex, sizeof hex, "%016llx", (unsigned long long)h);
    return leaf + "-" + hex;
}

/* `scion Foo.zip` and the library's "Add an app" (both hosts): unpacks path once into cache_root/<cache_name> (a marker
   says the copy is complete) and lists the App.apps in it, the one to run first.
   0 when path is not an archive, 1 with apps set, -1 with err set. */
inline int open_archive(const std::string &path, const std::string &cache_root, std::vector<std::string> &apps, std::string &err,
                        const Progress &progress = nullptr) {
    if (!is_archive(path)) return 0;
    try {
        const std::string dest = u8(upath(cache_root) / upath(cache_name(path)));
        const fs::path marker = upath(dest) / ".scion-ok";
        std::error_code ec;
        if (!fs::exists(marker, ec)) {
            fprintf(stderr, "scion: unpacking %s (once)...\n", u8(upath(path).filename()).c_str());
            /* beside dest and then renamed, so that two scions that open the same file at once do not see each other's halves */
#ifdef _WIN32
            const fs::path part = upath(dest + ".part" + std::to_string(GetCurrentProcessId()));
#else
            const fs::path part = upath(dest + ".part" + std::to_string(getpid()));
#endif
            fs::remove_all(part, ec);
            std::string why;
            if (!extract(path, u8(part), apps, why, progress)) { fs::remove_all(part, ec); err = path + ": " + why; return -1; }
            std::ofstream(part / ".scion-ok") << "ok\n";
            if (!fs::exists(marker, ec)) { fs::remove_all(upath(dest), ec); fs::rename(part, upath(dest), ec); }   /* what is there without the mark is half of an older one */
            fs::remove_all(part, ec);
        }
        apps = find_apps(dest);
        if (apps.empty()) { err = path + ": there is no App.app inside"; return -1; }
        return 1;
    } catch (const Err &e) { err = path + ": " + e.what; }
    catch (const std::exception &e) { err = path + ": " + e.what(); }
    return -1;
}
/* what `scion Foo.zip` says when the archive holds more than one app ("" for one) */
inline std::string many_apps_note(const std::string &path, const std::vector<std::string> &apps) {
    if (apps.size() < 2) return "";
    std::string s = u8(upath(path).filename()) + " holds " + std::to_string(apps.size()) + " apps; running the first. To run another, give scion its folder:";
    for (auto &a : apps) s += "\n  " + a;
    return s;
}

/* The folder inside `apps` (Scion's own) that `app` is in: what goes away with the app. "" when the app is the user's, elsewhere. */
inline std::string own_folder(const std::string &app, const std::string &apps) {
    if (app.empty() || apps.empty()) return "";
    const fs::path a = upath(app).lexically_normal(), base = (upath(apps) / "").lexically_normal();
    auto i = a.begin(); auto b = base.begin();
    for (; b != base.end() && !b->empty(); ++b, ++i) if (i == a.end() || *i != *b) return "";
    if (i == a.end() || i->empty() || *i == ".." || *i == ".") return "";
    const auto u = i->u8string(); return apps + (char)fs::path::preferred_separator + std::string(u.begin(), u.end());
}
inline void drop_folder(const std::string &dir) { std::error_code ec; if (!dir.empty()) fs::remove_all(upath(dir), ec); }

/* several apps out of one archive, to be added: each gets a folder of its own, because removing an app deletes the folder it is in.
 * One that cannot be moved (it is open, on Windows) stays, and the archive's folder with it */
inline std::vector<std::string> split(std::vector<std::string> all, const std::string &apps) {
    const std::string from = all.size() > 1 ? own_folder(all[0], apps) : "";
    if (from.empty()) return all;
    std::error_code ec; bool moved = true; int n = 0;
    for (auto &a : all) {
        const fs::path dir = upath(from + "-" + std::to_string(++n)), to = dir / upath(a).filename();
        fs::remove_all(dir, ec); fs::create_directories(dir, ec); fs::rename(upath(a), to, ec);
        if (ec) moved = false; else a = u8(to);
    }
    if (moved) drop_folder(from);
    return all;
}

/* An App.app added from the window is copied, so that it goes on working when the downloads folder is emptied. False: use it where it is. */
inline bool keep_copy(const std::string &app, const std::string &apps, const std::string &id, std::string &out) {
    std::error_code ec; fs::path from = upath(app); if (!from.has_filename()) from = from.parent_path();
    const std::string dest = apps + (char)fs::path::preferred_separator + "app-" + id, part = dest + ".part";
    fs::remove_all(upath(part), ec); fs::create_directories(upath(part), ec);
#ifdef _WIN32
    const auto how = fs::copy_options::recursive;   /* (a link needs a permission there: what it points at) */
#else
    const auto how = fs::copy_options::recursive | fs::copy_options::copy_symlinks;
#endif
    fs::copy(from, upath(part) / from.filename(), how, ec);
    if (!ec) { fs::remove_all(upath(dest), ec); if (!ec) fs::rename(upath(part), upath(dest), ec); }
    if (ec) { drop_folder(part); return false; }
    const auto u = (upath(dest) / from.filename()).u8string(); out.assign(u.begin(), u.end());
    return true;
}

}   // namespace unpack
