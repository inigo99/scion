/* sqlite_more.c — what macOS's own SQLite has beyond the plain one: uuid(), uuid_str(X) and uuid_blob(X), which apps use in the
 * defaults of their tables. sqlite3_initialize calls scion_sqlite_init (SQLITE_EXTRA_INIT, build_libs.sh). */
#include "sqlite3.h"
#include <stdint.h>
#include <string.h>
static void as_text(sqlite3_context *c, const uint8_t *u) {
    static const char hex[] = "0123456789abcdef"; char s[37], *p = s;
    for (int i = 0; i < 16; i++) { if (i == 4 || i == 6 || i == 8 || i == 10) *p++ = '-'; *p++ = hex[u[i] >> 4]; *p++ = hex[u[i] & 15]; }
    sqlite3_result_text(c, s, 36, SQLITE_TRANSIENT);
}
static int parse(sqlite3_value *v, uint8_t *u) {   /* 32 digits, with dashes and braces anywhere, or 16 bytes */
    if (sqlite3_value_type(v) == SQLITE_BLOB && sqlite3_value_bytes(v) == 16) { memcpy(u, sqlite3_value_blob(v), 16); return 1; }
    const char *s = (const char *)sqlite3_value_text(v); int n = 0; if (!s) return 0;
    for (; *s; s++) {
        int d = *s >= '0' && *s <= '9' ? *s - '0' : (*s | 32) >= 'a' && (*s | 32) <= 'f' ? (*s | 32) - 'a' + 10 : -1;
        if (d < 0) { if (*s == '-' || *s == '{' || *s == '}') continue; return 0; }
        if (n == 32) return 0; u[n / 2] = (uint8_t)(n % 2 ? u[n / 2] | d : d << 4); n++;
    }
    return n == 32;
}
static void make(sqlite3_context *c, int n, sqlite3_value **v) { uint8_t u[16]; sqlite3_randomness(16, u); u[6] = (u[6] & 15) | 64; u[8] = (u[8] & 63) | 128; as_text(c, u); }
static void text(sqlite3_context *c, int n, sqlite3_value **v) { uint8_t u[16]; if (parse(v[0], u)) as_text(c, u); }
static void blob(sqlite3_context *c, int n, sqlite3_value **v) { uint8_t u[16]; if (parse(v[0], u)) sqlite3_result_blob(c, u, 16, SQLITE_TRANSIENT); }
static int opened(sqlite3 *db, char **err, const void *api) {
    sqlite3_create_function(db, "uuid", 0, SQLITE_UTF8 | SQLITE_INNOCUOUS, 0, make, 0, 0);
    sqlite3_create_function(db, "uuid_str", 1, SQLITE_UTF8 | SQLITE_INNOCUOUS | SQLITE_DETERMINISTIC, 0, text, 0, 0);
    return sqlite3_create_function(db, "uuid_blob", 1, SQLITE_UTF8 | SQLITE_INNOCUOUS | SQLITE_DETERMINISTIC, 0, blob, 0, 0);
}
int scion_sqlite_init(const char *unused) { return sqlite3_auto_extension((void (*)(void))opened); }
