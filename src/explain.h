/* Why `scion <path>` cannot run what it was given, in plain words (a double click on a shortcut shows it in a message box).
   Header only, used by the Windows and Linux hosts when the loader refuses the file. */
#pragma once
#include <algorithm>
#include <vector>
#include <ctype.h>
#include "doctor.h"

/* an exit code that means the program crashed: 128 and a (Darwin) signal, or a Windows exception. Not SIGTERM, SIGINT... */
inline bool mw_crash_code(unsigned long rc) {
    switch (rc) { case 128 + 4: case 128 + 5: case 128 + 6: case 128 + 8: case 128 + 10: case 128 + 11: case 128 + 12: return true; }
    return rc >= 0xC0000000ul && rc != 0xC000013Aul /* Ctrl+C, logging off */;
}
inline bool mw_is_dir(const std::string &p) {
#ifdef _WIN32
    DWORD a = GetFileAttributesW(u8w(p).c_str());
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
#else
    struct stat st; return !stat(p.c_str(), &st) && S_ISDIR(st.st_mode);
#endif
}

/* the schemes of an app's links (CFBundleURLTypes). Those of the web, mail and files stay with the programs that have them */
template <class P> inline std::vector<std::string> url_schemes(const P &info) {
    std::vector<std::string> out; const P *types = info.get("CFBundleURLTypes"); if (!types || types->t != P::ARR) return out;
    for (auto &t : types->a) if (const P *s = t.get("CFBundleURLSchemes"); s && s->t == P::ARR) for (auto &e : s->a) {
        std::string x = e.t == P::STR ? e.s : ""; bool ok = x.size() > 1 && x.size() < 64 && isalpha((unsigned char)x[0]);
        for (char &c : x) { if (!isalnum((unsigned char)c) && c != '+' && c != '-' && c != '.') ok = false; c = (char)tolower((unsigned char)c); }
        for (const char *no : {"http", "https", "mailto", "file", "ftp", "tel", "sms", "facetime", "data", "javascript", "about", "ms-settings", "x-apple.systempreferences"}) if (x == no) ok = false;
        if (ok && std::find(out.begin(), out.end(), x) == out.end()) out.push_back(x);
    }
    return out;
}

/* whether a program has both an Intel and an Apple Silicon version (a universal Mach-O) */
inline bool mw_is_universal(const std::string &program) {
#ifdef _WIN32
    FILE *f = _wfopen(u8w(program).c_str(), L"rb");
#else
    FILE *f = fopen(program.c_str(), "rb");
#endif
    unsigned char m[8] = {}; if (!f) return false;
    size_t n = fread(m, 1, 8, f); fclose(f);
    return n == 8 && m[0] == 0xCA && m[1] == 0xFE && m[2] == 0xBA && (m[3] == 0xBE || m[3] == 0xBF) && !m[4] && !m[5] && !m[6] && m[7] > 1 && m[7] < 8;   /* (a Java class starts the same: its version is 45 or more) */
}

inline std::string mw_why_not(const std::string &path, const std::string &detail = "") {
    auto ends = [&](const char *e) {
        size_t n = strlen(e);
        if (path.size() < n) return false;
        for (size_t i = 0; i < n; i++) if (tolower((unsigned char)path[path.size() - n + i]) != e[i]) return false;
        return true;
    };
    const std::string q = "\"" + path + "\"";
    if (!doctor::exists(path)) return q + " does not exist. Give scion a macOS program or an App.app folder.";
    if (mw_is_dir(path)) {
        if (ends(".app")) return q + " has no program inside (Contents/MacOS is missing or empty). Is the app complete?";
        return q + " is a folder, not an App.app. Give scion the App.app folder itself.";
    }
    if (ends(".xip") || ends(".7z") || ends(".rar") || ends(".gz") || ends(".xz") || ends(".bz2") || ends(".tar"))
        return q + " is an archive that Scion does not open. Unpack it and give scion the App.app inside; a .dmg, .zip or .pkg works as it is.";
    if (ends(".exe") || ends(".msi") || ends(".dll"))
        return q + " is a Windows program: run it directly. scion runs macOS programs.";
    if (!detail.empty()) return q + " cannot run here: " + detail + ".";
    return q + " is not a macOS program. scion runs 64-bit macOS programs (x86_64 or arm64, Mach-O) and App.app folders.";
}
