/* unpack.h — App.app out of a .dmg, a .zip or a .pkg, so `scion Foo.dmg` (and "Add an app" in the library) work
 * without another program. Header only, shared by the Windows and Linux hosts.
 *   .zip   stored and deflate entries (the usual way an app is shipped); symlinks and, on Linux, permissions are kept.
 *   .pkg   xar archive whose Payload files are cpio (odc or newc) packed with gzip or xz ("pbzx"), also nested ones.
 *   .dmg   disk images with an HFS+ or APFS volume, read by scion-readers (src/readers/src/dmg.rs); the .pkg inside when
 *          there is no app.
 * Names that would leave the destination (.., absolute, drive letters) are refused. */
#pragma once
#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include <string>
#include <vector>
#include <map>
#include <fstream>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif
#include <filesystem>
#include <system_error>
#include <algorithm>
#include "readers.h"

namespace unpack {
namespace fs = std::filesystem;
struct Err { std::string what; };
[[noreturn]] inline void fail(const std::string &m) { throw Err{m}; }

/* ---------------------------------------------------------------- inflate (RFC 1951), after zlib's puff.c */
struct Huff { short count[16]; short symbol[288]; };
struct Bits { const uint8_t *in, *end; uint32_t buf = 0; int cnt = 0; };
inline int getbits(Bits &s, int need) {
    uint32_t v = s.buf;
    while (s.cnt < need) { if (s.in >= s.end) fail("the compressed data ends too soon"); v |= (uint32_t)*s.in++ << s.cnt; s.cnt += 8; }
    s.buf = v >> need; s.cnt -= need;
    return (int)(v & ((1u << need) - 1));
}
inline int build(Huff &h, const short *length, int n) {
    for (int l = 0; l <= 15; l++) h.count[l] = 0;
    for (int i = 0; i < n; i++) h.count[length[i]]++;
    if (h.count[0] == n) return 0;
    int left = 1;
    for (int l = 1; l <= 15; l++) { left <<= 1; left -= h.count[l]; if (left < 0) return left; }
    short offs[16]; offs[1] = 0;
    for (int l = 1; l < 15; l++) offs[l + 1] = offs[l] + h.count[l];
    for (int i = 0; i < n; i++) if (length[i]) h.symbol[offs[length[i]]++] = (short)i;
    return left;
}
inline int decode(Bits &s, const Huff &h) {
    int code = 0, first = 0, index = 0;
    for (int l = 1; l <= 15; l++) {
        code |= getbits(s, 1);
        int c = h.count[l];
        if (code - c < first) return h.symbol[index + (code - first)];
        index += c; first += c; first <<= 1; code <<= 1;
    }
    fail("bad compressed data (code)");
}
inline void codes(Bits &s, std::string &out, const Huff &lc, const Huff &dc) {
    static const short lens[29] = {3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258};
    static const short lext[29] = {0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0};
    static const short dists[30] = {1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577};
    static const short dext[30] = {0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13};
    for (;;) {
        int sym = decode(s, lc);
        if (sym < 256) out.push_back((char)sym);
        else if (sym == 256) return;
        else {
            sym -= 257; if (sym >= 29) fail("bad compressed data (length)");
            int len = lens[sym] + getbits(s, lext[sym]);
            int d = decode(s, dc); if (d >= 30) fail("bad compressed data (distance)");
            size_t dist = dists[d] + getbits(s, dext[d]);
            if (dist > out.size()) fail("bad compressed data (distance too far)");
            size_t from = out.size() - dist;
            for (int i = 0; i < len; i++) out.push_back(out[from + i]);
        }
    }
}
/* raw deflate stream -> bytes (expected: the size it must have, to stop at once on a bomb) */
inline std::string inflate(const uint8_t *p, size_t n, uint64_t expected = 0) {
    Bits s{p, p + n}; std::string out;
    if (expected) out.reserve((size_t)expected);
    int last;
    do {
        last = getbits(s, 1);
        int type = getbits(s, 2);
        if (type == 0) {
            s.buf = 0; s.cnt = 0;
            if (s.end - s.in < 4) fail("the compressed data ends too soon");
            unsigned len = s.in[0] | s.in[1] << 8, nlen = s.in[2] | s.in[3] << 8; s.in += 4;
            if (len != (~nlen & 0xffff)) fail("bad stored block");
            if ((size_t)(s.end - s.in) < len) fail("the compressed data ends too soon");
            out.append((const char *)s.in, len); s.in += len;
        } else if (type == 1) {
            static Huff lc, dc; static bool made = false;
            if (!made) {
                short l[288]; int i = 0;
                for (; i < 144; i++) l[i] = 8;
                for (; i < 256; i++) l[i] = 9;
                for (; i < 280; i++) l[i] = 7;
                for (; i < 288; i++) l[i] = 8;
                build(lc, l, 288);
                short d[30]; for (i = 0; i < 30; i++) d[i] = 5;
                build(dc, d, 30); made = true;
            }
            codes(s, out, lc, dc);
        } else if (type == 2) {
            static const short order[19] = {16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15};
            int nlen = getbits(s, 5) + 257, ndist = getbits(s, 5) + 1, ncode = getbits(s, 4) + 4;
            if (nlen > 286 || ndist > 30) fail("bad dynamic block");
            short lengths[320] = {};
            for (int i = 0; i < ncode; i++) lengths[order[i]] = (short)getbits(s, 3);
            Huff lc, dc;
            if (build(lc, lengths, 19) != 0) fail("bad code lengths");
            int idx = 0; short l2[320] = {};
            while (idx < nlen + ndist) {
                int sym = decode(s, lc);
                if (sym < 16) l2[idx++] = (short)sym;
                else {
                    int rep, val = 0;
                    if (sym == 16) { if (!idx) fail("bad repeat"); val = l2[idx - 1]; rep = 3 + getbits(s, 2); }
                    else if (sym == 17) rep = 3 + getbits(s, 3);
                    else rep = 11 + getbits(s, 7);
                    if (idx + rep > nlen + ndist) fail("bad repeat");
                    while (rep--) l2[idx++] = (short)val;
                }
            }
            if (l2[256] == 0) fail("no end-of-block code");
            if (build(lc, l2, nlen) < 0 || build(dc, l2 + nlen, ndist) < 0) fail("bad dynamic block");
            codes(s, out, lc, dc);
        } else fail("bad block type");
        if (expected && out.size() > expected + (1 << 16)) fail("the data is larger than it says");
    } while (!last);
    return out;
}
inline std::string unzlib(const std::string &d, uint64_t expected = 0) {
    if (d.size() < 6 || ((uint8_t)d[0] & 0x0f) != 8) fail("not zlib data");
    return inflate((const uint8_t *)d.data() + 2, d.size() - 2, expected);
}
inline std::string gunzip(const std::string &d) {
    const uint8_t *p = (const uint8_t *)d.data(); size_t n = d.size();
    if (n < 18 || p[0] != 0x1f || p[1] != 0x8b || p[2] != 8) fail("not gzip data");
    int flags = p[3]; size_t i = 10;
    if (flags & 4) { if (i + 2 > n) fail("bad gzip"); i += 2 + (p[i] | p[i + 1] << 8); }
    if (flags & 8) { while (i < n && p[i]) i++; i++; }
    if (flags & 16) { while (i < n && p[i]) i++; i++; }
    if (flags & 2) i += 2;
    if (i >= n) fail("bad gzip");
    return inflate(p + i, n - i);
}

/* ---------------------------------------------------------------- writing files under dest */
inline fs::path upath(const std::string &s) { return fs::path(std::u8string(s.begin(), s.end())); }
struct Sink {
    fs::path root; uint64_t total = 0;
    std::vector<std::pair<std::string, std::string>> links;   /* name -> target, resolved at the end */
    explicit Sink(const std::string &dest) : root(upath(dest)) { fs::create_directories(root); }
    fs::path target(std::string name) {
        for (char &c : name) if (c == '\\') c = '/';
        while (name.rfind("./", 0) == 0) name = name.substr(2);
        while (!name.empty() && name.back() == '/') name.pop_back();
        if (name.empty() || name[0] == '/' || name.find(':') != std::string::npos) fail("refusing the name \"" + name + "\"");
        for (size_t p = 0; p <= name.size();) {
            size_t q = name.find('/', p); if (q == std::string::npos) q = name.size();
            if (name.compare(p, q - p, "..") == 0) fail("refusing the name \"" + name + "\"");
            p = q + 1;
        }
        return root / upath(name);
    }
    void dir(const std::string &name) { fs::create_directories(target(name)); }
    void file(const std::string &name, const std::string &data, unsigned mode) {
        fs::path t = target(name);
        total += data.size(); if (total > (uint64_t)16 << 30) fail("the archive is too large");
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
        close_file(); file(name, "", mode);
        cur.open(target(name), std::ios::binary | std::ios::app); cur_name = name;
        if (!cur) fail("cannot write " + name);
    }
    void write(const uint8_t *d, size_t n) {
        total += n; if (total > (uint64_t)16 << 30) fail("the archive is too large");
        cur.write((const char *)d, (std::streamsize)n); if (!cur) fail("cannot write " + cur_name + " (is the disk full?)");
    }
    void close_file() { if (cur.is_open()) { cur.close(); if (!cur) fail("cannot write " + cur_name + " (is the disk full?)"); cur.clear(); } }
    void link(const std::string &name, const std::string &to) { target(name); links.push_back({name, to}); }
    /* a symlink becomes a real one on Linux; on Windows (no right to make them) a copy of what it points at */
    void finish() {
        for (int round = 0; round < 3; round++)   /* links to links */
            for (auto &[name, to] : links) {
                fs::path t = target(name);
                fs::path src = t.parent_path() / upath(to);
                std::error_code ec;
                if (fs::exists(t, ec) || fs::is_symlink(t, ec)) continue;
                fs::create_directories(t.parent_path(), ec);
#ifdef _WIN32
                if (!fs::exists(src, ec)) continue;
                if (fs::is_directory(src, ec)) fs::copy(src, t, fs::copy_options::recursive, ec); else fs::copy_file(src, t, ec);
#else
                fs::create_symlink(upath(to), t, ec);
#endif
            }
    }
};

/* ---------------------------------------------------------------- .zip */
inline uint32_t le32(const uint8_t *p) { return p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
inline unsigned le16(const uint8_t *p) { return p[0] | p[1] << 8; }
inline uint32_t be32(const uint8_t *p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
inline uint64_t be64(const uint8_t *p) { return (uint64_t)be32(p) << 32 | be32(p + 4); }
inline std::string slurp(const std::string &path) {
    std::ifstream f(upath(path), std::ios::binary); if (!f) fail("cannot read " + path);
    return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
}
inline void unzip(const std::string &data, Sink &out) {
    const uint8_t *d = (const uint8_t *)data.data(); size_t n = data.size();
    size_t e = std::string::npos;
    for (size_t i = n >= 22 ? n - 22 : 0, lim = n > 65557 ? n - 65557 : 0;; i--) { if (le32(d + i) == 0x06054b50) { e = i; break; } if (i == lim || i == 0) break; }
    if (e == std::string::npos) fail("not a zip file (no end record)");
    unsigned count = le16(d + e + 10); size_t cd = le32(d + e + 16);
    if (count == 0xffff || cd == 0xffffffffu) fail("zip64 archives are not supported yet");
    for (unsigned k = 0; k < count; k++) {
        if (cd + 46 > n || le32(d + cd) != 0x02014b50) fail("bad zip directory");
        unsigned made = le16(d + cd + 4), method = le16(d + cd + 10), nl = le16(d + cd + 28), el = le16(d + cd + 30), cl = le16(d + cd + 32);
        uint32_t csize = le32(d + cd + 20), usize = le32(d + cd + 24), attr = le32(d + cd + 38), lh = le32(d + cd + 42);
        if (csize == 0xffffffffu || usize == 0xffffffffu || lh == 0xffffffffu) fail("zip64 entries are not supported yet");
        if (cd + 46 + nl > n) fail("bad zip directory");
        std::string name((const char *)d + cd + 46, nl);
        cd += 46 + nl + el + cl;
        if (name.empty() || name.rfind("__MACOSX/", 0) == 0) continue;
        unsigned mode = (made >> 8) == 3 ? attr >> 16 : 0;
        if (name.back() == '/') { out.dir(name); continue; }
        if ((size_t)lh + 30 > n || le32(d + lh) != 0x04034b50) fail("bad zip entry " + name);
        size_t start = (size_t)lh + 30 + le16(d + lh + 26) + le16(d + lh + 28);
        if (start + csize > n) fail("the zip is cut short at " + name);
        std::string content;
        if (method == 0) content.assign((const char *)d + start, csize);
        else if (method == 8) content = inflate(d + start, csize, usize);
        else fail("unsupported compression in " + name);
        if (content.size() != usize) fail("bad size for " + name);
        if ((mode & 0170000) == 0120000) out.link(name, content);
        else out.file(name, content, mode & 0111 ? 0755 : 0644);
    }
}

/* ---------------------------------------------------------------- .pkg (xar) with gzip cpio payloads */
inline void cpio(const std::string &data, Sink &out) {
    const char *d = data.data(); size_t n = data.size(), i = 0;
    auto oct = [&](size_t off, int len) { uint64_t v = 0; for (int k = 0; k < len; k++) v = v * 8 + (uint64_t)(d[off + k] - '0'); return v; };
    auto hex = [&](size_t off) { uint64_t v = 0; for (int k = 0; k < 8; k++) { char c = d[off + k]; v = v * 16 + (uint64_t)(c <= '9' ? c - '0' : (c | 32) - 'a' + 10); } return v; };
    while (i + 6 <= n) {
        bool newc = !data.compare(i, 6, "070701") || !data.compare(i, 6, "070702");
        if (!newc && data.compare(i, 6, "070707")) fail("unknown cpio format");
        size_t hdr = newc ? 110 : 76;
        if (i + hdr > n) fail("the cpio data ends too soon");
        uint64_t mode = newc ? hex(i + 14) : oct(i + 18, 6), nsz = newc ? hex(i + 94) : oct(i + 59, 6), fsz = newc ? hex(i + 54) : oct(i + 65, 11);
        size_t np = i + hdr;
        if (np + nsz > n || nsz == 0) fail("bad cpio entry");
        std::string name(d + np, nsz - 1);
        size_t dp = np + nsz; if (newc) dp = (dp + 3) & ~(size_t)3;
        if (dp + fsz > n) fail("the cpio data ends too soon");
        if (name == "TRAILER!!!") return;
        std::string body(d + dp, fsz);
        i = dp + fsz; if (newc) i = (i + 3) & ~(size_t)3;
        if (name == ".") continue;
        switch (mode & 0170000) {
        case 0040000: out.dir(name); break;
        case 0120000: out.link(name, body); break;
        case 0100000: out.file(name, body, mode & 0111 ? 0755 : 0644); break;
        default: break;
        }
    }
}
inline std::string unxz(const uint8_t *d, size_t n, size_t limit) {
    std::string r;
    if (const char *e = scion_xz(d, n, limit, &r, [](void *c, const uint8_t *p, size_t k) { ((std::string *)c)->assign((const char *)p, k); })) fail(e);
    return r;
}
/* "pbzx": the size of a piece, then pieces (its flags, its packed size, an xz stream or the bytes as they are) */
inline std::string unpbzx(const std::string &s) {
    const uint8_t *d = (const uint8_t *)s.data(); size_t n = s.size(), i = 12; std::string out;
    if (n < 12) fail("bad .pkg payload");
    const uint64_t piece = be64(d + 4); if (piece > (64 << 20)) fail("bad .pkg payload");
    while (i + 16 <= n) {
        uint64_t len = be64(d + i + 8); i += 16;
        if (len > n - i) fail("the .pkg is cut short");
        if (len >= 6 && !memcmp(d + i, "\xfd" "7zXZ", 6)) out += unxz(d + i, (size_t)len, (size_t)piece); else out.append(s, i, (size_t)len);
        if (out.size() > (uint64_t)16 << 30) fail("the archive is too large");
        i += (size_t)len;
    }
    return out;
}
inline void unxar(const std::string &data, Sink &out) {
    const uint8_t *d = (const uint8_t *)data.data(); size_t n = data.size();
    if (n < 28 || be32(d) != 0x78617221) fail("not a .pkg (xar) file");
    size_t hs = (d[4] << 8) | d[5]; uint64_t clen = be64(d + 8), ulen = be64(d + 16);
    if (hs + clen > n || ulen > (64 << 20)) fail("bad .pkg header");
    std::string toc = unzlib(std::string((const char *)d + hs, (size_t)clen), ulen);
    size_t heap = hs + (size_t)clen;
    /* the table of contents is XML: <file><name>..</name><type>..</type><data><offset>..</offset><length>..</length><encoding style=".."/></data> ..nested files.. </file> */
    struct F { std::string path, type, enc; uint64_t off = 0, len = 0, size = 0; };
    std::vector<F> files; std::vector<std::string> stack; std::vector<int> idx;
    for (size_t p = 0; (p = toc.find('<', p)) != std::string::npos;) {
        size_t q = toc.find('>', p); if (q == std::string::npos) break;
        std::string tag = toc.substr(p + 1, q - p - 1); p = q + 1;
        if (tag.empty() || tag[0] == '?' || tag[0] == '!') continue;
        bool closing = tag[0] == '/', selfclose = tag.back() == '/';
        std::string nm = tag.substr(closing, tag.find_first_of(" /", closing) - closing);
        if (closing) {
            if (nm == "file" && !idx.empty()) idx.pop_back();
            if (!stack.empty()) stack.pop_back();
            continue;
        }
        auto text = [&]() { size_t e = toc.find('<', p); return toc.substr(p, e - p); };
        bool inData = false; for (auto &s : stack) if (s == "data") inData = true;
        if (nm == "file") { F f; files.push_back(f); idx.push_back((int)files.size() - 1); }
        else if (!idx.empty()) {
            F &f = files[idx.back()];
            if (nm == "name" && !stack.empty() && stack.back() == "file") f.path = text();
            else if (nm == "type" && !stack.empty() && stack.back() == "file") f.type = text();
            else if (inData && nm == "offset") f.off = std::stoull(text());
            else if (inData && nm == "length") f.len = std::stoull(text());
            else if (inData && nm == "size") f.size = std::stoull(text());
            else if (inData && nm == "encoding") { size_t a = tag.find("style=\""); if (a != std::string::npos) f.enc = tag.substr(a + 7, tag.find('"', a + 7) - a - 7); }
        }
        if (!selfclose) stack.push_back(nm);
    }
    /* full paths: a file's name is relative to its parent <file>; recompute with the nesting */
    std::vector<std::string> full(files.size()); std::vector<int> par(files.size(), -1);
    {   size_t fi = 0; std::vector<int> open;
        for (size_t p = 0; (p = toc.find('<', p)) != std::string::npos;) {
            size_t q = toc.find('>', p); if (q == std::string::npos) break;
            std::string tag = toc.substr(p + 1, q - p - 1); p = q + 1;
            if (tag == "file" || tag.rfind("file ", 0) == 0) { par[fi] = open.empty() ? -1 : open.back(); open.push_back((int)fi); fi++; }
            else if (tag == "/file" && !open.empty()) open.pop_back();
        }
        for (size_t k = 0; k < files.size(); k++) full[k] = par[k] < 0 ? files[k].path : full[par[k]] + "/" + files[k].path;
    }
    auto content = [&](const F &f) {
        if (heap + f.off + f.len > n) fail("the .pkg is cut short");
        std::string raw((const char *)d + heap + f.off, (size_t)f.len);
        if (f.enc.find("gzip") != std::string::npos) return unzlib(raw, f.size);
        if (f.enc.find("bzip2") != std::string::npos || f.enc.find("lzma") != std::string::npos || f.enc.find("xz") != std::string::npos) fail("this .pkg uses a compression Scion cannot read yet (" + f.enc + ")");
        return raw;
    };
    bool any = false;
    for (size_t k = 0; k < files.size(); k++) {
        const F &f = files[k];
        std::string leaf = full[k].substr(full[k].find_last_of('/') == std::string::npos ? 0 : full[k].find_last_of('/') + 1);
        if (f.type != "file" || leaf != "Payload") continue;
        std::string pl = content(f);
        if (pl.compare(0, 4, "pbzx") == 0) pl = unpbzx(pl);
        else if (pl.size() > 2 && (uint8_t)pl[0] == 0x1f && (uint8_t)pl[1] == 0x8b) pl = gunzip(pl);
        cpio(pl, out); any = true;
    }
    if (!any) fail("no Payload in this .pkg (is it a product archive that downloads its parts?)");
}

/* ---------------------------------------------------------------- the entry points */
inline bool ends(const std::string &s, const char *e) {
    size_t n = strlen(e); if (s.size() < n) return false;
    for (size_t i = 0; i < n; i++) if (tolower((unsigned char)s[s.size() - n + i]) != e[i]) return false;
    return true;
}
inline bool is_archive(const std::string &path) { return ends(path, ".zip") || ends(path, ".pkg") || ends(path, ".dmg"); }
/* the X.app (with Contents/Info.plist) nearest to dir, at most four folders under it; "" if none. Beside another app, its
 * uninstaller is not the one meant; among several, the first by name */
inline std::string find_app(const std::string &dir) {
    std::vector<fs::path> level{upath(dir)};
    for (int depth = 0; depth < 5 && !level.empty(); depth++) {
        std::vector<fs::path> next; std::vector<std::pair<bool, std::string>> apps;
        for (auto &p : level) {
            std::error_code ec;
            for (auto &e : fs::directory_iterator(p, ec)) {
                if (!e.is_directory(ec)) continue;
                std::string nm = e.path().filename().u8string().empty() ? "" : std::string((const char *)e.path().filename().u8string().c_str());
                if (ends(nm, ".app") && fs::exists(e.path() / "Contents" / "Info.plist", ec)) {
                    std::string low = nm; for (char &c : low) c = (char)tolower((unsigned char)c);
                    apps.push_back({low.find("uninstall") != std::string::npos, std::string((const char *)e.path().u8string().c_str())});
                } else next.push_back(e.path());
            }
        }
        if (!apps.empty()) return std::min_element(apps.begin(), apps.end())->second;
        level = next;
    }
    return "";
}
/* the apps of a disk image; without any, what its installer packages hold */
inline void undmg(const std::string &data, const std::string &dest, Sink &out) {
    struct Ctx { Sink *out; std::string err; } c{&out, ""};
    ScionDmgOut o{&c,
        [](void *x, uint32_t kind, const uint8_t *p, size_t n, const uint8_t *l, size_t ln) {
            Ctx *c = (Ctx *)x; std::string name((const char *)p, n);
            try {
                c->out->close_file();
                if (kind == SCION_DMG_DIR) c->out->dir(name);
                else if (kind == SCION_DMG_LINK) c->out->link(name, std::string((const char *)l, ln));
                else c->out->open_file(name, kind == SCION_DMG_EXEC ? 0755 : 0644);
                return true;
            } catch (const Err &e) { c->err = e.what; } catch (const std::exception &e) { c->err = e.what(); }
            return false;
        },
        [](void *x, const uint8_t *d, size_t n) {
            Ctx *c = (Ctx *)x;
            try { c->out->write(d, n); return true; } catch (const Err &e) { c->err = e.what; }
            return false;
        }};
    const char *e = scion_dmg_extract((const uint8_t *)data.data(), data.size(), &o);
    if (e) fail(c.err.empty() ? e : c.err);
    out.close_file();
    if (!find_app(dest).empty()) return;
    std::vector<fs::path> pkgs;
    for (auto &f : fs::recursive_directory_iterator(upath(dest))) if (f.is_regular_file() && ends(std::string((const char *)f.path().u8string().c_str()), ".pkg")) pkgs.push_back(f.path());
    for (auto &p : pkgs) { unxar(slurp(std::string((const char *)p.u8string().c_str())), out); fs::remove(p); }
}
/* extracts archive into dest (made if needed) and returns the App.app inside; false with err set on failure */
inline bool extract(const std::string &archive, const std::string &dest, std::string &app, std::string &err) {
    try {
        std::string data = slurp(archive);
        Sink out(dest);
        if (ends(archive, ".zip")) unzip(data, out); else if (ends(archive, ".dmg")) undmg(data, dest, out); else unxar(data, out);
        out.finish();
        app = find_app(dest);
        if (app.empty()) fail("there is no App.app inside");
        return true;
    } catch (const Err &e) { err = e.what; }
    catch (const std::exception &e) { err = e.what(); }
    return false;
}

/* extract, once: dest is complete when it exists. Unpacked beside it and then renamed, so that two scions that open the same
 * file at the same time do not see each other's halves */
inline bool extract_once(const std::string &archive, const std::string &dest, std::string &app, std::string &err) {
    std::error_code ec; const fs::path d = upath(dest);
    if (!fs::exists(d / ".scion-ok", ec)) {
        fprintf(stderr, "scion: unpacking %s (once)...\n", archive.substr(archive.find_last_of("\\/") + 1).c_str());
#ifdef _WIN32
        const std::string part = dest + ".part" + std::to_string(GetCurrentProcessId());
#else
        const std::string part = dest + ".part" + std::to_string(getpid());
#endif
        fs::remove_all(upath(part), ec);
        if (!extract(archive, part, app, err)) { fs::remove_all(upath(part), ec); err = archive + ": " + err; return false; }
        std::ofstream(upath(part) / ".scion-ok") << "ok\n";
        if (!fs::exists(d / ".scion-ok", ec)) { fs::remove_all(d, ec); fs::rename(upath(part), d, ec); }   /* what is there without the mark is half of an older one */
        fs::remove_all(upath(part), ec);
    }
    app = find_app(dest);
    if (app.empty()) err = archive + ": there is no App.app inside";
    return !app.empty();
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
