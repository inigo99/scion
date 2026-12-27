/* ccrypto.c: CommonCrypto against the vectors of its standards: SHA-2, HMAC, PBKDF2, AES in each mode and size, RC4; data in pieces of every
 * length, in place, padding, wrong keys and short buffers -> CRYPTO OK */
#include <CommonCrypto/CommonCrypto.h>
#include <CommonCrypto/CommonDigest.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int bad;
static const char *hex(const void *p, size_t n) { static char b[4][600]; static int k; char *o = b[k = (k + 1) & 3]; for (size_t i = 0; i < n; i++) sprintf(o + 2 * i, "%02x", ((const uint8_t *)p)[i]); return o; }
static size_t un(const char *h, uint8_t *o) { size_t n = strlen(h) / 2; for (size_t i = 0; i < n; i++) { unsigned v; sscanf(h + 2 * i, "%2x", &v); o[i] = (uint8_t)v; } return n; }
static void eq(const char *what, const void *got, size_t n, const char *want) { if (strcmp(hex(got, n), want)) { bad++; printf("%s: %s, not %s\n", what, hex(got, n), want); } }
#define CHECK(c) do { if (!(c)) { bad++; printf("line %d: %s\n", __LINE__, #c); } } while (0)
int main(void) {
    uint8_t o[256], k[64], iv[16], in[256], t[256]; size_t n, kn; CCCryptorRef c;
    CC_SHA512("abc", 3, o); eq("sha512", o, 64, "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f");
    CC_SHA384("abc", 3, o); eq("sha384", o, 48, "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7");
    CC_SHA224("abc", 3, o); eq("sha224", o, 28, "23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7");
    const char *two = "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu";
    CC_SHA512_CTX sc; CC_SHA512_Init(&sc); for (const char *p = two; *p; p++) CC_SHA512_Update(&sc, p, 1); CC_SHA512_Final(o, &sc);
    eq("sha512, by bytes", o, 64, "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909");
    memset(k, 0x0b, 20); CCHmac(kCCHmacAlgSHA256, k, 20, "Hi There", 8, o); eq("hmac 256", o, 32, "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7");
    CCHmac(kCCHmacAlgSHA512, k, 20, "Hi There", 8, o); eq("hmac 512", o, 64, "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cdedaa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854");
    CCHmac(kCCHmacAlgSHA1, "Jefe", 4, "what do ya want for nothing?", 28, o); eq("hmac 1", o, 20, "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79");
    CCHmac(kCCHmacAlgMD5, "Jefe", 4, "what do ya want for nothing?", 28, o); eq("hmac md5", o, 16, "750c783e6ab0b503eaa86e310a5db738");
    memset(in, 0xaa, 131); CCHmac(kCCHmacAlgSHA384, in, 131, "Test Using Larger Than Block-Size Key - Hash Key First", 54, o); eq("hmac 384, a long key", o, 48, "4ece084485813e9088d2c63a041bc5b44f9ef1012a2b588f3cd11f05033ac4c60c2ef6ab4030fe8296248df163f44952");
    CCKeyDerivationPBKDF(kCCPBKDF2, "password", 8, (const uint8_t *)"salt", 4, kCCPRFHmacAlgSHA1, 4096, o, 20); eq("pbkdf2 1", o, 20, "4b007901b765489abead49d926f721d065a429c1");
    CCKeyDerivationPBKDF(kCCPBKDF2, "passwordPASSWORDpassword", 24, (const uint8_t *)"saltSALTsaltSALTsaltSALTsaltSALTsalt", 36, kCCPRFHmacAlgSHA256, 4096, o, 40); eq("pbkdf2 256", o, 40, "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1c635518c7dac47e9");

    /* SP 800-38A: the same four blocks in every mode */
    static const char *text = "6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710";
    static const char *K128 = "2b7e151628aed2a6abf7158809cf4f3c", *K192 = "8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b", *K256 = "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4";
    static const char *IV = "000102030405060708090a0b0c0d0e0f", *CTR = "f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff";
    struct { const char *what; CCMode m; const char *key, *iv, *want; } V[] = {
        {"ecb 128", kCCModeECB, K128, 0, "3ad77bb40d7a3660a89ecaf32466ef97f5d3d58503b9699de785895a96fdbaaf43b1cd7f598ece23881b00e3ed0306887b0c785e27e8ad3f8223207104725dd4"},
        {"ecb 192", kCCModeECB, K192, 0, "bd334f1d6e45f25ff712a214571fa5cc974104846d0ad3ad7734ecb3ecee4eefef7afd2270e2e60adce0ba2face6444e9a4b41ba738d6c72fb16691603c18e0e"},
        {"ecb 256", kCCModeECB, K256, 0, "f3eed1bdb5d2a03c064b5a7e3db181f8591ccb10d410ed26dc5ba74a31362870b6ed21b99ca6f4f9f153e7b1beafed1d23304b7a39f9f3ff067d8d8f9e24ecc7"},
        {"cbc 128", kCCModeCBC, K128, IV, "7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b273bed6b8e3c1743b7116e69e222295163ff1caa1681fac09120eca307586e1a7"},
        {"cbc 256", kCCModeCBC, K256, IV, "f58c4c04d6e5f1ba779eabfb5f7bfbd69cfc4e967edb808d679f777bc6702c7d39f23369a9d9bacfa530e26304231461b2eb05e2c39be9fcda6c19078c6a9d1b"},
        {"cfb 128", kCCModeCFB, K128, IV, "3b3fd92eb72dad20333449f8e83cfb4ac8a64537a0b3a93fcde3cdad9f1ce58b26751f67a3cbb140b1808cf187a4f4dfc04b05357c5d1c0eeac4c66f9ff7f2e6"},
        {"ofb 128", kCCModeOFB, K128, IV, "3b3fd92eb72dad20333449f8e83cfb4a7789508d16918f03f53c52dac54ed8259740051e9c5fecf64344f7a82260edcc304c6528f659c77866a510d9c1d6ae5e"},
        {"ctr 128", kCCModeCTR, K128, CTR, "874d6191b620e3261bef6864990db6ce9806f66b7970fdff8617187bb9fffdff5ae4df3edbd5d35e5b4f09020db03eab1e031dda2fbe03d1792170a0f3009cee"},
        {"ctr 256", kCCModeCTR, K256, CTR, "601ec313775789a5b7a7f504bbf3d228f443e3ca4d62b59aca84e990cacaf5c52b0930daa23de94ce87017ba2d84988ddfc9c58db67aada613c2dd08457941a6"}};
    for (size_t v = 0; v < sizeof V / sizeof *V; v++) for (int dec = 0; dec < 2; dec++) for (size_t piece = 1; piece <= 64; piece++) {
        kn = un(V[v].key, k); if (V[v].iv) un(V[v].iv, iv); n = un(dec ? V[v].want : text, in);
        CHECK(!CCCryptorCreateWithMode(dec, V[v].m, kCCAlgorithmAES, ccNoPadding, V[v].iv ? iv : 0, k, kn, 0, 0, 0, V[v].m == kCCModeCTR ? kCCModeOptionCTR_BE : 0, &c)); size_t at = 0, m;
        for (size_t i = 0; i < n; i += piece) { CHECK(!CCCryptorUpdate(c, in + i, i + piece < n ? piece : n - i, in + at, sizeof in - at, &m)); at += m; }   /* in place */
        CHECK(at == n && !CCCryptorFinal(c, in + at, 0, &m) && !m); CCCryptorRelease(c); if (strcmp(hex(in, n), dec ? text : V[v].want)) { eq(V[v].what, in, n, dec ? text : V[v].want); break; }
    }
    un(K128, k); un(IV, iv); un(text, in); CCCryptorCreateWithMode(0, kCCModeCFB8, kCCAlgorithmAES, ccNoPadding, iv, k, 16, 0, 0, 0, 0, &c); CCCryptorUpdate(c, in, 18, o, 18, &n); eq("cfb8", o, 18, "3b79424c9c0dd436bace9e0ed4586a4f32b9"); CCCryptorRelease(c);
    /* padding: every length, by pieces and at once */
    for (size_t len = 0; len < 70; len++) for (size_t i = 0; i < len; i++) in[i] = (uint8_t)(i * 7 + len);
    for (size_t len = 0; len < 70; len++) {
        size_t e, d, a, b; CHECK(!CCCrypt(kCCEncrypt, kCCAlgorithmAES, kCCOptionPKCS7Padding, k, 32, iv, in, len, o, sizeof o, &e) && e == (len / 16 + 1) * 16);
        CHECK(!CCCrypt(kCCDecrypt, kCCAlgorithmAES, kCCOptionPKCS7Padding, k, 32, iv, o, e, t, len, &d) && d == len && !memcmp(t, in, len));
        CCCryptorCreate(kCCDecrypt, kCCAlgorithmAES, kCCOptionPKCS7Padding, k, 32, iv, &c); a = 0; for (size_t i = 0; i < e; i += 5) { CHECK(!CCCryptorUpdate(c, o + i, e - i < 5 ? e - i : 5, t + a, sizeof t - a, &b)); a += b; }
        CHECK(!CCCryptorFinal(c, t + a, sizeof t - a, &b) && a + b == len && !memcmp(t, in, len)); CCCryptorRelease(c);
    }
    CHECK(CCCrypt(0, kCCAlgorithmAES, 1, k, 16, iv, in, 20, o, 20, &n) == kCCBufferTooSmall && n == 32); CHECK(CCCrypt(0, kCCAlgorithmAES, 0, k, 16, iv, in, 20, o, 64, &n) == kCCAlignmentError);
    CHECK(CCCrypt(0, kCCAlgorithmAES, 1, k, 15, iv, in, 20, o, 64, &n) == kCCKeySizeError); CHECK(CCCrypt(0, kCCAlgorithmAES, 1, k, 16, iv, in, 20, o, 64, &n) == 0 && (k[0] ^= 1, CCCrypt(1, kCCAlgorithmAES, 1, k, 16, iv, o, 32, t, 64, &n)) == kCCDecodeError);
    CCCrypt(0, kCCAlgorithmRC4, 0, "Key", 3, 0, "Plaintext", 9, o, 9, &n); eq("rc4", o, 9, "bbf316e8d940af0ad3");
    puts(bad ? "CRYPTO FAIL" : "CRYPTO OK"); return bad != 0;
}
