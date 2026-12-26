/* events.m — Apple events as data (NSAppleEventDescriptor and the Apple Event Manager's C calls on it), and what is left of Carbon
 * and Launch Services that editors call: Gestalt, resource files, symbolic hot keys, applications for a file or a scheme.
 * Nothing is sent to other programs: there is no other Mac program to answer. */
#import "internal.h"
#import <CoreFoundation/CoreFoundation.h>

/* ---------------- descriptors ---------------- */
@interface NSAppleEventDescriptor : NSObject <NSCopying> { @public uint32_t _type; NSData *_data; NSMutableArray *_items, *_keys; NSMutableDictionary *_attrs; uint32_t _class, _id; int _kind; /* 0 plain, 1 list, 2 record, 3 event */ } @end
@implementation NSAppleEventDescriptor
+ (instancetype)descriptorWithDescriptorType:(uint32_t)t bytes:(const void *)b length:(NSUInteger)n { NSAppleEventDescriptor *d = [[[self alloc] init] autorelease]; d->_type = t; d->_data = [[NSData alloc] initWithBytes:b length:n]; return d; }
+ (instancetype)descriptorWithDescriptorType:(uint32_t)t data:(NSData *)x { return [self descriptorWithDescriptorType:t bytes:[x bytes] length:[x length]]; }
- (instancetype)initWithDescriptorType:(uint32_t)t bytes:(const void *)b length:(NSUInteger)n { _type = t; _data = [[NSData alloc] initWithBytes:b length:n]; return self; } - (instancetype)initWithDescriptorType:(uint32_t)t data:(NSData *)x { return [self initWithDescriptorType:t bytes:[x bytes] length:[x length]]; }
+ (instancetype)_kind:(int)k type:(uint32_t)t { NSAppleEventDescriptor *d = [[[self alloc] init] autorelease]; d->_kind = k; d->_type = t; d->_items = [[NSMutableArray alloc] init]; if (k > 1) d->_keys = [[NSMutableArray alloc] init]; return d; }
+ (instancetype)nullDescriptor { return [self descriptorWithDescriptorType:'null' bytes:"" length:0]; } + (instancetype)listDescriptor { return [self _kind:1 type:'list']; } + (instancetype)recordDescriptor { return [self _kind:2 type:'reco']; }
- (instancetype)initListDescriptor { [self release]; return [[NSAppleEventDescriptor listDescriptor] retain]; } - (instancetype)initRecordDescriptor { [self release]; return [[NSAppleEventDescriptor recordDescriptor] retain]; }
+ (instancetype)descriptorWithString:(NSString *)s { NSData *u = [s ?: @"" dataUsingEncoding:NSUTF16LittleEndianStringEncoding]; return [self descriptorWithDescriptorType:'utxt' bytes:[u bytes] length:[u length]]; }
+ (instancetype)descriptorWithInt32:(int32_t)v { return [self descriptorWithDescriptorType:'long' bytes:&v length:4]; } + (instancetype)descriptorWithDouble:(double)v { return [self descriptorWithDescriptorType:'doub' bytes:&v length:8]; } + (instancetype)descriptorWithBoolean:(Boolean)v { return [self descriptorWithDescriptorType:'bool' bytes:&v length:1]; }
+ (instancetype)descriptorWithTypeCode:(uint32_t)v { return [self descriptorWithDescriptorType:'type' bytes:&v length:4]; } + (instancetype)descriptorWithEnumCode:(uint32_t)v { return [self descriptorWithDescriptorType:'enum' bytes:&v length:4]; }
+ (instancetype)descriptorWithFileURL:(NSURL *)u { NSData *d = [[u absoluteString] dataUsingEncoding:NSUTF8StringEncoding]; return [self descriptorWithDescriptorType:'furl' data:d]; } + (instancetype)descriptorWithBundleIdentifier:(NSString *)b { return [self descriptorWithDescriptorType:'bund' data:[b dataUsingEncoding:NSUTF8StringEncoding]]; }
+ (instancetype)currentProcessDescriptor { uint32_t psn[2] = {0, 2}; return [self descriptorWithDescriptorType:'psn ' bytes:psn length:8]; } + (instancetype)descriptorWithProcessIdentifier:(pid_t)p { return [self descriptorWithDescriptorType:'kpid' bytes:&p length:4]; }
+ (instancetype)appleEventWithEventClass:(uint32_t)c eventID:(uint32_t)i targetDescriptor:(NSAppleEventDescriptor *)t returnID:(int16_t)r transactionID:(int32_t)x { NSAppleEventDescriptor *d = [self _kind:3 type:'aevt']; d->_class = c; d->_id = i; if (t) [d setAttributeDescriptor:t forKeyword:'addr']; return d; }
- (void)dealloc { [_data release]; [_items release]; [_keys release]; [_attrs release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { NSAppleEventDescriptor *d = [[NSAppleEventDescriptor alloc] init]; d->_type = _type; d->_data = [_data copy]; d->_items = [_items mutableCopy]; d->_keys = [_keys mutableCopy]; d->_attrs = [_attrs mutableCopy]; d->_class = _class; d->_id = _id; d->_kind = _kind; return d; }
- (uint32_t)descriptorType { return _type; } - (NSData *)data { return _data ?: [NSData data]; } - (uint32_t)eventClass { return _class; } - (uint32_t)eventID { return _id; } - (int16_t)returnID { return 0; } - (int32_t)transactionID { return 0; } - (BOOL)isRecordDescriptor { return _kind == 2; }
- (NSInteger)numberOfItems { return (NSInteger)[_items count]; }
- (NSAppleEventDescriptor *)descriptorAtIndex:(NSInteger)i { return i > 0 && i <= [self numberOfItems] ? _items[(NSUInteger)i - 1] : nil; } - (uint32_t)keywordForDescriptorAtIndex:(NSInteger)i { return i > 0 && i <= [self numberOfItems] && _keys ? [_keys[(NSUInteger)i - 1] unsignedIntValue] : 0; }
- (void)insertDescriptor:(NSAppleEventDescriptor *)d atIndex:(NSInteger)i { if (!i || i > [self numberOfItems]) [_items addObject:d]; else [_items replaceObjectAtIndex:(NSUInteger)i - 1 withObject:d]; } - (void)removeDescriptorAtIndex:(NSInteger)i { if ([self descriptorAtIndex:i]) { [_items removeObjectAtIndex:(NSUInteger)i - 1]; [_keys removeObjectAtIndex:(NSUInteger)i - 1]; } }
- (NSAppleEventDescriptor *)descriptorForKeyword:(uint32_t)k { NSUInteger i = _keys ? [_keys indexOfObject:@(k)] : NSNotFound; return i == NSNotFound ? nil : _items[i]; } - (NSAppleEventDescriptor *)paramDescriptorForKeyword:(uint32_t)k { return [self descriptorForKeyword:k]; }
- (void)removeDescriptorWithKeyword:(uint32_t)k { NSUInteger i = [_keys indexOfObject:@(k)]; if (_keys && i != NSNotFound) { [_items removeObjectAtIndex:i]; [_keys removeObjectAtIndex:i]; } } - (void)removeParamDescriptorWithKeyword:(uint32_t)k { [self removeDescriptorWithKeyword:k]; }
- (void)setDescriptor:(NSAppleEventDescriptor *)d forKeyword:(uint32_t)k { [self removeDescriptorWithKeyword:k]; [_keys addObject:@(k)]; [_items addObject:d]; } - (void)setParamDescriptor:(NSAppleEventDescriptor *)d forKeyword:(uint32_t)k { [self setDescriptor:d forKeyword:k]; }
- (NSAppleEventDescriptor *)attributeDescriptorForKeyword:(uint32_t)k { return k == 'evcl' ? [NSAppleEventDescriptor descriptorWithTypeCode:_class] : k == 'evid' ? [NSAppleEventDescriptor descriptorWithTypeCode:_id] : _attrs[@(k)]; } - (void)setAttributeDescriptor:(NSAppleEventDescriptor *)d forKeyword:(uint32_t)k { if (!_attrs) _attrs = [[NSMutableDictionary alloc] init]; _attrs[@(k)] = d; }
- (NSString *)stringValue {
    if (!_data) return _kind == 1 && [_items count] == 1 ? [_items[0] stringValue] : nil;
    switch (_type) {
    case 'utxt': case 'ut16': return [[[NSString alloc] initWithData:_data encoding:NSUTF16LittleEndianStringEncoding] autorelease];
    case 'utf8': case 'furl': case 'bund': return [[[NSString alloc] initWithData:_data encoding:NSUTF8StringEncoding] autorelease]; case 'TEXT': return [[[NSString alloc] initWithData:_data encoding:NSMacOSRomanStringEncoding] autorelease];
    case 'long': case 'shor': case 'comp': case 'magn': return [NSString stringWithFormat:@"%lld", [self _integer]]; case 'doub': case 'sing': return [NSString stringWithFormat:@"%g", [self doubleValue]]; case 'bool': case 'true': case 'fals': return [self booleanValue] ? @"true" : @"false";
    }
    return nil;
}
- (long long)_integer { const void *p = [_data bytes]; NSUInteger n = [_data length]; if (_type == 'doub' || _type == 'sing') return (long long)[self doubleValue]; if (_type == 'utxt' || _type == 'utf8' || _type == 'TEXT') return [[self stringValue] longLongValue]; return n == 8 ? *(const long long *)p : n == 4 ? *(const int *)p : n == 2 ? *(const short *)p : n == 1 ? *(const signed char *)p : 0; }
- (int32_t)int32Value { return (int32_t)[self _integer]; } - (double)doubleValue { return _type == 'doub' && [_data length] == 8 ? *(const double *)[_data bytes] : _type == 'sing' && [_data length] == 4 ? *(const float *)[_data bytes] : _type == 'utxt' || _type == 'utf8' || _type == 'TEXT' ? [[self stringValue] doubleValue] : (double)[self _integer]; }
- (Boolean)booleanValue { return _type == 'true' || (_type != 'fals' && [self _integer] != 0); } - (uint32_t)typeCodeValue { return [_data length] == 4 ? *(const uint32_t *)[_data bytes] : 0; } - (uint32_t)enumCodeValue { return [self typeCodeValue]; }
- (NSURL *)fileURLValue { return _type == 'furl' ? [NSURL URLWithString:[self stringValue]] : nil; }
- (NSAppleEventDescriptor *)coerceToDescriptorType:(uint32_t)t {
    if (t == _type || t == '****') return [[self copy] autorelease];
    if (t == 'list') { NSAppleEventDescriptor *l = [NSAppleEventDescriptor listDescriptor]; [l insertDescriptor:self atIndex:0]; return l; }
    if (t == 'reco' && _kind == 3) { NSAppleEventDescriptor *r = [[self copy] autorelease]; r->_kind = 2; r->_type = 'reco'; return r; }
    if (_kind == 1 && [_items count] == 1) return [_items[0] coerceToDescriptorType:t];
    NSString *s = [self stringValue]; if (!s) { if (([_data length] == 4) && (t == 'type' || t == 'enum' || t == 'long' || t == 'magn')) return [NSAppleEventDescriptor descriptorWithDescriptorType:t data:_data]; return nil; }
    double d = [self doubleValue]; long long i = [self _integer]; int32_t i4 = (int32_t)i; int16_t i2 = (int16_t)i; float f = (float)d;
    switch (t) {
    case 'utxt': case 'ut16': { NSAppleEventDescriptor *x = [NSAppleEventDescriptor descriptorWithString:s]; x->_type = t; return x; } case 'utf8': return [NSAppleEventDescriptor descriptorWithDescriptorType:t data:[s dataUsingEncoding:NSUTF8StringEncoding]];
    case 'TEXT': return [NSAppleEventDescriptor descriptorWithDescriptorType:t data:[s dataUsingEncoding:NSMacOSRomanStringEncoding allowLossyConversion:YES]];
    case 'long': case 'magn': return [NSAppleEventDescriptor descriptorWithDescriptorType:t bytes:&i4 length:4]; case 'shor': return [NSAppleEventDescriptor descriptorWithDescriptorType:t bytes:&i2 length:2]; case 'comp': return [NSAppleEventDescriptor descriptorWithDescriptorType:t bytes:&i length:8];
    case 'doub': return [NSAppleEventDescriptor descriptorWithDescriptorType:t bytes:&d length:8]; case 'sing': return [NSAppleEventDescriptor descriptorWithDescriptorType:t bytes:&f length:4]; case 'bool': return [NSAppleEventDescriptor descriptorWithBoolean:[self booleanValue]];
    }
    return nil;
}
- (id)sendEventWithOptions:(NSUInteger)o timeout:(NSTimeInterval)t error:(NSError **)e { if (e) *e = [NSError errorWithDomain:NSOSStatusErrorDomain code:-600 userInfo:nil]; return nil; }   /* procNotFound */
- (NSString *)description { return _items ? [NSString stringWithFormat:@"<NSAppleEventDescriptor: %@>", _items] : [NSString stringWithFormat:@"<NSAppleEventDescriptor: '%c%c%c%c'(%@)>", _type >> 24, _type >> 16 & 255, _type >> 8 & 255, _type & 255, [self stringValue] ?: _data]; }
@end

/* ---------------- the C calls: an AEDesc's handle is one of the above ---------------- */
#pragma pack(push, 2)
typedef struct { uint32_t type; NSAppleEventDescriptor *h; } AEDesc;
#pragma pack(pop)
typedef short OSErr; enum { paramErr = -50, errAECoercionFail = -1700, errAEDescNotFound = -1701, errAEWrongDataType = -1703, errAEHandlerNotFound = -1717, errAEIllegalIndex = -1719, procNotFound = -600 };
#define NAE NSAppleEventDescriptor
static OSErr give(AEDesc *out, NAE *d, int none) { if (!d) { *out = (AEDesc){'null', nil}; return (OSErr)none; } *out = (AEDesc){d->_type, [d retain]}; return noErr; }
static NAE *as(NAE *d, uint32_t want) { return d && want != '****' && want != d->_type ? [d coerceToDescriptorType:want] : d; }
static OSErr put_out(NAE *d, uint32_t want, uint32_t *type, void *p, long max, long *n) {
    if (!d) return errAEDescNotFound; if (!(d = as(d, want))) return errAECoercionFail; NSData *x = [d data]; if (type) *type = d->_type; if (n) *n = (long)[x length]; if (p) memcpy(p, [x bytes], (size_t)MIN(max, (long)[x length])); return noErr;
}
static NAE *own(const AEDesc *a) { return a->h ?: [NAE descriptorWithDescriptorType:a->type bytes:"" length:0]; }
void AEInitializeDesc(AEDesc *d) { *d = (AEDesc){'null', nil}; }
OSErr AECreateDesc(uint32_t t, const void *p, long n, AEDesc *out) { return give(out, [NAE descriptorWithDescriptorType:t bytes:p length:(NSUInteger)n], paramErr); }
OSErr AEDisposeDesc(AEDesc *d) { [d->h release]; *d = (AEDesc){'null', nil}; return noErr; }
OSErr AEDuplicateDesc(const AEDesc *a, AEDesc *b) { NAE *c = [[own(a) copy] autorelease]; return give(b, c, paramErr); }
OSErr AECoerceDesc(const AEDesc *a, uint32_t t, AEDesc *b) { return give(b, as(own(a), t), errAECoercionFail); }
OSErr AECoercePtr(uint32_t t, const void *p, long n, uint32_t want, AEDesc *b) { return give(b, as([NAE descriptorWithDescriptorType:t bytes:p length:(NSUInteger)n], want), errAECoercionFail); }
long AEGetDescDataSize(const AEDesc *a) { return a->h ? (long)[[a->h data] length] : 0; }
OSErr AEGetDescData(const AEDesc *a, void *p, long max) { return put_out(own(a), '****', NULL, p, max, NULL); }
OSErr AEReplaceDescData(uint32_t t, const void *p, long n, AEDesc *d) { AEDisposeDesc(d); return AECreateDesc(t, p, n, d); }
OSErr AECreateList(const void *f, long fn, Boolean record, AEDesc *out) { return give(out, record ? [NAE recordDescriptor] : [NAE listDescriptor], paramErr); }
OSErr AECountItems(const AEDesc *l, long *n) { *n = [l->h numberOfItems]; return noErr; }
Boolean AECheckIsRecord(const AEDesc *d) { return d->h && d->h->_kind >= 2; }
OSErr AEGetNthDesc(const AEDesc *l, long i, uint32_t want, uint32_t *key, AEDesc *out) { NAE *d = [l->h descriptorAtIndex:i]; if (key) *key = l->h && l->h->_keys ? [l->h keywordForDescriptorAtIndex:i] : '****'; return d ? give(out, as(d, want), errAECoercionFail) : give(out, nil, errAEDescNotFound); }
OSErr AEGetNthPtr(const AEDesc *l, long i, uint32_t want, uint32_t *key, uint32_t *type, void *p, long max, long *n) { if (key) *key = l->h && l->h->_keys ? [l->h keywordForDescriptorAtIndex:i] : '****'; return put_out([l->h descriptorAtIndex:i], want, type, p, max, n); }
OSErr AESizeOfNthItem(const AEDesc *l, long i, uint32_t *type, long *n) { return put_out([l->h descriptorAtIndex:i], '****', type, NULL, 0, n); }
OSErr AEPutDesc(AEDesc *l, long i, const AEDesc *d) { if (i < 0 || i > [l->h numberOfItems] + 1) return errAEIllegalIndex; [l->h insertDescriptor:own(d) atIndex:i]; return noErr; }
OSErr AEPutPtr(AEDesc *l, long i, uint32_t t, const void *p, long n) { if (i < 0 || i > [l->h numberOfItems] + 1) return errAEIllegalIndex; [l->h insertDescriptor:[NAE descriptorWithDescriptorType:t bytes:p length:(NSUInteger)n] atIndex:i]; return noErr; }
OSErr AEPutParamDesc(AEDesc *e, uint32_t k, const AEDesc *d) { [e->h setDescriptor:own(d) forKeyword:k]; return noErr; }
OSErr AEPutParamPtr(AEDesc *e, uint32_t k, uint32_t t, const void *p, long n) { [e->h setDescriptor:[NAE descriptorWithDescriptorType:t bytes:p length:(NSUInteger)n] forKeyword:k]; return noErr; }
OSErr AEGetParamDesc(const AEDesc *e, uint32_t k, uint32_t want, AEDesc *out) { NAE *d = [e->h descriptorForKeyword:k]; return d ? give(out, as(d, want), errAECoercionFail) : give(out, nil, errAEDescNotFound); }
OSErr AEGetParamPtr(const AEDesc *e, uint32_t k, uint32_t want, uint32_t *type, void *p, long max, long *n) { return put_out([e->h descriptorForKeyword:k], want, type, p, max, n); }
OSErr AESizeOfParam(const AEDesc *e, uint32_t k, uint32_t *type, long *n) { return put_out([e->h descriptorForKeyword:k], '****', type, NULL, 0, n); }
OSErr AEDeleteParam(AEDesc *e, uint32_t k) { if (![e->h descriptorForKeyword:k]) return errAEDescNotFound; [e->h removeDescriptorWithKeyword:k]; return noErr; }
OSErr AEGetAttributeDesc(const AEDesc *e, uint32_t k, uint32_t want, AEDesc *out) { NAE *d = [e->h attributeDescriptorForKeyword:k]; return d ? give(out, as(d, want), errAECoercionFail) : give(out, nil, errAEDescNotFound); }
OSErr AEGetAttributePtr(const AEDesc *e, uint32_t k, uint32_t want, uint32_t *type, void *p, long max, long *n) { return put_out([e->h attributeDescriptorForKeyword:k], want, type, p, max, n); }
OSErr AEPutAttributeDesc(AEDesc *e, uint32_t k, const AEDesc *d) { [e->h setAttributeDescriptor:own(d) forKeyword:k]; return noErr; }
OSErr AEPutAttributePtr(AEDesc *e, uint32_t k, uint32_t t, const void *p, long n) { [e->h setAttributeDescriptor:[NAE descriptorWithDescriptorType:t bytes:p length:(NSUInteger)n] forKeyword:k]; return noErr; }
OSErr AECreateAppleEvent(uint32_t c, uint32_t i, const AEDesc *target, short r, int x, AEDesc *out) { return give(out, [NAE appleEventWithEventClass:c eventID:i targetDescriptor:target ? own(target) : nil returnID:r transactionID:x], paramErr); }
/* handlers: kept, for AEGetEventHandler and for an event that the program sends to itself */
typedef OSErr (*AEHandler)(const AEDesc *, AEDesc *, void *); static NSMutableDictionary *handlers;
static NSString *hkey(uint32_t c, uint32_t i) { return [NSString stringWithFormat:@"%u.%u", c, i]; }
OSErr AEInstallEventHandler(uint32_t c, uint32_t i, void *h, void *ref, Boolean sys) { if (!handlers) handlers = [[NSMutableDictionary alloc] init]; void *v[2] = {h, ref}; handlers[hkey(c, i)] = [NSData dataWithBytes:v length:sizeof v]; return noErr; }
OSErr AERemoveEventHandler(uint32_t c, uint32_t i, void *h, Boolean sys) { if (!handlers[hkey(c, i)]) return errAEHandlerNotFound; [handlers removeObjectForKey:hkey(c, i)]; return noErr; }
OSErr AEGetEventHandler(uint32_t c, uint32_t i, void **h, void **ref, Boolean sys) { void *const *v = [handlers[hkey(c, i)] bytes]; if (!v) return errAEHandlerNotFound; *h = v[0]; *ref = v[1]; return noErr; }
int AESendMessage(const AEDesc *e, AEDesc *reply, int mode, long timeout) {
    if (reply) AEInitializeDesc(reply);
    NAE *to = [e->h attributeDescriptorForKeyword:'addr']; const uint32_t *psn = [[to data] bytes]; BOOL mine = to && ((to->_type == 'psn ' && [[to data] length] == 8 && psn[1] == 2) || (to->_type == 'kpid' && (pid_t)[to int32Value] == getpid()));
    void *const *v = mine ? [handlers[hkey(e->h->_class, e->h->_id)] bytes] : NULL; if (!v) return mine ? errAEHandlerNotFound : procNotFound;
    AEDesc r; give(&r, [NAE appleEventWithEventClass:'aevt' eventID:'ansr' targetDescriptor:nil returnID:0 transactionID:0], 0); OSErr x = ((AEHandler)v[0])(e, &r, v[1]);
    if (reply && (mode & 3) == 3) *reply = r; else AEDisposeDesc(&r);
    return x;
}
int AEDeterminePermissionToAutomateTarget(const AEDesc *t, uint32_t c, uint32_t i, Boolean ask) { return procNotFound; }

/* ---------------- NSAppleEventManager: the program's handlers, and a link of its own scheme as an event ---------------- */
@interface NSAppleEventManager : NSObject { NSMutableDictionary *_h; NSAppleEventDescriptor *_now; } @end
@implementation NSAppleEventManager
+ (instancetype)sharedAppleEventManager { static id m; return m ?: (m = [[self alloc] init]); }
- (void)setEventHandler:(id)h andSelector:(SEL)s forEventClass:(uint32_t)c andEventID:(uint32_t)i { if (!_h) _h = [[NSMutableDictionary alloc] init]; _h[hkey(c, i)] = @[[NSValue valueWithNonretainedObject:h], NSStringFromSelector(s)]; }
- (void)removeEventHandlerForEventClass:(uint32_t)c andEventID:(uint32_t)i { [_h removeObjectForKey:hkey(c, i)]; }
- (id)currentAppleEvent { return _now; } - (id)currentReplyAppleEvent { return nil; } - (void *)suspendCurrentAppleEvent { return NULL; } - (void)resumeWithSuspensionID:(void *)s {} - (id)appleEventForSuspensionID:(void *)s { return nil; }
- (BOOL)_scionDispatch:(NSAppleEventDescriptor *)e { NSArray *h = _h[hkey([e eventClass], [e eventID])]; if (!h) return NO; NSAppleEventDescriptor *was = _now; _now = e; ((void (*)(id, SEL, id, id))objc_msgSend)([h[0] nonretainedObjectValue], NSSelectorFromString(h[1]), e, [NSAppleEventDescriptor nullDescriptor]); _now = was; return YES; }
@end
BOOL mw_apple_event_url(NSString *url) {
    NSAppleEventDescriptor *e = [NSAppleEventDescriptor appleEventWithEventClass:'GURL' eventID:'GURL' targetDescriptor:nil returnID:0 transactionID:0]; [e setParamDescriptor:[NSAppleEventDescriptor descriptorWithString:url] forKeyword:'----'];
    return [[NSAppleEventManager sharedAppleEventManager] _scionDispatch:e];
}

/* ---------------- Carbon's leftovers ---------------- */
OSErr Gestalt(uint32_t sel, int *r) {   /* the version of the system, in the pieces that are still asked for */
    switch (sel) { case 'sysv': *r = 0x10F6; return noErr; case 'sys1': *r = 14; return noErr; case 'sys2': *r = 6; return noErr; case 'sys3': *r = 0; return noErr; case 'ram ': *r = 0x7fffffff; return noErr; case 'pgsz': *r = (int)getpagesize(); return noErr; }
    return -5551;   /* gestaltUndefSelectorErr */
}
short FSOpenResFile(const void *ref, signed char p) { return -1; } void CloseResFile(short r) {} void *Get1Resource(uint32_t t, short i) { return NULL; } void ReleaseResource(void *h) {} short ResError(void) { return -192; }   /* files have no resource forks */
void HLock(void **h) {} void HUnlock(void **h) {} long GetHandleSize(void **h) { return h ? ((long *)h)[1] : 0; } void **NewHandle(long n) { long *h = calloc(1, 16 + (size_t)n); h[0] = (long)(h + 2); h[1] = n; return (void **)h; } void DisposeHandle(void **h) { free(h); }   /* a handle: its block's address, its size, the block */
OSErr GetIconRef(short v, uint32_t c, uint32_t t, void **i) { *i = NULL; return -2580; } OSErr ReleaseIconRef(void *i) { return noErr; }
void *PushSymbolicHotKeyMode(uint32_t o) { return (void *)1; } void PopSymbolicHotKeyMode(void *t) {} OSErr EnableSecureEventInput(void) { return noErr; } OSErr DisableSecureEventInput(void) { return noErr; } Boolean IsSecureEventInputEnabled(void) { return false; }
uint32_t GetCurrentKeyModifiers(void) { NSEventModifierFlags f = [NSEvent modifierFlags]; return (f & NSEventModifierFlagCommand ? 0x100u : 0) | (f & NSEventModifierFlagShift ? 0x200u : 0) | (f & NSEventModifierFlagCapsLock ? 0x400u : 0) | (f & NSEventModifierFlagOption ? 0x800u : 0) | (f & NSEventModifierFlagControl ? 0x1000u : 0); }
Boolean UAZoomEnabled(void) { return false; } int UAZoomChangeFocus(const CGRect *r, const CGRect *h, uint32_t t) { return noErr; }

/* ---------------- Launch Services ---------------- */
typedef struct { uint32_t flags, type, creator; CFStringRef ext, icon; uint32_t kind; } LSItemInfo;
int LSCopyItemInfoForURL(CFURLRef u, uint32_t what, LSItemInfo *i) {
    memset(i, 0, sizeof *i); BOOL dir = NO; NSString *p = [(NSURL *)u path]; if (![[NSFileManager defaultManager] fileExistsAtPath:p isDirectory:&dir]) return -43;
    NSString *e = [p pathExtension]; BOOL pkg = dir && [[NSWorkspace sharedWorkspace] isFilePackageAtPath:p]; if (what & 1 && [e length]) i->ext = (CFStringRef)[e copy];
    i->flags = (dir ? 8u : 1u) | (pkg ? 2u : 0) | ([e isEqualToString:@"app"] ? 4u : 0) | ([[p lastPathComponent] hasPrefix:@"."] ? 0x40u : 0); return noErr;
}
CFArrayRef LSCopyApplicationURLsForURL(CFURLRef u, uint32_t role) { NSURL *a = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:(NSURL *)u]; return (CFArrayRef)[(a ? @[a] : @[]) retain]; }
CFURLRef LSCopyDefaultApplicationURLForURL(CFURLRef u, uint32_t role, CFErrorRef *e) { NSURL *a = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:(NSURL *)u]; if (!a && e) *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSOSStatusErrorDomain code:-10814 userInfo:nil]; return (CFURLRef)[a retain]; }
CFArrayRef LSCopyApplicationURLsForBundleIdentifier(CFStringRef b, CFErrorRef *e) { NSURL *a = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:(NSString *)b]; if (!a && e) *e = (CFErrorRef)[[NSError alloc] initWithDomain:NSOSStatusErrorDomain code:-10814 userInfo:nil]; return a ? (CFArrayRef)[@[a] retain] : NULL; }
int LSOpenURLsWithRole(CFArrayRef a, uint32_t role, const void *ae, const void *app, void *psn, long n) { for (NSURL *u in (NSArray *)a) [[NSWorkspace sharedWorkspace] openURL:u]; return noErr; }
int LSCanURLAcceptURL(CFURLRef u, CFURLRef app, uint32_t role, uint32_t f, Boolean *ok) { *ok = false; return noErr; } int LSRegisterURL(CFURLRef u, Boolean f) { return noErr; }
int LSSetDefaultHandlerForURLScheme(CFStringRef s, CFStringRef b) { return noErr; } int LSSetDefaultRoleHandlerForContentType(CFStringRef t, uint32_t r, CFStringRef b) { return noErr; }
@implementation NSWorkspace (ScionApps)
- (NSURL *)URLForApplicationToOpenURL:(NSURL *)u { return nil; } - (NSArray *)URLsForApplicationsToOpenURL:(NSURL *)u { return @[]; }
- (BOOL)isFilePackageAtPath:(NSString *)p { BOOL d = NO; if (![[NSFileManager defaultManager] fileExistsAtPath:p isDirectory:&d] || !d) return NO; if ([@[@"app", @"bundle", @"framework", @"plugin", @"kext", @"rtfd", @"tmbundle", @"xcodeproj", @"playground"] containsObject:[p pathExtension]]) return YES; return [[NSFileManager defaultManager] fileExistsAtPath:[p stringByAppendingPathComponent:@"Contents/Info.plist"]]; }
@end

/* ---------------- changes of files (FSEvents): none are told; streams start and stay quiet ---------------- */
void *FSEventStreamCreate(CFAllocatorRef a, void *cb, void *ctx, CFArrayRef p, uint64_t since, double lat, uint32_t f); void *FSEventStreamCreateRelativeToDevice(CFAllocatorRef a, void *cb, void *ctx, int32_t dev, CFArrayRef p, uint64_t since, double lat, uint32_t f) { return FSEventStreamCreate(a, cb, ctx, p, since, lat, f); }
void FSEventStreamFlushSync(void *s) {} uint64_t FSEventStreamFlushAsync(void *s) { return 0; } void FSEventStreamUnscheduleFromRunLoop(void *s, CFRunLoopRef r, CFStringRef m) {} CFStringRef FSEventStreamCopyDescription(void *s) { return (CFStringRef)[@"FSEventStream" copy]; }

/* ---------------- displays, reachability, sounds ---------------- */
int CGDisplayRegisterReconfigurationCallback(void *cb, void *ref) { return 0; } int CGDisplayRemoveReconfigurationCallback(void *cb, void *ref) { return 0; }   /* ponytail: NSApplicationDidChangeScreenParametersNotification tells */
void *SCNetworkReachabilityCreateWithName(CFAllocatorRef a, const char *n) { return [[NSObject alloc] init]; } Boolean SCNetworkReachabilityGetFlags(void *t, uint32_t *f) { *f = 2; return true; }   /* reachable: the connection itself will tell */
int AudioServicesCreateSystemSoundID(CFURLRef u, uint32_t *i) { *i = 0; return -1500; } int AudioServicesDisposeSystemSoundID(uint32_t i) { return 0; }   /* kAudioServicesUnsupportedPropertyError */

/* ---------------- CGEvent: an event as numbered fields. Programs take one from an NSEvent, change its modifiers and turn it back ---------------- */
@interface ScionCGEvent : NSObject <NSCopying> { @public uint32_t _type; uint64_t _flags, _time; CGPoint _at; NSMutableDictionary *_f; NSString *_text; NSEvent *_from; } @end
@implementation ScionCGEvent
- (instancetype)init { if ((self = [super init])) _f = [[NSMutableDictionary alloc] init]; return self; } - (void)dealloc { [_f release]; [_text release]; [_from release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { ScionCGEvent *c = [[ScionCGEvent alloc] init]; c->_type = _type; c->_flags = _flags; c->_time = _time; c->_at = _at; [c->_f addEntriesFromDictionary:_f]; c->_text = [_text copy]; c->_from = [_from retain]; return c; }
@end
#define EV(x) ((ScionCGEvent *)(x))
enum { F_CLICKS = 1, F_REPEAT = 8, F_KEYCODE = 9, F_DY = 11, F_DX = 12, F_PDY = 96, F_PDX = 97 };
static CGPoint flipped(NSPoint p) { return CGPointMake(p.x, mw_height0() - p.y); }
void *mw_cgevent(NSEvent *e) {
    ScionCGEvent *c = [[[ScionCGEvent alloc] init] autorelease]; c->_type = (uint32_t)e.type; c->_flags = e.modifierFlags; c->_time = (uint64_t)(e.timestamp * 1e9); c->_from = [e retain];
    c->_at = flipped(e.window ? [e.window convertPointToScreen:e.locationInWindow] : e.locationInWindow);
    if (e.type == NSEventTypeKeyDown || e.type == NSEventTypeKeyUp || e.type == NSEventTypeFlagsChanged) { c->_f[@(F_KEYCODE)] = @(e.keyCode); if (e.type != NSEventTypeFlagsChanged && e.isARepeat) c->_f[@(F_REPEAT)] = @1; }
    else if (e.type == NSEventTypeScrollWheel) { c->_f[@(F_DY)] = @(e.scrollingDeltaY); c->_f[@(F_DX)] = @(e.scrollingDeltaX); c->_f[@(F_PDY)] = @(e.scrollingDeltaY); c->_f[@(F_PDX)] = @(e.scrollingDeltaX); } else c->_f[@(F_CLICKS)] = @(e.clickCount);
    return c;
}
static CFTypeRef cg_event(uint32_t t, CGPoint p) { ScionCGEvent *c = [[ScionCGEvent alloc] init]; c->_type = t; c->_at = p; c->_time = (uint64_t)([[NSProcessInfo processInfo] systemUptime] * 1e9); return (CFTypeRef)c; }
CFTypeRef CGEventCreate(CFTypeRef s) { return cg_event(0, flipped([NSEvent mouseLocation])); } CFTypeRef CGEventCreateCopy(CFTypeRef e) { return (CFTypeRef)[EV(e) copy]; }
CFTypeRef CGEventCreateKeyboardEvent(CFTypeRef s, uint16_t k, bool down) { CFTypeRef e = cg_event(down ? 10 : 11, flipped([NSEvent mouseLocation])); EV(e)->_f[@(F_KEYCODE)] = @(k); return e; }
CFTypeRef CGEventCreateMouseEvent(CFTypeRef s, uint32_t t, CGPoint p, uint32_t b) { return cg_event(t, p); }
CFTypeRef CGEventCreateScrollWheelEvent2(CFTypeRef s, uint32_t unit, uint32_t n, int32_t y, int32_t x, int32_t z) { CFTypeRef e = cg_event(22, flipped([NSEvent mouseLocation])); EV(e)->_f[@(F_DY)] = EV(e)->_f[@(F_PDY)] = @(y); if (n > 1) EV(e)->_f[@(F_DX)] = EV(e)->_f[@(F_PDX)] = @(x); return e; }
void CGEventPost(uint32_t tap, CFTypeRef e) { }   /* no events for other programs */
uint32_t CGEventGetType(CFTypeRef e) { return e ? EV(e)->_type : 0; } void CGEventSetType(CFTypeRef e, uint32_t t) { if (e) EV(e)->_type = t; } uint64_t CGEventGetFlags(CFTypeRef e) { return e ? EV(e)->_flags : 0; } void CGEventSetFlags(CFTypeRef e, uint64_t f) { if (e) EV(e)->_flags = f; }
uint64_t CGEventGetTimestamp(CFTypeRef e) { return e ? EV(e)->_time : 0; } CGPoint CGEventGetLocation(CFTypeRef e) { return e ? EV(e)->_at : CGPointZero; } void CGEventSetLocation(CFTypeRef e, CGPoint p) { if (e) EV(e)->_at = p; }
int64_t CGEventGetIntegerValueField(CFTypeRef e, uint32_t f) { return e ? [EV(e)->_f[@(f)] longLongValue] : 0; } double CGEventGetDoubleValueField(CFTypeRef e, uint32_t f) { return e ? [EV(e)->_f[@(f)] doubleValue] : 0; }
void CGEventSetIntegerValueField(CFTypeRef e, uint32_t f, int64_t v) { if (e) EV(e)->_f[@(f)] = @(v); } void CGEventSetDoubleValueField(CFTypeRef e, uint32_t f, double v) { if (e) EV(e)->_f[@(f)] = @(v); }
void CGEventKeyboardSetUnicodeString(CFTypeRef e, unsigned long n, const uint16_t *s) { if (e) { [EV(e)->_text release]; EV(e)->_text = [[NSString alloc] initWithCharacters:s length:n]; } }
int UCKeyTranslate(const void *layout, uint16_t code, uint16_t action, uint32_t mods, uint32_t kbd, uint32_t opts, uint32_t *dead, unsigned long max, unsigned long *len, uint16_t *out);
/* what a key gives with these modifiers. The event it comes from knows its own layout: a letter only changes case */
static NSString *key_text(ScionCGEvent *c, uint16_t key, uint64_t flags) {
    if (c->_text) return c->_text;
    BOOL shift = (flags & (NSEventModifierFlagShift | NSEventModifierFlagCapsLock)) != 0; NSString *was = c->_from.type == NSEventTypeKeyDown || c->_from.type == NSEventTypeKeyUp ? c->_from.charactersIgnoringModifiers : nil;
    if ([was length] == 1 && (((c->_from.modifierFlags ^ flags) & NSEventModifierFlagShift) == 0 || ![[was lowercaseString] isEqualToString:[was uppercaseString]] || [was characterAtIndex:0] >= 0xF700)) return shift ? [was uppercaseString] : [was lowercaseString];
    uint16_t ch[4]; unsigned long n = 0; UCKeyTranslate(NULL, key, 0, shift ? 2 : 0, 0, 0, NULL, 4, &n, ch); return n ? [NSString stringWithCharacters:ch length:n] : was ?: @"";
}
@implementation NSEvent (ScionCG)
+ (NSEvent *)eventWithCGEvent:(void *)x {
    if (!x) return nil;
    ScionCGEvent *c = EV(x); NSPoint p = NSMakePoint(c->_at.x, mw_height0() - c->_at.y); NSWindow *w = c->_from.window; if (w) p = [w convertPointFromScreen:p]; NSTimeInterval t = (double)c->_time / 1e9;
    if (c->_type == 10 || c->_type == 11 || c->_type == 12) {
        uint16_t k = (uint16_t)[c->_f[@(F_KEYCODE)] intValue]; NSString *n = c->_type == 12 ? @"" : key_text(c, k, c->_flags), *s = n;
        if ((c->_flags & NSEventModifierFlagControl) && [n length] == 1 && [n characterAtIndex:0] >= '@' && [n characterAtIndex:0] < 128) { unichar u = [n characterAtIndex:0] & 0x1f; s = [NSString stringWithCharacters:&u length:1]; }
        return [NSEvent keyEventWithType:(NSEventType)c->_type location:p modifierFlags:c->_flags timestamp:t windowNumber:w.windowNumber context:nil characters:s charactersIgnoringModifiers:n isARepeat:[c->_f[@(F_REPEAT)] boolValue] keyCode:k];
    }
    if (c->_type && c->_type != 22) return [NSEvent mouseEventWithType:(NSEventType)c->_type location:p modifierFlags:c->_flags timestamp:t windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:[c->_f[@(F_CLICKS)] integerValue] pressure:1];
    return c->_from ?: [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:p modifierFlags:c->_flags timestamp:t windowNumber:0 context:nil subtype:0 data1:0 data2:0];
}
@end
