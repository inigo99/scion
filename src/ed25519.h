/* ed25519.h — checking an Ed25519 signature (RFC 8032) of a file as it arrives: what Sparkle signs Mac apps' updates with
 * (appupdate.h). It only verifies, everything in it is public, so nothing here runs in constant time. The arithmetic follows
 * TweetNaCl (Bernstein, van Gastel, Janssen, Lange, Schwabe, Smetsers; public domain): 16 limbs of 16 bits. */
#pragma once
#include <cstdint>
#include <cstring>
#include <string>

namespace ed25519 {
/* SHA-512 (FIPS 180-4) */
struct Sha512 {
    uint64_t h[8] = {0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1, 0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179};
    uint8_t buf[128]; size_t have = 0; uint64_t total = 0;
    static uint64_t ror(uint64_t x, int n) { return x >> n | x << (64 - n); }
    void block(const uint8_t *p) {
        static const uint64_t K[80] = {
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
        uint64_t w[80], s[8]; memcpy(s, h, sizeof s);
        for (int i = 0; i < 16; i++) { w[i] = 0; for (int k = 0; k < 8; k++) w[i] = w[i] << 8 | p[8 * i + k]; }
        for (int i = 16; i < 80; i++) w[i] = (ror(w[i - 2], 19) ^ ror(w[i - 2], 61) ^ w[i - 2] >> 6) + w[i - 7] + (ror(w[i - 15], 1) ^ ror(w[i - 15], 8) ^ w[i - 15] >> 7) + w[i - 16];
        for (int i = 0; i < 80; i++) {
            uint64_t a = s[7] + (ror(s[4], 14) ^ ror(s[4], 18) ^ ror(s[4], 41)) + ((s[4] & s[5]) ^ (~s[4] & s[6])) + K[i] + w[i];
            uint64_t b = (ror(s[0], 28) ^ ror(s[0], 34) ^ ror(s[0], 39)) + ((s[0] & s[1]) ^ (s[0] & s[2]) ^ (s[1] & s[2]));
            memmove(s + 1, s, 7 * 8); s[4] += a; s[0] = a + b;
        }
        for (int i = 0; i < 8; i++) h[i] += s[i];
    }
    void add(const void *data, size_t n) {
        const uint8_t *p = (const uint8_t *)data; total += n;
        while (n) { size_t k = 128 - have < n ? 128 - have : n; memcpy(buf + have, p, k); have += k; p += k; n -= k; if (have == 128) { block(buf); have = 0; } }
    }
    void end(uint8_t out[64]) {
        uint64_t bits = total * 8; uint8_t one = 0x80, zero = 0; add(&one, 1); while (have != 120) add(&zero, 1);   /* (a file has fewer than 2^64 bits) */
        for (int i = 0; i < 8; i++) buf[120 + i] = (uint8_t)(bits >> (56 - 8 * i));
        block(buf); for (int i = 0; i < 64; i++) out[i] = (uint8_t)(h[i / 8] >> (56 - 8 * (i % 8)));
    }
};

typedef int64_t gf[16];
static const gf D = {0x78a3, 0x1359, 0x4dca, 0x75eb, 0xd8ab, 0x4141, 0x0a4d, 0x0070, 0xe898, 0x7779, 0x4079, 0x8cc7, 0xfe73, 0x2b6f, 0x6cee, 0x5203},
    D2 = {0xf159, 0x26b2, 0x9b94, 0xebd6, 0xb156, 0x8283, 0x149a, 0x00e0, 0xd130, 0xeef3, 0x80f2, 0x198e, 0xfce7, 0x56df, 0xd9dc, 0x2406},
    X = {0xd51a, 0x8f25, 0x2d60, 0xc956, 0xa7b2, 0x9525, 0xc760, 0x692c, 0xdc5c, 0xfdd6, 0xe231, 0xc0a4, 0x53fe, 0xcd6e, 0x36d3, 0x2169},
    Y = {0x6658, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666, 0x6666},
    I = {0xa0b0, 0x4a0e, 0x1b27, 0xc4ee, 0xe478, 0xad2f, 0x1806, 0x2f43, 0xd7a7, 0x3dfb, 0x0099, 0x2b4d, 0xdf0b, 0x4fc1, 0x2480, 0x2b83};
inline void set(gf r, const gf a) { memcpy(r, a, sizeof(gf)); }
inline void num(gf r, int64_t v) { memset(r, 0, sizeof(gf)); r[0] = v; }
inline void carry(gf o) { for (int i = 0; i < 16; i++) { o[i] += 1LL << 16; int64_t c = o[i] >> 16; o[(i + 1) * (i < 15)] += c - 1 + 37 * (c - 1) * (i == 15); o[i] -= c * 65536; } }
inline void swap(gf p, gf q, int b) { if (b) { gf t; set(t, p); set(p, q); set(q, t); } }
inline void pack(uint8_t *o, const gf n) {
    gf t, m; set(t, n); carry(t); carry(t); carry(t);
    for (int j = 0; j < 2; j++) {
        m[0] = t[0] - 0xffed; for (int i = 1; i < 15; i++) { m[i] = t[i] - 0xffff - ((m[i - 1] >> 16) & 1); m[i - 1] &= 0xffff; }
        m[15] = t[15] - 0x7fff - ((m[14] >> 16) & 1); int b = (int)((m[15] >> 16) & 1); m[14] &= 0xffff; swap(t, m, 1 - b);
    }
    for (int i = 0; i < 16; i++) { o[2 * i] = (uint8_t)t[i]; o[2 * i + 1] = (uint8_t)(t[i] >> 8); }
}
inline bool differ(const gf a, const gf b) { uint8_t c[32], d[32]; pack(c, a); pack(d, b); return memcmp(c, d, 32) != 0; }
inline int parity(const gf a) { uint8_t d[32]; pack(d, a); return d[0] & 1; }
inline void unpack(gf o, const uint8_t *n) { for (int i = 0; i < 16; i++) o[i] = n[2 * i] + ((int64_t)n[2 * i + 1] << 8); o[15] &= 0x7fff; }
inline void add(gf o, const gf a, const gf b) { for (int i = 0; i < 16; i++) o[i] = a[i] + b[i]; }
inline void sub(gf o, const gf a, const gf b) { for (int i = 0; i < 16; i++) o[i] = a[i] - b[i]; }
inline void mul(gf o, const gf a, const gf b) {
    int64_t t[31] = {}; for (int i = 0; i < 16; i++) for (int j = 0; j < 16; j++) t[i + j] += a[i] * b[j];
    for (int i = 0; i < 15; i++) t[i] += 38 * t[i + 16];
    memcpy(o, t, sizeof(gf)); carry(o); carry(o);
}
inline void invert(gf o, const gf i) { gf c; set(c, i); for (int a = 253; a >= 0; a--) { mul(c, c, c); if (a != 2 && a != 4) mul(c, c, i); } set(o, c); }
inline void pow2523(gf o, const gf i) { gf c; set(c, i); for (int a = 250; a >= 0; a--) { mul(c, c, c); if (a != 1) mul(c, c, i); } set(o, c); }
inline void add(gf p[4], gf q[4]) {
    gf a, b, c, d, t, e, f, g, h;
    sub(a, p[1], p[0]); sub(t, q[1], q[0]); mul(a, a, t); add(b, p[0], p[1]); add(t, q[0], q[1]); mul(b, b, t);
    mul(c, p[3], q[3]); mul(c, c, D2); mul(d, p[2], q[2]); add(d, d, d);
    sub(e, b, a); sub(f, d, c); add(g, d, c); add(h, b, a); mul(p[0], e, f); mul(p[1], h, g); mul(p[2], g, f); mul(p[3], e, h);
}
inline void scalarmult(gf p[4], gf q[4], const uint8_t *s) {
    num(p[0], 0); num(p[1], 1); num(p[2], 1); num(p[3], 0);
    for (int i = 255; i >= 0; i--) { int b = (s[i / 8] >> (i & 7)) & 1; for (int k = 0; k < 4; k++) swap(p[k], q[k], b); add(q, p); add(p, p); for (int k = 0; k < 4; k++) swap(p[k], q[k], b); }
}
/* the point of a public key, negated; false when it is none */
inline bool unpack_negated(gf r[4], const uint8_t p[32]) {
    gf t, chk, n, den, den2, den4, den6; num(r[2], 1); unpack(r[1], p);
    mul(n, r[1], r[1]); mul(den, n, D); sub(n, n, r[2]); add(den, r[2], den);
    mul(den2, den, den); mul(den4, den2, den2); mul(den6, den4, den2); mul(t, den6, n); mul(t, t, den);
    pow2523(t, t); mul(t, t, n); mul(t, t, den); mul(t, t, den); mul(r[0], t, den);
    mul(chk, r[0], r[0]); mul(chk, chk, den); if (differ(chk, n)) mul(r[0], r[0], I);
    mul(chk, r[0], r[0]); mul(chk, chk, den); if (differ(chk, n)) return false;
    if (parity(r[0]) == p[31] >> 7) { gf z; num(z, 0); sub(r[0], z, r[0]); }
    mul(r[3], r[0], r[1]); return true;
}
static const uint8_t L[32] = {0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9, 0xde, 0x14, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x10};
inline void reduce(uint8_t out[32], const uint8_t h[64]) {   /* a 512-bit number modulo the group's order */
    int64_t x[64], c; for (int i = 0; i < 64; i++) x[i] = h[i];
    for (int i = 63; i >= 32; i--) {
        c = 0; int j; for (j = i - 32; j < i - 12; j++) { x[j] += c - 16 * x[i] * L[j - (i - 32)]; c = (x[j] + 128) >> 8; x[j] -= c * 256; }
        x[j] += c; x[i] = 0;
    }
    c = 0; for (int j = 0; j < 32; j++) { x[j] += c - (x[31] >> 4) * L[j]; c = x[j] >> 8; x[j] &= 255; }
    for (int j = 0; j < 32; j++) x[j] -= c * L[j];
    for (int i = 0; i < 32; i++) { x[i + 1] += x[i] >> 8; out[i] = (uint8_t)x[i]; }
}
/* Verify v(key, signature); v.add(...) with the message, in pieces; v.ok() */
struct Verify {
    uint8_t key[32], sig[64]; Sha512 h;
    Verify(const std::string &k, const std::string &s) { memcpy(key, k.data(), 32); memcpy(sig, s.data(), 64); h.add(sig, 32); h.add(key, 32); }   /* (32 and 64 bytes: the caller's check) */
    void add(const void *p, size_t n) { h.add(p, n); }
    bool ok() {
        for (int i = 31; i >= 0; i--) { if (sig[32 + i] < L[i]) break; if (sig[32 + i] > L[i] || !i) return false; }   /* a second form of the same signature */
        gf a[4], p[4], q[4]; uint8_t d[64], k[32], t[32];
        if (!unpack_negated(a, key)) return false;
        h.end(d); reduce(k, d); scalarmult(p, a, k);
        set(q[0], X); set(q[1], Y); num(q[2], 1); mul(q[3], X, Y); gf b[4]; scalarmult(b, q, sig + 32); ed25519::add(p, b);
        gf zi, x, y; invert(zi, p[2]); mul(x, p[0], zi); mul(y, p[1], zi); pack(t, y); t[31] ^= (uint8_t)(parity(x) << 7);
        return !memcmp(t, sig, 32);
    }
};
}   // namespace ed25519
