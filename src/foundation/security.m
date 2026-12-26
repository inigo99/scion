/* security.m — Security's certificates and trust, as command-line programs use them to check a TLS server: Go's crypto/x509 and Rust's
 * rustls-platform-verifier. The check is the host's (http.cpp, NET_VERIFY); here are the objects it is asked with. */
#import "internal.h"
#include "../hostcalls.h"
extern int64_t _scion_net(int op, uint64_t a, uint64_t b, uint64_t c, uint64_t d, uint64_t e);

typedef int OSStatus;
@interface MWCertificate : NSObject { @public NSData *der; } @end
@implementation MWCertificate
- (void)dealloc { [der release]; [super dealloc]; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[MWCertificate class]] && [((MWCertificate *)o)->der isEqual:der]; }
- (NSUInteger)hash { return der.hash; }
@end
@interface MWPolicy : NSObject { @public NSString *host; } @end
@implementation MWPolicy
- (void)dealloc { [host release]; [super dealloc]; }
@end
@interface MWTrust : NSObject { @public NSArray *certs, *anchors; NSString *host; int64_t when; BOOL only; } @end
@implementation MWTrust
- (void)dealloc { [certs release]; [anchors release]; [host release]; [super dealloc]; }
@end

/* the first bytes of a certificate: a SEQUENCE as long as the rest */
static BOOL is_der(NSData *d) {
    const uint8_t *b = d.bytes; NSUInteger n = d.length;
    if (n < 4 || b[0] != 0x30) return NO;
    if (b[1] < 0x80) return n == 2u + b[1];
    NSUInteger k = b[1] & 0x7F, l = 0; if (!k || k > 4 || n < 2 + k) return NO;
    for (NSUInteger i = 0; i < k; i++) l = l << 8 | b[2 + i];
    return n == 2 + k + l;
}
CFTypeRef SecCertificateCreateWithData(CFAllocatorRef a, CFDataRef d) {
    if (!d || !is_der((NSData *)d)) return NULL;
    MWCertificate *c = [MWCertificate new]; c->der = [(NSData *)d copy]; return (CFTypeRef)c;
}
CFDataRef SecCertificateCopyData(CFTypeRef c) { return (CFDataRef)[((MWCertificate *)c)->der retain]; }
CFStringRef SecCertificateCopySubjectSummary(CFTypeRef c) { return NULL; }   /* ponytail: the name is not read out of it */
CFTypeRef SecPolicyCreateSSL(Boolean server, CFStringRef host) { MWPolicy *p = [MWPolicy new]; p->host = [(NSString *)host copy]; return (CFTypeRef)p; }
CFTypeRef SecPolicyCreateBasicX509(void) { return SecPolicyCreateSSL(true, NULL); }

static id first(id x) { return [x isKindOfClass:[NSArray class]] ? [x count] ? [x objectAtIndex:0] : nil : x; }
OSStatus SecTrustSetPolicies(CFTypeRef t, CFTypeRef p) {
    id one = first((id)p); MWTrust *x = (MWTrust *)t; if (one && ![one isKindOfClass:[MWPolicy class]]) return -50;
    [x->host release]; x->host = [one ? ((MWPolicy *)one)->host : nil copy]; return 0;
}
OSStatus SecTrustCreateWithCertificates(CFTypeRef certs, CFTypeRef policies, CFTypeRef *out) {
    NSArray *a = [(id)certs isKindOfClass:[NSArray class]] ? (NSArray *)certs : certs ? @[(id)certs] : @[];
    *out = NULL; if (!a.count) return -50;   /* errSecParam */
    for (id c in a) if (![c isKindOfClass:[MWCertificate class]]) return -50;
    MWTrust *t = [MWTrust new]; t->certs = [a copy];
    OSStatus r = SecTrustSetPolicies((CFTypeRef)t, policies); if (r) { [t release]; return r; }
    *out = (CFTypeRef)t; return 0;
}
OSStatus SecTrustSetVerifyDate(CFTypeRef t, CFDateRef d) { ((MWTrust *)t)->when = (int64_t)[(NSDate *)d timeIntervalSince1970]; return 0; }
OSStatus SecTrustSetAnchorCertificates(CFTypeRef t, CFArrayRef a) { MWTrust *x = (MWTrust *)t; [x->anchors release]; x->anchors = [(NSArray *)a copy]; x->only = a != NULL; return 0; }
OSStatus SecTrustSetAnchorCertificatesOnly(CFTypeRef t, Boolean only) { ((MWTrust *)t)->only = only; return 0; }
OSStatus SecTrustSetNetworkFetchAllowed(CFTypeRef t, Boolean on) { return 0; }
OSStatus SecTrustSetOCSPResponse(CFTypeRef t, CFTypeRef r) { return 0; }   /* ponytail: revocation is not looked at */

static int64_t trust(MWTrust *t) {
    struct dblob c[64], a[64]; NSUInteger n = t->certs.count, k = t->anchors.count; if (n > 64 || k > 64) return DV_NOT_TRUSTED;
    for (NSUInteger i = 0; i < n; i++) { NSData *d = ((MWCertificate *)t->certs[i])->der; c[i] = (struct dblob){(uint64_t)d.bytes, d.length}; }
    for (NSUInteger i = 0; i < k; i++) { NSData *d = ((MWCertificate *)t->anchors[i])->der; a[i] = (struct dblob){(uint64_t)d.bytes, d.length}; }
    struct dverify v = {(uint64_t)c, n, (uint64_t)a, k, (uint64_t)t->host.UTF8String, t->when, t->only};
    return _scion_net(NET_VERIFY, (uint64_t)&v, 0, 0, 0, 0);
}
int SecTrustEvaluateWithError(CFTypeRef t, CFErrorRef *e) {   /* (bool: as an int, since Go reads all of the register) */
    int64_t r = trust((MWTrust *)t); if (e) *e = NULL;
    if (r == 0) return 1;
    if (e) {
        NSInteger code = r == DV_EXPIRED ? -67818 : r == DV_HOST ? -67602 : r == DV_USAGE ? -67609 : -67843;
        NSString *why = r == DV_EXPIRED ? @"certificate is expired or not valid yet" : r == DV_HOST ? @"certificate name does not match input" : r == DV_USAGE ? @"certificate is not for a server" : @"certificate is not trusted";
        *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSOSStatusErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: why}];
    }
    return 0;
}
/* kSecTrustResultUnspecified (trusted, by the system) or kSecTrustResultRecoverableTrustFailure */
OSStatus SecTrustEvaluate(CFTypeRef t, uint32_t *r) { *r = trust((MWTrust *)t) == 0 ? 4 : 5; return 0; }
/* ponytail: the certificates that were given; the root they lead to is not added */
CFArrayRef SecTrustCopyCertificateChain(CFTypeRef t) { return (CFArrayRef)[((MWTrust *)t)->certs retain]; }
CFIndex SecTrustGetCertificateCount(CFTypeRef t) { return (CFIndex)((MWTrust *)t)->certs.count; }
CFTypeRef SecTrustGetCertificateAtIndex(CFTypeRef t, CFIndex i) { return (CFTypeRef)((MWTrust *)t)->certs[(NSUInteger)i]; }
CFTypeRef SecTrustCopyKey(CFTypeRef t) { return NULL; }
CFStringRef SecCopyErrorMessageString(OSStatus s, void *r) { return (CFStringRef)[[NSString alloc] initWithFormat:@"OSStatus %d", (int)s]; }
CFDataRef CFStringCreateExternalRepresentation(CFAllocatorRef a, CFStringRef s, CFStringEncoding e, UInt8 loss) { return (CFDataRef)[[(NSString *)s dataUsingEncoding:e == 0x201 ? NSISOLatin1StringEncoding : e == 0x600 ? NSASCIIStringEncoding : NSUTF8StringEncoding] retain]; }
