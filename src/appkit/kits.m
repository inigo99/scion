/* kits.m — small pieces of frameworks with no hardware behind them here: CoreBluetooth (the central manager reports
 * Bluetooth as unsupported), IOBluetooth (no paired devices) and SpriteKit's SKKeyframeSequence (interpolation of
 * numbers, used on its own for charts) and Intents' base classes. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

/* ======================================================================= CoreBluetooth */
@interface CBManager : NSObject
@property (readonly) NSInteger state, authorization;
@end
@implementation CBManager
- (NSInteger)state { return 2; }            /* CBManagerStateUnsupported */
- (NSInteger)authorization { return 3; }    /* CBManagerAuthorizationAllowedAlways */
+ (NSInteger)authorization { return 3; }
@end
@interface CBCentralManager : CBManager
@property (assign) id delegate;
@end
@implementation CBCentralManager
- (instancetype)initWithDelegate:(id)d queue:(dispatch_queue_t)q options:(NSDictionary *)o {
    if (!(self = [super init])) return nil;
    self.delegate = d;
    [self retain];
    dispatch_async(q ?: dispatch_get_main_queue(), ^{   /* the first (and only) state change */
        id dl = self.delegate;
        if ([dl respondsToSelector:@selector(centralManagerDidUpdateState:)]) [dl performSelector:@selector(centralManagerDidUpdateState:) withObject:self];
        [self release];
    });
    return self;
}
- (instancetype)initWithDelegate:(id)d queue:(dispatch_queue_t)q { return [self initWithDelegate:d queue:q options:nil]; }
- (instancetype)init { return [self initWithDelegate:nil queue:nil options:nil]; }
- (BOOL)isScanning { return NO; }
- (void)scanForPeripheralsWithServices:(NSArray *)s options:(NSDictionary *)o { }
- (void)stopScan { }
- (void)connectPeripheral:(id)p options:(NSDictionary *)o { }
- (void)cancelPeripheralConnection:(id)p { }
- (NSArray *)retrieveConnectedPeripheralsWithServices:(NSArray *)s { return @[]; }
- (NSArray *)retrievePeripheralsWithIdentifiers:(NSArray *)i { return @[]; }
@end
@interface CBUUID : NSObject <NSCopying>
@end
@implementation CBUUID { NSData *_data; }
+ (CBUUID *)UUIDWithData:(NSData *)d { CBUUID *u = [[self new] autorelease]; u->_data = [d copy]; return u; }
/* "180F" or "0x180F" (16-bit), "XXXXXXXX" (32-bit) or a full UUID */
+ (CBUUID *)UUIDWithString:(NSString *)s {
    NSString *h = [[[s stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString] stringByReplacingOccurrencesOfString:@"0x" withString:@""];
    NSMutableData *d = [NSMutableData data];
    for (NSUInteger i = 0; i + 1 < h.length; i += 2) { unsigned char b = (unsigned char)strtoul([[h substringWithRange:NSMakeRange(i, 2)] UTF8String], 0, 16); [d appendBytes:&b length:1]; }
    return [self UUIDWithData:d];
}
+ (CBUUID *)UUIDWithNSUUID:(NSUUID *)u { uuid_t b; [u getUUIDBytes:b]; return [self UUIDWithData:[NSData dataWithBytes:b length:16]]; }
- (void)dealloc { [_data release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
- (NSData *)data { return _data; }
- (NSString *)UUIDString {
    NSMutableString *s = [NSMutableString string];
    const unsigned char *b = _data.bytes;
    for (NSUInteger i = 0; i < _data.length; i++) [s appendFormat:@"%s%02X", _data.length == 16 && (i == 4 || i == 6 || i == 8 || i == 10) ? "-" : "", b[i]];
    return s;
}
- (NSString *)description { return [self UUIDString]; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[CBUUID class]] && [_data isEqual:((CBUUID *)o)->_data]; }
- (NSUInteger)hash { return _data.hash; }
@end
/* what a central would hand back; none ever arrive */
@interface CBPeer : NSObject @end
@implementation CBPeer
- (NSUUID *)identifier { return nil; }
@end
@interface CBPeripheral : CBPeer @end
@implementation CBPeripheral
- (NSString *)name { return nil; }
- (NSArray *)services { return nil; }
- (NSInteger)state { return 0; }
- (void)discoverServices:(NSArray *)s { }
- (void)discoverCharacteristics:(NSArray *)c forService:(id)s { }
- (void)readValueForCharacteristic:(id)c { }
- (void)setNotifyValue:(BOOL)v forCharacteristic:(id)c { }
@end
@interface CBAttribute : NSObject @end
@implementation CBAttribute
- (CBUUID *)UUID { return nil; }
@end
@interface CBService : CBAttribute @end
@implementation CBService
- (NSArray *)characteristics { return nil; }
- (id)peripheral { return nil; }
@end
@interface CBCharacteristic : CBAttribute @end
@implementation CBCharacteristic
- (NSData *)value { return nil; }
- (id)service { return nil; }
@end

/* ======================================================================= IOBluetooth */
@interface IOBluetoothDevice : NSObject @end
@implementation IOBluetoothDevice
+ (NSArray *)pairedDevices { return @[]; }
+ (NSArray *)recentDevices:(NSUInteger)n { return @[]; }
- (BOOL)isConnected { return NO; }
- (BOOL)isPaired { return NO; }
- (NSString *)name { return nil; }
- (NSString *)nameOrAddress { return nil; }
- (NSString *)addressString { return nil; }
@end

@interface IOBluetoothHostController : NSObject @end
@implementation IOBluetoothHostController
+ (IOBluetoothHostController *)defaultController { return nil; }   /* no Bluetooth */
@end
NSString *const CBCentralManagerOptionShowPowerAlertKey = @"kCBInitOptionShowPowerAlert";

/* ======================================================================= SpriteKit: SKKeyframeSequence */
/* interpolation: linear 1, spline 2 (cubic Hermite, finite-difference slopes), step 3; repeat: clamp 1, loop 2.
 * Values that are not numbers are stepped. */
@interface SKKeyframeSequence : NSObject <NSCopying>
@property NSInteger interpolationMode, repeatMode;
@end
@implementation SKKeyframeSequence { NSMutableArray *_v, *_t; }
@synthesize interpolationMode, repeatMode;
- (instancetype)initWithKeyframeValues:(NSArray *)v times:(NSArray *)t {
    if (!(self = [super init])) return nil;
    _v = [v mutableCopy] ?: [NSMutableArray new]; _t = [t mutableCopy] ?: [NSMutableArray new];
    interpolationMode = 1; repeatMode = 1;
    return self;
}
- (instancetype)initWithCapacity:(NSUInteger)n { return [self initWithKeyframeValues:@[] times:@[]]; }
- (instancetype)init { return [self initWithCapacity:0]; }
- (void)dealloc { [_v release]; [_t release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z {
    SKKeyframeSequence *c = [[SKKeyframeSequence alloc] initWithKeyframeValues:_v times:_t];
    c.interpolationMode = interpolationMode; c.repeatMode = repeatMode;
    return c;
}
- (NSUInteger)count { return MIN(_v.count, _t.count); }
- (void)addKeyframeValue:(id)v time:(CGFloat)t { [_v addObject:v]; [_t addObject:@(t)]; }
- (void)removeLastKeyframe { if (self.count) { [_v removeLastObject]; [_t removeLastObject]; } }
- (void)removeKeyframeAtIndex:(NSUInteger)i { [_v removeObjectAtIndex:i]; [_t removeObjectAtIndex:i]; }
- (void)setKeyframeValue:(id)v forIndex:(NSUInteger)i { _v[i] = v; }
- (void)setKeyframeTime:(CGFloat)t forIndex:(NSUInteger)i { _t[i] = @(t); }
- (void)setKeyframeValue:(id)v time:(CGFloat)t forIndex:(NSUInteger)i { _v[i] = v; _t[i] = @(t); }
- (id)getKeyframeValueForIndex:(NSUInteger)i { return _v[i]; }
- (CGFloat)getKeyframeTimeForIndex:(NSUInteger)i { return [_t[i] doubleValue]; }
- (id)sampleAtTime:(CGFloat)x {
    NSUInteger n = self.count;
    if (!n) return nil;
    double t0 = [_t[0] doubleValue], tn = [_t[n - 1] doubleValue];
    if (repeatMode == 2 && tn > t0) { x = fmod(x - t0, tn - t0); if (x < 0) x += tn - t0; x += t0; }
    if (x <= t0) return _v[0];
    if (x >= tn) return _v[n - 1];
    NSUInteger k = 0;
    while (k + 2 < n && [_t[k + 1] doubleValue] <= x) k++;
    double ta = [_t[k] doubleValue], tb = [_t[k + 1] doubleValue];
    if (interpolationMode == 3 || ![_v[k] isKindOfClass:[NSNumber class]] || ![_v[k + 1] isKindOfClass:[NSNumber class]]) return _v[k];
    double a = [_v[k] doubleValue], b = [_v[k + 1] doubleValue], u = tb > ta ? (x - ta) / (tb - ta) : 0;
    if (interpolationMode != 2) return @(a + (b - a) * u);
    /* slopes at a and b from their neighbours, scaled to this interval */
    double (^val)(NSUInteger) = ^double(NSUInteger i) { return [_v[i] doubleValue]; };
    double (^tim)(NSUInteger) = ^double(NSUInteger i) { return [_t[i] doubleValue]; };
    NSUInteger p = k ? k - 1 : k, q = k + 2 < n ? k + 2 : k + 1;
    double ma = tim(k + 1) > tim(p) ? (val(k + 1) - val(p)) / (tim(k + 1) - tim(p)) * (tb - ta) : 0;
    double mb = tim(q) > tim(k) ? (val(q) - val(k)) / (tim(q) - tim(k)) * (tb - ta) : 0;
    double u2 = u * u, u3 = u2 * u;
    return @((2 * u3 - 3 * u2 + 1) * a + (u3 - 2 * u2 + u) * ma + (-2 * u3 + 3 * u2) * b + (u3 - u2) * mb);
}
@end

/* ======================================================================= Intents */
/* the base classes of the intents Xcode generates for widget configurations; nothing here runs them */
@interface INIntent : NSObject <NSCopying, NSSecureCoding> @end
@implementation INIntent
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)c { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)c { }
- (id)copyWithZone:(NSZone *)z { return [[[self class] alloc] init]; }
- (NSString *)identifier { return nil; }
- (NSString *)intentDescription { return nil; }
@end
@interface INIntentResponse : NSObject <NSCopying, NSSecureCoding> @end
@implementation INIntentResponse
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)c { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)c { }
- (id)copyWithZone:(NSZone *)z { return [[[self class] alloc] init]; }
- (id)userActivity { return nil; }
@end
@interface INObject : NSObject <NSCopying> @property (readonly, copy) NSString *identifier, *displayString; @end
@implementation INObject
- (instancetype)initWithIdentifier:(NSString *)i displayString:(NSString *)d { if ((self = [super init])) { _identifier = [i copy]; _displayString = [d copy]; } return self; }
- (void)dealloc { [_identifier release]; [_displayString release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
@end
@interface INObjectCollection : NSObject @property (readonly, copy) NSArray *allItems; @end
@implementation INObjectCollection
- (instancetype)initWithItems:(NSArray *)i { if ((self = [super init])) _allItems = [i copy]; return self; }
- (void)dealloc { [_allItems release]; [super dealloc]; }
@end
@interface INExtension : NSObject @end
@implementation INExtension
- (id)handlerForIntent:(id)i { return self; }
@end
@interface INIntentResolutionResult : NSObject @end
@implementation INIntentResolutionResult
+ (instancetype)needsValue { return [[self new] autorelease]; }
+ (instancetype)notRequired { return [[self new] autorelease]; }
+ (instancetype)unsupported { return [[self new] autorelease]; }
@end
@interface INEnumResolutionResult : INIntentResolutionResult @end
@implementation INEnumResolutionResult + (instancetype)successWithResolvedValue:(NSInteger)v { return [[self new] autorelease]; } @end
@interface INObjectResolutionResult : INIntentResolutionResult @end
@implementation INObjectResolutionResult + (instancetype)successWithResolvedObject:(id)o { return [[self new] autorelease]; } @end

/* ======================================================================= AVFoundation: AVAudioPlayer, on NSSound (WAV) */
#import <AppKit/AppKit.h>
#import <objc/message.h>
NSString *const AVFileTypeWAVE = @"com.microsoft.waveform-audio", *const AVFileTypeMPEGLayer3 = @"public.mp3", *const AVFileTypeAppleM4A = @"com.apple.m4a-audio";
@interface AVAudioPlayer : NSObject { NSSound *_sound; id _delegate; NSInteger _loops; float _rate; }
@property(assign) id delegate; @property NSInteger numberOfLoops; @property float volume, rate; @property BOOL enableRate; @property NSTimeInterval currentTime; @property(readonly) NSTimeInterval duration;
@end
@implementation AVAudioPlayer
@synthesize delegate = _delegate, rate = _rate;
- (instancetype)initWithData:(NSData *)d fileTypeHint:(NSString *)h error:(NSError **)e {
    self = [super init]; _sound = [[NSSound alloc] initWithData:d]; _rate = 1;
    if (!_sound) { if (e) *e = [NSError errorWithDomain:NSOSStatusErrorDomain code:1954115647 /* 'typ?' */ userInfo:nil]; [self release]; return nil; }
    _sound.delegate = (id)self; return self;
}
- (instancetype)initWithData:(NSData *)d error:(NSError **)e { return [self initWithData:d fileTypeHint:nil error:e]; }
- (instancetype)initWithContentsOfURL:(NSURL *)u fileTypeHint:(NSString *)h error:(NSError **)e { return [self initWithData:[NSData dataWithContentsOfURL:u] ?: [NSData data] fileTypeHint:h error:e]; }
- (instancetype)initWithContentsOfURL:(NSURL *)u error:(NSError **)e { return [self initWithContentsOfURL:u fileTypeHint:nil error:e]; }
- (void)dealloc { _sound.delegate = nil; [_sound stop]; [_sound release]; [super dealloc]; }
- (BOOL)prepareToPlay { return YES; }
- (BOOL)play { return _sound.isPlaying || [_sound play]; }
- (BOOL)playAtTime:(NSTimeInterval)t { return [self play]; }
- (void)pause { [_sound pause]; }
- (void)stop { [_sound pause]; }   /* (keeps its place, as Apple's does) */
- (BOOL)isPlaying { return _sound.isPlaying; }
- (NSInteger)numberOfLoops { return _loops; }
- (void)setNumberOfLoops:(NSInteger)n { _loops = n; _sound.loops = n != 0; }   /* ponytail: any number of times is for ever */
- (float)volume { return _sound.volume; } - (void)setVolume:(float)v { _sound.volume = v; } - (void)setVolume:(float)v fadeDuration:(NSTimeInterval)d { _sound.volume = v; }
- (BOOL)enableRate { return NO; } - (void)setEnableRate:(BOOL)b {}
- (NSTimeInterval)currentTime { return _sound.currentTime; } - (void)setCurrentTime:(NSTimeInterval)t { _sound.currentTime = t; }
- (NSTimeInterval)duration { return _sound.duration; }
- (void)sound:(NSSound *)s didFinishPlaying:(BOOL)ok { if ([_delegate respondsToSelector:@selector(audioPlayerDidFinishPlaying:successfully:)]) ((void (*)(id, SEL, id, BOOL))objc_msgSend)(_delegate, @selector(audioPlayerDidFinishPlaying:successfully:), self, ok); }
@end

/* ======================================================================= LocalAuthentication: no finger, face or password can be asked for */
NSString *const LAErrorDomain = @"com.apple.LocalAuthentication";
@interface LAContext : NSObject @property (copy) NSString *localizedFallbackTitle, *localizedCancelTitle, *localizedReason; @property BOOL interactionNotAllowed; @property NSTimeInterval touchIDAuthenticationAllowableReuseDuration; @end
@implementation LAContext
@synthesize localizedFallbackTitle, localizedCancelTitle, localizedReason, interactionNotAllowed, touchIDAuthenticationAllowableReuseDuration;
- (void)dealloc { self.localizedFallbackTitle = self.localizedCancelTitle = self.localizedReason = nil; [super dealloc]; }
- (NSError *)_no { return [NSError errorWithDomain:LAErrorDomain code:-6 /* LAErrorBiometryNotAvailable */ userInfo:nil]; }
- (BOOL)canEvaluatePolicy:(NSInteger)p error:(NSError **)e { if (e) *e = [self _no]; return NO; }
- (void)evaluatePolicy:(NSInteger)p localizedReason:(NSString *)r reply:(void (^)(BOOL, NSError *))h { NSError *e = [self _no]; dispatch_async(dispatch_get_global_queue(0, 0), ^{ h(NO, e); }); }
- (NSInteger)biometryType { return 0; } - (NSData *)evaluatedPolicyDomainState { return nil; } - (void)invalidate {}
@end
