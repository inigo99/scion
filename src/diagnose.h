/* diagnose.h — `scion diagnose [--seconds N] [--arch x86_64|arm64] <App.app | program>` (Linux).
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
#include <signal.h>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <sys/wait.h>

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

inline double now() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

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
        o += "\nTo try the app without them, save this as `~/.config/scion/shims.conf` (each line answers that message with 0/nil; "
             "change it to YES or a number where the app needs it, docs/shims.md):\n\n```\n";
        for (size_t i = 0; i < v.size() && (int)i < top; i++) o += "shim " + v[i].first + " = 0\n";
        o += "```\n\n";
    }
    o += "### Imports no library exports (" + std::to_string(r.imports.size()) + ")\n\n";
    if (r.imports.empty()) o += "None seen.\n\n";
    else { int n = 0; for (auto &s : r.imports) { if (n++ >= top) break; o += "- `" + s + "`\n"; } o += "\n"; }
    if (r.status != 0 && !r.tail.empty()) { o += "### Last lines of output\n\n```\n"; for (auto &t : r.tail) o += t + "\n"; o += "```\n\n"; }
    std::string leaf = app.substr(app.find_last_of('/') == std::string::npos ? 0 : app.find_last_of('/') + 1);
    o += "Report how it went: https://github.com/inigo99/scion/issues/new?template=app_compatibility.yml&title=" + url_encode(leaf) + "\n";
    return o;
}

/* runs `self app` and reads its stderr for `seconds` */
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

inline int main_cmd(const std::string &self, int argc, char **argv) {   /* argv: the arguments after "diagnose" */
    double seconds = 20; const char *arch = nullptr; std::vector<std::string> app;
    for (int i = 0; i < argc; i++) {
        if (!strcmp(argv[i], "--seconds") && i + 1 < argc) seconds = atof(argv[++i]);
        else if (!strcmp(argv[i], "--arch") && i + 1 < argc) arch = argv[++i];
        else if (!strcmp(argv[i], "--parse") && i + 1 < argc) {   /* a log saved earlier (or '-'), nothing is run */
            FILE *f = !strcmp(argv[i + 1], "-") ? stdin : fopen(argv[i + 1], "r");
            if (!f) { fprintf(stderr, "scion: cannot read %s\n", argv[i + 1]); return 1; }
            Result r; char b[4096]; while (fgets(b, sizeof b, f)) { std::string l = b; while (!l.empty() && (l.back() == '\n' || l.back() == '\r')) l.pop_back(); parse_line(l, r); }
            fputs(report(r, "app").c_str(), stdout); return 0;
        } else app.push_back(argv[i]);
    }
    if (app.empty()) { fprintf(stderr, "usage: scion diagnose [--seconds N] [--arch x86_64|arm64] <App.app | program> [args]\n       scion diagnose --parse <log>\n"); return 2; }
    fprintf(stderr, "scion: running %s for %g seconds to see what it is missing...\n", app[0].c_str(), seconds);
    Result r = run(self, app, seconds, arch);
    fputs(report(r, app[0]).c_str(), stdout);
    return 0;
}

}   // namespace diagnose
