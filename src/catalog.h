/* catalog.h — apps that work with Scion, for who has none at hand: the window's page of apps to get (library.h) and `scion get`. Scion has
 * none of them: each comes from its author's own address, in the version that was tried (docs/compatibility.md), and only if it is byte for
 * byte that file (SHA-256). From then on it is an app like the others: Updates looks for its new versions. */
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include "appupdate.h"

namespace catalog {
struct Item { const char *id, *name, *what, *from, *license, *version, *url, *sha256; uint64_t size; uint32_t color; };   /* what: English, translated by i18n.h; from: where it comes from, to read; color: of its tile, until its icon is here */
inline const std::vector<Item> &all() {
    static const std::vector<Item> t = {
        {"org.p0deje.Maccy", "Maccy", "Keeps what you copy, to find it and paste it again", "github.com/p0deje/Maccy", "MIT", "2.8.0", "https://github.com/p0deje/Maccy/releases/download/2.8.0/Maccy.app.zip", "e684e1ce0c60d7cffd3a2b182dc37bd7e88c29967a64a431a2c71be65b1d27e0", 5288775, 0xFFD9577F},
        {"com.ridiculousfish.HexFiend", "Hex Fiend", "Opens any file, however large, byte by byte", "github.com/HexFiend/HexFiend", "BSD", "2.18.1", "https://github.com/HexFiend/HexFiend/releases/download/v2.18.1/Hex_Fiend_2.18.1.dmg", "837041623a21eaae59b9b6c0bb7f75533938ab96580861ee7e276bb926e0e076", 5390717, 0xFF3F6E8C},
        {"info.marcel-dierkes.KeepingYouAwake", "KeepingYouAwake", "A cup next to the clock: one click and the computer does not go to sleep", "github.com/newmarcel/KeepingYouAwake", "MIT", "1.6.8", "https://github.com/newmarcel/KeepingYouAwake/releases/download/1.6.8/KeepingYouAwake-1.6.8.zip", "8001a149b4490c008fdac19898bce9902d516c4aa6412a7eb0f9a37443b15c6b", 4510061, 0xFF6B5B4B},
    };
    return t;
}
inline const Item *find(const std::string &what) {   /* by its identifier or its name, in any case, spaces apart */
    auto low = [](const std::string &s) { std::string o; for (char c : s) if (c != ' ' && c != '-') o += (char)tolower((unsigned char)c); return o; };
    for (auto &i : all()) if (low(what) == low(i.id) || low(what) == low(i.name)) return &i;
    return nullptr;
}
/* as appupdate.h knows an app and a version found of it: its download, checks and unpacking are the same */
inline appupdate::App app(const Item &i) { appupdate::App a; a.id = i.id; a.name = i.name; a.version = i.version; return a; }
inline appupdate::Found found(const Item &i) { appupdate::Found f; f.state = appupdate::NEWER; f.how = appupdate::GITHUB; f.version = i.version; f.url = i.url; f.sha256 = i.sha256; f.size = i.size; return f; }

/* scion get [name or bundle id...]: without arguments, the list */
template <class Fetch, class Install> int command(int argc, char **argv, Fetch fetch, Install install) {
    int rc = 0;
    if (!argc) { for (auto &i : all()) printf("%-18s %-8s %s\n", i.name, i.version, i.what); puts("\nscion get <name> brings one from its author and adds it to your apps."); }
    for (int k = 0; k < argc; k++) {
        const Item *i = find(argv[k]); if (!i) { fprintf(stderr, "scion: \"%s\" is not in the list (scion get)\n", argv[k]); rc = 1; continue; }
        printf("%s %s, from %s (%s)\n", i->name, i->version, i->from, i->license); fflush(stdout);
        std::string path, why = fetch(app(*i), found(*i), path); if (why.empty()) why = install(path);
        if (!why.empty()) { fprintf(stderr, "scion: %s: %s\n", i->name, why.c_str()); rc = 1; }
        fflush(stdout);
    }
    return rc;
}
}   // namespace catalog
