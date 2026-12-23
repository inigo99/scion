/* update_linux.cpp — updating the AppImage in place (update.h): the new one takes the name of the old, so menu entries go on
 * working, and apps that are open keep the old one until they close. A package (.deb, .rpm, Flatpak) is updated by its manager. */
#include <curl/curl.h>
#include <sys/stat.h>
#include <unistd.h>
#include "update.h"
#include "scion.h"
#if __has_include("version.h")
#include "version.h"
#endif
#ifndef SCION_VERSION
#define SCION_VERSION "dev"
#endif

static size_t to_sink(char *p, size_t s, size_t n, void *u) { return (*(const update::Sink *)u)(p, s * n) ? s * n : 0; }
static bool get(const std::string &url, const update::Sink &sink) {
    CURL *c = curl_easy_init(); if (!c) return false;
    const char *protocols = update::server().empty() ? "https" : "http";
    curl_easy_setopt(c, CURLOPT_URL, url.c_str()); curl_easy_setopt(c, CURLOPT_USERAGENT, "Scion"); curl_easy_setopt(c, CURLOPT_FAILONERROR, 1L);
    curl_easy_setopt(c, CURLOPT_FOLLOWLOCATION, 1L); curl_easy_setopt(c, CURLOPT_PROTOCOLS_STR, protocols); curl_easy_setopt(c, CURLOPT_REDIR_PROTOCOLS_STR, protocols);
    curl_easy_setopt(c, CURLOPT_CONNECTTIMEOUT, 12L); curl_easy_setopt(c, CURLOPT_LOW_SPEED_LIMIT, 1000L); curl_easy_setopt(c, CURLOPT_LOW_SPEED_TIME, 30L);
    curl_easy_setopt(c, CURLOPT_NOSIGNAL, 1L); curl_easy_setopt(c, CURLOPT_WRITEFUNCTION, to_sink); curl_easy_setopt(c, CURLOPT_WRITEDATA, &sink);
    bool ok = curl_easy_perform(c) == CURLE_OK; curl_easy_cleanup(c); return ok;
}
static std::string appimage() {   /* "" when this is not one that can be replaced */
    const char *a = getenv("APPIMAGE"); char *full = a && *a ? realpath(a, nullptr) : nullptr; std::string p = full ? full : ""; free(full);
    return !p.empty() && !access(p.substr(0, p.find_last_of('/')).c_str(), W_OK) ? p : "";
}
MwUpdate mw_update_check() {
#ifdef __aarch64__
    const char *suffix = "-aarch64.AppImage";
#else
    const char *suffix = "-x86_64.AppImage";
#endif
    update::Release r = update::latest(get, suffix); MwUpdate u; u.version = r.version; u.newer = update::newer(r.version, SCION_VERSION);
    if (u.newer && !appimage().empty()) { u.url = r.url; u.sha256 = r.sha256; u.size = r.size; }
    return u;
}
std::string mw_update_install(const MwUpdate &u, const std::function<void(int)> &percent) {
    std::string old = appimage(), part = old + ".part"; if (old.empty() || u.url.empty()) return "This copy of Scion cannot update itself.";
    FILE *f = fopen(part.c_str(), "wbx"); if (!f && !unlink(part.c_str())) f = fopen(part.c_str(), "wbx");   /* what is left of an earlier try */
    if (!f) return "The update could not be saved: is the disk full?";
    update::Release r; r.version = u.version; r.url = u.url; r.sha256 = u.sha256; r.size = u.size;
    std::string why = update::download(get, r, f, percent); struct stat st;
    if (fchmod(fileno(f), !stat(old.c_str(), &st) ? (st.st_mode & 0777) | 0100 : 0755) || fsync(fileno(f))) { if (why.empty()) why = "The update could not be saved: is the disk full?"; }
    fclose(f);
    if (why.empty() && rename(part.c_str(), old.c_str())) why = "The update could not be saved: is the disk full?";
    if (!why.empty()) unlink(part.c_str());
    return why;
}
int mw_update_command() {   /* scion update */
    MwUpdate u = mw_update_check();
    if (u.version.empty()) { fprintf(stderr, "scion: could not reach GitHub to look for a new version\n"); return 1; }
    if (!u.newer) { printf("Scion %s is up to date (the newest release is %s).\n", SCION_VERSION, u.version.c_str()); return 0; }
    if (u.url.empty()) { printf("Scion %s is out (you have %s). Update it the way you installed it, or see https://github.com/inigo99/scion/releases/latest\n", u.version.c_str(), SCION_VERSION); return 0; }
    printf("Downloading Scion %s...\n", u.version.c_str()); fflush(stdout);
    std::string why = mw_update_install(u, nullptr); if (!why.empty()) { fprintf(stderr, "scion: %s\n", why.c_str()); return 1; }
    printf("Scion is now %s.\n", u.version.c_str()); return 0;
}
