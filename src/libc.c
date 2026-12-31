/* libc.c — C library pieces of scion's libSystem: stdio (printf family, FILE), stdlib, string, ctype.
 * Formatting supports %@ through a hook installed by Foundation (object -> description). */
#include <stdint.h>
#include <stddef.h>
#include <stdarg.h>

void *malloc(size_t); void free(void *); void *realloc(void *, size_t); void *calloc(size_t, size_t);
void *memcpy(void *, const void *, size_t); void *memmove(void *, const void *, size_t); void *memset(void *, int, size_t);
int memcmp(const void *, const void *, size_t); size_t strlen(const char *); int strcmp(const char *, const char *);
int strncmp(const char *, const char *, size_t); char *strchr(const char *, int);
int64_t write(int, const void *, size_t); int64_t read(int, void *, size_t); int open(const char *, int, ...); int close(int);
int64_t lseek(int, int64_t, int); int *__error(void); void exit(int); int64_t clock_gettime_ns_realtime(void);

/* ===================================================================== ctype */
int isdigit(int c) { return c >= '0' && c <= '9'; }
int isalpha(int c) { return (c | 32) >= 'a' && (c | 32) <= 'z'; }
int isalnum(int c) { return isdigit(c) || isalpha(c); }
int isspace(int c) { return c == ' ' || (c >= 9 && c <= 13); }
int isupper(int c) { return c >= 'A' && c <= 'Z'; }
int islower(int c) { return c >= 'a' && c <= 'z'; }
int isxdigit(int c) { return isdigit(c) || ((c | 32) >= 'a' && (c | 32) <= 'f'); }
int isprint(int c) { return c >= 32 && c < 127; }
int ispunct(int c) { return isprint(c) && !isalnum(c) && c != ' '; }
int iscntrl(int c) { return (c >= 0 && c < 32) || c == 127; }
int isgraph(int c) { return c > 32 && c < 127; }
int toupper(int c) { return islower(c) ? c - 32 : c; }
int tolower(int c) { return isupper(c) ? c + 32 : c; }
/* Darwin <ctype.h> inlines go through these when the "fast" tables are not used */
int __tolower(int c) { return tolower(c); }
int __toupper(int c) { return toupper(c); }
unsigned long ___runetype(int c) { return 0; }
int __maskrune(int c, unsigned long f) {
    unsigned long m = 0;
    if (isalpha(c)) m |= 0x100; if (isdigit(c)) m |= 0x400; if (isspace(c)) m |= 0x4000; if (isupper(c)) m |= 0x8000;
    if (islower(c)) m |= 0x1000; if (isxdigit(c)) m |= 0x10000; if (ispunct(c)) m |= 0x2000; if (isprint(c)) m |= 0x40000;
    if (iscntrl(c)) m |= 0x200; if (isgraph(c)) m |= 0x800;
    return (int)(m & f);
}

/* ===================================================================== string */
char *strcpy(char *d, const char *s) { char *r = d; while ((*d++ = *s++)) continue; return r; }
char *strncpy(char *d, const char *s, size_t n) { size_t i = 0; for (; i < n && s[i]; i++) d[i] = s[i]; for (; i < n; i++) d[i] = 0; return d; }
char *strcat(char *d, const char *s) { strcpy(d + strlen(d), s); return d; }
char *strncat(char *d, const char *s, size_t n) { char *e = d + strlen(d); size_t i = 0; for (; i < n && s[i]; i++) e[i] = s[i]; e[i] = 0; return d; }
size_t strlcpy(char *d, const char *s, size_t n) { size_t l = strlen(s); if (n) { size_t c = l < n - 1 ? l : n - 1; memcpy(d, s, c); d[c] = 0; } return l; }
size_t strlcat(char *d, const char *s, size_t n) { size_t dl = strlen(d); if (dl >= n) return n + strlen(s); return dl + strlcpy(d + dl, s, n - dl); }
char *strdup(const char *s) { size_t l = strlen(s) + 1; char *r = malloc(l); if (r) memcpy(r, s, l); return r; }
char *strndup(const char *s, size_t n) { size_t l = 0; while (l < n && s[l]) l++; char *r = malloc(l + 1); if (r) { memcpy(r, s, l); r[l] = 0; } return r; }
size_t strnlen(const char *s, size_t n) { size_t l = 0; while (l < n && s[l]) l++; return l; }
char *strrchr(const char *s, int c) { const char *r = 0; for (;; s++) { if (*s == (char)c) r = s; if (!*s) return (char *)r; } }
char *strstr(const char *h, const char *n) { size_t l = strlen(n); if (!l) return (char *)h; for (; *h; h++) if (!strncmp(h, n, l)) return (char *)h; return 0; }
int strcasecmp(const char *a, const char *b) { while (*a && tolower((unsigned char)*a) == tolower((unsigned char)*b)) a++, b++; return tolower((unsigned char)*a) - tolower((unsigned char)*b); }
int strncasecmp(const char *a, const char *b, size_t n) {
    for (; n; n--, a++, b++) { int d = tolower((unsigned char)*a) - tolower((unsigned char)*b); if (d || !*a) return d; }
    return 0;
}
char *strcasestr(const char *h, const char *n) { size_t l = strlen(n); for (; *h; h++) if (!strncasecmp(h, n, l)) return (char *)h; return l ? 0 : (char *)h; }
size_t strspn(const char *s, const char *a) { size_t n = 0; while (s[n] && strchr(a, s[n])) n++; return n; }
size_t strcspn(const char *s, const char *a) { size_t n = 0; while (s[n] && !strchr(a, s[n])) n++; return n; }
char *strpbrk(const char *s, const char *a) { s += strcspn(s, a); return *s ? (char *)s : 0; }
char *strtok_r(char *s, const char *d, char **save) {
    if (!s) s = *save;
    s += strspn(s, d);
    if (!*s) { *save = s; return 0; }
    char *e = s + strcspn(s, d);
    if (*e) *e++ = 0;
    *save = e; return s;
}
static char *tok_save;
char *strtok(char *s, const char *d) { return strtok_r(s, d, &tok_save); }
char *strsep(char **sp, const char *d) { char *s = *sp; if (!s) return 0; char *e = s + strcspn(s, d); if (*e) { *e = 0; *sp = e + 1; } else *sp = 0; return s; }
void *memrchr(const void *p, int c, size_t n) { const unsigned char *a = p; while (n--) if (a[n] == (unsigned char)c) return (void *)(a + n); return 0; }
void *memmem(const void *h, size_t hl, const void *n, size_t nl) {
    if (!nl) return (void *)h;
    for (size_t i = 0; i + nl <= hl; i++) if (!memcmp((const char *)h + i, n, nl)) return (char *)h + i;
    return 0;
}
int bcmp(const void *a, const void *b, size_t n) { return memcmp(a, b, n); }
void bcopy(const void *s, void *d, size_t n) { memmove(d, s, n); }
char *strerror(int e) { static char b[64]; extern int strerror_r(int, char *, size_t); strerror_r(e, b, sizeof b); return b; }

/* ===================================================================== stdlib */
int abs(int x) { return x < 0 ? -x : x; }
long labs(long x) { return x < 0 ? -x : x; }
long long llabs(long long x) { return x < 0 ? -x : x; }
/* the digits of a number in a base: how it ended (1: too large); *end is s when there is none */
static int parse_int(const char *s, char **end, int base, unsigned long long *v, int *neg) {
    const char *p = s; while (isspace((unsigned char)*p)) p++;
    *neg = *p == '-'; if (*p == '-' || *p == '+') p++;
    if ((base == 0 || base == 16) && p[0] == '0' && (p[1] | 32) == 'x' && isxdigit((unsigned char)p[2])) { p += 2; base = 16; }
    else if (base == 0) base = *p == '0' ? 8 : 10;
    int any = 0, over = 0; *v = 0;
    for (;; p++) {
        int d = isdigit((unsigned char)*p) ? *p - '0' : isalpha((unsigned char)*p) ? (*p | 32) - 'a' + 10 : 99;
        if (d >= base) break;
        any = 1; if (__builtin_mul_overflow(*v, (unsigned long long)base, v) || __builtin_add_overflow(*v, (unsigned long long)d, v)) over = 1;
    }
    if (end) *end = (char *)(any ? p : s);
    return over;
}
unsigned long long strtoull(const char *s, char **end, int base) {
    unsigned long long v; int neg; if (parse_int(s, end, base, &v, &neg)) { *__error() = 34 /* ERANGE */; return ~0ull; }
    return neg ? -v : v;
}
long long strtoll(const char *s, char **end, int base) {
    unsigned long long v; int neg, over = parse_int(s, end, base, &v, &neg); const unsigned long long most = 0x7FFFFFFFFFFFFFFFull + (unsigned)neg;
    if (over || v > most) { *__error() = 34; v = most; }
    return neg ? (long long)-v : (long long)v;
}
unsigned long strtoul(const char *s, char **e, int b) { return strtoull(s, e, b); }
long strtol(const char *s, char **e, int b) { return strtoll(s, e, b); }
int atoi(const char *s) { return (int)strtol(s, 0, 10); }
long atol(const char *s) { return strtol(s, 0, 10); }
long long atoll(const char *s) { return strtoll(s, 0, 10); }
#include "number.h"
static uint64_t parse_float(const char *s, char **end, const struct ffmt *f, int *neg, int *nan) {   /* the bits, without the sign */
    struct fnum r; const char *e = fnum_parse(s, f, &r); if (end) *end = (char *)(e ? e : s);
    *neg = r.neg; *nan = 0; int b = f->bits - 1; uint64_t inf = (uint64_t)(f->high * 2 - 1) << b;
    if (!e) { *neg = 0; return 0; }
    if (r.range) *__error() = 34;
    if (r.kind) { *nan = r.kind == 2; return inf | (uint64_t)*nan << (b - 1); }
    return r.m >> b ? (uint64_t)(r.e - f->low + 1) << b | (r.m & ((1ull << b) - 1)) : r.m;
}
double strtod(const char *s, char **end) {
    static const struct ffmt f = {53, -1074, 1024}; int neg, nan; uint64_t b = parse_float(s, end, &f, &neg, &nan) | (uint64_t)neg << 63; double v; memcpy(&v, &b, 8); return v;
}
float strtof(const char *s, char **end) {
    static const struct ffmt f = {24, -149, 128}; int neg, nan; uint32_t b = (uint32_t)parse_float(s, end, &f, &neg, &nan) | (uint32_t)neg << 31; float v; memcpy(&v, &b, 4); return v;
}
long double strtold(const char *s, char **end) {
#if __LDBL_MANT_DIG__ == 64
    static const struct ffmt f = {64, -16445, 16384}; struct fnum r; const char *e = fnum_parse(s, &f, &r); if (end) *end = (char *)(e ? e : s);
    if (!e) return 0;
    if (r.range) *__error() = 34;
    struct { uint64_t m; uint16_t se, pad[3]; } u = {r.kind ? 1ull << 63 | (uint64_t)(r.kind == 2) << 62 : r.m, 0, {0}}; u.se = (uint16_t)((r.kind ? 0x7FFF : r.m >> 63 ? r.e + 16446 : 0) | r.neg << 15);
    long double v; memcpy(&v, &u, 16); return v;
#else
    return strtod(s, end);
#endif
}
double atof(const char *s) { return strtod(s, 0); }
static void swapb(char *a, char *b, size_t n) {
    if (a == b) return;
    if (!(((uintptr_t)a | (uintptr_t)b | n) & 7)) { for (uint64_t *x = (uint64_t *)a, *y = (uint64_t *)b; n; n -= 8, x++, y++) { uint64_t t = *x; *x = *y; *y = t; } return; }
    if (!(((uintptr_t)a | (uintptr_t)b | n) & 3)) { for (uint32_t *x = (uint32_t *)a, *y = (uint32_t *)b; n; n -= 4, x++, y++) { uint32_t t = *x; *x = *y; *y = t; } return; }
    while (n--) { char t = *a; *a++ = *b; *b++ = t; }
}
/* introsort: median-of-3 quicksort, insertion sort for small runs, heapsort if recursion gets too deep. */
typedef int (*cmp3_t)(void *, const void *, const void *);
static void heap_sift(char *b, size_t i, size_t n, size_t sz, void *th, cmp3_t c) {
    for (size_t k; (k = 2 * i + 1) < n; i = k) {
        if (k + 1 < n && c(th, b + k * sz, b + (k + 1) * sz) < 0) k++;
        if (c(th, b + i * sz, b + k * sz) >= 0) return;
        swapb(b + i * sz, b + k * sz, sz);
    }
}
static void isort(char *b, size_t n, size_t sz, void *th, cmp3_t c, int depth) {
    while (n > 12) {
        if (!depth--) { /* heapsort */
            for (size_t i = n / 2; i--;) heap_sift(b, i, n, sz, th, c);
            for (size_t i = n; --i;) { swapb(b, b + i * sz, sz); heap_sift(b, 0, i, sz, th, c); }
            return;
        }
        char *lo = b, *mid = b + n / 2 * sz, *hi = b + (n - 1) * sz;
        if (c(th, mid, lo) < 0) swapb(mid, lo, sz);
        if (c(th, hi, mid) < 0) { swapb(hi, mid, sz); if (c(th, mid, lo) < 0) swapb(mid, lo, sz); }
        swapb(b, mid, sz); /* pivot at b[0] */
        size_t i = 1, j = n - 1;
        for (;;) {
            while (i <= j && c(th, b + i * sz, b) < 0) i++;
            while (j >= i && c(th, b + j * sz, b) > 0) j--;
            if (i >= j) break;
            swapb(b + i * sz, b + j * sz, sz); i++; j--;
        }
        swapb(b, b + j * sz, sz);
        size_t ln = j, rn = n - j - 1;
        if (ln < rn) { isort(b, ln, sz, th, c, depth); b += (j + 1) * sz; n = rn; }
        else { isort(b + (j + 1) * sz, rn, sz, th, c, depth); n = ln; }
    }
    for (size_t i = 1; i < n; i++)
        for (size_t k = i; k && c(th, b + (k - 1) * sz, b + k * sz) > 0; k--) swapb(b + (k - 1) * sz, b + k * sz, sz);
}
static int cmp2(void *f, const void *a, const void *b) { return ((int (*)(const void *, const void *))f)(a, b); }
void qsort_r(void *base, size_t n, size_t sz, void *th, int (*cmp)(void *, const void *, const void *)) {
    int d = 0; for (size_t m = n; m; m >>= 1) d += 2;
    isort(base, n, sz, th, cmp, d);
}
void qsort(void *base, size_t n, size_t sz, int (*cmp)(const void *, const void *)) { qsort_r(base, n, sz, (void *)cmp, cmp2); }
static int cmpb(void *f, const void *a, const void *b) { return ((int (^)(const void *, const void *))f)(a, b); }
void qsort_b(void *base, size_t n, size_t sz, int (^cmp)(const void *, const void *)) { qsort_r(base, n, sz, (void *)cmp, cmpb); }
void *bsearch(const void *k, const void *base, size_t n, size_t sz, int (*cmp)(const void *, const void *)) {
    size_t lo = 0, hi = n;
    while (lo < hi) { size_t m = (lo + hi) / 2; int c = cmp(k, (const char *)base + m * sz); if (!c) return (char *)base + m * sz; if (c < 0) hi = m; else lo = m + 1; }
    return 0;
}
static uint64_t rng = 0x853c49e6748fea9bull;
int rand(void) { rng = rng * 6364136223846793005ull + 1442695040888963407ull; return (int)(rng >> 33) & 0x7fffffff; }
void srand(unsigned s) { rng = s; }
long random(void) { return rand(); }
void srandom(unsigned s) { srand(s); }
uint32_t arc4random(void) { uint32_t v; extern void arc4random_buf(void *, size_t); arc4random_buf(&v, 4); return v; }
uint32_t arc4random_uniform(uint32_t n) { return n ? arc4random() % n : 0; }
int64_t time(int64_t *t) { struct { int64_t s, ns; } ts; extern int clock_gettime(int, void *); clock_gettime(0, &ts); if (t) *t = ts.s; return ts.s; }
int posix_memalign(void **p, size_t al, size_t n);   /* libsystem.c, next to free */
void *aligned_alloc(size_t al, size_t n) { void *p; return posix_memalign(&p, al, n) ? 0 : p; }
void *valloc(size_t n) { return aligned_alloc(4096, n); }
void *reallocf(void *p, size_t n) { void *r = realloc(p, n); if (!r) free(p); return r; }
size_t malloc_good_size(size_t n) { return (n + 15) & ~(size_t)15; }

/* ===================================================================== formatting */
/* Foundation installs this to format %@ (returns a UTF-8 description that stays valid until the next call) */
const char *(*_scion_describe_object)(void *obj);

struct fout { char *buf; size_t cap, len; int fd; };
static void put(struct fout *o, const char *s, size_t n) {
    if (o->fd >= 0) { write(o->fd, s, n); o->len += n; return; }
    for (size_t i = 0; i < n; i++, o->len++) if (o->len + 1 < o->cap) o->buf[o->len] = s[i];
}
static void pad(struct fout *o, char c, int n) { while (n-- > 0) put(o, &c, 1); }
static int utf8_of(uint32_t c, char *o) {
    if (c < 0x80) { o[0] = (char)c; return 1; }
    if (c < 0x800) { o[0] = (char)(0xC0 | c >> 6); o[1] = (char)(0x80 | (c & 63)); return 2; }
    if (c < 0x10000) { o[0] = (char)(0xE0 | c >> 12); o[1] = (char)(0x80 | (c >> 6 & 63)); o[2] = (char)(0x80 | (c & 63)); return 3; }
    o[0] = (char)(0xF0 | c >> 18); o[1] = (char)(0x80 | (c >> 12 & 63)); o[2] = (char)(0x80 | (c >> 6 & 63)); o[3] = (char)(0x80 | (c & 63)); return 4;
}
/* positional arguments ("%2$@ of %1$@"): the types are scanned first, then every argument is read in order */
enum { K_NONE, K_INT, K_LL, K_DBL, K_LDBL, K_PTR };
union farg { long long i; double d; long double ld; void *p; };
static int fpos(const char **fp) { const char *f = *fp; int n = 0; while (isdigit((unsigned char)*f)) n = n * 10 + (*f++ - '0'); if (*f != '$' || !n) return 0; *fp = f + 1; return n; }
static int fpositional(const char *f, union farg *args, int max, va_list ap) {
    unsigned char kind[64] = {0}; int top = 0;
    for (; *f; f++) {
        if (*f != '%') continue;
        f++; if (*f == '%') continue;
        int i = fpos(&f); if (!i) return 0;
        while (strchr("-0+ #'", *f) && *f) f++;
        while (isdigit((unsigned char)*f) || *f == '*' || *f == '.') f++;
        int lng = 0; for (;; f++) { if (*f == 'l') lng++; else if (*f == 'z' || *f == 't' || *f == 'j' || *f == 'q' || *f == 'L') lng = 2; else if (*f != 'h') break; }
        if (!*f || i > max) return 0;
        int k = strchr("diuxXoc", *f) ? (lng ? K_LL : K_INT) : strchr("OUD", *f) ? K_LL : strchr("fFeEgGaA", *f) ? (lng == 2 ? K_LDBL : K_DBL) : strchr("psS@nC", *f) ? K_PTR : K_INT;
        kind[i - 1] = (unsigned char)k; if (i > top) top = i;
    }
    for (int i = 0; i < top; i++)
        switch (kind[i]) { case K_LL: args[i].i = va_arg(ap, long long); break; case K_DBL: args[i].d = va_arg(ap, double); break; case K_LDBL: args[i].ld = va_arg(ap, long double); break; case K_PTR: args[i].p = va_arg(ap, void *); break; default: args[i].i = va_arg(ap, int); }
    return top;
}
static void vformat(struct fout *o, const char *f, va_list ap) {
    union farg args[64]; int positional = strchr(f, '$') && fpositional(f, args, 64, ap), cur = 0;
#undef va_arg
#define va_arg(ap, T) (positional ? *(T *)&args[cur] : __builtin_va_arg(ap, T))   /* little-endian: an int is the low half of its slot */
    for (; *f; f++) {
        if (*f != '%') { const char *s = f; while (f[1] && f[1] != '%') f++; put(o, s, (size_t)(f - s + 1)); continue; }
        f++;
        if (positional && *f != '%') cur = fpos(&f) - 1;
        int left = 0, zero = 0, plus = 0, space = 0, alt = 0, width = -1, prec = -1, lng = 0, hh = 0, h = 0;
        for (;; f++) { if (*f == '-') left = 1; else if (*f == '0') zero = 1; else if (*f == '+') plus = 1; else if (*f == ' ') space = 1; else if (*f == '#') alt = 1; else if (*f == '\'') ; else break; }
        if (*f == '*') { width = va_arg(ap, int); if (width < 0) left = 1, width = -width; f++; } else if (isdigit((unsigned char)*f)) { width = 0; while (isdigit((unsigned char)*f)) width = width * 10 + (*f++ - '0'); }
        if (*f == '.') { f++; prec = 0; if (*f == '*') { prec = va_arg(ap, int); if (prec < 0) prec = -1; f++; } else while (isdigit((unsigned char)*f)) prec = prec * 10 + (*f++ - '0'); }
        for (;; f++) { if (*f == 'l') lng++; else if (*f == 'h') { if (h) hh = 1; h = 1; } else if (*f == 'z' || *f == 't' || *f == 'j' || *f == 'q') lng = 2; else if (*f == 'L') lng = 2; else break; }
        char buf[352], num[FNUM_TEXT], *s = buf; int n = 0, neg = 0, zeros = 0;   /* zeros: those a precision puts before a whole number */
        const char *pre = "";
        switch (*f) {
        case 'd': case 'i': {
            long long v = lng ? va_arg(ap, long long) : va_arg(ap, int);
            if (hh) v = (signed char)v; else if (h) v = (short)v;
            unsigned long long u = v < 0 ? 0ull - (unsigned long long)v : (unsigned long long)v; neg = v < 0;
            char t[24]; int k = 0; do t[k++] = (char)('0' + u % 10); while (u /= 10);
            if (prec == 0 && v == 0) k = 0;
            if (prec >= 0) { zero = 0; zeros = prec > k ? prec - k : 0; }
            while (k) buf[n++] = t[--k];
            pre = neg ? "-" : plus ? "+" : space ? " " : "";
            break;
        }
        case 'u': case 'x': case 'X': case 'o': case 'p': case 'O': case 'U': case 'D': {
            unsigned long long u; int base = (*f == 'x' || *f == 'X' || *f == 'p') ? 16 : (*f == 'o' || *f == 'O') ? 8 : 10;
            if (*f == 'p') { u = (uintptr_t)va_arg(ap, void *); alt = 1; }
            else if (*f == 'D') { long long v = va_arg(ap, long); neg = v < 0; u = neg ? 0ull - (unsigned long long)v : (unsigned long long)v; }
            else u = (lng || *f == 'O' || *f == 'U') ? va_arg(ap, unsigned long long) : va_arg(ap, unsigned int);
            if (hh) u = (unsigned char)u; else if (h) u = (unsigned short)u;
            const char *dig = *f == 'X' ? "0123456789ABCDEF" : "0123456789abcdef";
            char t[24]; int k = 0; int u0 = !u; do t[k++] = dig[u % base]; while (u /= base);
            if (prec == 0 && u0 && *f != 'p') k = 0;
            if (prec >= 0) { zero = 0; zeros = prec > k ? prec - k : 0; }
            while (k) buf[n++] = t[--k];
            if (alt && base == 16) pre = *f == 'X' ? "0X" : "0x";
            if (alt && base == 8 && !zeros && (!n || buf[0] != '0')) pre = "0";
            if (neg) pre = "-";
            break;
        }
        case 'f': case 'F': case 'e': case 'E': case 'g': case 'G': case 'a': case 'A': {
            struct fnum v; if (lng == 2) fnum_ofl(&v, va_arg(ap, long double)); else fnum_of(&v, va_arg(ap, double));
            n = fnum_text(num, &v, prec, *f, alt); s = num; pre = v.neg && v.kind != 2 ? "-" : plus ? "+" : space ? " " : ""; if (v.kind) zero = 0;
            prec = -1;
            break;
        }
        case 'c': case 'C': { uint32_t c = (uint32_t)va_arg(ap, int); n = *f == 'C' || lng ? utf8_of(c, buf) : (buf[0] = (char)c, 1); break; }
        case 's': case 'S': {
            if (*f == 'S' || lng) { /* wide string: UTF-32 on Darwin for %ls, UTF-16 for %S in NSString formats */
                const uint16_t *w = va_arg(ap, const uint16_t *);
                if (!w) { s = "(null)"; n = 6; break; }
                char *t = buf; for (int i = 0; w[i] && t - buf < 340 && (prec < 0 || t - buf < prec); i++) t += utf8_of(w[i], t);
                n = (int)(t - buf); break;
            }
            s = va_arg(ap, char *);
            if (!s) s = "(null)";
            n = 0; while (s[n] && (prec < 0 || n < prec)) n++;
            break;
        }
        case '@': {
            void *obj = va_arg(ap, void *);
            s = obj ? (_scion_describe_object ? (char *)_scion_describe_object(obj) : "<object>") : "(null)";
            n = (int)strlen(s);
            break;
        }
        case 'n': { int *p = va_arg(ap, int *); if (p) *p = (int)o->len; continue; }
        case '%': buf[0] = '%'; n = 1; break;
        case 0: return;
        default: buf[0] = '%'; buf[1] = *f; n = 2; break;
        }
        int total = n + zeros + (int)strlen(pre);
        if (!left && !zero) pad(o, ' ', width - total);
        put(o, pre, strlen(pre));
        if (!left && zero) pad(o, '0', width - total);
        pad(o, '0', zeros); put(o, s, (size_t)n);
        if (left) pad(o, ' ', width - total);
    }
#undef va_arg
#define va_arg(ap, T) __builtin_va_arg(ap, T)
}
int vsnprintf(char *b, size_t cap, const char *f, va_list ap) {
    struct fout o = {b, cap, 0, -1};
    vformat(&o, f, ap);
    if (cap) b[o.len < cap ? o.len : cap - 1] = 0;
    return (int)o.len;
}
int snprintf(char *b, size_t cap, const char *f, ...) { va_list ap; va_start(ap, f); int r = vsnprintf(b, cap, f, ap); va_end(ap); return r; }
int vsprintf(char *b, const char *f, va_list ap) { return vsnprintf(b, (size_t)-1 >> 1, f, ap); }
int sprintf(char *b, const char *f, ...) { va_list ap; va_start(ap, f); int r = vsprintf(b, f, ap); va_end(ap); return r; }
int vasprintf(char **out, const char *f, va_list ap) {
    va_list c; va_copy(c, ap);
    int n = vsnprintf(0, 0, f, c); va_end(c);
    *out = malloc((size_t)n + 1);
    if (!*out) return -1;
    return vsnprintf(*out, (size_t)n + 1, f, ap);
}
int asprintf(char **out, const char *f, ...) { va_list ap; va_start(ap, f); int r = vasprintf(out, f, ap); va_end(ap); return r; }

/* ===================================================================== FILE (Darwin __sFILE-compatible prefix, unbuffered) */
typedef struct FILE {
    unsigned char *p; int r, w; short flags, file;  /* Darwin layout: getc/putc_unlocked macros see r == w == 0 */
    char pad[140];
    int fd, eof, err, ungot;
    /* funopen(): callbacks instead of a descriptor */
    void *cookie; int (*rd)(void *, char *, int); int (*wr)(void *, const char *, int); int64_t (*sk)(void *, int64_t, int); int (*cl)(void *);
} FILE;
static int64_t f_write(FILE *fp, const void *p, size_t n) { return fp->wr ? fp->wr(fp->cookie, p, (int)n) : fp->rd ? -1 : write(fp->fd, p, n); }
static int64_t f_read(FILE *fp, void *p, size_t n) { return fp->rd ? fp->rd(fp->cookie, p, (int)n) : fp->wr ? -1 : read(fp->fd, p, n); }
static FILE f_in = {.fd = 0, .file = 0, .ungot = -1}, f_out = {.fd = 1, .file = 1, .ungot = -1}, f_err = {.fd = 2, .file = 2, .ungot = -1};
FILE *__stdinp = &f_in, *__stdoutp = &f_out, *__stderrp = &f_err;
int vfprintf(FILE *fp, const char *f, va_list ap) {
    char tmp[1024]; va_list c; va_copy(c, ap);
    int n = vsnprintf(tmp, sizeof tmp, f, c); va_end(c);
    if (n < (int)sizeof tmp) { f_write(fp, tmp, (size_t)n); return n; }
    if (fp->wr) { char *b = malloc((size_t)n + 1); vsnprintf(b, (size_t)n + 1, f, ap); f_write(fp, b, (size_t)n); free(b); return n; }
    struct fout o = {0, 0, 0, fp->fd}; vformat(&o, f, ap); return (int)o.len;
}
int fprintf(FILE *fp, const char *f, ...) { va_list ap; va_start(ap, f); int r = vfprintf(fp, f, ap); va_end(ap); return r; }
int vprintf(const char *f, va_list ap) { return vfprintf(__stdoutp, f, ap); }
int printf(const char *f, ...) { va_list ap; va_start(ap, f); int r = vfprintf(__stdoutp, f, ap); va_end(ap); return r; }
int vdprintf(int fd, const char *f, va_list ap) { FILE t = {.fd = fd}; return vfprintf(&t, f, ap); }
int dprintf(int fd, const char *f, ...) { FILE t = {.fd = fd}; va_list ap; va_start(ap, f); int r = vfprintf(&t, f, ap); va_end(ap); return r; }
size_t fwrite(const void *p, size_t sz, size_t n, FILE *fp) {
    if (!sz || !n) return 0;
    int64_t w = f_write(fp, p, sz * n);
    if (w < 0) { fp->err = 1; return 0; }
    return (size_t)w / sz;
}
int fputs(const char *s, FILE *fp) { return fwrite(s, 1, strlen(s), fp) == strlen(s) ? 0 : -1; }
int puts(const char *s) { fputs(s, __stdoutp); return fputs("\n", __stdoutp); }
int fputc(int c, FILE *fp) { unsigned char b = (unsigned char)c; return fwrite(&b, 1, 1, fp) ? c : -1; }
int putc(int c, FILE *fp) { return fputc(c, fp); }
int putchar(int c) { return fputc(c, __stdoutp); }
int __swbuf(int c, FILE *fp) { return fputc(c, fp); }
size_t fread(void *p, size_t sz, size_t n, FILE *fp) {
    if (!sz || !n) return 0;
    size_t want = sz * n, got = 0;
    if (fp->ungot >= 0 && want) { ((unsigned char *)p)[got++] = (unsigned char)fp->ungot; fp->ungot = -1; }
    while (got < want) {
        int64_t r = f_read(fp, (char *)p + got, want - got);
        if (r <= 0) { if (r == 0) fp->eof = 1; else fp->err = 1; break; }
        got += (size_t)r;
    }
    return got / sz;
}
int fgetc(FILE *fp) { unsigned char c; return fread(&c, 1, 1, fp) ? c : -1; }
int getc(FILE *fp) { return fgetc(fp); }
int getchar(void) { return fgetc(__stdinp); }
int __srget(FILE *fp) { return fgetc(fp); }
int ungetc(int c, FILE *fp) { if (c < 0) return -1; fp->ungot = c; fp->eof = 0; return c; }
char *fgets(char *s, int n, FILE *fp) {
    int i = 0;
    while (i < n - 1) { int c = fgetc(fp); if (c < 0) break; s[i++] = (char)c; if (c == '\n') break; }
    if (!i) return 0;
    s[i] = 0; return s;
}
int64_t getline(char **lp, size_t *cap, FILE *fp) {
    size_t n = 0;
    for (;;) {
        int c = fgetc(fp);
        if (c < 0) break;
        if (n + 2 > *cap || !*lp) { *cap = *cap ? *cap * 2 : 128; *lp = realloc(*lp, *cap); }
        (*lp)[n++] = (char)c;
        if (c == '\n') break;
    }
    if (!n) return -1;
    (*lp)[n] = 0; return (int64_t)n;
}
FILE *fdopen(int fd, const char *mode) { FILE *f = calloc(1, sizeof *f); if (f) { f->fd = fd; f->file = (short)fd; f->ungot = -1; } return f; }
FILE *fopen(const char *path, const char *mode) {
    int fl = 0;
    switch (mode[0]) { case 'r': fl = strchr(mode, '+') ? 2 : 0; break;
                       case 'w': fl = (strchr(mode, '+') ? 2 : 1) | 0x200 | 0x400; break;
                       case 'a': fl = (strchr(mode, '+') ? 2 : 1) | 0x200 | 8; break;
                       default: *__error() = 22; return 0; }
    int fd = open(path, fl, 0644);
    return fd < 0 ? 0 : fdopen(fd, mode);
}
FILE *funopen(const void *cookie, int (*rd)(void *, char *, int), int (*wr)(void *, const char *, int),
               int64_t (*sk)(void *, int64_t, int), int (*cl)(void *)) {
    FILE *f = calloc(1, sizeof *f);
    if (!f) return 0;
    f->fd = -1; f->file = -1; f->ungot = -1; f->cookie = (void *)cookie; f->rd = rd; f->wr = wr; f->sk = sk; f->cl = cl;
    return f;
}
int fclose(FILE *fp) { int r = fp->rd || fp->wr ? (fp->cl ? fp->cl(fp->cookie) : 0) : close(fp->fd); if (fp != &f_in && fp != &f_out && fp != &f_err) free(fp); return r; }
int fflush(FILE *fp) { return 0; }
int dup2(int, int);
FILE *freopen(const char *path, const char *mode, FILE *fp) {
    if (!path) return fp;   /* mode change only: nothing to do */
    FILE *n = fopen(path, mode);
    if (!n) return 0;
    if (fp->fd >= 0 && !fp->rd && !fp->wr) { dup2(n->fd, fp->fd); close(n->fd); free(n); }   /* stderr stays fd 2 */
    else { int fd = n->fd; free(n); fp->rd = 0; fp->wr = 0; fp->fd = fd; fp->file = (short)fd; }
    fp->eof = fp->err = 0; fp->ungot = -1;
    return fp;
}
/* ===================================================================== system, popen: /bin/sh -c (proc.cpp maps it on Windows) */
int posix_spawn(int *, const char *, void *const *, void *const *, char *const[], char *const[]);
int posix_spawn_file_actions_init(void **); int posix_spawn_file_actions_destroy(void **);
int posix_spawn_file_actions_adddup2(void **, int, int); int posix_spawn_file_actions_addclose(void **, int);
int waitpid(int, int *, int); int pipe(int[2]);
static int sh(const char *cmd, void **fa, int *pid) {
    char *argv[] = {"sh", "-c", (char *)cmd, 0};
    return posix_spawn(pid, "/bin/sh", fa, 0, argv, 0);
}
int system(const char *cmd) {
    int pid, st = 0;
    if (!cmd) return 1;   /* a shell is there */
    if (sh(cmd, 0, &pid)) return 127 << 8;
    while (waitpid(pid, &st, 0) < 0 && *__error() == 4 /* EINTR */) {}
    return st;
}
/* the FILE of each popen, with its child */
static struct { FILE *f; int pid; } g_popen[64];
FILE *popen(const char *cmd, const char *mode) {
    int fds[2], pid, w = mode[0] == 'w';
    if ((mode[0] != 'r' && !w) || pipe(fds)) { *__error() = 22; return 0; }
    void *fa; posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_adddup2(&fa, fds[w ? 0 : 1], w ? 0 : 1);
    posix_spawn_file_actions_addclose(&fa, fds[w ? 1 : 0]);
    int e = sh(cmd, &fa, &pid);
    posix_spawn_file_actions_destroy(&fa);
    close(fds[w ? 0 : 1]);
    if (e) { close(fds[w ? 1 : 0]); *__error() = e; return 0; }
    FILE *f = fdopen(fds[w ? 1 : 0], mode);
    for (int i = 0; i < 64; i++) if (!g_popen[i].f) { g_popen[i].f = f; g_popen[i].pid = pid; break; }   /* ponytail: 64 at a time */
    return f;
}
int pclose(FILE *f) {
    int pid = -1, st = 0;
    for (int i = 0; i < 64; i++) if (g_popen[i].f == f) { pid = g_popen[i].pid; g_popen[i].f = 0; break; }
    fclose(f);
    if (pid < 0) { *__error() = 10 /* ECHILD */; return -1; }
    while (waitpid(pid, &st, 0) < 0) if (*__error() != 4) return -1;
    return st;
}
int fseek(FILE *fp, long off, int wh) {
    fp->eof = 0; fp->ungot = -1;
    if (fp->rd || fp->wr) return fp->sk && fp->sk(fp->cookie, off, wh) >= 0 ? 0 : -1;
    return lseek(fp->fd, off, wh) < 0 ? -1 : 0;
}
int fseeko(FILE *fp, int64_t off, int wh) { return fseek(fp, (long)off, wh); }
long ftell(FILE *fp) { return fp->rd || fp->wr ? (fp->sk ? (long)fp->sk(fp->cookie, 0, 1) : -1) : (long)lseek(fp->fd, 0, 1); }
int64_t ftello(FILE *fp) { return ftell(fp); }
void rewind(FILE *fp) { fseek(fp, 0, 0); fp->err = 0; }
int feof(FILE *fp) { return fp->eof; }
int ferror(FILE *fp) { return fp->err; }
void clearerr(FILE *fp) { fp->eof = fp->err = 0; }
int fileno(FILE *fp) { return fp->fd; }
int setvbuf(FILE *fp, char *b, int m, size_t n) { return 0; }
void setbuf(FILE *fp, char *b) {}
void setlinebuf(FILE *fp) {}
void perror(const char *s) { extern char *strerror(int); if (s && *s) { fputs(s, __stderrp); fputs(": ", __stderrp); } fputs(strerror(*__error()), __stderrp); fputs("\n", __stderrp); }
int remove(const char *p) { extern int unlink(const char *); extern int rmdir(const char *); return unlink(p) == 0 ? 0 : rmdir(p); }
void flockfile(FILE *f) {}
/* temporary files and directories: the trailing X's become random letters */
extern void arc4random_buf(void *, size_t); extern int mkdir(const char *, int);
static int tmpname(char *t, int suffix) {
    size_t n = strlen(t) - (size_t)suffix, k = 0;
    while (k < n && t[n - 1 - k] == 'X') k++;
    if (k < 1) { *__error() = 22; return -1; }
    unsigned char r[64]; arc4random_buf(r, k > 64 ? 64 : k);
    for (size_t i = 0; i < k; i++) t[n - k + i] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"[r[i % 64] % 62];
    return 0;
}
int mkstemps(char *t, int suffix) {
    char *copy = strdup(t);
    for (int tries = 0; tries < 100; tries++) {
        strcpy(t, copy);
        if (tmpname(t, suffix) < 0) break;
        int fd = open(t, 2 | 0x200 | 0x800, 0600); /* O_RDWR | O_CREAT | O_EXCL */
        if (fd >= 0 || *__error() != 17 /* EEXIST */) { free(copy); return fd; }
    }
    free(copy); return -1;
}
int mkstemp(char *t) { return mkstemps(t, 0); }
char *mkdtemp(char *t) {
    char *copy = strdup(t);
    for (int tries = 0; tries < 100; tries++) {
        strcpy(t, copy);
        if (tmpname(t, 0) < 0) break;
        if (mkdir(t, 0700) == 0) { free(copy); return t; }
        if (*__error() != 17) break;
    }
    free(copy); return 0;
}
char *mktemp(char *t) { return tmpname(t, 0) < 0 ? 0 : t; }
void funlockfile(FILE *f) {}

/* scanf, from a string or a file: every conversion of C11, with its width, * and size (ponytail: %ls, %lc and %l[ store bytes, not wide characters) */
struct scan { const char *s; FILE *fp; long n; int c, have; };
static int sc_peek(struct scan *q) { if (!q->have) { q->c = q->fp ? fgetc(q->fp) : *q->s ? (unsigned char)*q->s++ : -1; q->have = 1; } return q->c; }
static int sc_next(struct scan *q) { int c = sc_peek(q); if (c >= 0) { q->have = 0; q->n++; } return c; }
static int sc_digit(int c, int base) { int v = c >= '0' && c <= '9' ? c - '0' : (c | 32) >= 'a' && (c | 32) <= 'f' ? (c | 32) - 'a' + 10 : 99; return c >= 0 && v < base; }
/* the characters of a number into b, no more than width; 0: there is none */
static int sc_int(struct scan *q, char *b, int width, int *base) {
    int n = 0, digits = 0;
#define TAKE() (b[n++] = (char)sc_next(q))
    if (n < width && (sc_peek(q) == '+' || sc_peek(q) == '-')) TAKE();
    if (n < width && sc_peek(q) == '0') {
        TAKE(); digits++;
        if ((!*base || *base == 16) && n < width && (sc_peek(q) | 32) == 'x') { TAKE(); *base = 16; } else if (!*base) *base = 8;
    }
    if (!*base) *base = 10;
    while (n < width && sc_digit(sc_peek(q), *base)) { TAKE(); digits++; }
    b[n] = 0; return digits;
}
static int sc_float(struct scan *q, char *b, int width) {
    int n = 0, digits = 0, base = 10;
    if (n < width && (sc_peek(q) == '+' || sc_peek(q) == '-')) TAKE();
    int c = sc_peek(q) | 32;
    if (c == 'i' || c == 'n') {
        const char *w = c == 'i' ? "infinity" : "nan"; int k = 0;
        while (w[k] && n < width && (sc_peek(q) | 32) == w[k]) { TAKE(); k++; }
        b[n] = 0; return k == 3 || k == 8;
    }
    if (n < width && sc_peek(q) == '0') { TAKE(); digits++; if (n < width && (sc_peek(q) | 32) == 'x') { TAKE(); base = 16; digits = 0; } }
    while (n < width && sc_digit(sc_peek(q), base)) { TAKE(); digits++; }
    if (n < width && sc_peek(q) == '.') { TAKE(); while (n < width && sc_digit(sc_peek(q), base)) { TAKE(); digits++; } }
    if (digits && n < width && (sc_peek(q) | 32) == (base == 16 ? 'p' : 'e')) {
        TAKE(); if (n < width && (sc_peek(q) == '+' || sc_peek(q) == '-')) TAKE();
        while (n < width && sc_digit(sc_peek(q), 10)) TAKE();
    }
#undef TAKE
    b[n] = 0; return digits;
}
static int scan(struct scan *q, const char *f, va_list ap) {
    int count = 0;
    for (; *f; f++) {
        if (isspace((unsigned char)*f)) { while (isspace(sc_peek(q))) sc_next(q); continue; }
        if (*f != '%') { if (sc_peek(q) != (unsigned char)*f) return sc_peek(q) < 0 && !count ? -1 : count; sc_next(q); continue; }
        int skip = *++f == '*'; if (skip) f++;
        int width = 0; while (isdigit((unsigned char)*f)) width = width * 10 + (*f++ - '0');
        int size = 4;   /* bytes of the integer; 8 and 16 also tell double and long double from float */
        for (;; f++) { if (*f == 'h') size = size == 2 ? 1 : 2; else if (*f == 'l' || *f == 'q' || *f == 'j' || *f == 'z' || *f == 't') size = 8; else if (*f == 'L') size = 16; else break; }
        if (*f != 'c' && *f != 'n' && *f != '[') while (isspace(sc_peek(q))) sc_next(q);
        if (*f != 'n' && sc_peek(q) < 0) return count ? count : -1;
        char b[512]; int wide = width && width < 500 ? width : 500, base = 0;
        switch (*f) {
        case 'n': if (!skip) { void *o = va_arg(ap, void *); if (size == 1) *(char *)o = (char)q->n; else if (size == 2) *(short *)o = (short)q->n; else if (size == 4) *(int *)o = (int)q->n; else *(long *)o = q->n; } break;
        case '%': if (sc_peek(q) != '%') return count; sc_next(q); break;
        case 'p': size = 8; /* fall through */
        case 'x': case 'X': base = 16; goto integer;
        case 'o': base = 8; goto integer;
        case 'd': case 'u': base = 10; /* fall through */
        case 'i': integer: {
            if (!sc_int(q, b, wide, &base)) return count;
            if (skip) break;
            unsigned long long v = *f == 'd' || *f == 'i' ? (unsigned long long)strtoll(b, 0, base) : strtoull(b, 0, base); void *o = va_arg(ap, void *);
            if (size == 1) *(char *)o = (char)v; else if (size == 2) *(short *)o = (short)v; else if (size == 4) *(int *)o = (int)v; else *(unsigned long long *)o = v;
            count++; break;
        }
        case 'a': case 'A': case 'e': case 'E': case 'f': case 'F': case 'g': case 'G': {
            if (!sc_float(q, b, wide)) return count;
            if (skip) break;
            void *o = va_arg(ap, void *); if (size == 16) *(long double *)o = strtold(b, 0); else if (size == 8) *(double *)o = strtod(b, 0); else *(float *)o = strtof(b, 0);
            count++; break;
        }
        case 's': case 'c': case '[': {
            char set[256]; const char *e = f; memset(set, *f != '[', sizeof set);
            if (*f == 's') for (int i = 0; i < 256; i++) set[i] = !isspace(i);
            if (*f == '[') {
                int not = f[1] == '^'; e = f + 1 + not; const char *first = e;
                for (; *e && (*e != ']' || e == first); e++) {
                    if (e[0] == '-' && e != first && e[1] && e[1] != ']') { for (int i = (unsigned char)e[-1]; i <= (unsigned char)e[1]; i++) set[i] = 1; e++; } else set[(unsigned char)*e] = 1;
                }
                if (not) for (int i = 0; i < 256; i++) set[i] = !set[i];
            }
            char *o = skip ? 0 : va_arg(ap, char *); int k = 0, most = width ? width : *f == 'c' ? 1 : 0x7FFFFFFF;
            while (k < most && sc_peek(q) >= 0 && set[sc_peek(q)]) { int c = sc_next(q); if (o) o[k] = (char)c; k++; }
            if (*f == 'c' ? k < most : !k) return count || sc_peek(q) >= 0 ? count : -1;
            if (o && *f != 'c') o[k] = 0;
            count += !skip; f = *e ? e : e - 1; break;
        }
        default: return count;
        }
    }
    return count;
}
int vsscanf(const char *s, const char *f, va_list ap) { struct scan q = {s, 0, 0, 0, 0}; return scan(&q, f, ap); }
int vfscanf(FILE *fp, const char *f, va_list ap) { struct scan q = {0, fp, 0, 0, 0}; int r = scan(&q, f, ap); if (q.have) ungetc(q.c, fp); return r; }
int fscanf(FILE *fp, const char *f, ...) { va_list ap; va_start(ap, f); int r = vfscanf(fp, f, ap); va_end(ap); return r; }
int sscanf(const char *s, const char *f, ...) { va_list ap; va_start(ap, f); int r = vsscanf(s, f, ap); va_end(ap); return r; }

/* ---------- _FORTIFY_SOURCE checks (Apple's *_chk entry points) ---------- */
extern void abort(void);
static void chk_fail(void) { fputs("detected buffer overflow\n", __stderrp); abort(); }
#define CHK(n, need) do { if ((need) > (n)) chk_fail(); } while (0)
char *stpcpy(char *d, const char *s) { size_t l = strlen(s); memcpy(d, s, l + 1); return d + l; }
char *stpncpy(char *d, const char *s, size_t n) { size_t l = strnlen(s, n); memcpy(d, s, l); memset(d + l, 0, n - l); return d + l; }
void *memccpy(void *d, const void *s, int c, size_t n) {
    unsigned char *a = d; const unsigned char *b = s;
    for (size_t i = 0; i < n; i++) { a[i] = b[i]; if (b[i] == (unsigned char)c) return a + i + 1; }
    return 0;
}
void *__memcpy_chk(void *d, const void *s, size_t n, size_t dn) { CHK(dn, n); return memcpy(d, s, n); }
void *__memmove_chk(void *d, const void *s, size_t n, size_t dn) { CHK(dn, n); return memmove(d, s, n); }
void *__memset_chk(void *d, int c, size_t n, size_t dn) { CHK(dn, n); return memset(d, c, n); }
void *__memccpy_chk(void *d, const void *s, int c, size_t n, size_t dn) { CHK(dn, n); return memccpy(d, s, c, n); }
char *__strcpy_chk(char *d, const char *s, size_t dn) { CHK(dn, strlen(s) + 1); return strcpy(d, s); }
char *__stpcpy_chk(char *d, const char *s, size_t dn) { CHK(dn, strlen(s) + 1); return stpcpy(d, s); }
char *__strncpy_chk(char *d, const char *s, size_t n, size_t dn) { CHK(dn, n); return strncpy(d, s, n); }
char *__stpncpy_chk(char *d, const char *s, size_t n, size_t dn) { CHK(dn, n); return stpncpy(d, s, n); }
char *__strcat_chk(char *d, const char *s, size_t dn) { CHK(dn, strlen(d) + strlen(s) + 1); return strcat(d, s); }
char *__strncat_chk(char *d, const char *s, size_t n, size_t dn) { size_t l = strnlen(s, n); CHK(dn, strlen(d) + l + 1); return strncat(d, s, n); }
size_t __strlcpy_chk(char *d, const char *s, size_t n, size_t dn) { CHK(dn, n); return strlcpy(d, s, n); }
size_t __strlcat_chk(char *d, const char *s, size_t n, size_t dn) { CHK(dn, n); return strlcat(d, s, n); }
int __vsnprintf_chk(char *b, size_t n, int fl, size_t bn, const char *f, va_list ap) { CHK(bn, n); return vsnprintf(b, n, f, ap); }
int __snprintf_chk(char *b, size_t n, int fl, size_t bn, const char *f, ...) { va_list ap; va_start(ap, f); int r = __vsnprintf_chk(b, n, fl, bn, f, ap); va_end(ap); return r; }
int __vsprintf_chk(char *b, int fl, size_t bn, const char *f, va_list ap) {
    int r = vsnprintf(b, bn, f, ap);
    if (r >= 0 && (size_t)r >= bn) chk_fail();
    return r;
}
int __sprintf_chk(char *b, int fl, size_t bn, const char *f, ...) { va_list ap; va_start(ap, f); int r = __vsprintf_chk(b, fl, bn, f, ap); va_end(ap); return r; }

/* ===================================================================== CommonCrypto: SHA-256 (FIPS 180-4) */
#include "sha256.h"
int CC_SHA256_Init(sha256_ctx *c) { return sha256_Init(c); }
int CC_SHA256_Update(sha256_ctx *c, const void *data, uint32_t len) { return sha256_Update(c, data, len); }
int CC_SHA256_Final(unsigned char *md, sha256_ctx *c) { return sha256_Final(md, c); }
unsigned char *CC_SHA256(const void *data, uint32_t len, unsigned char *md) { sha256_ctx c; CC_SHA256_Init(&c); CC_SHA256_Update(&c, data, len); CC_SHA256_Final(md, &c); return md; }
