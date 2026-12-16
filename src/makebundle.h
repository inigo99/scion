/* makebundle.h — `scion bundle`: wraps a macOS executable (what SwiftPM builds with Scion's Swift SDK) in an app
 * bundle, so it runs as an app, has an icon and `scion install` adds it to the system's menus:
 *   scion bundle <executable> [--name Name] [--id bundle.id] [--version 1.0] [--icon icon.png|icon.icns] [-o dir]
 * -> <dir>/<Name>.app (dir: the current one): Contents/MacOS/<Name>, Contents/Info.plist, the icon in
 * Contents/Resources, and SwiftPM's resource bundles (<Package>_<Target>.bundle next to the executable) at the top of
 * the .app, where SwiftPM's Bundle.module looks (Bundle.main.bundleURL). Shared by the Windows and Linux hosts. */
#pragma once
#include <cctype>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace mwfs = std::filesystem;

/* UTF-8 <-> path on both hosts (a plain std::string path is the ANSI code page on Windows) */
static mwfs::path mb_path(const std::string &s) { return mwfs::path(std::u8string(s.begin(), s.end())); }
static std::string mb_str(const mwfs::path &p) { auto u = p.u8string(); return std::string(u.begin(), u.end()); }

static std::string mb_xml(const std::string &s) {
    std::string o;
    for (char c : s) switch (c) { case '&': o += "&amp;"; break; case '<': o += "&lt;"; break; case '>': o += "&gt;"; break; default: o += c; }
    return o;
}
static bool mb_read(const mwfs::path &p, std::string &out) {
    std::ifstream f(p, std::ios::binary); if (!f) return false;
    std::ostringstream s; s << f.rdbuf(); out = s.str(); return true;
}
/* a PNG becomes a one-image .icns (the PNG as an 'ic10' entry), which macOS and `scion install` both read */
static std::string mb_png_icns(const std::string &png) {
    auto be32 = [](uint32_t v) { std::string s(4, 0); for (int i = 0; i < 4; i++) s[i] = (char)(v >> (24 - 8 * i)); return s; };
    return "icns" + be32((uint32_t)png.size() + 16) + "ic10" + be32((uint32_t)png.size() + 8) + png;
}

static int mw_make_bundle(const std::vector<std::string> &args) {
    std::string exe, name, id, version = "1.0", icon, outdir = ".";
    for (size_t i = 0; i < args.size(); i++) {
        const std::string &a = args[i];
        bool more = i + 1 < args.size();
        if (a == "--name" && more) name = args[++i];
        else if (a == "--id" && more) id = args[++i];
        else if (a == "--version" && more) version = args[++i];
        else if (a == "--icon" && more) icon = args[++i];
        else if (a == "-o" && more) outdir = args[++i];
        else if (exe.empty() && a[0] != '-') exe = a;
        else { exe.clear(); break; }
    }
    if (exe.empty()) {
        fprintf(stderr, "usage: scion bundle <executable> [--name Name] [--id bundle.id] [--version 1.0] [--icon icon.png|.icns] [-o dir]\n");
        return 2;
    }
    mwfs::path src = mb_path(exe);
    std::string bin;
    if (!mb_read(src, bin) || bin.size() < 4) { fprintf(stderr, "scion bundle: cannot read %s\n", exe.c_str()); return 1; }
    uint32_t magic = (uint8_t)bin[0] | (uint8_t)bin[1] << 8 | (uint8_t)bin[2] << 16 | (uint32_t)(uint8_t)bin[3] << 24;
    if (magic != 0xfeedfacf && magic != 0xbebafeca) { fprintf(stderr, "scion bundle: %s is not a macOS (Mach-O) executable\n", exe.c_str()); return 1; }
    if (name.empty()) name = mb_str(src.filename());
    if (id.empty()) {   /* local.scion.<name>, in the characters a bundle identifier allows */
        id = "local.scion.";
        for (char c : name) id += isalnum((unsigned char)c) || c == '-' || c == '.' ? c : '-';
    }
    mwfs::path app = mb_path(outdir) / mb_path(name + ".app");
    std::error_code ec;
    if (mwfs::exists(app)) {
        if (!mwfs::exists(app / "Contents" / "Info.plist")) { fprintf(stderr, "scion bundle: %s exists and is not an app bundle\n", mb_str(app).c_str()); return 1; }
        mwfs::remove_all(app, ec);   /* (an older build of the same app) */
    }
    mwfs::create_directories(app / "Contents" / "MacOS", ec);
    mwfs::create_directories(app / "Contents" / "Resources", ec);
    mwfs::path dst = app / "Contents" / "MacOS" / mb_path(name);
    if (!mwfs::copy_file(src, dst, mwfs::copy_options::overwrite_existing, ec)) { fprintf(stderr, "scion bundle: cannot write %s\n", mb_str(dst).c_str()); return 1; }
    mwfs::permissions(dst, mwfs::perms::owner_exec | mwfs::perms::group_exec | mwfs::perms::others_exec, mwfs::perm_options::add, ec);
    std::string iconfile;
    if (!icon.empty()) {
        std::string data;
        if (!mb_read(mb_path(icon), data)) { fprintf(stderr, "scion bundle: cannot read %s\n", icon.c_str()); return 1; }
        if (data.size() > 8 && !memcmp(data.data(), "\x89PNG", 4)) data = mb_png_icns(data);
        else if (data.size() < 8 || memcmp(data.data(), "icns", 4)) { fprintf(stderr, "scion bundle: %s is neither a PNG nor an .icns\n", icon.c_str()); return 1; }
        iconfile = name + ".icns";
        std::ofstream(app / "Contents" / "Resources" / mb_path(iconfile), std::ios::binary) << data;
    }
    int resources = 0;
    for (auto &e : mwfs::directory_iterator(src.has_parent_path() ? src.parent_path() : mwfs::path("."), ec))
        if (e.is_directory() && e.path().extension() == ".bundle") {
            mwfs::copy(e.path(), app / e.path().filename(), mwfs::copy_options::recursive | mwfs::copy_options::overwrite_existing, ec);
            resources++;
        }
    std::string plist =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
        "<plist version=\"1.0\">\n<dict>\n"
        "\t<key>CFBundleDevelopmentRegion</key>\n\t<string>en</string>\n"
        "\t<key>CFBundleExecutable</key>\n\t<string>" + mb_xml(name) + "</string>\n"
        "\t<key>CFBundleIdentifier</key>\n\t<string>" + mb_xml(id) + "</string>\n"
        "\t<key>CFBundleInfoDictionaryVersion</key>\n\t<string>6.0</string>\n"
        "\t<key>CFBundleName</key>\n\t<string>" + mb_xml(name) + "</string>\n"
        "\t<key>CFBundlePackageType</key>\n\t<string>APPL</string>\n"
        "\t<key>CFBundleShortVersionString</key>\n\t<string>" + mb_xml(version) + "</string>\n"
        "\t<key>CFBundleVersion</key>\n\t<string>" + mb_xml(version) + "</string>\n" +
        (iconfile.empty() ? "" : "\t<key>CFBundleIconFile</key>\n\t<string>" + mb_xml(iconfile) + "</string>\n") +
        "\t<key>LSMinimumSystemVersion</key>\n\t<string>14.0</string>\n"
        "\t<key>NSHighResolutionCapable</key>\n\t<true/>\n"
        "\t<key>NSPrincipalClass</key>\n\t<string>NSApplication</string>\n"
        "</dict>\n</plist>\n";
    std::ofstream(app / "Contents" / "Info.plist", std::ios::binary) << plist;
    printf("%s (%s)%s%s\n", mb_str(app).c_str(), id.c_str(), iconfile.empty() ? "" : ", with its icon",
           resources ? (", " + std::to_string(resources) + " resource bundle" + (resources > 1 ? "s" : "")).c_str() : "");
    return 0;
}
