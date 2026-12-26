/* update.h — a newer release of Scion: what GitHub says of the latest one, and its file for this machine, downloaded and checked
 * against the SHA-256 GitHub has of it before anything uses it. Only when the user asks. What arrives is read in Rust (readers.h,
 * src/readers/src/updates.rs). The caller brings `get`, which fetches an https URL into a function (libcurl, WinHTTP). */
#pragma once
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <functional>
#include <string>
#include "readers.h"

namespace update {
using Sink = std::function<bool(const char *, size_t)>;                    /* false: stop */
using Get = std::function<bool(const std::string &url, const Sink &)>;     /* true: 200, all of it */
struct Release { std::string version, url, sha256, signature; uint64_t size = 0; uint32_t state = 0; };   /* url "": the release has no file of that name */

/* tests: another server (SCION_UPDATE_TEST=http://127.0.0.1:PORT) */
inline std::string server() { const char *t = getenv("SCION_UPDATE_TEST"); return t && !strncmp(t, "http://127.0.0.1:", 17) ? t : ""; }
inline std::string api_url() { std::string s = server(); return s.empty() ? "https://api.github.com/repos/inigo99/scion/releases/latest" : s + "/latest"; }
inline std::string files_url() { std::string s = server(); return s.empty() ? "https://github.com/inigo99/scion/releases/download/" : s + "/download/"; }

/* for the calls of readers.h: text into a std::string, an update into a Release */
inline void text(void *to, const uint8_t *s, size_t n) { ((std::string *)to)->assign((const char *)s, n); }
inline void told(void *to, const ScionUpdate *u) {
    Release &r = *(Release *)to; r.state = u->state; r.size = u->size;
    text(&r.version, u->version.p, u->version.n); text(&r.url, u->url.p, u->url.n); text(&r.sha256, u->sha256.p, u->sha256.n); text(&r.signature, u->signature.p, u->signature.n);
}
inline bool newer(const std::string &a, const std::string &b) { return scion_newer(a.c_str(), b.c_str()); }
/* the release in the API's answer, with its file called scion-<version><suffix>. version "": not an answer of the API */
inline Release parse(const std::string &json, const std::string &suffix) {
    Release r; scion_release((const uint8_t *)json.data(), json.size(), suffix.c_str(), files_url().c_str(), &r, told); return r;
}
inline Release latest(const Get &get, const std::string &suffix) {
    std::string body; bool ok = get(api_url(), [&](const char *p, size_t n) { body.append(p, n); return body.size() < (1u << 20); });
    return ok ? parse(body, suffix) : Release();
}
/* the file, written to `f`: "" when it is the one GitHub has, or why not */
inline std::string download(const Get &get, const Release &r, FILE *f, const std::function<void(int)> &percent) {
    ScionCheck *c = scion_check_new(nullptr, nullptr); uint64_t n = 0; bool wrote = true;
    bool ok = get(r.url, [&](const char *p, size_t k) {
        n += k; wrote = n <= r.size && fwrite(p, 1, k, f) == k; scion_check_add(c, (const uint8_t *)p, k);
        if (percent && r.size) percent((int)(n * 100 / r.size));
        return wrote;
    });
    const bool same = scion_check_end(c, r.sha256.c_str());
    if (fflush(f)) wrote = false;
    if (!wrote && n <= r.size) return "The update could not be saved: is the disk full?";
    const char *half = "The download stopped half way. Check your connection and try again.", *other = "The file that arrived is not the one GitHub has. Nothing was changed.";
    return n > r.size ? other : !ok || n < r.size ? half : !same ? other : "";
}
}   // namespace update
