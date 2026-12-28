/* scanf.c: what sscanf and fscanf take, with widths, sizes, sets and every way to fail -> SCANF OK */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
static int bad;
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
int main(void) {
    int a = 0, b = 0, c = 0, n = 0; unsigned u = 0, v = 0, w = 0; char s[32], t[32]; float f; double d; long double ld; long long ll; void *p;
    CHECK(sscanf("#6bc1be", "#%2x%2x%2x", &u, &v, &w) == 3 && u == 0x6b && v == 0xc1 && w == 0xbe);
    CHECK(sscanf("20261227", "%4d%2d%2d", &a, &b, &c) == 3 && a == 2026 && b == 12 && c == 27);
    unsigned char h[4] = {9, 9, 9, 9}; CHECK(sscanf("ff01", "%2hhx%2hhx", &h[0], &h[1]) == 2 && h[0] == 255 && h[1] == 1 && h[2] == 9);
    short sh[3] = {7, 7, 7}; CHECK(sscanf("-300", "%hd", &sh[0]) == 1 && sh[0] == -300 && sh[1] == 7);
    CHECK(sscanf("0x1f 017 12 -5", "%i %i %i %i", &a, &b, &c, &n) == 4 && a == 31 && b == 15 && c == 12 && n == -5);
    CHECK(sscanf("-9223372036854775808", "%lld", &ll) == 1 && ll == INT64_MIN); CHECK(sscanf("0x7fff5a", "%p", &p) == 1 && p == (void *)0x7fff5a); CHECK(sscanf("755", "%o", &u) == 1 && u == 0755);
    CHECK(sscanf("3.25e2,-.5", "%f,%lf", &f, &d) == 2 && f == 325 && d == -.5); CHECK(sscanf("0x1p4 inf nan", "%lf %f %Lf", &d, &f, &ld) == 3 && d == 16 && isinf(f) && isnan(ld)); CHECK(sscanf("1.234567", "%4lf%n", &d, &n) == 1 && d == 1.23 && n == 4);
    CHECK(sscanf("key = some value;x", "%31[a-z] = %31[^;];%c", s, t, &s[30]) == 3 && !strcmp(s, "key") && !strcmp(t, "some value") && s[30] == 'x');
    CHECK(sscanf("a]b-c", "%31[]a]%31[b-]", s, t) == 2 && !strcmp(s, "a]") && !strcmp(t, "b-")); CHECK(sscanf("abcdef", "%3s%s", s, t) == 2 && !strcmp(s, "abc") && !strcmp(t, "def"));
    memset(s, '#', 8); CHECK(sscanf(" ab", "%3c", s) == 1 && !memcmp(s, " ab#", 4)); CHECK(sscanf("12 34 56", "%*d %d%n", &a, &n) == 1 && a == 34 && n == 5); CHECK(sscanf("50% x", "%d%% %c", &a, s) == 2 && *s == 'x');
    CHECK(sscanf("", "%d", &a) == EOF); CHECK(sscanf("  ", "%d", &a) == EOF); CHECK(sscanf("abc", "%d", &a) == 0); CHECK(sscanf("1 x", "%d %d", &a, &b) == 1); CHECK(sscanf("1", "%d %d", &a, &b) == 1); CHECK(sscanf("x", "y%d", &a) == 0); CHECK(sscanf("-", "%d", &a) == 0);
    FILE *fp = tmpfile(); fputs("10 20\n30\n  forty 5.5rest\n", fp); rewind(fp);
    CHECK(fscanf(fp, "%d %d %d", &a, &b, &c) == 3 && a == 10 && b == 20 && c == 30); CHECK(fscanf(fp, "%31s%f", s, &f) == 2 && !strcmp(s, "forty") && f == 5.5f); CHECK(fgetc(fp) == 'r'); CHECK(fscanf(fp, "%31s", s) == 1 && !strcmp(s, "est")); CHECK(fscanf(fp, "%d", &a) == EOF); fclose(fp);
    puts(bad ? "SCANF FAIL" : "SCANF OK"); return bad != 0;
}
