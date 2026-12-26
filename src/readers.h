/* readers.h — the C interface of scion-readers (src/readers, Rust): the readers of the files that come with an app.
 * Built as a static library by src/build.sh (cargo). */

#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

/* ======================================================================= Mach-O (src/dyld.cpp) */

/* the slice to load: want = the CPU type to require, or 0 to prefer x86_64 (else arm64) */
bool scion_macho_slice(const uint8_t *file, size_t n, uint32_t want, size_t *off, size_t *len);

/* load commands, reported to cmd(ctx, kind, value); value is an offset from the slice unless noted */
enum { SCION_LC_SEGMENT = 1, SCION_LC_DYLD_INFO, SCION_LC_CHAINED_FIXUPS, SCION_LC_EXPORTS_TRIE,
       SCION_LC_MAIN /* entry offset from __TEXT */, SCION_LC_UNIXTHREAD /* pc */,
       SCION_LC_DYLIB /* name */, SCION_LC_WEAK_DYLIB, SCION_LC_REEXPORT_DYLIB, SCION_LC_ID_DYLIB, SCION_LC_RPATH };
struct ScionMachoLayout { uint64_t lo, hi; bool arm; };   /* mapped address range */
/* an error, or NULL with *out filled in */
const char *scion_macho_commands(const uint8_t *slice, size_t n, void *ctx, void (*cmd)(void *ctx, uint32_t kind, uint64_t value),
                                 struct ScionMachoLayout *out);

/* the export trie; false when malformed (the entries reported so far stand) */
bool scion_macho_exports(const uint8_t *trie, size_t n, void *ctx,
                         void (*sym)(void *ctx, const uint8_t *name, size_t len, uint64_t value, bool absolute),
                         void (*reexport)(void *ctx, const uint8_t *name, size_t len, int32_t ordinal, const uint8_t *import, size_t import_len));

/* rebase and bind a mapped image: chained fixups when `chained` is set, else LC_DYLD_INFO's streams */
struct ScionMachoLink {
    uint8_t *mem; size_t size; int64_t slide; uint64_t mh_rt;
    const uint64_t *segs; size_t nsegs;            /* every LC_SEGMENT_64's vmaddr, in order */
    const uint8_t *chained; size_t chained_n;
    bool dyld_info;
    const uint8_t *rebase; size_t rebase_n;
    const uint8_t *bind; size_t bind_n;
    const uint8_t *lazy; size_t lazy_n;
    void *ctx;
    uint64_t (*resolve)(void *ctx, int32_t ordinal, const char *name, bool weak);
};
const char *scion_macho_link(const struct ScionMachoLink *l);   /* an error, or NULL */

/* ======================================================================= Info.plist and .icns (src/bundle.h) */
/* a property list, reported once read whole: ev(ctx, kind, bytes, len); false (nothing reported) if it is not one */
enum { SCION_PLIST_STR = 1, SCION_PLIST_ARRAY, SCION_PLIST_DICT, SCION_PLIST_END, SCION_PLIST_KEY };
bool scion_plist_parse(const uint8_t *f, size_t n, void *ctx, void (*ev)(void *ctx, uint32_t kind, const uint8_t *s, size_t len));
/* the PNG images of an .icns, the first of each width */
void scion_icns_pngs(const uint8_t *f, size_t n, void *ctx, void (*png)(void *ctx, uint32_t width, size_t off, size_t len));

/* ======================================================================= .metallib (src/metal/air2spv) */
/* each function's name and the offset and length of its bitcode in the file; an error, or NULL */
const char *scion_metallib_functions(const uint8_t *d, size_t n, void *ctx,
                                     void (*func)(void *ctx, const uint8_t *name, size_t len, size_t off, size_t size));

/* ======================================================================= disk images, .zip, .pkg and xz (src/unpack.h) */
/* the apps of a .dmg (or its .pkg files when it has none), entry by entry; a file's data follows it. Both callbacks answer
 * false to stop. An error, or NULL */
enum { SCION_OUT_DIR = 1, SCION_OUT_FILE, SCION_OUT_EXEC, SCION_OUT_LINK };
struct ScionOut {
    void *ctx;
    bool (*entry)(void *ctx, uint32_t kind, const uint8_t *path, size_t len, const uint8_t *link, size_t link_len);
    bool (*data)(void *ctx, const uint8_t *d, size_t n);
    void (*total)(void *ctx, uint64_t n);   /* the size of everything, from an archive that says it */
};
/* an answer that is text */
typedef void (*scion_text)(void *ctx, const uint8_t *s, size_t n);
const char *scion_dmg_extract(const uint8_t *d, size_t n, const struct ScionOut *out);
/* a .zip or a .pkg, by its first bytes; `most`: what one stream may unpack to. False, and the reason in `why` */
bool scion_archive_extract(const uint8_t *d, size_t n, uint64_t most, const struct ScionOut *out, void *ctx, scion_text why);
/* an entry's name, relative and checked; false, and the reason, for one that would leave the destination (or, on Windows, is a device) */
bool scion_entry_name(const uint8_t *name, size_t n, void *ctx, scion_text out);
/* where the symlink `name` -> `to` lands, relative to the destination; false when it leads out of it or onto itself */
bool scion_link_target(const uint8_t *name, size_t n, const uint8_t *to, size_t to_len, void *ctx, scion_text out);
/* one xz stream (LZMA2), at most `limit` bytes; an error, or NULL */
const char *scion_xz(const uint8_t *d, size_t n, size_t limit, void *ctx, void (*out)(void *ctx, const uint8_t *d, size_t n));

/* ======================================================================= fonts (src/fontnames.h) */
void scion_font_faces(const uint8_t *d, size_t n, void *ctx, void (*face)(void *ctx, const char *family, const char *style, const char *full, const char *postscript));

/* ======================================================================= updates (src/update.h, src/appupdate.h) */
struct ScionText { const uint8_t *p; size_t n; };
enum { SCION_UNREACHABLE = 1, SCION_CURRENT, SCION_NEWER };
struct ScionUpdate { uint32_t state; struct ScionText version, url, sha256, signature; uint64_t size; };
typedef void (*scion_update)(void *ctx, const struct ScionUpdate *u);
bool scion_newer(const char *a, const char *b);     /* "0.4.10" than "v0.4.9": numbers, not text */
bool scion_runs(const char *minimum);               /* an app that asks for this macOS */
bool scion_https(const char *url, void *ctx, scion_text out);   /* the https form of an address; false when it is not one */
void scion_leaf(const char *url, void *ctx, scion_text out);    /* the name of the file at an address, fit for the disk */
/* GitHub's answer about a release: Scion's own (nothing when it is no such answer), the newest of an app's repository, and the file by a name */
void scion_release(const uint8_t *json, size_t n, const char *suffix, const char *files, void *ctx, scion_update out);
void scion_github(const uint8_t *json, size_t n, const char *version, void *ctx, scion_update out);
void scion_asset(const uint8_t *json, size_t n, const char *name, void *ctx, scion_update out);
/* the newest version of an app's appcast that Scion could run */
void scion_appcast(const uint8_t *xml, size_t n, const char *version, const char *build, void *ctx, scion_update out);
/* the file as it arrives: its author's signature (Ed25519; key and signature in base64; NULL when they are not) or, with neither, its
 * SHA-256, which `end` compares. `end` frees it */
struct ScionCheck *scion_check_new(const char *key, const char *signature);
void scion_check_add(struct ScionCheck *c, const uint8_t *d, size_t n);
bool scion_check_end(struct ScionCheck *c, const char *sha256);

#ifdef __cplusplus
}
#endif
