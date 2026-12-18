/* Why `scion <path>` cannot run what it was given, in plain words (a double click on a shortcut shows it in a message box).
   Header only, used by the Windows and Linux hosts when the loader refuses the file. */
#pragma once
#include <ctype.h>
#include "doctor.h"

inline bool mw_is_dir(const std::string &p) {
#ifdef _WIN32
    DWORD a = GetFileAttributesW(u8w(p).c_str());
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
#else
    struct stat st; return !stat(p.c_str(), &st) && S_ISDIR(st.st_mode);
#endif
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
    if (ends(".dmg") || ends(".xip") || ends(".pkg") || ends(".zip"))
        return q + " is a disk image or archive that Scion cannot open. A .zip or .pkg with an App.app works directly; for a .dmg, open it with 7-Zip and give scion the App.app inside.";
    if (ends(".exe") || ends(".msi") || ends(".dll"))
        return q + " is a Windows program: run it directly. scion runs macOS programs.";
    if (!detail.empty()) return q + " cannot run here: " + detail + ".";
    return q + " is not a macOS program. scion runs 64-bit macOS programs (x86_64 or arm64, Mach-O) and App.app folders.";
}
