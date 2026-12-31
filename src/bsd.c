/* bsd.c — more of libSystem's C and BSD calls, those that desktop programs (TextMate, iTerm2, BBEdit) and bun import beyond posix.c:
 * regular expressions (ICU's), glob, named semaphores, digests, syslog, the $NOCANCEL names. Compiled against the Darwin headers. */
#include <CommonCrypto/CommonDigest.h>
#include <arpa/inet.h>
#include <dirent.h>
#include <dlfcn.h>
#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <fnmatch.h>
#include <glob.h>
#include <langinfo.h>
#include <libgen.h>
#include <limits.h>
#include <mach-o/loader.h>
#include <netdb.h>
#include <pthread.h>
#include <regex.h>
#include <semaphore.h>
#include <malloc/malloc.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/uio.h>
#include <syslog.h>
#include <time.h>
#include <unistd.h>
#include <xlocale.h>
static int no(int e) { errno = e; return -1; }

/* ---------------- the names that skip pthread cancellation (which is not there) ---------------- */
#define NC(ret, name, params, args) ret name##_nc params __asm("_" #name "$NOCANCEL"); ret name##_nc params { return name args; }
NC(ssize_t, read, (int fd, void *b, size_t n), (fd, b, n)) NC(ssize_t, write, (int fd, const void *b, size_t n), (fd, b, n))
NC(ssize_t, pread, (int fd, void *b, size_t n, off_t o), (fd, b, n, o)) NC(ssize_t, pwrite, (int fd, const void *b, size_t n, off_t o), (fd, b, n, o))
NC(ssize_t, readv, (int fd, const struct iovec *v, int n), (fd, v, n)) NC(ssize_t, writev, (int fd, const struct iovec *v, int n), (fd, v, n))
ssize_t preadv(int, const struct iovec *, int, off_t); ssize_t pwritev(int, const struct iovec *, int, off_t);
NC(ssize_t, preadv, (int fd, const struct iovec *v, int n, off_t o), (fd, v, n, o)) NC(ssize_t, pwritev, (int fd, const struct iovec *v, int n, off_t o), (fd, v, n, o))
int pthread_setcancelstate(int s, int *old) { if (old) *old = PTHREAD_CANCEL_ENABLE; return 0; }
int fdatasync(int fd) { return fsync(fd); }

/* ---------------- files ---------------- */
/* directory entries of 1048 bytes at most, as many as fit */
ssize_t __getdirentries64(int fd, void *buf, size_t n, off_t *base) {
    struct dirent e, *r; size_t at = 0; DIR *d = fdopendir(fd);
    while (n - at >= sizeof e) { int x = readdir_r(d, &e, &r); if (x) return at ? (ssize_t)at : no(x); if (!r) break; size_t len = (offsetof(struct dirent, d_name) + e.d_namlen + 1 + 7) & ~7ul; e.d_reclen = (uint16_t)len; memcpy((char *)buf + at, &e, len); at += len; }
    if (base) *base = 0;
    return (ssize_t)at;
}
int mkostemp(char *t, int fl) { int fd = mkstemp(t); if (fd >= 0 && fl & O_CLOEXEC) fcntl(fd, F_SETFD, FD_CLOEXEC); return fd; }
int statfs64_(const char *p, struct statfs *s) __asm("_statfs64"); int statfs64_(const char *p, struct statfs *s) { return statfs(p, s); }
int __pthread_fchdir(int fd) { return no(ENOTSUP); }   /* (a directory per thread) */
int chflags(const char *p, unsigned f) { return access(p, F_OK); }
int exchangedata(const char *a, const char *b, unsigned o) { return no(ENOTSUP); }   /* (callers rename instead) */
int posix_madvise(void *p, size_t n, int a) { return 0; }
int getmntinfo_r_np(struct statfs **m, int fl) { struct statfs *s = calloc(1, sizeof *s); if (statfs("/", s)) { free(s); return 0; } *m = s; return 1; }   /* ponytail: just the root */
int getmntinfo(struct statfs **m, int fl) { static struct statfs *s; free(s); s = 0; int n = getmntinfo_r_np(&s, fl); *m = s; return n; }
int scandir(const char *p, struct dirent ***out, int (*want)(const struct dirent *), int (*cmp)(const struct dirent **, const struct dirent **)) {
    DIR *d = opendir(p); struct dirent *e, **v = 0; int n = 0; if (!d) return -1;
    while ((e = readdir(d))) if (!want || want(e)) { v = realloc(v, (size_t)(n + 1) * sizeof *v); memcpy(v[n++] = malloc(sizeof *e), e, sizeof *e); }
    closedir(d); if (cmp && n) qsort(v, (size_t)n, sizeof *v, (int (*)(const void *, const void *))cmp);
    *out = v; return n;
}
char *basename_r(const char *p, char *b) {
    if (!p || !*p) return strcpy(b, "."); size_t n = strlen(p); while (n > 1 && p[n - 1] == '/') n--;
    size_t s = n; while (s && p[s - 1] != '/') s--; if (n == 1 && *p == '/') s = 0;
    if (n - s >= PATH_MAX) { errno = ENAMETOOLONG; return 0; }
    memcpy(b, p + s, n - s); b[n - s] = 0; return b;
}
char *dirname_r(const char *p, char *b) {
    size_t n = p ? strlen(p) : 0; while (n > 1 && p[n - 1] == '/') n--;
    while (n && p[n - 1] != '/') n--; while (n > 1 && p[n - 1] == '/') n--;
    if (!n) return strcpy(b, ".");
    if (n >= PATH_MAX) { errno = ENAMETOOLONG; return 0; }
    memcpy(b, p, n); b[n] = 0; return b;
}
char *basename(char *p) { static char b[PATH_MAX]; return basename_r(p, b); }
char *fgetln(FILE *f, size_t *n) {   /* (one line at a time, so one buffer) */
    static char *b; static size_t room; size_t k = 0; int c;
    while ((c = getc(f)) != EOF) { if (k == room) b = realloc(b, room = room ? room * 2 : 256); b[k++] = (char)c; if (c == '\n') break; }
    *n = k; return k ? b : 0;
}

/* ---------------- file name patterns ---------------- */
static int fn(const char *p, const char *s, int fl, int start) {
    #define FOLD(c) ((fl & FNM_CASEFOLD) && (c) >= 'A' && (c) <= 'Z' ? (c) + 32 : (c))
    for (;; start = 0) {
        char c = *p++;
        if (*s == '.' && (fl & FNM_PERIOD) && start && c != '.') return c || *s ? FNM_NOMATCH : 0;
        if (!c) return !*s || ((fl & FNM_LEADING_DIR) && *s == '/') ? 0 : FNM_NOMATCH;
        if (c == '?') { if (!*s || (*s == '/' && fl & FNM_PATHNAME)) return FNM_NOMATCH; s++; continue; }
        if (c == '*') {
            while (*p == '*') p++;
            for (;; s++) { if (!fn(p, s, fl & ~FNM_PERIOD, 0)) return 0; if (!*s || (*s == '/' && fl & FNM_PATHNAME)) return FNM_NOMATCH; }
        }
        if (c == '[' && strchr(p + 1, ']')) {
            if (!*s || (*s == '/' && fl & FNM_PATHNAME)) return FNM_NOMATCH;
            int neg = *p == '!' || *p == '^', ok = 0; unsigned char x = (unsigned char)FOLD(*s); p += neg; const char *q = p;
            do { unsigned char a = (unsigned char)FOLD(*q), z = a; if (q[1] == '-' && q[2] && q[2] != ']') { z = (unsigned char)FOLD(q[2]); q += 2; } if (x >= a && x <= z) ok = 1; q++; } while (*q && *q != ']');
            if (ok == neg) return FNM_NOMATCH;
            p = q + 1; s++; continue;
        }
        if (c == '\\' && !(fl & FNM_NOESCAPE) && *p) c = *p++;
        if (FOLD(c) != FOLD(*s)) return FNM_NOMATCH;
        if (*s++ == '/' && *s == '.' && fl & FNM_PATHNAME && fl & FNM_PERIOD && *p != '.') return FNM_NOMATCH;
    }
}
int fnmatch(const char *p, const char *s, int fl) { return fn(p, s, fl, 1); }
static int by_name(const void *a, const void *b) { return strcmp(*(char *const *)a, *(char *const *)b); }
static void glob_add(glob_t *g, const char *p) { g->gl_pathv = realloc(g->gl_pathv, (g->gl_offs + g->gl_pathc + 2) * sizeof(char *)); g->gl_pathv[g->gl_offs + g->gl_pathc++] = strdup(p); g->gl_pathv[g->gl_offs + g->gl_pathc] = 0; }
static void glob_in(glob_t *g, const char *done, const char *rest, int fl) {   /* done: a path so far, ending in / unless empty */
    char part[PATH_MAX], path[PATH_MAX]; size_t n = strcspn(rest, "/"); if (n >= sizeof part) return;
    memcpy(part, rest, n); part[n] = 0; const char *next = rest + n; while (*next == '/') next++;
    #define STEP(name) do { snprintf(path, sizeof path, "%s%s%s", done, name, rest[n] ? "/" : ""); struct stat st; \
        if (*next) glob_in(g, path, next, fl); else if (!lstat(path, &st)) { if (fl & GLOB_MARK && S_ISDIR(st.st_mode) && !rest[n]) strlcat(path, "/", sizeof path); glob_add(g, path); } } while (0)
    if (!strpbrk(part, "*?[")) { STEP(part); return; }
    DIR *d = opendir(*done ? done : "."); struct dirent *e; if (!d) return;
    while ((e = readdir(d))) if (!fnmatch(part, e->d_name, FNM_PERIOD)) STEP(e->d_name);
    closedir(d);
}
int glob(const char *pat, int fl, int (*err)(const char *, int), glob_t *g) {
    char home[PATH_MAX]; if (!(fl & GLOB_DOOFFS)) g->gl_offs = 0;
    if (!(fl & GLOB_APPEND)) { g->gl_pathc = 0; g->gl_pathv = calloc(g->gl_offs + 1, sizeof(char *)); }
    if (fl & GLOB_TILDE && *pat == '~' && (!pat[1] || pat[1] == '/') && getenv("HOME")) { snprintf(home, sizeof home, "%s%s", getenv("HOME"), pat + 1); pat = home; }
    size_t was = g->gl_pathc, root = strspn(pat, "/"); glob_in(g, root ? "/" : "", pat + root, fl); g->gl_matchc = (int)(g->gl_pathc - was); g->gl_flags = fl;
    if (g->gl_pathc == was) { if (fl & GLOB_NOCHECK) glob_add(g, pat); else return GLOB_NOMATCH; }
    else if (!(fl & GLOB_NOSORT)) qsort(g->gl_pathv + g->gl_offs + was, g->gl_pathc - was, sizeof(char *), by_name);
    return 0;
}
void globfree(glob_t *g) { for (size_t i = 0; i < g->gl_pathc; i++) free(g->gl_pathv[g->gl_offs + i]); free(g->gl_pathv); g->gl_pathv = 0; g->gl_pathc = 0; }

/* ---------------- POSIX regular expressions, by ICU's: its syntax contains the extended one; the basic one is turned into it.
 * ponytail: the first alternative that matches wins, not the longest; and text is matched byte by byte */
#define ICU(ret, name, ...) static ret (*name)(__VA_ARGS__); if (!name) name = (ret (*)(__VA_ARGS__))dlsym(dlopen("/usr/lib/libicucore.A.dylib", RTLD_LAZY), #name)
int regcomp(regex_t *r, const char *pat, int fl) {
    ICU(void *, uregex_open, const uint16_t *, int32_t, uint32_t, void *, int *); ICU(int32_t, uregex_groupCount, void *, int *);
    if (!uregex_open) return REG_ESPACE;
    size_t n = strlen(pat), k = 0; uint16_t *u = malloc((n * 2 + 1) * 2); int err = 0, set = 0;
    for (const unsigned char *p = (const unsigned char *)pat; *p; p++) {
        if (set) { if (*p == '[' && !strchr(":.=", p[1])) u[k++] = '\\'; u[k++] = *p; if (*p == '[' && p[1] == ':') { while (p[1] && !(p[1] == ':' && p[2] == ']')) u[k++] = *++p; if (p[1]) { u[k++] = *++p; u[k++] = *++p; } } else if (*p == ']' && set++ > 1) set = 0; else if (*p != '^' || set > 1) set = 2; continue; }
        if (*p == '[' && !(fl & REG_NOSPEC)) { set = 1; u[k++] = *p; if (p[1] == '^') u[k++] = *++p; if (p[1] == ']') { u[k++] = '\\'; u[k++] = *++p; set = 2; } continue; }
        int special = strchr("(){}|+?", *p) != 0;
        if (fl & REG_NOSPEC) { if (special || strchr(".*[]^$\\", *p)) u[k++] = '\\'; }
        else if (!(fl & REG_EXTENDED)) { if (special) u[k++] = '\\'; else if (*p == '\\' && p[1] && strchr("(){}|+?", p[1])) p++; else if (*p == '\\' && p[1]) u[k++] = *p++; }
        else if (*p == '\\' && p[1]) u[k++] = *p++;
        u[k++] = *p;
    }
    r->re_g = uregex_open(u, (int32_t)k, (fl & REG_ICASE ? 2u : 0) | (fl & REG_NEWLINE ? 8u : 32u), 0, &err); free(u);
    if (err > 0) return REG_BADPAT;
    r->re_nsub = (size_t)uregex_groupCount((void *)r->re_g, &err); r->re_magic = fl; return 0;
}
int regcomp_l(regex_t *r, const char *p, int fl, locale_t l) { return regcomp(r, p, fl); }
int regexec(const regex_t *r, const char *s, size_t nm, regmatch_t m[], int fl) {
    ICU(void, uregex_setText, void *, const uint16_t *, int32_t, int *); ICU(int8_t, uregex_find, void *, int32_t, int *); ICU(void, uregex_useAnchoringBounds, void *, int8_t, int *);
    ICU(int32_t, uregex_start, void *, int32_t, int *); ICU(int32_t, uregex_end, void *, int32_t, int *);
    size_t from = fl & REG_STARTEND ? (size_t)m[0].rm_so : 0, n = fl & REG_STARTEND ? (size_t)(m[0].rm_eo - m[0].rm_so) : strlen(s); int err = 0;
    static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER;   /* (a compiled expression holds its text) */
    uint16_t *u = malloc((n + 1) * 2); for (size_t i = 0; i < n; i++) u[i] = (unsigned char)s[from + i];
    pthread_mutex_lock(&mu); void *x = (void *)r->re_g; uregex_setText(x, u, (int32_t)n, &err); uregex_useAnchoringBounds(x, !(fl & REG_NOTBOL), &err);
    int ok = uregex_find(x, fl & REG_NOTBOL && n ? 0 : -1, &err) && err <= 0;
    if (ok && !(r->re_magic & REG_NOSUB)) for (size_t i = 0; i < nm; i++) {
        int a = -1, b = -1; if (i <= r->re_nsub) { a = uregex_start(x, (int32_t)i, &err); b = uregex_end(x, (int32_t)i, &err); }
        m[i].rm_so = a < 0 ? -1 : (regoff_t)(from + (size_t)a); m[i].rm_eo = b < 0 ? -1 : (regoff_t)(from + (size_t)b);
    }
    pthread_mutex_unlock(&mu); free(u); return ok ? 0 : REG_NOMATCH;
}
void regfree(regex_t *r) { ICU(void, uregex_close, void *); if (r->re_g) uregex_close((void *)r->re_g); r->re_g = 0; }
size_t regerror(int e, const regex_t *r, char *b, size_t n) { return strlcpy(b, e == REG_NOMATCH ? "regexec() failed to match" : e == REG_BADPAT ? "invalid regular expression" : e ? "out of memory" : "success", n) + 1; }

/* ---------------- named semaphores (ponytail: among the threads of this process; another process has its own) ---------------- */
struct sem { struct sem *next; char name[64]; int v; pthread_mutex_t mu; pthread_cond_t cv; };
static struct sem *sems; static pthread_mutex_t sems_mu = PTHREAD_MUTEX_INITIALIZER;
sem_t *sem_open(const char *name, int fl, ...) {
    va_list ap; va_start(ap, fl); if (fl & O_CREAT) va_arg(ap, int); unsigned v = fl & O_CREAT ? va_arg(ap, unsigned) : 0; va_end(ap);
    pthread_mutex_lock(&sems_mu); struct sem *s = sems; while (s && strcmp(s->name, name)) s = s->next;
    int e = strlen(name) >= sizeof s->name ? ENAMETOOLONG : s && (fl & O_CREAT) && (fl & O_EXCL) ? EEXIST : !s && !(fl & O_CREAT) ? ENOENT : 0;
    if (!e && !s) { s = calloc(1, sizeof *s); strcpy(s->name, name); s->v = (int)v; pthread_mutex_init(&s->mu, 0); pthread_cond_init(&s->cv, 0); s->next = sems; sems = s; }
    pthread_mutex_unlock(&sems_mu); if (e) { errno = e; return SEM_FAILED; }
    return (sem_t *)s;
}
int sem_unlink(const char *n) { pthread_mutex_lock(&sems_mu); struct sem *s = sems; while (s && strcmp(s->name, n)) s = s->next; if (s) s->name[0] = 0; pthread_mutex_unlock(&sems_mu); return s ? 0 : no(ENOENT); }
int sem_close(sem_t *s) { return 0; }
int sem_post(sem_t *x) { struct sem *s = (void *)x; pthread_mutex_lock(&s->mu); s->v++; pthread_cond_signal(&s->cv); pthread_mutex_unlock(&s->mu); return 0; }
int sem_wait(sem_t *x) { struct sem *s = (void *)x; pthread_mutex_lock(&s->mu); while (!s->v) pthread_cond_wait(&s->cv, &s->mu); s->v--; pthread_mutex_unlock(&s->mu); return 0; }
int sem_trywait(sem_t *x) { struct sem *s = (void *)x; pthread_mutex_lock(&s->mu); int ok = s->v > 0; if (ok) s->v--; pthread_mutex_unlock(&s->mu); return ok ? 0 : no(EAGAIN); }

/* ---------------- digests ---------------- */
int CC_MD5_Init(CC_MD5_CTX *c) { memset(c, 0, sizeof *c); c->A = 0x67452301; c->B = 0xefcdab89; c->C = 0x98badcfe; c->D = 0x10325476; return 1; }
static void md5_block(CC_MD5_CTX *c, const uint8_t *p) {
    static const uint8_t R[16] = {7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21};
    static const uint32_t K[64] = {0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501, 0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
        0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8, 0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
        0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70, 0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
        0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1, 0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391};
    uint32_t w[16], a = c->A, b = c->B, x = c->C, d = c->D; memcpy(w, p, 64);
    for (int i = 0; i < 64; i++) {
        uint32_t f = i < 16 ? (b & x) | (~b & d) : i < 32 ? (d & b) | (~d & x) : i < 48 ? b ^ x ^ d : x ^ (b | ~d), g = (uint32_t)(i < 16 ? i : i < 32 ? 5 * i + 1 : i < 48 ? 3 * i + 5 : 7 * i) & 15, s = R[i / 16 * 4 + i % 4];
        f += a + K[i] + w[g]; a = d; d = x; x = b; b += f << s | f >> (32 - s);
    }
    c->A += a; c->B += b; c->C += x; c->D += d;
}
int CC_MD5_Update(CC_MD5_CTX *c, const void *data, CC_LONG n) {
    const uint8_t *p = data; uint64_t bits = ((uint64_t)c->Nh << 32 | c->Nl) + (uint64_t)n * 8; c->Nl = (uint32_t)bits; c->Nh = (uint32_t)(bits >> 32);
    while (n) { if (!c->num && n >= 64) { md5_block(c, p); p += 64; n -= 64; continue; } ((uint8_t *)c->data)[c->num++] = *p++; n--; if (c->num == 64) { md5_block(c, (uint8_t *)c->data); c->num = 0; } }
    return 1;
}
int CC_MD5_Final(unsigned char *out, CC_MD5_CTX *c) {
    uint64_t bits = (uint64_t)c->Nh << 32 | c->Nl; uint8_t pad[72] = {0x80}; CC_MD5_Update(c, pad, (c->num < 56 ? 56u : 120u) - (uint32_t)c->num); CC_MD5_Update(c, &bits, 8); memcpy(out, &c->A, 16); return 1;
}
unsigned char *CC_MD5(const void *d, CC_LONG n, unsigned char *out) { static unsigned char b[16]; CC_MD5_CTX c; CC_MD5_Init(&c); CC_MD5_Update(&c, d, n); CC_MD5_Final(out ? out : b, &c); return out ? out : b; }
/* MD4 (RFC 1320) */
unsigned char *CC_MD4(const void *d, CC_LONG n, unsigned char *out) {
    static unsigned char b[16]; uint32_t h[4] = {0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476}; const uint8_t *p = d; uint8_t end[128] = {0}; uint64_t bits = (uint64_t)n * 8;
    size_t full = n / 64, rest = n % 64, tail = rest < 56 ? 1 : 2; memcpy(end, p + full * 64, rest); end[rest] = 0x80; memcpy(end + tail * 64 - 8, &bits, 8);
    static const uint8_t at[3][16] = {{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}, {0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15}, {0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15}}, turn[3][4] = {{3, 7, 11, 19}, {3, 5, 9, 13}, {3, 9, 11, 15}};
    for (size_t k = 0; k < full + tail; k++) {
        uint32_t x[16], v[4]; memcpy(x, k < full ? p + k * 64 : end + (k - full) * 64, 64); memcpy(v, h, 16);
        for (int r = 0; r < 3; r++) for (int i = 0; i < 16; i++) {
            uint32_t *a = &v[(16 - i) % 4], B = v[(17 - i) % 4], C = v[(18 - i) % 4], D = v[(19 - i) % 4], f = r == 0 ? (B & C) | (~B & D) : r == 1 ? (B & C) | (B & D) | (C & D) : B ^ C ^ D;
            uint32_t t = *a + f + x[at[r][i]] + (r == 0 ? 0 : r == 1 ? 0x5a827999 : 0x6ed9eba1); *a = t << turn[r][i % 4] | t >> (32 - turn[r][i % 4]);
        }
        for (int i = 0; i < 4; i++) h[i] += v[i];
    }
    memcpy(out ? out : b, h, 16); return out ? out : b;
}
int timingsafe_bcmp(const void *a, const void *b, size_t n) { const volatile unsigned char *x = a, *y = b; int r = 0; while (n--) r |= *x++ ^ *y++; return r != 0; }

/* ---------------- text, numbers, errors ---------------- */
int __mb_cur_max = 4;
char *nl_langinfo(nl_item i) { return i == CODESET ? "UTF-8" : i == RADIXCHAR ? "." : i == D_T_FMT ? "%a %b %e %H:%M:%S %Y" : i == D_FMT ? "%m/%d/%y" : i == T_FMT ? "%H:%M:%S" : i == YESEXPR ? "^[yYsS]" : i == NOEXPR ? "^[nN]" : ""; }
char *index(const char *s, int c) { return strchr(s, c); }
quad_t strtoq(const char *s, char **e, int b) { return strtoll(s, e, b); }
u_quad_t strtouq(const char *s, char **e, int b) { return strtoull(s, e, b); }
char *asctime(const struct tm *t) { static char b[64]; strftime(b, sizeof b, "%a %b %e %H:%M:%S %Y\n", t); return b; }
const char *const sys_siglist[NSIG] = {"Signal 0", "Hangup: 1", "Interrupt: 2", "Quit: 3", "Illegal instruction: 4", "Trace/BPT trap: 5", "Abort trap: 6", "EMT trap: 7", "Floating point exception: 8", "Killed: 9", "Bus error: 10",
    "Segmentation fault: 11", "Bad system call: 12", "Broken pipe: 13", "Alarm clock: 14", "Terminated: 15", "Urgent I/O condition: 16", "Suspended (signal): 17", "Suspended: 18", "Continued: 19", "Child exited: 20", "Stopped (tty input): 21",
    "Stopped (tty output): 22", "I/O possible: 23", "Cputime limit exceeded: 24", "Filesize limit exceeded: 25", "Virtual timer expired: 26", "Profiling timer expired: 27", "Window size changes: 28", "Information request: 29", "User defined signal 1: 30", "User defined signal 2: 31"};
char *strsignal(int n) { static char b[32]; if (n > 0 && n < NSIG) return (char *)sys_siglist[n]; snprintf(b, sizeof b, "Unknown signal: %d", n); return b; }
static uint64_t seed48_ = 0x1234abcd330e; void srand48(long s) { seed48_ = (uint64_t)(uint32_t)s << 16 | 0x330e; }
static uint64_t next48(void) { return seed48_ = (seed48_ * 0x5deece66dull + 11) & 0xffffffffffffull; }
double drand48(void) { return (double)next48() / 281474976710656.0; } long lrand48(void) { return (long)(next48() >> 17); } long mrand48(void) { return (int)(next48() >> 16); }
void arc4random_stir(void) { }
void verr(int code, const char *f, va_list ap) { vwarn(f, ap); exit(code); }
void err(int code, const char *f, ...) { va_list ap; va_start(ap, f); verr(code, f, ap); }
void errx(int code, const char *f, ...) { va_list ap; va_start(ap, f); vwarnx(f, ap); exit(code); }
int mergesort(void *v, size_t n, size_t w, int (*cmp)(const void *, const void *)) {
    if (n < 2) return 0;
    char *b = malloc(n * w), *a = v; if (!b) return no(ENOMEM); size_t h = n / 2, i = 0, j = h, k = 0;
    if (mergesort(a, h, w, cmp) || mergesort(a + h * w, n - h, w, cmp)) { free(b); return -1; }
    while (i < h || j < n) { size_t *q = j == n || (i < h && cmp(a + i * w, a + j * w) <= 0) ? &i : &j; memcpy(b + k++ * w, a + (*q)++ * w, w); }
    memcpy(v, b, n * w); free(b); return 0;
}
int getdtablesize(void) { return 10240; }

/* ---------------- the system log: standard error, when SCION_SYSLOG asks for it ---------------- */
static const char *log_id = "";
void openlog(const char *id, int o, int f) { log_id = id ? id : ""; } void closelog(void) { } int setlogmask(int m) { return 0xff; }
void vsyslog(int p, const char *f, va_list ap) { if (!getenv("SCION_SYSLOG")) return; fprintf(stderr, "%s: ", log_id); vfprintf(stderr, f, ap); fputc('\n', stderr); }
void syslog(int p, const char *f, ...) { va_list ap; va_start(ap, f); vsyslog(p, f, ap); va_end(ap); }
void syslog_x(int p, const char *f, ...) __asm("_syslog"); void syslog_x(int p, const char *f, ...) { va_list ap; va_start(ap, f); vsyslog(p, f, ap); va_end(ap); }

/* ---------------- names and sockets ---------------- */
int h_errno;
struct hostent *gethostbyname(const char *name) {
    static struct hostent h; static struct in_addr a[16]; static char *l[17], *none[1], nm[256]; struct addrinfo want = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *r;
    if (getaddrinfo(name, 0, &want, &r)) { h_errno = HOST_NOT_FOUND; return 0; }
    int n = 0; for (struct addrinfo *i = r; i && n < 16; i = i->ai_next) { a[n] = ((struct sockaddr_in *)(void *)i->ai_addr)->sin_addr; l[n] = (char *)&a[n]; n++; }
    l[n] = 0; freeaddrinfo(r); strlcpy(nm, name, sizeof nm); h = (struct hostent){nm, none, AF_INET, 4, l}; return &h;
}
struct hostent *gethostbyaddr(const void *addr, socklen_t n, int family) {
    static struct hostent h; static char nm[1025], *l[2], *none[1], a[16]; struct sockaddr_in s4 = {.sin_len = sizeof s4, .sin_family = AF_INET}; struct sockaddr_in6 s6 = {.sin6_len = sizeof s6, .sin6_family = AF_INET6};
    if (family == AF_INET) memcpy(&s4.sin_addr, addr, 4); else memcpy(&s6.sin6_addr, addr, 16);
    if (getnameinfo(family == AF_INET ? (void *)&s4 : (void *)&s6, family == AF_INET ? sizeof s4 : sizeof s6, nm, sizeof nm, 0, 0, NI_NAMEREQD)) { h_errno = HOST_NOT_FOUND; return 0; }
    memcpy(a, addr, n); l[0] = a; h = (struct hostent){nm, none, family, (int)n, l}; return &h;
}
int getpeereid(int s, uid_t *u, gid_t *g) { *u = getuid(); *g = getgid(); return 0; }   /* (local sockets: this user's) */
struct msghdr_x { struct msghdr h; size_t n; };   /* several datagrams at a time */
ssize_t recvmsg_x(int s, struct msghdr_x *m, unsigned n, int fl) { unsigned i = 0; for (; i < n; i++) { ssize_t r = recvmsg(s, &m[i].h, i ? fl | MSG_DONTWAIT : fl); if (r < 0) break; m[i].n = (size_t)r; } return i ? (ssize_t)i : -1; }
ssize_t sendmsg_x(int s, struct msghdr_x *m, unsigned n, int fl) { unsigned i = 0; for (; i < n; i++) { ssize_t r = sendmsg(s, &m[i].h, fl); if (r < 0) break; m[i].n = (size_t)r; } return i ? (ssize_t)i : -1; }
/* multicast DNS: no mDNSResponder to ask (kDNSServiceErr_ServiceNotRunning) */
int DNSServiceCreateConnection(void **s) { *s = 0; return -65563; }
int DNSServiceQueryRecord(void **s, uint32_t fl, uint32_t ifi, const char *n, uint16_t t, uint16_t c, void *cb, void *ctx) { *s = 0; return -65563; }
int DNSServiceProcessResult(void *s) { return -65563; }
int DNSServiceRefSockFD(void *s) { return -1; }
void DNSServiceRefDeallocate(void *s) { }

/* ---------------- processes, threads, launchd ---------------- */
int proc_listchildpids(pid_t p, void *b, int n) { return 0; }   /* ponytail: none known */
int proc_pidfdinfo(int pid, int fd, int flavor, void *b, int n) { return 0; }
int launch_activate_socket(const char *n, int **fds, size_t *k) { return ESRCH; }   /* (not started by launchd) */
int csr_get_active_config(uint32_t *c) { *c = 0; return 0; }
void xpc_transaction_begin(void) { } void xpc_transaction_end(void) { }
int pthread_attr_setstack(pthread_attr_t *a, void *p, size_t n) { return pthread_attr_setstacksize(a, n); }   /* (on a stack of the system's, of that size) */
size_t malloc_zone_pressure_relief(malloc_zone_t *z, size_t goal) { return 0; }
void OSSpinLockLock(volatile int *l) { extern void os_unfair_lock_lock(void *); os_unfair_lock_lock((void *)l); }
void OSSpinLockUnlock(volatile int *l) { extern void os_unfair_lock_unlock(void *); os_unfair_lock_unlock((void *)l); }
void os_unfair_lock_assert_owner(void *l) { }
void _os_activity_initiate(void *dso, const char *d, uint32_t fl, void (^b)(void)) { b(); }
int atexit_b(void (^b)(void)) { extern void *_Block_copy(const void *); extern int __cxa_atexit(void (*)(void *), void *, void *); b = _Block_copy((void *)b); return __cxa_atexit(((void (**)(void *))b)[2], (void *)b, 0); }
void backtrace_image_offsets(void *const *a, void *o, int n) { memset(o, 0, (size_t)n * 20); }
uint8_t *getsegmentdata(const struct mach_header_64 *h, const char *name, unsigned long *n) {
    const struct load_command *c = (const void *)(h + 1); uint64_t text = 0;
    for (int pass = 0; pass < 2; pass++) { c = (const void *)(h + 1); for (uint32_t i = 0; i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize)) if (c->cmd == LC_SEGMENT_64) {
        const struct segment_command_64 *s = (const void *)c; if (!pass) { if (!strcmp(s->segname, "__TEXT")) text = s->vmaddr; } else if (!strncmp(s->segname, name, 16)) { *n = s->vmsize; return (uint8_t *)h + (s->vmaddr - text); }
    } }
    return 0;
}

/* ---------------- notifications between programs (notifyd): none arrive; a registration is accepted and stays quiet ---------------- */
uint32_t notify_register_dispatch(const char *n, int *t, void *q, void *b) { static int next; *t = ++next; return 0; }
uint32_t notify_register_file_descriptor(const char *n, int *fd, int fl, int *t) { int p[2]; if (pipe(p)) return 1000000; *fd = p[0]; *t = p[1]; return 0; }
uint32_t notify_register_check(const char *n, int *t) { return notify_register_dispatch(n, t, 0, 0); }
uint32_t notify_check(int t, int *c) { *c = 0; return 0; }
uint32_t notify_post(const char *n) { return 0; }
uint32_t notify_cancel(int t) { return 0; }

/* ---------------- access control lists: files have none ---------------- */
void *acl_get_file(const char *p, int type) { errno = ENOENT; return 0; }
int acl_set_file(const char *p, int type, void *a) { return no(ENOTSUP); }
void *acl_init(int n) { return calloc(1, 16); }
int acl_free(void *a) { free(a); return 0; }

/* launchd's old interface: there is no launchd to talk to. Its messages are made and let go of, and sending one fails */
struct launch_data { int type; long long n; char *s; }; void *launch_data_alloc(int t) { struct launch_data *d = calloc(1, sizeof *d); d->type = t; return d; } void launch_data_free(void *d) { if (d) free(((struct launch_data *)d)->s); free(d); } int launch_data_get_type(const void *d) { return ((const struct launch_data *)d)->type; }
void *launch_data_new_string(const char *s) { struct launch_data *d = launch_data_alloc(7); d->s = strdup(s); return d; } bool launch_data_set_string(void *p, const char *s) { struct launch_data *d = p; free(d->s); d->s = strdup(s); return 1; } const char *launch_data_get_string(const void *d) { return ((const struct launch_data *)d)->s; }
void *launch_data_new_bool(bool b) { struct launch_data *d = launch_data_alloc(5); d->n = b; return d; } void *launch_data_new_integer(long long n) { struct launch_data *d = launch_data_alloc(3); d->n = n; return d; } int launch_data_get_errno(const void *d) { return ESRCH; } mach_port_t launch_data_get_machport(const void *d) { return 0; }
bool launch_data_dict_insert(void *d, const void *v, const char *k) { launch_data_free((void *)v); return 1; } void *launch_data_dict_lookup(const void *d, const char *k) { return 0; } void launch_data_dict_iterate(const void *d, void (*f)(const void *, const char *, void *), void *c) {}   /* (nothing reads them: they are not sent) */
size_t launch_data_array_get_count(const void *d) { return 0; } void *launch_data_array_get_index(const void *d, size_t i) { return 0; } bool launch_data_array_set_index(void *d, const void *v, size_t i) { launch_data_free((void *)v); return 1; } void *launch_msg(const void *m) { errno = ECONNREFUSED; return 0; }

/* ---------------- time zones by their names, with ICU's rules: 2 x seconds east of GMT + 1 in summer time; INT64_MIN when there is no such zone */
int64_t mw_zone_at(const char *name, int64_t t, char *abbr) {
    ICU(void *, ucal_open, const uint16_t *, int32_t, const char *, int, int *); ICU(void, ucal_setMillis, void *, double, int *); ICU(int32_t, ucal_get, void *, int, int *); ICU(int32_t, ucal_getTimeZoneDisplayName, const void *, int, const char *, uint16_t *, int32_t, int *);
    ICU(int32_t, ucal_getCanonicalTimeZoneID, const uint16_t *, int32_t, uint16_t *, int32_t, int8_t *, int *); if (!ucal_open) return INT64_MIN;
    static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER; static struct { char name[64], abbr[16]; void *cal; int64_t from, r; } kept[4]; static int next;
    size_t n = strlen(name); if (!n || n > 63) return INT64_MIN;
    pthread_mutex_lock(&mu); int k = 0, e = 0; while (k < 4 && strcmp(kept[k].name, name)) k++;
    if (k == 4) {
        uint16_t u[64], c[128]; int8_t known = 0; for (size_t i = 0; i <= n; i++) u[i] = (uint8_t)name[i];
        ucal_getCanonicalTimeZoneID(u, (int32_t)n, c, 128, &known, &e); void *cal = e <= 0 && known ? ucal_open(u, (int32_t)n, "en_US", 1 /* UCAL_GREGORIAN */, &e) : 0;
        if (!cal || e > 0) { pthread_mutex_unlock(&mu); return INT64_MIN; }
        k = next; next = (next + 1) % 4; ICU(void, ucal_close, void *); if (kept[k].cal) ucal_close(kept[k].cal);
        strcpy(kept[k].name, name); kept[k].cal = cal; kept[k].from = INT64_MIN;
    }
    int64_t q = t - (t % 900 + 900) % 900;   /* no zone changes within a quarter of an hour */
    if (kept[k].from != q) {
        e = 0; ucal_setMillis(kept[k].cal, (double)q * 1000, &e); int32_t z = ucal_get(kept[k].cal, 15 /* UCAL_ZONE_OFFSET */, &e), d = ucal_get(kept[k].cal, 16 /* UCAL_DST_OFFSET */, &e);
        uint16_t u[64]; int a = 0, m = ucal_getTimeZoneDisplayName(kept[k].cal, d ? 3 : 1 /* UCAL_SHORT_DST, UCAL_SHORT_STANDARD */, !strncmp(name, "America/", 8) || !strcmp(name, "Pacific/Honolulu") ? "en_US" : !strncmp(name, "Australia/", 10) ? "en_AU" : "en_150", u, 64, &a);
        if (a > 0) m = 0; if (m > 15) m = 15; for (int i = 0; i < m; i++) kept[k].abbr[i] = u[i] < 128 ? (char)u[i] : '-'; kept[k].abbr[m] = 0;
        kept[k].from = q; kept[k].r = (int64_t)((z + d) / 1000) * 2 + (d != 0);
    }
    if (abbr) strcpy(abbr, kept[k].abbr); int64_t r = kept[k].r; pthread_mutex_unlock(&mu); return r;
}
