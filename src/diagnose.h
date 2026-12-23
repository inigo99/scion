/* diagnose.h — `scion diagnose [--seconds N] [--arch x86_64|arm64] <App.app | program>`.
 * Runs the program for a while with the diagnosing switches on (SCION_TOLERANT, SCION_TRACE_MSG, SCION_TRACE) and prints
 * what it is missing, most wanted first, as Markdown: the Objective-C methods nothing implements, the imports no library
 * exports, a shims.conf to try (docs/shims.md) and a link that opens a compatibility report with the result.
 * scripts/trace-report.py does the same from a source checkout; this one ships with Scion. */
#pragma once
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <set>
#include <string>
#include <vector>
#include <algorithm>
#include "profile.h"
#ifdef _WIN32
#include <direct.h>
#else
#include <signal.h>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <sys/stat.h>
#include <sys/wait.h>
#endif

#ifdef _WIN32
#define SCION_SHIMS_CONF "%APPDATA%\\scion\\shims.conf"
#else
#define SCION_SHIMS_CONF "~/.config/scion/shims.conf"
#endif

namespace diagnose {

struct Result { std::map<std::string, int> sels; std::set<std::string> imports; std::vector<std::string> tail; int status = 0; };

/* one stderr line: `[tolerant] -sel to Class`, `[msg] -[Class sel] (not implemented)`, `[scion] unimplemented import: SYM` */
inline void parse_line(const std::string &l, Result &r) {
    auto starts = [&](const char *p) { return l.compare(0, strlen(p), p) == 0; };
    if (starts("[tolerant] ") && l.size() > 13 && (l[11] == '-' || l[11] == '+')) {
        size_t sp = l.find(" to ", 12);
        if (sp != std::string::npos) r.sels[std::string(1, l[11]) + "[" + l.substr(sp + 4) + " " + l.substr(12, sp - 12) + "]"]++;
    } else if (starts("[msg] ") && l.size() > 8 && l.find("(not implemented)") != std::string::npos) {
        size_t e = l.find(']', 7); if (e != std::string::npos) r.sels[l.substr(6, e - 5)]++;
    } else if (starts("[scion] unimplemented import: ")) r.imports.insert(l.substr(30));
    else if (!starts("[msg]") && !starts("[scion]") && !starts("[trace]") && !l.empty()) {
        r.tail.push_back(l); if (r.tail.size() > 15) r.tail.erase(r.tail.begin());
    }
}

inline std::string url_encode(const std::string &s) {
    std::string o; char b[4];
    for (unsigned char c : s) { if (isalnum(c) || c == '-' || c == '_' || c == '.') o += (char)c; else { snprintf(b, sizeof b, "%%%02X", c); o += b; } }
    return o;
}

#ifndef _WIN32
inline double now() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

#endif
/* "Try with fixes": the app's profile (profile.h) answers what it asks for in vain with nothing, instead of stopping it.
 * A profile the user wrote is never touched. Returns its path, "" if it could not be written. */
inline const char *fixes_mark() { return "# Written by Scion (\"Try with fixes\"): delete this file to go back\n"; }
inline std::string fixes_path(const std::string &bundle_id) {
    std::string c = profile::config_dir();
    return c.empty() || bundle_id.empty() ? "" : c + "/profiles/" + profile::safe_id(bundle_id) + ".conf";
}
inline bool has_fixes(const std::string &bundle_id) {   /* ours, not the user's */
    std::string p = fixes_path(bundle_id); FILE *f = p.empty() ? nullptr : fopen(p.c_str(), "rb"); if (!f) return false;
    char b[256] = ""; size_t n = fread(b, 1, strlen(fixes_mark()), f); fclose(f);
    return std::string(b, n) == fixes_mark();
}
inline std::string write_fixes(const std::string &bundle_id, const Result &r) {
    std::string p = fixes_path(bundle_id), old;
    if (p.empty() || r.sels.empty() || (profile::readable(p) && !has_fixes(bundle_id))) return "";
    for (size_t i = 1; i < p.size(); i++) if (p[i] == '/' || p[i] == '\\') {
#ifdef _WIN32
        _mkdir(p.substr(0, i).c_str());
#else
        mkdir(p.substr(0, i).c_str(), 0755);
#endif
    }
    if (FILE *f = fopen(p.c_str(), "rb")) { char b[4096]; size_t n; while ((n = fread(b, 1, sizeof b, f)) > 0) old.append(b, n); fclose(f); }
    if (old.empty()) old = fixes_mark();
    for (auto &s : r.sels) { std::string l = "shim " + s.first + " = 0\n"; if (old.find(l) == std::string::npos) old += l; }   /* each try may get the app further, to new ones */
    FILE *f = fopen(p.c_str(), "wb"); if (!f) return "";
    bool ok = fwrite(old.data(), 1, old.size(), f) == old.size(); ok = !fclose(f) && ok;
    return ok ? p : "";
}

/* the Markdown for a result: kept apart from the process handling so a test can feed it a log */
inline std::string report(const Result &r, const std::string &app, int top = 40) {
    std::string o = "## What this app is missing\n\n";
    o += "Exit status: `" + std::to_string(r.status) + "`\n\n";
    std::vector<std::pair<std::string, int>> v(r.sels.begin(), r.sels.end());
    std::stable_sort(v.begin(), v.end(), [](auto &a, auto &b) { return a.second > b.second; });
    o += "### Objective-C methods nothing implements (" + std::to_string(v.size()) + ")\n\n";
    if (v.empty()) o += "None seen.\n\n";
    else {
        o += "| method | sent |\n|---|---:|\n";
        for (size_t i = 0; i < v.size() && (int)i < top; i++) o += "| `" + v[i].first + "` | " + std::to_string(v[i].second) + " |\n";
        o += "\nTo try the app without them, save this as `" SCION_SHIMS_CONF "` (each line answers that message with 0/nil; "
             "change it to YES or a number where the app needs it, docs/shims.md):\n\n```\n";
        for (size_t i = 0; i < v.size() && (int)i < top; i++) o += "shim " + v[i].first + " = 0\n";
        o += "```\n\n";
    }
    o += "### Imports no library exports (" + std::to_string(r.imports.size()) + ")\n\n";
    if (r.imports.empty()) o += "None seen.\n\n";
    else { int n = 0; for (auto &s : r.imports) { if (n++ >= top) break; o += "- `" + s + "`\n"; } o += "\n"; }
    if (r.status != 0 && !r.tail.empty()) { o += "### Last lines of output\n\n```\n"; for (auto &t : r.tail) o += t + "\n"; o += "```\n\n"; }
    std::string leaf = app.substr(app.find_last_of("/\\") == std::string::npos ? 0 : app.find_last_of("/\\") + 1);
    o += "Report how it went: https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml&title=" + url_encode(leaf) + "\n";
    return o;
}

/* runs `self app` and reads its stderr for `seconds` */
#ifdef _WIN32
inline Result run(const std::string &self, const std::vector<std::string> &app, double seconds, const char *arch) {
    Result r; r.status = 127;
    SECURITY_ATTRIBUTES sa{sizeof sa, nullptr, TRUE}; HANDLE rd, wr;
    if (!CreatePipe(&rd, &wr, &sa, 0)) return r;
    SetHandleInformation(rd, HANDLE_FLAG_INHERIT, 0);
    HANDLE nul = CreateFileW(L"NUL", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, OPEN_EXISTING, 0, nullptr);
    std::wstring cmd = L"\"" + u8w(self) + L"\"";
    for (auto &a : app) cmd += L" \"" + u8w(a) + L"\"";
    const wchar_t *names[] = {L"SCION_TOLERANT", L"SCION_TRACE_MSG", L"SCION_TRACE", L"SCION_ARCH"};   /* set here for the child, and put back */
    std::wstring old[4]; bool had[4];
    for (int i = 0; i < 4; i++) { wchar_t b[256]; DWORD n = GetEnvironmentVariableW(names[i], b, 256); had[i] = n > 0 && n < 256; if (had[i]) old[i] = b; }
    for (int i = 0; i < 3; i++) SetEnvironmentVariableW(names[i], L"1");
    if (arch) SetEnvironmentVariableW(names[3], u8w(arch).c_str());
    STARTUPINFOW si{sizeof si}; si.dwFlags = STARTF_USESTDHANDLES; si.hStdInput = si.hStdOutput = nul; si.hStdError = wr;
    PROCESS_INFORMATION pi{}; HANDLE job = CreateJobObjectW(nullptr, nullptr);   /* what the app starts ends with it */
    bool ok = CreateProcessW(nullptr, cmd.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW | CREATE_SUSPENDED, nullptr, nullptr, &si, &pi);
    for (int i = 0; i < 4; i++) SetEnvironmentVariableW(names[i], had[i] ? old[i].c_str() : nullptr);
    CloseHandle(wr); CloseHandle(nul);
    if (!ok) { CloseHandle(rd); CloseHandle(job); return r; }
    AssignProcessToJobObject(job, pi.hProcess); ResumeThread(pi.hThread);
    ULONGLONG end = GetTickCount64() + (ULONGLONG)(seconds * 1000); std::string buf; bool killed = false;
    for (;;) {
        DWORD n = 0, k = 0; char b[4096];
        if (!PeekNamedPipe(rd, nullptr, 0, nullptr, &n, nullptr)) break;   /* closed: the app ended */
        if (n && ReadFile(rd, b, sizeof b, &k, nullptr) && k) {
            buf.append(b, k);
            size_t a; while ((a = buf.find('\n')) != std::string::npos) { std::string l = buf.substr(0, a); if (!l.empty() && l.back() == '\r') l.pop_back(); parse_line(l, r); buf.erase(0, a + 1); }
        } else if (GetTickCount64() >= end) { killed = true; TerminateJobObject(job, 1); break; }
        else Sleep(20);
    }
    if (!buf.empty()) parse_line(buf, r);
    WaitForSingleObject(pi.hProcess, 5000);
    DWORD rc = 0; GetExitCodeProcess(pi.hProcess, &rc);
    r.status = killed ? 0 : (int)rc;   /* still running when time ran out: it got as far as it could */
    CloseHandle(rd); CloseHandle(job); CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
    return r;
}
#else
inline Result run(const std::string &self, const std::vector<std::string> &app, double seconds, const char *arch) {
    Result r; int p[2];
    if (pipe(p)) { r.status = 127; return r; }
    pid_t pid = fork();
    if (pid == 0) {
        setsid(); dup2(p[1], 2); close(p[0]); close(p[1]);
        int nul = open("/dev/null", O_WRONLY); if (nul >= 0) { dup2(nul, 1); close(nul); }
        setenv("SCION_TOLERANT", "1", 1); setenv("SCION_TRACE_MSG", "1", 1); setenv("SCION_TRACE", "1", 1);
        if (arch) setenv("SCION_ARCH", arch, 1);
        std::vector<char *> a = {(char *)self.c_str()};
        for (auto &s : app) a.push_back((char *)s.c_str());
        a.push_back(nullptr); execv(self.c_str(), a.data()); _exit(127);
    }
    close(p[1]);
    double end = now() + seconds; std::string buf; bool done = false, killed = false;
    while (!done) {
        int wait_ms = (int)std::max(0.0, (end - now()) * 1000);
        pollfd pf = {p[0], POLLIN, 0};
        int n = poll(&pf, 1, wait_ms);
        if (n > 0) {
            char b[4096]; ssize_t k = read(p[0], b, sizeof b);
            if (k <= 0) done = true;
            else { buf.append(b, (size_t)k); size_t a; while ((a = buf.find('\n')) != std::string::npos) { parse_line(buf.substr(0, a), r); buf.erase(0, a + 1); } }
        } else if (n == 0 && now() >= end) { killed = true; kill(-pid, SIGTERM); usleep(300000); kill(-pid, SIGKILL); break; }
    }
    if (!buf.empty()) parse_line(buf, r);
    close(p[0]);
    int st = 0; waitpid(pid, &st, 0);
    r.status = killed ? 0 : WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st);   /* still running when time ran out: it got as far as it could */
    return r;
}

#endif

inline int main_cmd(const std::string &self, int argc, char **argv) {   /* argv: the arguments after "diagnose" */
    double seconds = 20; const char *arch = nullptr; std::vector<std::string> app; bool fix = false;
    for (int i = 0; i < argc; i++) {
        if (!strcmp(argv[i], "--seconds") && i + 1 < argc) seconds = atof(argv[++i]);
        else if (!strcmp(argv[i], "--arch") && i + 1 < argc) arch = argv[++i];
        else if (!strcmp(argv[i], "--fix")) fix = true;   /* the window's "Try with fixes" */
        else if (!strcmp(argv[i], "--parse") && i + 1 < argc) {   /* a log saved earlier (or '-'), nothing is run */
            FILE *f = !strcmp(argv[i + 1], "-") ? stdin : fopen(argv[i + 1], "r");
            if (!f) { fprintf(stderr, "scion: cannot read %s\n", argv[i + 1]); return 1; }
            Result r; char b[4096]; while (fgets(b, sizeof b, f)) { std::string l = b; while (!l.empty() && (l.back() == '\n' || l.back() == '\r')) l.pop_back(); parse_line(l, r); }
            fputs(report(r, "app").c_str(), stdout); return 0;
        } else app.push_back(argv[i]);
    }
    if (app.empty()) { fprintf(stderr, "usage: scion diagnose [--fix] [--seconds N] [--arch x86_64|arm64] <App.app | program> [args]\n       scion diagnose --parse <log>\n"); return 2; }
    fprintf(stderr, "scion: running %s for %g seconds to see what it is missing...\n", app[0].c_str(), seconds);
    Result r = run(self, app, seconds, arch);
    fputs(report(r, app[0]).c_str(), stdout);
    if (fix && !r.sels.empty()) {
        mw_bundle_executable(app[0]); std::string p = write_fixes(g_bundle_id, r);
        if (p.empty()) { fprintf(stderr, "scion: no fixes written: they need an App.app without a profile of yours\n"); return 1; }
        fprintf(stderr, "scion: the app starts without those now. To go back, delete %s\n", p.c_str());
    }
    return 0;
}

}   // namespace diagnose
