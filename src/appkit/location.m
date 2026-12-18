/* location.m — CoreLocation: the host's location (PROC_LOCATION: SCION_LOCATION, or GeoClue on Linux). An app is
 * authorized when the host has a location service; updates are polled from it once a second, and the delegate hears
 * on the main queue. Geocoding only when SCION_GEOCODER is set (see below), no regions, beacons or visits; no heading (no compass: headingAvailable is NO, heading is nil,
 * and nothing is delivered). */
#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#include <math.h>
#include <stdlib.h>
#include <strings.h>
#include "../hostcalls.h"
int64_t _scion_location(struct dlocation *l, int timeout_ms);

const CLLocationAccuracy kCLLocationAccuracyBestForNavigation = -2, kCLLocationAccuracyBest = -1, kCLLocationAccuracyNearestTenMeters = 10,
    kCLLocationAccuracyHundredMeters = 100, kCLLocationAccuracyKilometer = 1000, kCLLocationAccuracyThreeKilometers = 3000,
    kCLLocationAccuracyReduced = 3000;
const CLLocationDistance kCLDistanceFilterNone = -1;
const CLLocationDegrees kCLHeadingFilterNone = -1;
const CLLocationCoordinate2D kCLLocationCoordinate2DInvalid = {-180, -180};
NSString *const kCLErrorDomain = @"kCLErrorDomain";
CLLocationCoordinate2D CLLocationCoordinate2DMake(CLLocationDegrees lat, CLLocationDegrees lon) { CLLocationCoordinate2D c = {lat, lon}; return c; }
BOOL CLLocationCoordinate2DIsValid(CLLocationCoordinate2D c) { return fabs(c.latitude) <= 90 && fabs(c.longitude) <= 180; }

/* ======================================================================= CLLocation */
@implementation CLLocation {
    CLLocationCoordinate2D _c; CLLocationDistance _alt; CLLocationAccuracy _hacc, _vacc; CLLocationDirection _course;
    CLLocationSpeed _speed; NSDate *_time;
}
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c altitude:(CLLocationDistance)alt horizontalAccuracy:(CLLocationAccuracy)h
                  verticalAccuracy:(CLLocationAccuracy)v course:(CLLocationDirection)course speed:(CLLocationSpeed)speed timestamp:(NSDate *)t {
    if (!(self = [super init])) return nil;
    _c = c; _alt = alt; _hacc = h; _vacc = v; _course = course; _speed = speed; _time = [t copy];
    return self;
}
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c altitude:(CLLocationDistance)alt horizontalAccuracy:(CLLocationAccuracy)h
                  verticalAccuracy:(CLLocationAccuracy)v timestamp:(NSDate *)t {
    return [self initWithCoordinate:c altitude:alt horizontalAccuracy:h verticalAccuracy:v course:-1 speed:-1 timestamp:t];
}
- (instancetype)initWithLatitude:(CLLocationDegrees)lat longitude:(CLLocationDegrees)lon {
    return [self initWithCoordinate:CLLocationCoordinate2DMake(lat, lon) altitude:0 horizontalAccuracy:0 verticalAccuracy:-1 timestamp:[NSDate date]];
}
- (instancetype)init { return [self initWithLatitude:0 longitude:0]; }
- (void)dealloc { [_time release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)k {
    [k encodeDouble:_c.latitude forKey:@"kCLLocationCodingKeyCoordinateLatitude"]; [k encodeDouble:_c.longitude forKey:@"kCLLocationCodingKeyCoordinateLongitude"];
    [k encodeDouble:_alt forKey:@"kCLLocationCodingKeyAltitude"]; [k encodeDouble:_hacc forKey:@"kCLLocationCodingKeyHorizontalAccuracy"];
    [k encodeDouble:_vacc forKey:@"kCLLocationCodingKeyVerticalAccuracy"]; [k encodeDouble:_course forKey:@"kCLLocationCodingKeyCourse"];
    [k encodeDouble:_speed forKey:@"kCLLocationCodingKeySpeed"]; [k encodeObject:_time forKey:@"kCLLocationCodingKeyTimestamp"];
}
- (instancetype)initWithCoder:(NSCoder *)k {
    return [self initWithCoordinate:CLLocationCoordinate2DMake([k decodeDoubleForKey:@"kCLLocationCodingKeyCoordinateLatitude"], [k decodeDoubleForKey:@"kCLLocationCodingKeyCoordinateLongitude"])
                           altitude:[k decodeDoubleForKey:@"kCLLocationCodingKeyAltitude"] horizontalAccuracy:[k decodeDoubleForKey:@"kCLLocationCodingKeyHorizontalAccuracy"]
                   verticalAccuracy:[k decodeDoubleForKey:@"kCLLocationCodingKeyVerticalAccuracy"] course:[k decodeDoubleForKey:@"kCLLocationCodingKeyCourse"]
                              speed:[k decodeDoubleForKey:@"kCLLocationCodingKeySpeed"] timestamp:[k decodeObjectForKey:@"kCLLocationCodingKeyTimestamp"] ?: [NSDate date]];
}
- (CLLocationCoordinate2D)coordinate { return _c; }
- (CLLocationDistance)altitude { return _alt; }
- (CLLocationAccuracy)horizontalAccuracy { return _hacc; }
- (CLLocationAccuracy)verticalAccuracy { return _vacc; }
- (CLLocationDirection)course { return _course; }
- (CLLocationSpeed)speed { return _speed; }
- (NSDate *)timestamp { return _time; }
/* along the surface of a sphere of the Earth's mean radius (haversine) */
- (CLLocationDistance)distanceFromLocation:(CLLocation *)o {
    double r = M_PI / 180, la1 = _c.latitude * r, la2 = o.coordinate.latitude * r, dla = la2 - la1, dlo = (o.coordinate.longitude - _c.longitude) * r;
    double h = sin(dla / 2) * sin(dla / 2) + cos(la1) * cos(la2) * sin(dlo / 2) * sin(dlo / 2);
    return 2 * 6371008.8 * asin(fmin(1, sqrt(h)));
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%+.8f,%+.8f> +/- %.2fm (speed %.2f mps / course %.2f) @ %@", _c.latitude, _c.longitude, _hacc, _speed, _course, _time];
}
@end

/* ======================================================================= CLHeading */
/* a type for the delegate's signature: a desktop has no compass, so none is ever made */
@implementation CLHeading
- (CLLocationDirection)magneticHeading { return -1; }
- (CLLocationDirection)trueHeading { return -1; }
- (CLLocationDirection)headingAccuracy { return -1; }
- (CLHeadingComponentValue)x { return 0; }
- (CLHeadingComponentValue)y { return 0; }
- (CLHeadingComponentValue)z { return 0; }
- (NSDate *)timestamp { return [NSDate dateWithTimeIntervalSince1970:0]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)k { }
- (instancetype)initWithCoder:(NSCoder *)k { return [super init]; }
@end

/* ======================================================================= CLLocationManager */
static CLLocation *host_location(int timeout_ms, int64_t *err) {
    struct dlocation l;
    *err = _scion_location(&l, timeout_ms);
    if (*err) return nil;
    return [[[CLLocation alloc] initWithCoordinate:CLLocationCoordinate2DMake(l.lat, l.lon) altitude:l.alt horizontalAccuracy:l.hacc
                                  verticalAccuracy:l.vacc course:l.course speed:l.speed timestamp:[NSDate dateWithTimeIntervalSince1970:l.time_ms / 1000.0]] autorelease];
}
/* a location service there? Asked once (no wait for a fix) */
static CLAuthorizationStatus host_status(void) {
    static int s = -1;
    if (s < 0) { int64_t e; host_location(0, &e); s = e == -D_EACCES ? kCLAuthorizationStatusDenied : kCLAuthorizationStatusAuthorizedAlways; }
    return (CLAuthorizationStatus)s;
}

@implementation CLLocationManager {
    id _delegate;   /* not retained */
    CLLocation *_last;
    CLLocationAccuracy _accuracy; CLLocationDistance _filter;
    CLLocationDegrees _headingFilter; CLDeviceOrientation _headingOrientation;
    unsigned _generation;   /* bumped by stop: a running update loop sees it and ends */
    BOOL _updating;
}
+ (BOOL)locationServicesEnabled { return host_status() != kCLAuthorizationStatusDenied; }
+ (CLAuthorizationStatus)authorizationStatus { return host_status(); }
+ (BOOL)headingAvailable { return NO; }
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _accuracy = kCLLocationAccuracyBest; _filter = kCLDistanceFilterNone;
    [self retain];
    dispatch_async(dispatch_get_main_queue(), ^{ [self _mwAuthorizationChanged]; [self release]; });   /* as on a Mac: once, after creation */
    return self;
}
- (void)dealloc { [_last release]; [super dealloc]; }
- (id)delegate { return _delegate; }
- (void)setDelegate:(id)d { _delegate = d; }
- (CLAuthorizationStatus)authorizationStatus { return host_status(); }
- (CLAccuracyAuthorization)accuracyAuthorization { return CLAccuracyAuthorizationFullAccuracy; }
- (CLLocationAccuracy)desiredAccuracy { return _accuracy; }
- (void)setDesiredAccuracy:(CLLocationAccuracy)a { _accuracy = a; }
- (CLLocationDistance)distanceFilter { return _filter; }
- (void)setDistanceFilter:(CLLocationDistance)f { _filter = f; }
- (CLLocation *)location { @synchronized(self) { return [[_last retain] autorelease]; } }
- (void)requestWhenInUseAuthorization { [self retain]; dispatch_async(dispatch_get_main_queue(), ^{ [self _mwAuthorizationChanged]; [self release]; }); }
- (void)requestAlwaysAuthorization { [self requestWhenInUseAuthorization]; }
- (void)_mwAuthorizationChanged {
    id d = _delegate;
    if ([d respondsToSelector:@selector(locationManagerDidChangeAuthorization:)]) [d locationManagerDidChangeAuthorization:self];
    else if ([d respondsToSelector:@selector(locationManager:didChangeAuthorizationStatus:)]) [d locationManager:self didChangeAuthorizationStatus:host_status()];
}
/* on the main queue: a new location (kept, and told unless it moved less than the distance filter), or an error */
- (void)_mwDeliver:(CLLocation *)l error:(int64_t)e force:(BOOL)force {
    id d = _delegate;
    if (l) {
        CLLocation *prev = self.location;
        @synchronized(self) { [_last release]; _last = [l retain]; }
        if (!force && prev && _filter > 0 && [l distanceFromLocation:prev] < _filter) return;
        if ([d respondsToSelector:@selector(locationManager:didUpdateLocations:)]) [d locationManager:self didUpdateLocations:@[l]];
    } else if ([d respondsToSelector:@selector(locationManager:didFailWithError:)])
        [d locationManager:self didFailWithError:[NSError errorWithDomain:kCLErrorDomain code:e == -D_EACCES ? kCLErrorDenied : kCLErrorLocationUnknown userInfo:nil]];
}
- (void)requestLocation {
    [self retain];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        int64_t e; CLLocation *l = [host_location(10000, &e) retain];
        dispatch_async(dispatch_get_main_queue(), ^{ [self _mwDeliver:l error:e force:YES]; [l release]; [self release]; });
    });
}
- (void)startUpdatingLocation {
    unsigned gen;
    @synchronized(self) { if (_updating) return; _updating = YES; gen = _generation; }
    [self retain];
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        for (BOOL first = YES;; first = NO) {
            @synchronized(self) { if (_generation != gen) break; }
            int64_t e; CLLocation *l = [host_location(10000, &e) retain];
            BOOL report = l || first || e == -D_EACCES;   /* "unknown" is told once, as on a Mac it can be ignored */
            if (report) dispatch_async(dispatch_get_main_queue(), ^{
                BOOL live; @synchronized(self) { live = _generation == gen; }
                if (live) [self _mwDeliver:l error:e force:first];
                [l release];
            });
            else [l release];
            if (e == -D_EACCES) break;
            [NSThread sleepForTimeInterval:1];
        }
        @synchronized(self) { if (_generation == gen) _updating = NO; }
        [self release];
    });
}
- (void)stopUpdatingLocation { @synchronized(self) { _generation++; _updating = NO; } }
- (CLLocationDegrees)headingFilter { return _headingFilter ?: 1; }
- (void)setHeadingFilter:(CLLocationDegrees)f { _headingFilter = f; }
- (CLDeviceOrientation)headingOrientation { return _headingOrientation ?: CLDeviceOrientationPortrait; }
- (void)setHeadingOrientation:(CLDeviceOrientation)o { _headingOrientation = o; }
- (CLHeading *)heading { return nil; }
- (void)startUpdatingHeading { }
- (void)stopUpdatingHeading { }
- (void)dismissHeadingCalibrationDisplay { }
- (void)startMonitoringSignificantLocationChanges { [self startUpdatingLocation]; }
- (void)stopMonitoringSignificantLocationChanges { [self stopUpdatingLocation]; }
@end

/* ======================================================================= CLGeocoder, CLPlacemark */
/* SCION_GEOCODER decides: unset or "off", every request ends with "no result" (an address or a place is the user's data, and
 * it is not sent anywhere unasked); "nominatim", the public OpenStreetMap server; an http(s) URL, a Nominatim-compatible
 * server (one's own, or Photon's). At most one request a second (Nominatim's usage policy), with an identifying User-Agent. */
static NSString *geocoder_base(void) {
    const char *e = getenv("SCION_GEOCODER");
    if (!e || !*e || !strcasecmp(e, "off")) return nil;
    if (!strcasecmp(e, "nominatim")) return @"https://nominatim.openstreetmap.org";
    NSString *b = [NSString stringWithUTF8String:e];
    NSURL *u = b ? [NSURL URLWithString:b] : nil;
    if (!u.host || !([u.scheme isEqualToString:@"https"] || [u.scheme isEqualToString:@"http"])) return nil;
    while ([b hasSuffix:@"/"]) b = [b substringToIndex:b.length - 1];
    return b;
}
/* how long to wait so that requests start a second apart */
static NSTimeInterval geocoder_delay(void) {
    static NSTimeInterval next = 0; static NSObject *lock;
    static dispatch_once_t once; dispatch_once(&once, ^{ lock = [NSObject new]; });
    @synchronized(lock) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate], at = next > now ? next : now;
        next = at + 1;
        return at - now;
    }
}

@implementation CLPlacemark {
    CLLocation *_loc; NSString *_name, *_thoroughfare, *_subThoroughfare, *_locality, *_subLocality, *_area, *_subArea, *_postal, *_country, *_iso;
}
static NSString *str(id v) { return [v isKindOfClass:[NSString class]] && [v length] ? v : nil; }
static NSString *first(NSDictionary *a, NSArray *keys) { for (NSString *k in keys) if (str(a[k])) return a[k]; return nil; }
/* from one Nominatim result (jsonv2 with addressdetails) */
- (instancetype)_mwInitWithResult:(NSDictionary *)r {
    if (!(self = [super init])) return nil;
    double lat = [r[@"lat"] doubleValue], lon = [r[@"lon"] doubleValue];
    _loc = [[CLLocation alloc] initWithLatitude:lat longitude:lon];
    NSDictionary *a = [r[@"address"] isKindOfClass:[NSDictionary class]] ? r[@"address"] : @{};
    _thoroughfare = [first(a, @[@"road", @"pedestrian", @"footway", @"path"]) copy];
    _subThoroughfare = [str(a[@"house_number"]) copy];
    _locality = [first(a, @[@"city", @"town", @"village", @"hamlet", @"municipality"]) copy];
    _subLocality = [first(a, @[@"suburb", @"neighbourhood", @"quarter", @"city_district"]) copy];
    _area = [first(a, @[@"state", @"region"]) copy];
    _subArea = [first(a, @[@"county", @"state_district", @"province"]) copy];
    _postal = [str(a[@"postcode"]) copy];
    _country = [str(a[@"country"]) copy];
    _iso = [[str(a[@"country_code"]) uppercaseString] copy];
    NSString *n = str(r[@"name"]);
    if (!n && _thoroughfare) n = _subThoroughfare ? [NSString stringWithFormat:@"%@ %@", _thoroughfare, _subThoroughfare] : _thoroughfare;
    if (!n) n = [[str(r[@"display_name"]) componentsSeparatedByString:@","] firstObject];
    _name = [n copy];
    return self;
}
- (void)dealloc { [_loc release]; [_name release]; [_thoroughfare release]; [_subThoroughfare release]; [_locality release]; [_subLocality release];
    [_area release]; [_subArea release]; [_postal release]; [_country release]; [_iso release]; [super dealloc]; }
- (id)copyWithZone:(NSZone *)z { return [self retain]; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)k { }
- (instancetype)initWithCoder:(NSCoder *)k { return [self init]; }
- (CLLocation *)location { return _loc; }
- (NSString *)name { return _name; }
- (NSString *)thoroughfare { return _thoroughfare; }
- (NSString *)subThoroughfare { return _subThoroughfare; }
- (NSString *)locality { return _locality; }
- (NSString *)subLocality { return _subLocality; }
- (NSString *)administrativeArea { return _area; }
- (NSString *)subAdministrativeArea { return _subArea; }
- (NSString *)postalCode { return _postal; }
- (NSString *)country { return _country; }
- (NSString *)ISOcountryCode { return _iso; }
@end

@implementation CLGeocoder {
    unsigned _generation;   /* bumped by cancelGeocode: the answer of an older request becomes "canceled" */
    int _pending;
}
- (void)_mwFinish:(CLGeocodeCompletionHandler)h placemarks:(NSArray *)p code:(CLError)code {
    dispatch_async(dispatch_get_main_queue(), ^{
        @synchronized(self) { _pending--; }
        h(p, p ? nil : [NSError errorWithDomain:kCLErrorDomain code:code userInfo:nil]);
        [h release]; [self release];
    });
}
/* path "/search" or "/reverse", with its query items; the answer is one result or a list of them */
- (void)_mwAsk:(NSString *)path items:(NSDictionary<NSString *, NSString *> *)items language:(NSString *)lang handler:(CLGeocodeCompletionHandler)h {
    h = [h copy]; [self retain];
    unsigned gen; @synchronized(self) { _pending++; gen = _generation; }
    NSString *base = geocoder_base();
    if (!base) { [self _mwFinish:h placemarks:nil code:kCLErrorGeocodeFoundNoResult]; return; }
    NSTimeInterval wait = geocoder_delay();
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        @autoreleasepool {
            if (wait > 0) [NSThread sleepForTimeInterval:wait];
            NSURLComponents *c = [NSURLComponents componentsWithString:[base stringByAppendingString:path]];
            NSMutableArray *q = [NSMutableArray array];
            for (NSString *k in items) [q addObject:[NSURLQueryItem queryItemWithName:k value:items[k]]];
            [q addObject:[NSURLQueryItem queryItemWithName:@"format" value:@"jsonv2"]];
            [q addObject:[NSURLQueryItem queryItemWithName:@"addressdetails" value:@"1"]];
            c.queryItems = q;
            NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:c.URL];
            r.timeoutInterval = 15;
            [r setValue:@"Scion (+https://github.com/inigo99/scion)" forHTTPHeaderField:@"User-Agent"];
            if (lang.length) [r setValue:lang forHTTPHeaderField:@"Accept-Language"];
            __block NSData *d = nil; __block NSError *err = nil; __block NSInteger status = 0;
            dispatch_semaphore_t sem = dispatch_semaphore_create(0);
            [[[NSURLSession sharedSession] dataTaskWithRequest:r completionHandler:^(NSData *data, NSURLResponse *resp, NSError *e) {
                d = [data retain]; err = [e retain]; status = [(NSHTTPURLResponse *)resp statusCode]; dispatch_semaphore_signal(sem);
            }] resume];
            dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
            NSMutableArray *out = nil; CLError code = kCLErrorGeocodeFoundNoResult;
            BOOL live; @synchronized(self) { live = _generation == gen; }
            if (!live) code = kCLErrorGeocodeCanceled;
            else if (err || status / 100 != 2) code = kCLErrorNetwork;
            else {
                id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
                NSArray *list = [j isKindOfClass:[NSArray class]] ? j : ([j isKindOfClass:[NSDictionary class]] && !j[@"error"] ? @[j] : @[]);
                for (id one in list) if ([one isKindOfClass:[NSDictionary class]]) {
                    CLPlacemark *p = [[[CLPlacemark alloc] _mwInitWithResult:one] autorelease];
                    if (p) { if (!out) out = [NSMutableArray array]; [out addObject:p]; }
                }
            }
            [d release]; [err release];
            [self _mwFinish:h placemarks:out code:code];
        }
    });
}
static NSString *lang_of(NSLocale *l) { return l.localeIdentifier ? [l.localeIdentifier stringByReplacingOccurrencesOfString:@"_" withString:@"-"] : [NSLocale preferredLanguages].firstObject; }
- (void)reverseGeocodeLocation:(CLLocation *)l preferredLocale:(NSLocale *)loc completionHandler:(CLGeocodeCompletionHandler)h {
    [self _mwAsk:@"/reverse" items:@{@"lat": [NSString stringWithFormat:@"%.7f", l.coordinate.latitude], @"lon": [NSString stringWithFormat:@"%.7f", l.coordinate.longitude]}
        language:lang_of(loc) handler:h];
}
- (void)reverseGeocodeLocation:(CLLocation *)l completionHandler:(CLGeocodeCompletionHandler)h { [self reverseGeocodeLocation:l preferredLocale:nil completionHandler:h]; }
- (void)geocodeAddressString:(NSString *)s completionHandler:(CLGeocodeCompletionHandler)h {
    [self _mwAsk:@"/search" items:@{@"q": s ?: @"", @"limit": @"5"} language:lang_of(nil) handler:h];
}
- (void)cancelGeocode { @synchronized(self) { _generation++; } }
- (BOOL)isGeocoding { @synchronized(self) { return _pending > 0; } }
@end
