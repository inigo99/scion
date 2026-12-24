/* update.h — a newer release of Scion: what GitHub says of the latest one, and its file for this machine, downloaded and checked
 * against the SHA-256 GitHub has of it before anything uses it. Only when the user asks. The caller brings `get`, which fetches an
 * https URL into a function (libcurl, WinHTTP). */
#pragma once
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <functional>
#include <string>
#include "sha256.h"

namespace update {
using Sink = std::function<bool(const char *, size_t)>;                    /* false: stop */
using Get = std::function<bool(const std::string &url, const Sink &)>;     /* true: 200, all of it */
struct Release { std::string version, url, sha256; uint64_t size = 0; };   /* url "": the release has no file of that name */

/* tests: another server (SCION_UPDATE_TEST=http://127.0.0.1:PORT) */
inline std::string server() { const char *t = getenv("SCION_UPDATE_TEST"); return t && !strncmp(t, "http://127.0.0.1:", 17) ? t : ""; }
inline std::string api_url() { std::string s = server(); return s.empty() ? "https://api.github.com/repos/inigo99/scion/releases/latest" : s + "/latest"; }
inline std::string files_url() { std::string s = server(); return s.empty() ? "https://github.com/inigo99/scion/releases/download/" : s + "/download/"; }

inline bool newer(const std::string &a, const std::string &b) {   /* "0.4.10" > "0.4.9": numbers, not text */
    for (size_t i = 0, j = 0; i < a.size() || j < b.size();) {
        uint64_t x = 0, y = 0;   /* (a build number may be a date and time) */
        while (i < a.size() && a[i] != '.') x = x * 10 + (isdigit((unsigned char)a[i]) ? uint64_t(a[i] - '0') : 0), i++;
        while (j < b.size() && b[j] != '.') y = y * 10 + (isdigit((unsigned char)b[j]) ? uint64_t(b[j] - '0') : 0), j++;
        i++; j++;
        if (x != y) return x > y;
    }
    return false;
}
/* the value of "key" in s, from p up to `end`: a string's text (GitHub escapes nothing in these), or a number's digits */
inline std::string value(const std::string &s, const char *key, size_t p, size_t end) {
    std::string k = std::string("\"") + key + "\""; p = s.find(k, p); if (p == std::string::npos || p >= end) return "";
    p += k.size(); while (p < s.size() && (isspace((unsigned char)s[p]) || s[p] == ':')) p++;
    if (p < s.size() && s[p] == '"') { size_t q = s.find('"', p + 1); return q == std::string::npos ? "" : s.substr(p + 1, q - p - 1); }
    size_t q = p; while (q < s.size() && isdigit((unsigned char)s[q])) q++;
    return s.substr(p, q - p);
}
/* the release in the API's answer, with its file called scion-<version><suffix>. version "": not an answer of the API */
inline Release parse(const std::string &json, const std::string &suffix) {
    Release r; std::string v = value(json, "tag_name", 0, json.size()); if (!v.empty() && v[0] == 'v') v.erase(0, 1);
    if (v.empty() || v.find_first_not_of("0123456789.") != std::string::npos) return r;
    r.version = v; const std::string name = "scion-" + v + suffix; if (suffix.empty()) return r;
    for (size_t p = json.find("\"assets\""); p != std::string::npos && (p = json.find("\"name\"", p)) != std::string::npos; p += 6) {
        size_t end = json.find("\"name\"", p + 6); if (end == std::string::npos) end = json.size();
        if (value(json, "name", p, end) != name) continue;
        std::string d = value(json, "digest", p, end), u = value(json, "browser_download_url", p, end);
        if (d.size() == 71 && !d.compare(0, 7, "sha256:") && u == files_url() + "v" + v + "/" + name) {
            r.sha256 = d.substr(7); r.url = u; r.size = strtoull(value(json, "size", p, end).c_str(), nullptr, 10);
        }
        break;
    }
    return r;
}
inline Release latest(const Get &get, const std::string &suffix) {
    std::string body; bool ok = get(api_url(), [&](const char *p, size_t n) { body.append(p, n); return body.size() < (1u << 20); });
    return ok ? parse(body, suffix) : Release();
}
/* the file, written to `f`: "" when it is the one GitHub has, or why not */
inline std::string download(const Get &get, const Release &r, FILE *f, const std::function<void(int)> &percent) {
    sha256_ctx c; sha256_Init(&c); uint64_t n = 0; bool wrote = true;
    bool ok = get(r.url, [&](const char *p, size_t k) {
        n += k; wrote = n <= r.size && fwrite(p, 1, k, f) == k; sha256_Update(&c, p, (uint32_t)k);
        if (percent && r.size) percent((int)(n * 100 / r.size));
        return wrote;
    });
    unsigned char md[32]; sha256_Final(md, &c); char hex[65]; for (int i = 0; i < 32; i++) snprintf(hex + 2 * i, 3, "%02x", md[i]);
    if (fflush(f)) wrote = false;
    if (!wrote && n <= r.size) return "The update could not be saved: is the disk full?";
    const char *half = "The download stopped half way. Check your connection and try again.", *other = "The file that arrived is not the one GitHub has. Nothing was changed.";
    return n > r.size ? other : !ok || n < r.size ? half : r.sha256 != hex ? other : "";
}
}   // namespace update
