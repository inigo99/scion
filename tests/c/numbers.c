/* numbers.c: numbers from text and to text, to the last bit: strtod, strtof, strtold, strtol and its family, %a %e %f %g -> NUMBERS OK.
 * The sums at the end are glibc's for the same calls (this file, built for Linux, prints them with an argument). */
#define TEXT_SUM 0x10ed95082cdf08ccull
#define VALUE_SUM 0x655717d321a7ed4eull
#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int bad;
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
#define FMT(want, ...) do { char o[2000]; int n = snprintf(o, sizeof o, __VA_ARGS__); if (strcmp(o, want) || n != (int)strlen(want)) { bad++; printf("line %d: \"%s\", not \"%s\"\n", __LINE__, o, want); } } while (0)
static uint64_t rnd(void) { static uint64_t x = 88172645463325252ull; x ^= x << 13; x ^= x >> 7; return x ^= x << 17; }
static uint64_t hash(uint64_t h, const void *p, size_t n) { for (const unsigned char *b = p; n--;) h = (h ^ *b++) * 1099511628211ull; return h; }
static double bits(uint64_t b) { double d; memcpy(&d, &b, 8); return d; }
int main(int argc, char **argv) {
    char *e; double d;
    CHECK(strtod("0.3", 0) == 0.3 && strtod("0.7", 0) == 0.7 && strtod("1e23", 0) == 1e23 && strtod("5e-324", 0) == 0x1p-1074 && strtod("2.2250738585072011e-308", 0) == 0x0.fffffffffffffp-1022);
    CHECK(strtod("9007199254740993", 0) == 9007199254740992 && strtod("9007199254740993.00000000000000000000000000000000000000001", 0) == 9007199254740994); CHECK(strtof("16777217", 0) == 16777216 && strtof("1.00000017881393432617187499", 0) == 0x1.000002p0f);
    errno = 0; CHECK(strtod("1e999", 0) == HUGE_VAL && errno == ERANGE); errno = 0; CHECK(strtod("1e-999", 0) == 0 && errno == ERANGE); errno = 0; CHECK(strtod("0e99999999999", 0) == 0 && !errno); CHECK(strtof("1e39", 0) == HUGE_VALF);
    const char *s = " +.5e+ x"; CHECK(strtod(s, &e) == .5 && e == s + 4); s = "0x.8p1z"; CHECK(strtod(s, &e) == 1 && *e == 'z'); s = "0xg"; CHECK(strtod(s, &e) == 0 && e == s + 1); s = " -."; CHECK(strtod(s, &e) == 0 && e == s); s = "infinitx"; CHECK(isinf(strtod(s, &e)) && e == s + 3); s = "-nan(ab)c"; CHECK(isnan(strtod(s, &e)) && *e == 'c'); CHECK(signbit(strtod("-0", 0)));
    CHECK(strtold("0.1", 0) == 0.1L && strtold("1.5e3", 0) == 1500);
    errno = 0; CHECK(strtol("99999999999999999999", 0, 10) == LONG_MAX && errno == ERANGE); errno = 0; CHECK(strtol("-9223372036854775809", 0, 10) == LONG_MIN && errno == ERANGE); errno = 0; CHECK(strtol("-9223372036854775808", 0, 10) == LONG_MIN && !errno);
    CHECK(strtoul("-1", 0, 10) == ULONG_MAX && !errno); CHECK(strtoull("18446744073709551616", 0, 10) == ULLONG_MAX && errno == ERANGE); s = "  -x"; CHECK(!strtol(s, &e, 10) && e == s); s = "0xg"; CHECK(!strtol(s, &e, 16) && e == s + 1); CHECK(strtol("-0x1F", 0, 0) == -31 && strtol("017", 0, 0) == 15 && strtol("zz", 0, 36) == 1295);
    FMT("0.3 0.10000000000000001 1e+23 2.67 -0", "%g %.17g %g %.2f %g", 0.3, 0.1, 1e23, 2.675, -0.0); FMT("99999999999999991611392.00", "%.2f", 1e23); FMT("0 2 2 4 1e+01 0.2 0.3", "%.0f %.0f %.0f %.0f %.0e %.1f %.1f", 0.5, 1.5, 2.5, 3.5, 9.5, 0.25, 0.35);
    FMT("0.1000000000000000055511151231257827021181583404541015625000", "%.58f", 0.1); FMT("1.e+00 1. 1.00000 100000 1e+06 0.0001 1e-05", "%#.0e %#.0f %#g %g %g %g %g", 1.0, 1.0, 1.0, 1e5, 1e6, 1e-4, 1e-5);
    FMT("+1.50|  -2.5|00001.5|3.5   | inf|  NAN| -inf", "%+.2f|%6.1f|%07.1f|%-6.1f|% g|%5G|%05f", 1.5, -2.5, 1.5, 3.5, HUGE_VAL, NAN, -HUGE_VAL);
    FMT("0x1p+0 0x1.8p+1 -0X1.999999999999AP-4 0x0p+0 0x1.4p+0", "%a %a %A %a %.1a", 1.0, 3.0, -0.1, 0.0, 1.25);
    FMT("0.1 1.50 1e+300", "%Lg %.2Lf %Lg", 0.1L, 1.5L, 1e300L); { char o[2000]; CHECK(snprintf(o, sizeof o, "%.900f", 1e-300) == 902); CHECK(snprintf(o, 20, "%f", 1e300) == 308); }

    uint64_t a = 14695981039346656037ull, b = a; char t[64], o[1500];
    for (int i = 0; i < 60000; i++) {
        d = bits(rnd()); if (!isfinite(d)) continue;
        snprintf(o, sizeof o, "%.17g", d); double r = strtod(o, 0); if (memcmp(&r, &d, 8)) { bad++; printf("%s does not come back\n", o); break; }
        int p = (int)(rnd() % 20), x = (int)(rnd() % 40) - 20, y = (int)(rnd() % 680) - 350; uint64_t u = rnd(), v = rnd(), w = rnd() % 1000; u >>= rnd() % 64; v >>= rnd() % 64;
        a = hash(a, o, strlen(o)); snprintf(o, sizeof o, "%.*e|%.*g|%.*f|%.*f", p, d, p, d, p, (double)(int64_t)(u ^ v) / 1e14, p, ldexp(1, x) * (double)w); a = hash(a, o, strlen(o));
        snprintf(t, sizeof t, "%llu.%llue%d", (unsigned long long)u, (unsigned long long)v, y); r = strtod(t, 0); float f = strtof(t, 0); b = hash(b, &r, 8); b = hash(b, &f, 4);
    }
    if (argc > 1) printf("%llxull %llxull\n", (unsigned long long)a, (unsigned long long)b);
    CHECK(a == TEXT_SUM && b == VALUE_SUM);
    puts(bad ? "NUMBERS FAIL" : "NUMBERS OK"); return bad != 0;
}
