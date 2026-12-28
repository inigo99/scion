/* pieces.c — odds and ends of libSystem: wide strings, memory streams, the constants of xpc (which finds no service here), access control
 * lists (files have none), logs packed for later. Compiled against the Darwin headers, as bsd.c. */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/acl.h>
#include <sys/stat.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>
#include <util.h>
#include <uuid/uuid.h>
#include <wchar.h>
extern void *os_log_create(const char *, const char *);
static int no(int e) { errno = e; return -1; }

/* ---------------- wide strings ---------------- */
wchar_t *wcschr(const wchar_t *s, wchar_t c) { for (;; s++) { if (*s == c) return (wchar_t *)s; if (!*s) return 0; } }
wchar_t *wcsrchr(const wchar_t *s, wchar_t c) { const wchar_t *r = 0; for (;; s++) { if (*s == c) r = s; if (!*s) return (wchar_t *)r; } }
wchar_t *wcscpy(wchar_t *d, const wchar_t *s) { wchar_t *o = d; while ((*o++ = *s++)) {} return d; }
wchar_t *wcsncpy(wchar_t *d, const wchar_t *s, size_t n) { size_t i = 0; for (; i < n && s[i]; i++) d[i] = s[i]; for (; i < n; i++) d[i] = 0; return d; }
wchar_t *wcscat(wchar_t *d, const wchar_t *s) { wcscpy(d + wcslen(d), s); return d; }
wchar_t *wcsncat(wchar_t *d, const wchar_t *s, size_t n) { wchar_t *o = d + wcslen(d); while (n-- && *s) *o++ = *s++; *o = 0; return d; }
int wcsncmp(const wchar_t *a, const wchar_t *b, size_t n) { for (; n; n--, a++, b++) { if (*a != *b) return *a < *b ? -1 : 1; if (!*a) break; } return 0; }
wchar_t *wcsstr(const wchar_t *s, const wchar_t *f) { size_t n = wcslen(f); for (;; s++) { if (!wcsncmp(s, f, n)) return (wchar_t *)s; if (!*s) return 0; } }
wchar_t *wcspbrk(const wchar_t *s, const wchar_t *set) { for (; *s; s++) if (wcschr(set, *s)) return (wchar_t *)s; return 0; }
size_t wcsspn(const wchar_t *s, const wchar_t *set) { size_t n = 0; while (s[n] && wcschr(set, s[n])) n++; return n; }
size_t wcscspn(const wchar_t *s, const wchar_t *set) { size_t n = 0; while (s[n] && !wcschr(set, s[n])) n++; return n; }
wchar_t *wcstok(wchar_t *s, const wchar_t *sep, wchar_t **st) { if (!s) s = *st; s += wcsspn(s, sep); if (!*s) { *st = s; return 0; } wchar_t *e = s + wcscspn(s, sep); *st = *e ? e + 1 : e; *e = 0; return s; }
int wcwidth(wchar_t c) {   /* columns of a terminal: East Asian wide and emoji take two, combining marks none */
    if (!c) return 0; if (c < 32 || (c >= 0x7F && c < 0xA0)) return -1;
    if ((c >= 0x300 && c <= 0x36F) || (c >= 0x483 && c <= 0x489) || (c >= 0x591 && c <= 0x5BD) || (c >= 0x610 && c <= 0x61A) || (c >= 0x64B && c <= 0x65F) || (c >= 0x200B && c <= 0x200F) || (c >= 0x20D0 && c <= 0x20FF) || (c >= 0xFE00 && c <= 0xFE0F) || (c >= 0xFE20 && c <= 0xFE2F) || (c >= 0xE0100 && c <= 0xE01EF)) return 0;
    return (c >= 0x1100 && c <= 0x115F) || (c >= 0x2E80 && c <= 0xA4CF && c != 0x303F) || (c >= 0xAC00 && c <= 0xD7A3) || (c >= 0xF900 && c <= 0xFAFF) || (c >= 0xFE30 && c <= 0xFE6F) || (c >= 0xFF00 && c <= 0xFF60) || (c >= 0xFFE0 && c <= 0xFFE6) || (c >= 0x1F300 && c <= 0x1F64F) || (c >= 0x1F680 && c <= 0x1F6FF) || (c >= 0x1F900 && c <= 0x1F9FF) || (c >= 0x20000 && c <= 0x3FFFD) ? 2 : 1;
}
int wcswidth(const wchar_t *s, size_t n) { int w = 0; for (; n && *s; n--, s++) { int k = wcwidth(*s); if (k < 0) return -1; w += k; } return w; }
wchar_t *fgetws(wchar_t *b, int n, FILE *f) { int i = 0; while (i + 1 < n) { wint_t c = fgetwc(f); if (c == WEOF) { if (!i) return 0; break; } b[i++] = (wchar_t)c; if (c == '\n') break; } if (n > 0) b[i] = 0; return b; }
int fputws(const wchar_t *s, FILE *f) { for (; *s; s++) if (fputwc(*s, f) == WEOF) return -1; return 0; }
wint_t putwchar(wchar_t c) { return fputwc(c, stdout); } wint_t getwchar(void) { return fgetwc(stdin); }

/* ---------------- C ---------------- */
char *strnstr(const char *s, const char *f, size_t n) { size_t k = strlen(f); if (!k) return (char *)s; for (; n >= k && *s; s++, n--) if (!strncmp(s, f, k)) return (char *)s; return 0; }
char *(rindex)(const char *s, int c) { return strrchr(s, c); }
int is_ascii(int c) __asm__("_isascii"); int is_ascii(int c) { return (c & ~0x7F) == 0; }
void _Exit(int c) { _exit(c); }
int rand_r(unsigned *s) { *s = *s * 1103515245u + 12345u; return (int)(*s >> 1 & 0x7FFFFFFF); }
int timespec_get(struct timespec *t, int base) { if (base != TIME_UTC) return 0; clock_gettime(CLOCK_REALTIME, t); return base; }
size_t strxfrm(char *d, const char *s, size_t n) { return strlcpy(d, s, n); }   /* strcoll's order is the bytes' */
__uint128_t __ashlti3(__uint128_t a, int n) { uint64_t lo = (uint64_t)a, hi = (uint64_t)(a >> 64); union { uint64_t w[2]; __uint128_t v; } r = {{0, 0}}; if (n >= 64) r.w[1] = lo << (n - 64); else if (!n) return a; else { r.w[0] = lo << n; r.w[1] = hi << n | lo >> (64 - n); } return r.v; }
struct mem { char **p; size_t *n, len, cap, at; char *b; };
static int mem_write(void *c, const char *s, int k) {
    struct mem *m = c; size_t end = m->at + (size_t)k; if (end + 1 > m->cap) { size_t cap = end * 2 + 64; char *b = realloc(m->b, cap); if (!b) return no(ENOMEM); memset(b + m->cap, 0, cap - m->cap); m->b = b; m->cap = cap; }
    memcpy(m->b + m->at, s, (size_t)k); m->at = end; if (end > m->len) m->len = end; m->b[m->len] = 0; *m->p = m->b; *m->n = m->at; return k;
}
static fpos_t mem_seek(void *c, fpos_t o, int w) { struct mem *m = c; long long to = o + (w == SEEK_CUR ? (long long)m->at : w == SEEK_END ? (long long)m->len : 0); if (to < 0) return no(EINVAL); m->at = (size_t)to; return to; }
static int mem_close(void *c) { free(c); return 0; }
FILE *open_memstream(char **p, size_t *n) { struct mem *m = calloc(1, sizeof *m); m->p = p; m->n = n; m->cap = 64; *p = m->b = calloc(1, 64); *n = 0; return funopen(m, 0, mem_write, mem_seek, mem_close); }
int mkpath_np(const char *path, mode_t mode) { char b[PATH_MAX]; strlcpy(b, path, sizeof b); for (char *s = b + 1; *s; s++) if (*s == '/') { *s = 0; if (mkdir(b, 0777) && errno != EEXIST) return errno; *s = '/'; } return mkdir(b, mode) ? errno : 0; }
char *readpassphrase(const char *prompt, char *b, size_t n, int flags) {
    int fd = open("/dev/tty", O_RDWR); if (fd < 0) { if (flags & 2) { errno = ENOTTY; return 0; } fd = 0; } struct termios t, q; int tty = !tcgetattr(fd, &t); if (tty) { q = t; if (!(flags & 1)) q.c_lflag &= ~(tcflag_t)ECHO; tcsetattr(fd, TCSANOW, &q); }
    write(fd ? fd : 2, prompt, strlen(prompt)); size_t i = 0; char c; ssize_t r; while ((r = read(fd, &c, 1)) == 1 && c != '\n' && c != '\r') if (i + 1 < n) b[i++] = c; b[i] = 0; if (tty) { tcsetattr(fd, TCSANOW, &t); if (!(flags & 1)) write(fd ? fd : 2, "\n", 1); } if (fd) close(fd); return r < 0 ? 0 : b;
}
char *getpass(const char *p) { static char b[129]; return readpassphrase(p, b, sizeof b, 0) ? b : 0; }
int pthread_attr_setinheritsched(pthread_attr_t *a, int i) { return 0; } int pthread_cancel(pthread_t t) { return ENOTSUP; }   /* ponytail: a thread ends by itself */
int lchflags(const char *p, unsigned f) { return 0; } int fchflags(int fd, unsigned f) { return 0; }

/* ---------------- matrices ---------------- */
#define INV(T, n, suf, E) typedef E T##_col __attribute__((ext_vector_type(n))); typedef struct { T##_col columns[n]; } T; \
T __invert_##suf(T m) { /* Gauss-Jordan with the largest pivot; a matrix without an inverse gives infinities, as Apple's */ \
    E a[n][2 * n]; for (int c = 0; c < n; c++) for (int r = 0; r < n; r++) { a[r][c] = m.columns[c][r]; a[r][n + c] = r == c; } \
    for (int i = 0; i < n; i++) { int p = i; for (int r = i + 1; r < n; r++) if (fabs((double)a[r][i]) > fabs((double)a[p][i])) p = r; for (int c = 0; c < 2 * n; c++) { E t = a[i][c]; a[i][c] = a[p][c]; a[p][c] = t; } E d = a[i][i]; for (int c = 0; c < 2 * n; c++) a[i][c] /= d; for (int r = 0; r < n; r++) if (r != i) { E k = a[r][i]; for (int c = 0; c < 2 * n; c++) a[r][c] -= k * a[i][c]; } } \
    T o; for (int c = 0; c < n; c++) for (int r = 0; r < n; r++) o.columns[c][r] = a[r][n + c]; return o; }
INV(m_float2x2, 2, f2, float) INV(m_float3x3, 3, f3, float) INV(m_float4x4, 4, f4, float) INV(m_double2x2, 2, d2, double) INV(m_double3x3, 3, d3, double) INV(m_double4x4, 4, d4, double)

/* ---------------- xpc: its types and errors are there to compare with ---------------- */
struct xpc_t { void *isa; const char *name; uint64_t pad[6]; };
#define XT(n) const struct xpc_t _xpc_type_##n = {0, #n};
XT(activity) XT(array) XT(bool) XT(connection) XT(data) XT(date) XT(dictionary) XT(double) XT(endpoint) XT(error) XT(fd) XT(int64) XT(null) XT(shmem) XT(string) XT(uint64) XT(uuid) XT(rich_error) XT(session)
const struct xpc_t _xpc_bool_true = {0, "true"}, _xpc_bool_false = {0, "false"}, _xpc_error_connection_interrupted = {0, "Connection interrupted"}, _xpc_error_connection_invalid = {0, "Connection invalid"}, _xpc_error_termination_imminent = {0, "Termination imminent"};
const char *const _xpc_error_key_description = "XPCErrorDescription", *const _xpc_event_key_name = "XPCEventName";

/* ---------------- logs ---------------- */
void *_os_log_create(void *dso, const char *sub, const char *cat) { return os_log_create(sub, cat); } void _os_log_internal(void *dso, void *log, uint8_t t, const char *f, ...) {}
size_t _os_log_pack_size(size_t n) { return n + 64; } uint8_t *_os_log_pack_fill(void *p, size_t n, int e, const void *dso, const char *f) { return (uint8_t *)p + 64; } void os_log_pack_send(void *p, void *log, uint8_t t) {}
uint8_t *_os_signpost_pack_fill(void *p, size_t n, int e, const void *dso, const char *f, const char *name, uint64_t id) { return (uint8_t *)p + 64; } void _os_signpost_pack_send(void *p, void *log, uint8_t t) {} uint64_t os_signpost_id_make_with_pointer(void *log, const void *p) { return (uint64_t)(uintptr_t)p; }

/* ---------------- access control lists ---------------- */
#define NOACL(sig) int sig { return no(EINVAL); }
NOACL(acl_add_perm(acl_permset_t p, acl_perm_t m)) NOACL(acl_clear_perms(acl_permset_t p)) NOACL(acl_create_entry(acl_t *a, acl_entry_t *e)) NOACL(acl_create_entry_np(acl_t *a, acl_entry_t *e, int i)) NOACL(acl_get_entry(acl_t a, int i, acl_entry_t *e)) NOACL(acl_get_flag_np(acl_flagset_t f, acl_flag_t v)) NOACL(acl_get_flagset_np(void *o, acl_flagset_t *f))
NOACL(acl_get_permset(acl_entry_t e, acl_permset_t *p)) NOACL(acl_get_perm_np(acl_permset_t p, acl_perm_t m)) NOACL(acl_get_tag_type(acl_entry_t e, acl_tag_t *t)) NOACL(acl_set_qualifier(acl_entry_t e, const void *q)) NOACL(acl_set_tag_type(acl_entry_t e, acl_tag_t t)) NOACL(acl_set_permset(acl_entry_t e, acl_permset_t p)) NOACL(acl_add_flag_np(acl_flagset_t f, acl_flag_t v)) NOACL(acl_clear_flags_np(acl_flagset_t f))
NOACL(acl_copy_entry(acl_entry_t d, acl_entry_t s)) NOACL(acl_delete_entry(acl_t a, acl_entry_t e))
#define NOSET(sig) int sig { return no(ENOTSUP); }
NOSET(acl_set_fd(int fd, acl_t a)) NOSET(acl_set_fd_np(int fd, acl_t a, acl_type_t t)) NOSET(acl_set_link_np(const char *p, acl_type_t t, acl_t a))
void *acl_get_qualifier(acl_entry_t e) { no(EINVAL); return 0; } acl_t acl_get_fd(int fd) { no(ENOENT); return 0; } acl_t acl_get_fd_np(int fd, acl_type_t t) { no(ENOENT); return 0; } acl_t acl_get_link_np(const char *p, acl_type_t t) { no(ENOENT); return 0; } acl_t acl_dup(acl_t a) { return acl_init(1); }
acl_t acl_from_text(const char *s) { no(EINVAL); return 0; } char *acl_to_text(acl_t a, ssize_t *n) { if (n) *n = 5; return strdup("!#acl 1\n"); }
/* accounts as UUIDs: Apple's own rule for the ones without a record */
int mbr_uid_to_uuid(uid_t u, uuid_t o) { static const uint8_t b[12] = {0xFF, 0xFF, 0xEE, 0xEE, 0xDD, 0xDD, 0xCC, 0xCC, 0xBB, 0xBB, 0xAA, 0xAA}; memcpy(o, b, 12); for (int i = 0; i < 4; i++) o[12 + i] = (uint8_t)(u >> (24 - 8 * i)); return 0; }
int mbr_gid_to_uuid(gid_t g, uuid_t o) { static const uint8_t b[12] = {0xAB, 0xCD, 0xEF, 0xAB, 0xCD, 0xEF, 0xAB, 0xCD, 0xEF, 0xAB, 0xCD, 0xEF}; memcpy(o, b, 12); for (int i = 0; i < 4; i++) o[12 + i] = (uint8_t)(g >> (24 - 8 * i)); return 0; }
int mbr_uuid_to_id(const uuid_t u, uid_t *id, int *type) { int g = u[0] == 0xAB; if (!g && (u[0] != 0xFF || u[2] != 0xEE)) return ENOENT; *id = (uid_t)u[12] << 24 | (uid_t)u[13] << 16 | (uid_t)u[14] << 8 | u[15]; *type = g; return 0; }

/* ---------------- code signatures: this process has none, so its status word says nothing ---------------- */
int csops(pid_t pid, unsigned op, void *out, size_t n) { if (op) return no(op == 7 || op == 11 ? EINVAL : ENOTSUP); if (n < 4) return no(ERANGE); memset(out, 0, 4); return 0; }
