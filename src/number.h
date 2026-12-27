/* number.h: numbers from text and to text, exact: a decimal is rounded once, to the nearest (ties to even), as IEEE 754 asks, with integers of any
 * size. For libc.c: strtod and its family, and %a %e %f %g. ponytail: a long double out of double's range prints as inf or 0 */
#pragma once
typedef unsigned __int128 u128_t;
struct bigu { int n; uint32_t w[720]; };
static void big_muladd(struct bigu *b, uint32_t m, uint32_t a) {
    uint64_t c = a; for (int i = 0; i < b->n; i++) { c += (uint64_t)b->w[i] * m; b->w[i] = (uint32_t)c; c >>= 32; }
    if (c && b->n < 720) b->w[b->n++] = (uint32_t)c;
}
static void big_pow10(struct bigu *b, int e) { static const uint32_t P[] = {1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000}; for (; e >= 9; e -= 9) big_muladd(b, 1000000000, 0); if (e) big_muladd(b, P[e], 0); }
static int big_bits(const struct bigu *b) { return b->n ? 32 * b->n - __builtin_clz(b->w[b->n - 1]) : 0; }
static void big_shl(struct bigu *b, int s) {
    int k = s / 32, r = s % 32; if (!b->n || !s) return;
    for (int i = b->n + k; i >= 0; i--) {
        uint32_t hi = i - k >= 0 && i - k < b->n ? b->w[i - k] : 0, lo = i - k - 1 >= 0 && i - k - 1 < b->n ? b->w[i - k - 1] : 0;
        if (i < 720) b->w[i] = r ? hi << r | lo >> (32 - r) : hi;
    }
    b->n += k + 1; while (b->n && !b->w[b->n - 1]) b->n--;
}
static void big_shr1(struct bigu *b) { for (int i = 0; i < b->n; i++) b->w[i] = b->w[i] >> 1 | (i + 1 < b->n ? b->w[i + 1] << 31 : 0); while (b->n && !b->w[b->n - 1]) b->n--; }
static int big_cmp(const struct bigu *a, const struct bigu *b) { if (a->n != b->n) return a->n < b->n ? -1 : 1; for (int i = a->n; i--;) if (a->w[i] != b->w[i]) return a->w[i] < b->w[i] ? -1 : 1; return 0; }
static void big_sub(struct bigu *a, const struct bigu *b) { int64_t c = 0; for (int i = 0; i < a->n; i++) { c += (int64_t)a->w[i] - (i < b->n ? b->w[i] : 0); a->w[i] = (uint32_t)c; c >>= 32; } while (a->n && !a->w[a->n - 1]) a->n--; }

/* a floating-point format: bits of its fraction (the first one included), the exponents of its last bit and of its limit */
struct ffmt { int bits, low, high; };
struct fnum { int neg, kind; /* 0 a number, 1 infinity, 2 not a number */ uint64_t m; int e; /* m * 2^e */ int range; };
/* q * 2^x, and something more if sticky, in the format */
static void fnum_round(struct fnum *r, const struct ffmt *f, u128_t q, int x, int sticky) {
    if (!q) { r->m = 0; r->e = f->low; return; }
    int len = (uint64_t)(q >> 64) ? 128 - __builtin_clzll((uint64_t)(q >> 64)) : 64 - __builtin_clzll((uint64_t)q), e = x + len - f->bits; if (e < f->low) e = f->low;
    int drop = e - x; u128_t m;
    if (drop <= 0) m = q << -drop;
    else if (drop > len) { m = 0; sticky = 1; }
    else { u128_t rest = q & (((u128_t)1 << drop) - 1), half = (u128_t)1 << (drop - 1); m = drop > 127 ? 0 : q >> drop; if (rest > half || (rest == half && (sticky || (m & 1)))) m++; sticky |= rest != 0; }
    if (m >> f->bits) { m >>= 1; e++; }
    r->m = (uint64_t)m; r->e = e;
    if (e + f->bits > f->high) { r->kind = 1; r->range = 1; } else if (sticky && e == f->low && !(m >> (f->bits - 1))) r->range = 1;
}
static const char *fnum_parse(const char *s, const struct ffmt *f, struct fnum *r) {   /* where it ends; NULL: there is none */
    memset(r, 0, sizeof *r); while (isspace((unsigned char)*s)) s++;
    r->neg = *s == '-'; if (*s == '-' || *s == '+') s++;
    if (!strncasecmp(s, "inf", 3)) { r->kind = 1; return s + (strncasecmp(s, "infinity", 8) ? 3 : 8); }
    if (!strncasecmp(s, "nan", 3)) { r->kind = 2; s += 3; if (*s == '(') { const char *p = s + 1; while (isalnum((unsigned char)*p) || *p == '_') p++; if (*p == ')') s = p + 1; } return s; }
    if (s[0] == '0' && (s[1] | 32) == 'x' && (isxdigit((unsigned char)s[2]) || (s[2] == '.' && isxdigit((unsigned char)s[3])))) {
        uint64_t m = 0; long e = 0; int sticky = 0, dot = 0;
        for (s += 2;; s++) {
            if (*s == '.' && !dot) { dot = 1; continue; }
            if (!isxdigit((unsigned char)*s)) break;
            int d = isdigit((unsigned char)*s) ? *s - '0' : (*s | 32) - 'a' + 10;
            if (m >> 60) { sticky |= d != 0; e += dot ? 0 : 4; } else { m = m << 4 | (unsigned)d; e -= dot ? 4 : 0; }
        }
        if ((*s | 32) == 'p') { const char *p = s + 1; int neg = *p == '-'; long x = 0; if (*p == '-' || *p == '+') p++; if (isdigit((unsigned char)*p)) { while (isdigit((unsigned char)*p)) { if (x < 100000) x = x * 10 + (*p - '0'); p++; } e += neg ? -x : x; s = p; } }
        fnum_round(r, f, (u128_t)m << 60, (int)(e < -60000 ? -60000 : e > 60000 ? 60000 : e) - 60, sticky); return s;
    }
    struct bigu n; n.n = 0; uint32_t part = 0, scale = 1; int digits = 0, any = 0, dot = 0, sticky = 0; long e = 0; uint64_t small = 0;
    for (;; s++) {
        if (*s == '.' && !dot) { dot = 1; continue; }
        if (!isdigit((unsigned char)*s)) break;
        any = 1; unsigned d = (unsigned)(*s - '0');
        if (!digits && !d) { e -= dot; continue; }   /* zeros in front */
        if (digits >= 800) { sticky |= d != 0; e += !dot; continue; }
        digits++; e -= dot; part = part * 10 + d; scale *= 10; if (digits <= 19) small = small * 10 + d;
        if (scale == 1000000000) { big_muladd(&n, scale, part); part = 0; scale = 1; }
    }
    if (!any) return 0;
    if ((*s | 32) == 'e') { const char *p = s + 1; int neg = *p == '-'; long x = 0; if (*p == '-' || *p == '+') p++; if (isdigit((unsigned char)*p)) { while (isdigit((unsigned char)*p)) { if (x < 1000000) x = x * 10 + (*p - '0'); p++; } e += neg ? -x : x; s = p; } }
    r->e = f->low; if (!digits) return s;
    if (e + digits > 5000) { r->kind = 1; r->range = 1; return s; }
    if (e + digits < -5000) { r->range = 1; return s; }
    if (f->bits == 53 && digits <= 15 && e >= -22 && e <= 22) {   /* both exact in a double: one operation, rounded once */
        static const double P[] = {1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22};
        double v = e < 0 ? (double)small / P[-e] : (double)small * P[e]; uint64_t b; memcpy(&b, &v, 8); r->m = (b & 0xFFFFFFFFFFFFF) | 1ull << 52; r->e = (int)(b >> 52) - 1075; return s;
    }
    if (scale > 1) big_muladd(&n, scale, part);
    struct bigu m; m.n = 1; m.w[0] = 1; if (e >= 0) big_pow10(&n, (int)e); else big_pow10(&m, (int)-e);
    int up = 66 - (big_bits(&n) - big_bits(&m)); if (up > 0) big_shl(&n, up); else big_shl(&m, -up);   /* a quotient of 66 or 67 bits */
    u128_t q = 0; big_shl(&m, 67); for (int i = 67; i >= 0; i--) { q <<= 1; if (big_cmp(&n, &m) >= 0) { big_sub(&n, &m); q |= 1; } big_shr1(&m); }
    fnum_round(r, f, q, -up, sticky || n.n); return s;
}

/* every digit of m * 2^e: how many; *point: how many of them are before the decimal point (below 0: zeros after it) */
static int fnum_digits(uint64_t m, int e, char *d, int *point) {
    int n = 0; *point = 0; if (!m) return 0;
    uint32_t w[48]; int k = 0; uint64_t whole = e >= 0 ? 0 : e > -64 ? m >> -e : 0;
    if (e >= 0) { for (; m; m /= 1000000000) w[k++] = (uint32_t)(m % 1000000000); for (; e > 0; e -= 29) { int s = e < 29 ? e : 29; uint64_t c = 0; for (int i = 0; i < k; i++) { c += (uint64_t)w[i] << s; w[i] = (uint32_t)(c % 1000000000); c /= 1000000000; } if (c) w[k++] = (uint32_t)c; } m = 0; e = 0; }
    else for (; whole; whole /= 1000000000) w[k++] = (uint32_t)(whole % 1000000000);
    while (k--) { uint32_t v = w[k]; for (uint32_t p = 100000000; p; p /= 10) { char c = (char)('0' + v / p % 10); if (n || c != '0') d[n++] = c; } }
    *point = n; if (!e) return n;
    int bits = -e, words = (bits + 31) / 32; if (bits < 64) m &= (1ull << bits) - 1;
    u128_t top = (u128_t)m << (words * 32 - bits); memset(w, 0, sizeof w); for (int i = 0; i < 4 && i < words; i++) w[i] = (uint32_t)(top >> 32 * i);
    for (int low = 0; low < words;) {
        if (!w[low]) { low++; continue; }
        uint64_t c = 0; for (int i = low; i < words; i++) { c += (uint64_t)w[i] * 1000000000; w[i] = (uint32_t)c; c >>= 32; }
        for (uint32_t p = 100000000, v = (uint32_t)c; p; p /= 10) { char x = (char)('0' + v / p % 10); if (n || x != '0') d[n++] = x; else --*point; }
    }
    return n;
}
/* the first `keep` digits, rounded */
static int digits_round(char *d, int n, int keep, int *point) {
    if (keep >= n) return n;
    if (keep < 0) return 0;
    int up = d[keep] > '5'; if (d[keep] == '5') { up = keep && (d[keep - 1] & 1); for (int i = keep + 1; i < n && !up; i++) up = d[i] != '0'; }
    n = keep; if (!up) return n;
    while (n && d[n - 1] == '9') n--;
    if (n) d[n - 1]++; else { d[n++] = '1'; ++*point; }
    return n;
}
#define FNUM_TEXT 1700   /* room for the text of any number; a precision over 1100 is 1100 */
/* %e %f %g %a and their capitals, without the sign, into b: how long */
static int fnum_text(char *b, const struct fnum *x, int prec, char conv, int alt) {
    int big = conv < 'a'; char *p = b, c = (char)(conv | 32);
    if (x->kind) { memcpy(b, x->kind == 1 ? big ? "INF" : "inf" : big ? "NAN" : "nan", 4); return 3; }
    if (prec > 1100) prec = 1100;
    if (c == 'a') {
        uint64_t m = x->m; int e = x->e; if (m) { int s = __builtin_clzll(m); m <<= s; e += 63 - s; m <<= 1; } else e = 0;   /* 1.m, the first bit gone */
        int lead = x->m != 0;
        if (prec >= 0 && prec < 16) { int drop = 64 - 4 * prec; uint64_t rest = drop == 64 ? m : m & ((1ull << drop) - 1), half = 1ull << (drop - 1), keep = drop == 64 ? 0 : m >> drop; int odd = prec ? (int)(keep & 1) : lead & 1; if (rest > half || (rest == half && odd)) { keep++; if (!prec || keep >> (4 * prec)) { keep = 0; lead++; } } m = drop == 64 ? 0 : keep << drop; }
        *p++ = '0'; *p++ = big ? 'X' : 'x'; *p++ = (char)('0' + lead); int n = prec; if (prec < 0) for (n = 16; n && !(m >> (64 - 4 * n) & 15); n--) { }
        if (n || alt) *p++ = '.';
        for (int i = 0; i < n; i++) *p++ = i < 16 ? (big ? "0123456789ABCDEF" : "0123456789abcdef")[m >> (60 - 4 * i) & 15] : '0';
        *p++ = big ? 'P' : 'p'; *p++ = e < 0 ? '-' : '+'; char t[8]; int k = 0; unsigned u = (unsigned)(e < 0 ? -e : e); do t[k++] = (char)('0' + u % 10); while (u /= 10); while (k) *p++ = t[--k];
        *p = 0; return (int)(p - b);
    }
    char d[1500]; int point, n = fnum_digits(x->m, x->e, d, &point); if (prec < 0) prec = 6;
    if (c == 'g') {
        if (!prec) prec = 1;
        n = digits_round(d, n, prec, &point); int e = n ? point - 1 : 0; while (n && d[n - 1] == '0') n--;
        if (e < -4 || e >= prec) { c = 'e'; prec = alt ? prec - 1 : n ? n - 1 : 0; } else { c = 'f'; prec = alt ? prec - 1 - e : n > point ? n - point : 0; }
    } else n = digits_round(d, n, c == 'e' ? prec + 1 : point + prec, &point);
    if (c == 'e') {
        int e = n ? point - 1 : 0; *p++ = n ? d[0] : '0'; if (prec || alt) *p++ = '.';
        for (int i = 1; i <= prec; i++) *p++ = i < n ? d[i] : '0';
        *p++ = big ? 'E' : 'e'; *p++ = e < 0 ? '-' : '+'; if (e < 0) e = -e; if (e >= 100) *p++ = (char)('0' + e / 100); *p++ = (char)('0' + e / 10 % 10); *p++ = (char)('0' + e % 10);
    } else {
        if (point <= 0) *p++ = '0'; for (int i = 0; i < point; i++) *p++ = i < n ? d[i] : '0';
        if (prec || alt) *p++ = '.';
        for (int i = 0; i < prec; i++) { int k = point + i; *p++ = k >= 0 && k < n ? d[k] : '0'; }
    }
    *p = 0; return (int)(p - b);
}
static void fnum_of(struct fnum *x, double v) {
    uint64_t b; memcpy(&b, &v, 8); int e = (int)(b >> 52 & 2047); uint64_t m = b & 0xFFFFFFFFFFFFF;
    x->neg = (int)(b >> 63); x->kind = e == 2047 ? m ? 2 : 1 : 0; x->m = e ? m | 1ull << 52 : m; x->e = e ? e - 1075 : -1074;
}
static void fnum_ofl(struct fnum *x, long double v) {
#if __LDBL_MANT_DIG__ == 64
    struct { uint64_t m; uint16_t se; } u; memcpy(&u, &v, 10); int e = u.se & 0x7FFF;
    if (e && e != 0x7FFF && e - 16383 < 1024 && e - 16383 > -1022) { x->neg = u.se >> 15; x->kind = 0; x->m = u.m; x->e = e - 16446; return; }
#endif
    fnum_of(x, (double)v);
}
