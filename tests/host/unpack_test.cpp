// The archive reader (src/unpack.h): App.apps out of zips and .pkgs, and the archives it must refuse or tame. A host
// test, not run through Scion; it writes into a scratch folder under the system's temp folder. Build and run (R: src/readers'
// libscion_readers.a, for that system: cargo build --release --manifest-path src/readers/Cargo.toml --target-dir out/rust):
//   g++ -std=c++20 tests/host/unpack_test.cpp $R -o /tmp/unpack_test && /tmp/unpack_test                      (Linux)
//   x86_64-w64-mingw32-g++-posix -std=c++20 -static tests/host/unpack_test.cpp $R -lws2_32 -luserenv -lntdll -lbcrypt -o out/unpack_test.exe   (Windows)
#include "../../src/unpack.h"
#include <cstdio>
#include <cstdlib>
#ifdef _WIN32
#include <process.h>
#define getpid _getpid
#else
#include <unistd.h>
#endif
namespace fs = std::filesystem;
using unpack::u8;
using unpack::upath;

static int failures = 0;
#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); failures++; } } while (0)

/* a zip of stored entries: files, folders ("name/") and symlinks (target as the content, Unix mode 0120777) */
struct Entry { std::string name, data; bool link = false; uint16_t flags = 0; };
static void put16(std::string &s, unsigned v) { s += (char)(v & 0xff); s += (char)(v >> 8 & 0xff); }
static void put32(std::string &s, uint32_t v) { put16(s, v & 0xffff); put16(s, v >> 16); }
static std::string zip(const std::vector<Entry> &es) {
    std::string out, cd;
    for (auto &e : es) {
        uint32_t off = (uint32_t)out.size();
        put32(out, 0x04034b50); put16(out, 20); put16(out, e.flags); put16(out, 0); put32(out, 0); put32(out, 0);
        put32(out, (uint32_t)e.data.size()); put32(out, (uint32_t)e.data.size()); put16(out, (unsigned)e.name.size()); put16(out, 0);
        out += e.name; out += e.data;
        put32(cd, 0x02014b50); put16(cd, 3 << 8 | 20); put16(cd, 20); put16(cd, e.flags); put16(cd, 0); put32(cd, 0); put32(cd, 0);
        put32(cd, (uint32_t)e.data.size()); put32(cd, (uint32_t)e.data.size()); put16(cd, (unsigned)e.name.size());
        put16(cd, 0); put16(cd, 0); put16(cd, 0); put16(cd, 0);
        put32(cd, (uint32_t)(e.link ? 0120777 : 0100644) << 16); put32(cd, off);
        cd += e.name;
    }
    uint32_t cdoff = (uint32_t)out.size();
    out += cd;
    put32(out, 0x06054b50); put16(out, 0); put16(out, 0); put16(out, (unsigned)es.size()); put16(out, (unsigned)es.size());
    put32(out, (uint32_t)cd.size()); put32(out, cdoff); put16(out, 0);
    return out;
}
static std::vector<Entry> app(const std::string &dir) {   /* the least an App.app needs to be found */
    return {{dir + "/Contents/Info.plist", "<plist><dict/></plist>"}, {dir + "/Contents/MacOS/x", "program"}};
}
static void add(std::vector<Entry> &to, const std::vector<Entry> &more) { to.insert(to.end(), more.begin(), more.end()); }
static fs::path g_tmp;
static std::string write(const std::string &name, const std::string &data) {
    fs::path p = g_tmp / upath(name);
    std::ofstream(p, std::ios::binary) << data;
    return u8(p);
}
static std::string slurp(const fs::path &p) { std::ifstream f(p, std::ios::binary); return std::string(std::istreambuf_iterator<char>(f), {}); }
/* the error extract gives, "" when it succeeds */
static std::string extract_error(const std::string &archive) {
    std::vector<std::string> apps; std::string err;
    std::error_code ec; fs::remove_all(g_tmp / "x", ec);
    return unpack::extract(archive, u8(g_tmp / "x"), apps, err) ? "" : err;
}

int main() {
    g_tmp = fs::temp_directory_path() / ("scion-unpack-test-" + std::to_string(getpid()));
    fs::create_directories(g_tmp);
    const std::string cache = u8(g_tmp / "cache");

    {   /* symlinks: one inside the app is kept, the ones that lead out of the destination or onto themselves are not */
        auto es = app("Hello.app");
        es.push_back({"Hello.app/Contents/Resources/data.txt", "data"});
        es.push_back({"Hello.app/Contents/Resources/ok", "data.txt", true});
        es.push_back({"Hello.app/Contents/Resources/okdir", "../MacOS", true});
        es.push_back({"Applications", "/Applications", true});
        es.push_back({"Hello.app/abs", "/etc/hostname", true});
        es.push_back({"Hello.app/drive", "C:/Windows/win.ini", true});
        es.push_back({"Hello.app/back", "C:\\Windows\\win.ini", true});
        es.push_back({"Hello.app/up", "../../outside", true});
        es.push_back({"Hello.app/Contents/self", ".", true});
        es.push_back({"Hello.app/Contents/parent", "..", true});
        es.push_back({"Hello.app/Contents/loop", "../Contents", true});
        std::vector<std::string> apps; std::string err;
        int u = unpack::open_archive(write("links.zip", zip(es)), cache, apps, err);
        CHECK(u == 1);
        CHECK(apps.size() == 1);
        if (u == 1) {
            fs::path a = upath(apps[0]);
            CHECK(a.filename() == "Hello.app");
            CHECK(slurp(a / "Contents/Resources/ok") == "data");
            CHECK(slurp(a / "Contents/Resources/okdir/x") == "program");
            std::error_code ec;
            for (const char *gone : {"abs", "drive", "back", "up", "Contents/self", "Contents/parent", "Contents/loop"})
                CHECK(!fs::exists(a / gone, ec) && !fs::is_symlink(a / gone, ec));
            CHECK(!fs::exists(a.parent_path() / "Applications", ec) && !fs::is_symlink(a.parent_path() / "Applications", ec));
            CHECK(!fs::exists(a.parent_path().parent_path() / "outside", ec));
        }
    }
    {   /* links through links: made where they really land, the second would lead out of (or be in) another folder */
        auto es = app("A.app");
        es.push_back({"in/x", "x"}); es.push_back({"y/z", "z"});
        es.push_back({"A.app/b/c/d/dir", "../../../../in", true});            /* fine: in */
        es.push_back({"A.app/b/c/d/dir/up", "../../../../../y", true});       /* y by its name, but made in "in" it is far above */
        es.push_back({"in/up/planted", "z", true});
        es.push_back({"A.app/out", u8(g_tmp / "victim"), true}); es.push_back({"A.app/out/planted", "../b", true});
        fs::create_directories(g_tmp / "victim");
        CHECK(extract_error(write("chain.zip", zip(es))).empty());
        std::error_code ec; const fs::path root = fs::canonical(g_tmp / "x");
        CHECK(slurp(root / "A.app/b/c/d/dir/x") == "x");
        CHECK(fs::is_empty(g_tmp / "victim", ec));
        int links = 0;
        for (auto &e : fs::recursive_directory_iterator(root)) if (e.is_symlink()) {
            links++; fs::path to = fs::weakly_canonical(e.path(), ec), rel = to.lexically_relative(root);
            CHECK(!ec && !rel.empty() && *rel.begin() != "..");
        }
#ifndef _WIN32
        CHECK(links == 2);   /* dir, and planted in a real folder "out" */
#endif
    }
    {   /* several apps to add: a folder for each, so that removing one leaves the others; an uninstaller is not one */
        std::vector<Entry> es; add(es, app("B.app")); add(es, app("A.app")); add(es, app("Uninstall A.app"));
        std::vector<std::string> apps; std::string err;
        CHECK(unpack::open_archive(write("two.zip", zip(es)), cache, apps, err) == 1 && apps.size() == 2);
        const std::string old = unpack::own_folder(apps[0], cache); apps = unpack::split(apps, cache);
        CHECK(!fs::exists(upath(old)) && fs::exists(upath(apps[0]) / "Contents/Info.plist"));
        unpack::drop_folder(unpack::own_folder(apps[0], cache));
        CHECK(!fs::exists(upath(apps[0])) && fs::exists(upath(apps[1]) / "Contents/Info.plist"));
    }
    {   /* every app, shallowest first and by name; an app's own helper app is not one of them */
        std::vector<Entry> es;
        add(es, app("Zeta.app")); add(es, app("Alpha.app")); add(es, app("Deep/Inner/Gamma.app"));
        add(es, app("Alpha.app/Contents/Library/Helper.app"));
        es.push_back({"NotAnApp.app/readme", "no Info.plist"});
        std::vector<std::string> apps; std::string err;
        CHECK(unpack::open_archive(write("many.zip", zip(es)), cache, apps, err) == 1);
        CHECK(apps.size() == 3);
        if (apps.size() == 3) {
            CHECK(upath(apps[0]).filename() == "Alpha.app");
            CHECK(upath(apps[1]).filename() == "Zeta.app");
            CHECK(upath(apps[2]).filename() == "Gamma.app");
        }
        CHECK(unpack::many_apps_note("many.zip", apps).find("holds 3 apps") != std::string::npos);
        CHECK(unpack::many_apps_note("one.zip", {"x"}).empty());
    }
    {   /* told by content: a zip by another name opens; a folder and a missing file are not archives */
        std::string z = zip(app("Renamed.app"));
        CHECK(unpack::detect(write("download.bin", z)) == unpack::ZIP);
        std::vector<std::string> apps; std::string err;
        CHECK(unpack::open_archive(u8(g_tmp / "download.bin"), cache, apps, err) == 1);
        CHECK(unpack::detect(write("image.bin", std::string(600, 'x') + "koly" + std::string(508, '\0'))) == unpack::DMG);
        CHECK(unpack::detect(u8(g_tmp)) == unpack::NONE);
        CHECK(unpack::detect(u8(g_tmp / "missing.zip")) == unpack::NONE);
        CHECK(unpack::open_archive(write("program", "not an archive"), cache, apps, err) == 0);
        CHECK(unpack::detect(write("fake.zip", "not a zip at all")) == unpack::ZIP);   /* named as one: its reader explains */
        CHECK(unpack::open_archive(u8(g_tmp / "fake.zip"), cache, apps, err) == -1 && err.find("not a zip") != std::string::npos);
        CHECK(unpack::detect(write("tiny.pkg", "xar!")) == unpack::XAR);
    }
    {   /* the cache: the same archive is unpacked once; another one by the same name and size is unpacked again */
        std::string p = write("same.zip", zip(app("One.app")));
        std::string n1 = unpack::cache_name(p);
        std::vector<std::string> apps; std::string err;
        CHECK(unpack::open_archive(p, cache, apps, err) == 1);
        std::ofstream(upath(apps[0]) / "Contents" / "marker") << "kept";
        CHECK(unpack::open_archive(p, cache, apps, err) == 1);
        CHECK(fs::exists(upath(apps[0]) / "Contents" / "marker"));
        write("same.zip", zip(app("Two.app")));   /* the same length */
        CHECK(unpack::cache_name(p) != n1);
        CHECK(unpack::open_archive(p, cache, apps, err) == 1 && upath(apps[0]).filename() == "Two.app");
        CHECK(unpack::cache_name(write("same copy.zip", zip(app("Two.app")))) != unpack::cache_name(p));   /* the name counts too */
        std::string longname(200, 'a');
        CHECK(unpack::cache_name(write(longname.substr(0, 150) + ".zip", "PK")).size() < 90);
    }
    {   /* names that would leave the destination, or name a device on Windows */
        for (const char *bad : {"../evil", "a/../../evil", "/abs", "C:/x", "C:x", "a\\..\\..\\evil"}) {
            auto es = app("A.app"); es.push_back({bad, "x"});
            CHECK(extract_error(write("bad.zip", zip(es))).find("refusing the name") != std::string::npos);
        }
#ifdef _WIN32
        for (const char *dev : {"A.app/CON", "A.app/nul.", "A.app/Contents/com1", "LPT9/x"}) {
            auto es = app("A.app"); es.push_back({dev, "x"});
            CHECK(extract_error(write("dev.zip", zip(es))).find("device") != std::string::npos);
        }
#endif
        CHECK(!unpack::windows_device("con.txt") && !unpack::windows_device("COM0") && unpack::windows_device("Aux "));
    }
    {   /* damaged and hostile archives fail with a reason, and never crash */
        auto es = app("A.app"); es[0].flags = 1;
        CHECK(extract_error(write("enc.zip", zip(es))).find("encrypted") != std::string::npos);
        CHECK(!extract_error(write("short.zip", std::string("PK\3\4\0\0", 6))).empty());
        std::string z = zip(app("A.app"));
        for (size_t cut : {z.size() - 1, z.size() / 2, (size_t)30})
            CHECK(!extract_error(write("cut.zip", z.substr(0, cut))).empty());
        std::string x = "xar!";   /* a header whose table of contents is far larger than the file */
        put16(x, 0); x[4] = 0; x[5] = 28; x.resize(28, '\xff');
        CHECK(extract_error(write("big.pkg", x)).find("bad .pkg header") != std::string::npos);
        uint64_t saved = unpack::max_total;
        unpack::max_total = 100;   /* more data than allowed: stops */
        auto big = app("A.app"); big.push_back({"A.app/Contents/big", std::string(200, 'b')});
        CHECK(extract_error(write("huge.zip", zip(big))).find("too large") != std::string::npos);
        unpack::max_total = saved;
        /* a cpio header whose name size is not a number (found by fuzz_unpack: it made a size that wrapped around) */
        {
            std::string c = "070707" + std::string(53, '0') + "-77777" + std::string(11, '0') + "x";
            unpack::Sink dry("unused", true); bool threw = false;
            try { unpack::cpio(c, dry); } catch (const unpack::Err &) { threw = true; }
            CHECK(threw);
        }
        /* an archive with no app */
        CHECK(extract_error(write("noapp.zip", zip({{"readme.txt", "hi"}}))).find("no App.app") != std::string::npos);
    }
    {   /* inflate: a stream may not grow past what it claims, nor past max_inflate */
        /* one final stored deflate block of 5 bytes */
        std::string raw = std::string("\x01\x05\x00\xfa\xff", 5) + "aaaaa";
        CHECK(unpack::inflate((const uint8_t *)raw.data(), raw.size()) == "aaaaa");
        uint64_t saved = unpack::max_inflate;
        unpack::max_inflate = 4;
        bool threw = false;
        try { unpack::inflate((const uint8_t *)raw.data(), raw.size()); } catch (const unpack::Err &) { threw = true; }
        CHECK(threw);
        unpack::max_inflate = saved;
    }
    {   /* progress: reported as files are written, with the total the zip's directory gives */
        uint64_t last = 0, total = 0; int calls = 0;
        std::vector<std::string> apps; std::string err;
        std::error_code ec; fs::remove_all(g_tmp / "p", ec);
        CHECK(unpack::extract(write("progress.zip", zip(app("P.app"))), u8(g_tmp / "p"), apps, err,
                              [&](uint64_t done, uint64_t t) { last = done; total = t; calls++; }));
        CHECK(calls == 2 && total == strlen("<plist><dict/></plist>") + strlen("program") && last == total);
    }
    std::error_code ec;
    fs::remove_all(g_tmp, ec);
    if (failures) { fprintf(stderr, "unpack: %d check(s) failed\n", failures); return 1; }
    printf("UNPACK OK\n");
    return 0;
}
