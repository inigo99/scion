/* ccrypto.c: the ciphers, message codes and key derivation of CommonCrypto, from their standards: AES (FIPS 197) in the ECB, CBC, CTR, CFB, CFB8
 * and OFB modes (SP 800-38A), RC4, SHA-224/384/512 (FIPS 180-4; the other digests are in libc.c, libc_ext.c and bsd.c), HMAC (RFC 2104) and
 * PBKDF2 (RFC 8018). ponytail: AES by tables, whose time depends on the data; no DES, 3DES, CAST, RC2, Blowfish or XTS (kCCUnimplemented). */
#define __STDC_WANT_LIB_EXT1__ 1   /* memset_s */
#include <CommonCrypto/CommonCrypto.h>
#include <CommonCrypto/CommonDigest.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <dispatch/dispatch.h>

/* ---------------------------------------------------------------- SHA-2, 512 bits; and 224 */
static const uint64_t K512[80] = {
    0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc, 0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118,
    0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2, 0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694,
    0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65, 0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
    0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4, 0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x06ca6351e003826f, 0x142929670a0e6e70,
    0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df, 0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b,
    0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30, 0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8,
    0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8, 0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3,
    0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec, 0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b,
    0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178, 0x06f067aa72176fba, 0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b,
    0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c, 0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817};
static uint64_t ror64(uint64_t x, int n) { return x >> n | x << (64 - n); }
static void sha512_block(CC_SHA512_CTX *c, const uint8_t *p) {
    uint64_t w[80], s[8]; memcpy(s, c->hash, sizeof s);
    for (int i = 0; i < 16; i++) { uint64_t v; memcpy(&v, p + 8 * i, 8); w[i] = __builtin_bswap64(v); }
    for (int i = 16; i < 80; i++) w[i] = w[i - 16] + w[i - 7] + (ror64(w[i - 15], 1) ^ ror64(w[i - 15], 8) ^ w[i - 15] >> 7) + (ror64(w[i - 2], 19) ^ ror64(w[i - 2], 61) ^ w[i - 2] >> 6);
    for (int i = 0; i < 80; i++) {
        uint64_t t = s[7] + (ror64(s[4], 14) ^ ror64(s[4], 18) ^ ror64(s[4], 41)) + ((s[4] & s[5]) ^ (~s[4] & s[6])) + K512[i] + w[i];
        uint64_t u = (ror64(s[0], 28) ^ ror64(s[0], 34) ^ ror64(s[0], 39)) + ((s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]));
        memmove(s + 1, s, 7 * sizeof *s); s[4] += t; s[0] = t + u;
    }
    for (int i = 0; i < 8; i++) c->hash[i] += s[i];
}
static int sha512_init(CC_SHA512_CTX *c, const uint64_t h[8]) { memset(c, 0, sizeof *c); memcpy(c->hash, h, 64); return 1; }
int CC_SHA512_Init(CC_SHA512_CTX *c) {
    return sha512_init(c, (const uint64_t[]){0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1, 0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179});
}
int CC_SHA384_Init(CC_SHA512_CTX *c) {
    return sha512_init(c, (const uint64_t[]){0xcbbb9d5dc1059ed8, 0x629a292a367cd507, 0x9159015a3070dd17, 0x152fecd8f70e5939, 0x67332667ffc00b31, 0x8eb44a8768581511, 0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4});
}
int CC_SHA512_Update(CC_SHA512_CTX *c, const void *data, CC_LONG n) {   /* count[0]: bytes so far */
    const uint8_t *p = data; size_t have = c->count[0] & 127; c->count[0] += n;
    if (have) { size_t k = 128 - have < n ? 128 - have : n; memcpy((uint8_t *)c->wbuf + have, p, k); p += k; n -= (CC_LONG)k; if (have + k < 128) return 1; sha512_block(c, (uint8_t *)c->wbuf); }
    for (; n >= 128; n -= 128, p += 128) sha512_block(c, p);
    memcpy(c->wbuf, p, n); return 1;
}
static int sha512_final(unsigned char *md, CC_SHA512_CTX *c, int out) {
    uint64_t bits = c->count[0] * 8; size_t have = c->count[0] & 127; uint8_t *b = (uint8_t *)c->wbuf;
    b[have++] = 0x80; if (have > 112) { memset(b + have, 0, 128 - have); sha512_block(c, b); have = 0; }
    memset(b + have, 0, 120 - have); bits = __builtin_bswap64(bits); memcpy(b + 120, &bits, 8); sha512_block(c, b);
    for (int i = 0; i < 8; i++) c->hash[i] = __builtin_bswap64(c->hash[i]);
    if (md) memcpy(md, c->hash, (size_t)out);
    memset_s(c, sizeof *c, 0, sizeof *c); return 1;
}
int CC_SHA512_Final(unsigned char *md, CC_SHA512_CTX *c) { return sha512_final(md, c, 64); }
int CC_SHA384_Update(CC_SHA512_CTX *c, const void *d, CC_LONG n) { return CC_SHA512_Update(c, d, n); }
int CC_SHA384_Final(unsigned char *md, CC_SHA512_CTX *c) { return sha512_final(md, c, 48); }
unsigned char *CC_SHA512(const void *d, CC_LONG n, unsigned char *md) { CC_SHA512_CTX c; CC_SHA512_Init(&c); CC_SHA512_Update(&c, d, n); CC_SHA512_Final(md, &c); return md; }
unsigned char *CC_SHA384(const void *d, CC_LONG n, unsigned char *md) { CC_SHA512_CTX c; CC_SHA384_Init(&c); CC_SHA512_Update(&c, d, n); CC_SHA384_Final(md, &c); return md; }
int CC_SHA224_Init(CC_SHA256_CTX *c) {   /* SHA-256 from other values, cut */
    CC_SHA256_Init(c); memcpy(c->hash, (const uint32_t[]){0xc1059ed8, 0x367cd507, 0x3070dd17, 0xf70e5939, 0xffc00b31, 0x68581511, 0x64f98fa7, 0xbefa4fa4}, 32); return 1;
}
int CC_SHA224_Update(CC_SHA256_CTX *c, const void *d, CC_LONG n) { return CC_SHA256_Update(c, d, n); }
int CC_SHA224_Final(unsigned char *md, CC_SHA256_CTX *c) { unsigned char b[32]; CC_SHA256_Final(b, c); memcpy(md, b, 28); return 1; }
unsigned char *CC_SHA224(const void *d, CC_LONG n, unsigned char *md) { CC_SHA256_CTX c; CC_SHA224_Init(&c); CC_SHA224_Update(&c, d, n); CC_SHA224_Final(md, &c); return md; }

/* ---------------------------------------------------------------- HMAC and PBKDF2 */
typedef union { CC_MD5_CTX md5; CC_SHA1_CTX sha1; CC_SHA256_CTX sha256; CC_SHA512_CTX sha512; } Hash;
static const struct { int size, block; int (*init)(void *), (*update)(void *, const void *, CC_LONG), (*final)(unsigned char *, void *); } HASH[] = {
#define A(size, block, n) {size, block, (int (*)(void *))CC_##n##_Init, (int (*)(void *, const void *, CC_LONG))CC_##n##_Update, (int (*)(unsigned char *, void *))CC_##n##_Final}
    [kCCHmacAlgSHA1] = A(20, 64, SHA1), [kCCHmacAlgMD5] = A(16, 64, MD5), [kCCHmacAlgSHA256] = A(32, 64, SHA256), [kCCHmacAlgSHA384] = A(48, 128, SHA384),
    [kCCHmacAlgSHA512] = A(64, 128, SHA512), [kCCHmacAlgSHA224] = A(28, 64, SHA224)};
static void feed(uint32_t alg, void *h, const void *d, size_t n) { for (const uint8_t *p = d; n;) { CC_LONG k = n > 1u << 30 ? 1u << 30 : (CC_LONG)n; HASH[alg].update(h, p, k); p += k; n -= k; } }
typedef struct { uint32_t alg; uint8_t outer[128]; Hash h; } Mac;
_Static_assert(sizeof(Mac) <= sizeof(CCHmacContext), "fits in the caller's context");
void CCHmacInit(CCHmacContext *ctx, CCHmacAlgorithm alg, const void *key, size_t n) {
    Mac *m = (Mac *)ctx; uint8_t k[128] = {0}; if (alg > kCCHmacAlgSHA224) alg = kCCHmacAlgSHA256;
    m->alg = alg; int b = HASH[alg].block;
    if (n > (size_t)b) { HASH[alg].init(&m->h); feed(alg, &m->h, key, n); HASH[alg].final(k, &m->h); } else if (n) memcpy(k, key, n);
    for (int i = 0; i < b; i++) { m->outer[i] = k[i] ^ 0x5c; k[i] ^= 0x36; }
    HASH[alg].init(&m->h); HASH[alg].update(&m->h, k, (CC_LONG)b); memset_s(k, sizeof k, 0, sizeof k);
}
void CCHmacUpdate(CCHmacContext *ctx, const void *d, size_t n) { Mac *m = (Mac *)ctx; feed(m->alg, &m->h, d, n); }
void CCHmacFinal(CCHmacContext *ctx, void *out) {
    Mac *m = (Mac *)ctx; uint8_t in[64]; HASH[m->alg].final(in, &m->h);
    HASH[m->alg].init(&m->h); HASH[m->alg].update(&m->h, m->outer, (CC_LONG)HASH[m->alg].block); HASH[m->alg].update(&m->h, in, (CC_LONG)HASH[m->alg].size); HASH[m->alg].final(out, &m->h);
}
void CCHmac(CCHmacAlgorithm alg, const void *key, size_t kn, const void *d, size_t n, void *out) { CCHmacContext c; CCHmacInit(&c, alg, key, kn); CCHmacUpdate(&c, d, n); CCHmacFinal(&c, out); memset_s(&c, sizeof c, 0, sizeof c); }

static int prf_alg(CCPseudoRandomAlgorithm p) { return p == kCCPRFHmacAlgSHA1 ? kCCHmacAlgSHA1 : p == kCCPRFHmacAlgSHA224 ? kCCHmacAlgSHA224 : p == kCCPRFHmacAlgSHA256 ? kCCHmacAlgSHA256 : p == kCCPRFHmacAlgSHA384 ? kCCHmacAlgSHA384 : p == kCCPRFHmacAlgSHA512 ? kCCHmacAlgSHA512 : -1; }
int CCKeyDerivationPBKDF(CCPBKDFAlgorithm a, const char *pw, size_t pn, const uint8_t *salt, size_t sn, CCPseudoRandomAlgorithm prf, unsigned rounds, uint8_t *key, size_t kn) {
    int alg = prf_alg(prf); if (a != kCCPBKDF2 || alg < 0 || !rounds || !key || !kn || (!pw && pn) || (!salt && sn)) return kCCParamError;
    CCHmacContext start; Mac *s = (Mac *)&start; CCHmacInit(&start, (CCHmacAlgorithm)alg, pw, pn); size_t hn = (size_t)HASH[alg].size;
    Hash outer; HASH[alg].init(&outer); HASH[alg].update(&outer, s->outer, (CC_LONG)HASH[alg].block);   /* (both halves of each HMAC start from here) */
    for (uint32_t block = 1; kn; block++) {
        CCHmacContext c = start; uint32_t be = __builtin_bswap32(block); uint8_t u[64], t[64]; CCHmacUpdate(&c, salt, sn); CCHmacUpdate(&c, &be, 4); CCHmacFinal(&c, u); memcpy(t, u, hn);
        for (unsigned i = 1; i < rounds; i++) {
            Hash h = s->h; HASH[alg].update(&h, u, (CC_LONG)hn); HASH[alg].final(u, &h);
            h = outer; HASH[alg].update(&h, u, (CC_LONG)hn); HASH[alg].final(u, &h);
            for (size_t k = 0; k < hn; k++) t[k] ^= u[k];
        }
        size_t k = kn < hn ? kn : hn; memcpy(key, t, k); key += k; kn -= k;
    }
    memset_s(&start, sizeof start, 0, sizeof start); return kCCSuccess;
}
unsigned CCCalibratePBKDF(CCPBKDFAlgorithm a, size_t pn, size_t sn, CCPseudoRandomAlgorithm prf, size_t kn, uint32_t ms) {
    char pw[64] = "a password to measure with"; uint8_t salt[64] = {1}, key[256]; struct timespec t0, t1; const unsigned n = 20000;
    clock_gettime(CLOCK_MONOTONIC, &t0); if (CCKeyDerivationPBKDF(a, pw, pn < 64 ? pn : 64, salt, sn < 64 ? sn : 64, prf, n, key, kn && kn < 256 ? kn : 256)) return 0; clock_gettime(CLOCK_MONOTONIC, &t1);
    double took = (double)(t1.tv_sec - t0.tv_sec) * 1e3 + (double)(t1.tv_nsec - t0.tv_nsec) / 1e6; double r = n * (double)ms / (took > 0.01 ? took : 0.01);
    return r < 10000 ? 10000 : r > 4e9 ? 4000000000u : (unsigned)r;
}

/* ---------------------------------------------------------------- AES */
static uint8_t SB[256], IS[256]; static uint32_t TE[4][256], TD[4][256];
static uint8_t mul(uint8_t a, uint8_t b) { uint8_t r = 0; for (; b; b >>= 1, a = (uint8_t)(a << 1 ^ (a >> 7) * 0x1b)) if (b & 1) r ^= a; return r; }
static void aes_tables(void *x) {
    uint8_t p = 1, q = 1;
    do {   /* p runs over the field by 3, q by its inverse */
        p = (uint8_t)(p ^ p << 1 ^ (p >> 7) * 0x1b); q ^= (uint8_t)(q << 1); q ^= (uint8_t)(q << 2); q ^= (uint8_t)(q << 4); if (q & 0x80) q ^= 0x09;
        SB[p] = (uint8_t)(q ^ (q << 1 | q >> 7) ^ (q << 2 | q >> 6) ^ (q << 3 | q >> 5) ^ (q << 4 | q >> 4) ^ 0x63);
    } while (p != 1);
    SB[0] = 0x63; for (int i = 0; i < 256; i++) IS[SB[i]] = (uint8_t)i;
    for (int i = 0; i < 256; i++) {
        uint8_t s = SB[i], d = IS[i];
        uint32_t e = (uint32_t)mul(s, 2) | (uint32_t)s << 8 | (uint32_t)s << 16 | (uint32_t)mul(s, 3) << 24, f = (uint32_t)mul(d, 14) | (uint32_t)mul(d, 9) << 8 | (uint32_t)mul(d, 13) << 16 | (uint32_t)mul(d, 11) << 24;
        for (int k = 0; k < 4; k++) { TE[k][i] = k ? e << 8 * k | e >> (32 - 8 * k) : e; TD[k][i] = k ? f << 8 * k | f >> (32 - 8 * k) : f; }
    }
}
typedef struct { uint32_t k[60]; int rounds; } Aes;
#define B(x, n) ((x) >> 8 * (n) & 255)
static uint32_t sub(uint32_t w) { return (uint32_t)SB[B(w, 0)] | (uint32_t)SB[B(w, 1)] << 8 | (uint32_t)SB[B(w, 2)] << 16 | (uint32_t)SB[B(w, 3)] << 24; }
static void aes_key(Aes *a, const uint8_t *key, size_t n, int decrypt) {
    static dispatch_once_t once; dispatch_once_f(&once, 0, aes_tables);
    int nk = (int)n / 4, total; a->rounds = nk + 6; total = 4 * (a->rounds + 1); memcpy(a->k, key, n); uint8_t rc = 1;
    for (int i = nk; i < total; i++) {
        uint32_t t = a->k[i - 1];
        if (i % nk == 0) { t = sub(t >> 8 | t << 24) ^ rc; rc = mul(rc, 2); } else if (nk > 6 && i % nk == 4) t = sub(t);
        a->k[i] = a->k[i - nk] ^ t;
    }
    if (!decrypt) return;
    for (int i = 4; i < total - 4; i++) { uint32_t w = a->k[i]; a->k[i] = TD[0][SB[B(w, 0)]] ^ TD[1][SB[B(w, 1)]] ^ TD[2][SB[B(w, 2)]] ^ TD[3][SB[B(w, 3)]]; }
}
static void aes_encrypt(const Aes *a, const uint8_t *in, uint8_t *out) {
    uint32_t s[4], t[4]; const uint32_t *k = a->k; memcpy(s, in, 16); for (int i = 0; i < 4; i++) s[i] ^= k[i];
    for (int r = 1; r < a->rounds; r++) { k += 4; for (int i = 0; i < 4; i++) t[i] = TE[0][B(s[i], 0)] ^ TE[1][B(s[(i + 1) & 3], 1)] ^ TE[2][B(s[(i + 2) & 3], 2)] ^ TE[3][B(s[(i + 3) & 3], 3)] ^ k[i]; memcpy(s, t, 16); }
    k += 4; for (int i = 0; i < 4; i++) t[i] = ((uint32_t)SB[B(s[i], 0)] | (uint32_t)SB[B(s[(i + 1) & 3], 1)] << 8 | (uint32_t)SB[B(s[(i + 2) & 3], 2)] << 16 | (uint32_t)SB[B(s[(i + 3) & 3], 3)] << 24) ^ k[i];
    memcpy(out, t, 16);
}
static void aes_decrypt(const Aes *a, const uint8_t *in, uint8_t *out) {
    uint32_t s[4], t[4]; const uint32_t *k = a->k + 4 * a->rounds; memcpy(s, in, 16); for (int i = 0; i < 4; i++) s[i] ^= k[i];
    for (int r = 1; r < a->rounds; r++) { k -= 4; for (int i = 0; i < 4; i++) t[i] = TD[0][B(s[i], 0)] ^ TD[1][B(s[(i + 3) & 3], 1)] ^ TD[2][B(s[(i + 2) & 3], 2)] ^ TD[3][B(s[(i + 1) & 3], 3)] ^ k[i]; memcpy(s, t, 16); }
    k -= 4; for (int i = 0; i < 4; i++) t[i] = ((uint32_t)IS[B(s[i], 0)] | (uint32_t)IS[B(s[(i + 3) & 3], 1)] << 8 | (uint32_t)IS[B(s[(i + 2) & 3], 2)] << 16 | (uint32_t)IS[B(s[(i + 1) & 3], 3)] << 24) ^ k[i];
    memcpy(out, t, 16);
}

/* ---------------------------------------------------------------- cryptors */
struct _CCCryptor {
    int op, mode, pad, held, used, freed;   /* held: bytes of `buf` waiting for the rest of their block; used: bytes of `ks` spent */
    Aes aes; uint8_t iv[16], buf[16], ks[16]; uint8_t rc4[256], i, j;
};
static int stream(CCCryptorRef c) { return c->mode != kCCModeECB && c->mode != kCCModeCBC; }
CCCryptorStatus CCCryptorReset(CCCryptorRef c, const void *iv) {
    if (!c) return kCCParamError;
    if (iv) memcpy(c->iv, iv, 16); else memset(c->iv, 0, 16);
    c->held = 0; c->used = 16; return kCCSuccess;
}
CCCryptorStatus CCCryptorCreateWithMode(CCOperation op, CCMode mode, CCAlgorithm alg, CCPadding pad, const void *iv, const void *key, size_t kn, const void *tweak, size_t tn, int rounds, CCModeOptions mo, CCCryptorRef *out) {
    if (out) *out = 0;
    if (!out || !key || op > kCCDecrypt) return kCCParamError;
    if (alg == kCCAlgorithmRC4) mode = kCCModeRC4;
    if (alg != kCCAlgorithmAES && alg != kCCAlgorithmRC4) return kCCUnimplemented;
    if (mode != kCCModeECB && mode != kCCModeCBC && mode != kCCModeCTR && mode != kCCModeCFB && mode != kCCModeCFB8 && mode != kCCModeOFB && !(alg == kCCAlgorithmRC4)) return kCCUnimplemented;
    if (alg == kCCAlgorithmRC4 ? kn < 1 || kn > 512 : kn != 16 && kn != 24 && kn != 32) return kCCKeySizeError;
    CCCryptorRef c = calloc(1, sizeof *c); if (!c) return kCCMemoryFailure;
    c->op = (int)op; c->mode = (int)mode; c->pad = pad == ccPKCS7Padding && !stream(c);
    if (alg == kCCAlgorithmRC4) {
        const uint8_t *k = key; uint8_t j = 0; for (int i = 0; i < 256; i++) c->rc4[i] = (uint8_t)i;
        for (int i = 0; i < 256; i++) { uint8_t t = c->rc4[i]; j = (uint8_t)(j + t + k[(size_t)i % kn]); c->rc4[i] = c->rc4[j]; c->rc4[j] = t; }
    } else aes_key(&c->aes, key, kn, op == kCCDecrypt && !stream(c));
    CCCryptorReset(c, mode == kCCModeECB || alg == kCCAlgorithmRC4 ? 0 : iv); *out = c; return kCCSuccess;
}
CCCryptorStatus CCCryptorCreate(CCOperation op, CCAlgorithm alg, CCOptions o, const void *key, size_t kn, const void *iv, CCCryptorRef *out) {
    return CCCryptorCreateWithMode(op, o & kCCOptionECBMode ? kCCModeECB : kCCModeCBC, alg, o & kCCOptionPKCS7Padding ? ccPKCS7Padding : ccNoPadding, iv, key, kn, 0, 0, 0, 0, out);
}
CCCryptorStatus CCCryptorCreateFromData(CCOperation op, CCAlgorithm alg, CCOptions o, const void *key, size_t kn, const void *iv, const void *d, size_t n, CCCryptorRef *out, size_t *used) { if (used) *used = sizeof(struct _CCCryptor); return CCCryptorCreate(op, alg, o, key, kn, iv, out); }   /* (in memory of its own all the same) */
CCCryptorStatus CCCryptorRelease(CCCryptorRef c) { if (c) { memset_s(c, sizeof *c, 0, sizeof *c); free(c); } return kCCSuccess; }
size_t CCCryptorGetOutputLength(CCCryptorRef c, size_t n, bool final) {
    if (!c || stream(c)) return n;
    size_t all = (size_t)c->held + n; return c->pad ? final ? c->op == kCCEncrypt ? (all / 16 + 1) * 16 : (all + 15) / 16 * 16 : all / 16 * 16 : all / 16 * 16;
}
static void one(CCCryptorRef c, const uint8_t *in, uint8_t *out) {
    uint8_t b[16];
    if (c->op == kCCEncrypt) { memcpy(b, in, 16); if (c->mode == kCCModeCBC) for (int i = 0; i < 16; i++) b[i] ^= c->iv[i]; aes_encrypt(&c->aes, b, out); if (c->mode == kCCModeCBC) memcpy(c->iv, out, 16); }
    else { memcpy(b, in, 16); uint8_t o[16]; aes_decrypt(&c->aes, b, o); if (c->mode == kCCModeCBC) { for (int i = 0; i < 16; i++) o[i] ^= c->iv[i]; memcpy(c->iv, b, 16); } memcpy(out, o, 16); }
}
static void bytes(CCCryptorRef c, const uint8_t *in, size_t n, uint8_t *out) {
    for (size_t k = 0; k < n; k++) {
        uint8_t x = in[k], y;
        if (c->mode == kCCModeRC4) { uint8_t t = c->rc4[++c->i]; c->j = (uint8_t)(c->j + t); c->rc4[c->i] = c->rc4[c->j]; c->rc4[c->j] = t; out[k] = x ^ c->rc4[(uint8_t)(c->rc4[c->i] + t)]; continue; }
        if (c->mode == kCCModeCFB8) { aes_encrypt(&c->aes, c->iv, c->ks); y = x ^ c->ks[0]; memmove(c->iv, c->iv + 1, 15); c->iv[15] = c->op == kCCEncrypt ? y : x; out[k] = y; continue; }
        if (c->used == 16) {
            aes_encrypt(&c->aes, c->iv, c->ks); c->used = 0;
            if (c->mode == kCCModeCTR) for (int i = 15; i >= 0 && !++c->iv[i]; i--) { }
            else if (c->mode == kCCModeOFB) memcpy(c->iv, c->ks, 16);
        }
        y = x ^ c->ks[c->used]; if (c->mode == kCCModeCFB) c->iv[c->used] = c->op == kCCEncrypt ? y : x;
        c->used++; out[k] = y;
    }
}
CCCryptorStatus CCCryptorUpdate(CCCryptorRef c, const void *in, size_t n, void *out, size_t room, size_t *moved) {
    if (moved) *moved = 0;
    if (!c || (!in && n)) return kCCParamError;
    if (stream(c)) { if (room < n) return kCCBufferTooSmall; bytes(c, in, n, out); if (moved) *moved = n; return kCCSuccess; }
    size_t all = (size_t)c->held + n, blocks = all / 16; if (c->pad && c->op == kCCDecrypt && blocks && all % 16 == 0) blocks--;   /* the last one may be the padding: Final gives it */
    if (room < blocks * 16) return kCCBufferTooSmall;
    const uint8_t *p = in; uint8_t *o = out, b[16];
    for (size_t i = 0; i < blocks; i++) {   /* (out may be in) */
        if (c->held) { size_t k = 16 - (size_t)c->held; memcpy(b, c->buf, (size_t)c->held); memcpy(b + c->held, p, k); p += k; n -= k; uint8_t next[16]; size_t h = (size_t)c->held < n ? (size_t)c->held : n; memcpy(next, p, h); one(c, b, o); memcpy(c->buf, next, h); p += h; n -= h; c->held = (int)h; }
        else { one(c, p, o); p += 16; n -= 16; }
        o += 16;
    }
    if (n) { memmove(c->buf + c->held, p, n); c->held += (int)n; }
    if (moved) *moved = blocks * 16;
    return kCCSuccess;
}
CCCryptorStatus CCCryptorFinal(CCCryptorRef c, void *out, size_t room, size_t *moved) {
    if (moved) *moved = 0;
    if (!c) return kCCParamError;
    if (stream(c)) return kCCSuccess;
    if (!c->pad) return c->held ? kCCAlignmentError : kCCSuccess;
    uint8_t b[16];
    if (c->op == kCCEncrypt) {
        if (room < 16) return kCCBufferTooSmall;
        int k = 16 - c->held; memset(c->buf + c->held, k, (size_t)k); one(c, c->buf, out); c->held = 0; if (moved) *moved = 16; return kCCSuccess;
    }
    if (!c->held) return kCCSuccess;
    if (c->held != 16) return kCCAlignmentError;
    uint8_t iv[16]; memcpy(iv, c->iv, 16); one(c, c->buf, b); int k = b[15], bad = k < 1 || k > 16; for (int i = 0; !bad && i < k; i++) bad |= b[15 - i] != k;
    if (bad) return kCCDecodeError;
    if (room < (size_t)(16 - k)) { memcpy(c->iv, iv, 16); return kCCBufferTooSmall; }
    memcpy(out, b, (size_t)(16 - k)); c->held = 0; if (moved) *moved = (size_t)(16 - k); return kCCSuccess;
}
CCCryptorStatus CCCrypt(CCOperation op, CCAlgorithm alg, CCOptions o, const void *key, size_t kn, const void *iv, const void *in, size_t n, void *out, size_t room, size_t *moved) {
    if (moved) *moved = 0;
    CCCryptorRef c; CCCryptorStatus r = CCCryptorCreate(op, alg, o, key, kn, iv, &c); if (r) return r;
    size_t need = CCCryptorGetOutputLength(c, n, true), a = 0, b = 0;
    if (op == kCCEncrypt && room < need) { if (moved) *moved = need; CCCryptorRelease(c); return kCCBufferTooSmall; }
    r = CCCryptorUpdate(c, in, n, out, room, &a); if (!r) r = CCCryptorFinal(c, (uint8_t *)out + a, room - a, &b);
    if (moved) *moved = r == kCCBufferTooSmall ? need : r ? 0 : a + b;
    CCCryptorRelease(c); return r;
}
