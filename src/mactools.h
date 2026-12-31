/* mactools.h — the programs of macOS that apps start and other systems lack or have by the same name for something else (open).
 * proc.cpp starts scion itself for them: "scion mac-tool NAME ARGS". */
#pragma once
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>
namespace mactools {
/* the tool that `path` names, if scion is to answer for it; `here`: whether this computer has a program there */
inline std::string which(const std::string &path, const std::vector<std::string> &args, bool here) {
    if (path == "/usr/bin/open") return "open";
    if (path == "/usr/bin/getconf") for (auto &a : args) if (!a.compare(0, 12, "DARWIN_USER_")) return "getconf";
    if (!here && path == "/usr/bin/sw_vers") return "sw_vers";
    if (!here && path == "/usr/bin/pmset") return "pmset";
    return "";
}
/* open_it(target, app): shows a file or an address, with an app of the Mac if one is given (its folder); app alone: starts it */
template <class Open> int run(const std::vector<std::string> &a, Open open_it) {
    if (a.empty()) return 64;
    if (a[0] == "sw_vers") {
        std::string w = a.size() > 1 ? a[1] : ""; while (!w.empty() && w[0] == '-') w.erase(0, 1);
        if (w.empty()) printf("ProductName:\t\tmacOS\nProductVersion:\t\t14.6\nBuildVersion:\t\t23G80\n");
        else if (w == "productName") puts("macOS"); else if (w == "productVersion") puts("14.6"); else if (w == "buildVersion") puts("23G80"); else return 1;
        return 0;
    }
    if (a[0] == "getconf") {   /* the folders of confstr (libsystem.c) */
        const char *h = getenv("HOME"), *t = getenv("TMPDIR"); std::string home = h ? h : "", tmp = t ? t : "/tmp"; if (tmp.back() != '/') tmp += '/';
        for (auto &x : a) if (x == "DARWIN_USER_TEMP_DIR") puts(tmp.c_str()); else if (x == "DARWIN_USER_CACHE_DIR") printf("%s/Library/Caches/\n", home.c_str()); else if (x == "DARWIN_USER_DIR") printf("%s/Library/Caches/0/\n", home.c_str());
        return 0;
    }
    if (a[0] == "pmset") return 0;   /* (nothing about power that way) */
    if (a[0] == "open") {
        std::string app; std::vector<std::string> what; bool folder = false;
        for (size_t i = 1; i < a.size(); i++) {
            if (a[i] == "--args") break;
            if (a[i] == "-a" && i + 1 < a.size()) app = a[++i];
            else if (a[i] == "-b" || a[i] == "--env" || a[i] == "-i" || a[i] == "-o" || a[i] == "--stdin" || a[i] == "--stdout" || a[i] == "--stderr") i++;
            else if (a[i] == "-R" || a[i] == "--reveal") folder = true;
            else if (a[i].size() > 1 && a[i][0] == '-') continue;   /* -n -g -j -F -W -e -t */
            else what.push_back(a[i]);
        }
        if (app.size() < 5 || app.compare(app.size() - 4, 4, ".app") || app.find('/') == std::string::npos) app = "";   /* (by name: the system's own program for it does) */
        if (what.empty()) return app.empty() ? 1 : open_it("", app) ? 0 : 1;
        int rc = 0;
        for (auto w : what) {
            if (folder) { size_t k = w.find_last_of('/'); if (k != std::string::npos && k) w.resize(k); }
            if (!open_it(w, app)) { fprintf(stderr, "The file %s does not exist.\n", w.c_str()); rc = 1; }
        }
        return rc;
    }
    return 64;
}
}
