/* SecTrust: a server's certificates checked by the host, with roots of the test's own. trust DIR: DIR has leaf.der, mid.der, root.der and
 * other.der (another root), made by tests/build.sh. Prints TRUST OK. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef const void *T; typedef long I;
T CFDataCreate(T, const uint8_t *, I), CFArrayCreateMutable(T, I, T), CFStringCreateWithBytes(T, const uint8_t *, I, uint32_t, uint8_t), CFDateCreate(T, double);
void CFArrayAppendValue(T, T), CFRelease(T); I CFErrorGetCode(T); extern const char kCFTypeArrayCallBacks[];
T SecCertificateCreateWithData(T, T), SecPolicyCreateSSL(uint8_t, T); int SecTrustCreateWithCertificates(T, T, T *), SecTrustSetVerifyDate(T, T), SecTrustSetAnchorCertificates(T, T);
_Bool SecTrustEvaluateWithError(T, T *);
static const char *dir;
static T cert(const char *n) { char p[1100]; uint8_t b[8192]; snprintf(p, sizeof p, "%s/%s.der", dir, n); FILE *f = fopen(p, "rb"); if (!f) return 0; size_t k = fread(b, 1, sizeof b, f); fclose(f); return SecCertificateCreateWithData(0, CFDataCreate(0, b, (I)k)); }
static T list(T a, T b) { T l = CFArrayCreateMutable(0, 0, kCFTypeArrayCallBacks); if (a) CFArrayAppendValue(l, a); if (b) CFArrayAppendValue(l, b); return l; }
/* 0 when trusted, else the error's code */
static I check(T certs, const char *host, T anchors, double when) {
    T t = 0, e = 0; if (SecTrustCreateWithCertificates(certs, SecPolicyCreateSSL(1, CFStringCreateWithBytes(0, (const uint8_t *)host, (I)strlen(host), 0x08000100, 0)), &t)) return -1;
    if (anchors) SecTrustSetAnchorCertificates(t, anchors);
    if (when) SecTrustSetVerifyDate(t, CFDateCreate(0, when));
    I r = SecTrustEvaluateWithError(t, &e) ? 0 : CFErrorGetCode(e); CFRelease(t); return r;
}
int main(int argc, char **argv) {
    int fails = 0; dir = argc > 1 ? argv[1] : "trust";
#define CHECK(want, call) do { I g = call; if (g != (want)) { printf("FAIL line %d: %ld, not %ld\n", __LINE__, g, (I)(want)); fails++; } } while (0)
    T leaf = cert("leaf"), mid = cert("mid"), root = cert("root"), other = cert("other"); if (!leaf || !mid || !root || !other) { printf("FAIL no certificates\n"); return 1; }
    T chain = list(leaf, mid), ours = list(root, 0), theirs = list(other, 0);
    CHECK(0, check(chain, "scion.test", ours, 0));
    CHECK(0, check(chain, "www.scion.test", ours, 0));             /* *.scion.test */
    CHECK(-67602, check(chain, "evil.test", ours, 0));             /* errSecHostNameMismatch */
    CHECK(-67843, check(chain, "scion.test", theirs, 0));          /* errSecNotTrusted: signed by nobody known */
    CHECK(-67843, check(chain, "scion.test", 0, 0));               /* nor by the system */
    CHECK(-67843, check(list(leaf, 0), "scion.test", ours, 0));    /* a link missing */
    CHECK(-67818, check(chain, "scion.test", ours, 4000000000.0)); /* errSecCertificateExpired: in 2127 */
    if (SecCertificateCreateWithData(0, CFDataCreate(0, (const uint8_t *)"nonsense", 8))) { printf("FAIL nonsense is a certificate\n"); fails++; }
    printf(fails ? "TRUST FAIL\n" : "TRUST OK\n"); return fails;
}
