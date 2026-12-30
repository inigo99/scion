/* IOKit: the I/O Registry holds no services here (no SMC, no accelerators, no Bluetooth controller), so lookups
 * find nothing and opening fails as on a machine without that hardware. The one entry is the computer itself
 * (IOPlatformExpertDevice), where programs read the model and an identifier of the machine. Power sources are real: the host's
 * battery and mains state (PROC_STATS) in IOPowerSources' dictionaries. */
#import <Foundation/Foundation.h>
#include "../hostcalls.h"
int64_t _scion_stats(struct dstats *s);

typedef uint32_t io_object_t;
enum { kIOReturnSuccess = 0, kIOReturnUnsupported = (int)0xe00002c7, kIOReturnNotFound = (int)0xe00002f0 };
const uint32_t kIOMasterPortDefault = 0, kIOMainPortDefault = 0;
kern_return_t IOMasterPort(mach_port_t boot, mach_port_t *p) { *p = 0; return KERN_SUCCESS; }
kern_return_t IOMainPort(mach_port_t boot, mach_port_t *p) { *p = 0; return KERN_SUCCESS; }

CFMutableDictionaryRef IOServiceMatching(const char *name) {
    return (CFMutableDictionaryRef)[@{ @"IOProviderClass": @(name ?: "") } mutableCopy];
}
CFMutableDictionaryRef IOServiceNameMatching(const char *name) {
    return (CFMutableDictionaryRef)[@{ @"IONameMatch": @(name ?: "") } mutableCopy];
}
/* the matching dictionary is consumed */
enum { PLATFORM = 1 };
static NSDictionary *platform(void) {
    uint8_t u[16]; char model[64]; size_t n = sizeof model; struct timespec none = {0, 0}; gethostuuid(u, &none);
    if (sysctlbyname("hw.model", model, &n, NULL, 0)) return @{};
    return @{@"IOPlatformUUID": [[[[NSUUID alloc] initWithUUIDBytes:u] autorelease] UUIDString], @"model": [NSData dataWithBytes:model length:strlen(model) + 1], @"manufacturer": [NSData dataWithBytes:"Scion" length:6], @"IOClass": @"IOPlatformExpertDevice"};
}
io_object_t IOServiceGetMatchingService(uint32_t port, CFDictionaryRef m) { BOOL own = [[(NSDictionary *)m objectForKey:@"IOProviderClass"] isEqual:@"IOPlatformExpertDevice"]; if (m) CFRelease(m); return own ? PLATFORM : 0; }
int IOServiceGetMatchingServices(uint32_t port, CFDictionaryRef m, io_object_t *it) { if (m) CFRelease(m); *it = 0; return kIOReturnSuccess; }
io_object_t IOIteratorNext(io_object_t it) { return 0; }
int IOObjectRelease(io_object_t o) { return kIOReturnSuccess; }
int IOObjectRetain(io_object_t o) { return kIOReturnSuccess; }
int IOServiceOpen(io_object_t s, uint32_t task, uint32_t type, io_object_t *c) { *c = 0; return kIOReturnNotFound; }
int IOServiceClose(io_object_t c) { return kIOReturnSuccess; }
int IOConnectCallStructMethod(io_object_t c, uint32_t sel, const void *in, size_t inn, void *out, size_t *outn) { return kIOReturnUnsupported; }
int IORegistryEntryCreateCFProperties(io_object_t e, CFMutableDictionaryRef *p, CFAllocatorRef a, uint32_t opt) { *p = e == PLATFORM ? (CFMutableDictionaryRef)[platform() mutableCopy] : NULL; return *p ? kIOReturnSuccess : kIOReturnNotFound; }
io_object_t IORegistryEntryFromPath(uint32_t port, const char *path) { return path && !strncmp(path, "IOService:/", 11) && !path[11] ? PLATFORM : 0; }
CFTypeRef IORegistryEntryCreateCFProperty(io_object_t e, CFStringRef key, CFAllocatorRef a, uint32_t opt) { return e == PLATFORM ? (CFTypeRef)[[platform() objectForKey:(NSString *)key] retain] : NULL; }
CFMutableDictionaryRef IOBSDNameMatching(uint32_t port, uint32_t opt, const char *name) { return (CFMutableDictionaryRef)[@{ @"BSD Name": @(name ?: "") } mutableCopy]; }
unsigned char IOIteratorIsValid(io_object_t it) { return 1; } void IOIteratorReset(io_object_t it) {} unsigned char IOObjectIsEqualTo(io_object_t a, io_object_t b) { return a == b; } uint32_t IOObjectGetRetainCount(io_object_t o) { return 1; }
unsigned char IOObjectConformsTo(io_object_t o, const char *c) { return o == PLATFORM && c && (!strcmp(c, "IOPlatformExpertDevice") || !strcmp(c, "IOService") || !strcmp(c, "IORegistryEntry")); }
int IOObjectGetClass(io_object_t o, char *name) { if (o != PLATFORM) return kIOReturnNotFound; strcpy(name, "IOPlatformExpertDevice"); return kIOReturnSuccess; }
int IORegistryEntryGetName(io_object_t e, char *name) { if (e != PLATFORM) return kIOReturnNotFound; size_t n = 128; return sysctlbyname("hw.model", name, &n, NULL, 0) ? kIOReturnNotFound : kIOReturnSuccess; }
int IORegistryEntryGetRegistryEntryID(io_object_t e, uint64_t *id) { *id = e; return e ? kIOReturnSuccess : kIOReturnNotFound; }
int IORegistryEntryGetParentEntry(io_object_t e, const char *plane, io_object_t *p) { *p = 0; return kIOReturnNotFound; } int IORegistryEntryGetChildEntry(io_object_t e, const char *plane, io_object_t *p) { *p = 0; return kIOReturnNotFound; }
int IORegistryEntryGetParentIterator(io_object_t e, const char *plane, io_object_t *it) { *it = 0; return kIOReturnSuccess; } int IORegistryEntryGetChildIterator(io_object_t e, const char *plane, io_object_t *it) { *it = 0; return kIOReturnSuccess; }
int IOCreatePlugInInterfaceForService(io_object_t s, CFTypeRef type, CFTypeRef face, void ***out, int32_t *score) { *out = NULL; return kIOReturnUnsupported; } int IODestroyPlugInInterface(void **p) { return kIOReturnSuccess; }
int IOPMCopyAssertionsStatus(CFDictionaryRef *d) { *d = (CFDictionaryRef)[[NSDictionary alloc] init]; return kIOReturnSuccess; }
CFDictionaryRef IOPSCopyExternalPowerAdapterDetails(void) { return NULL; }   /* "no adapter, or nothing is known of it" */
/* what apps that read sensors find in Apple's private libraries: no sensors and no channels, as on a virtual machine */
CFTypeRef IOHIDEventSystemClientCreate(CFAllocatorRef a) { return NULL; } int IOHIDEventSystemClientSetMatching(CFTypeRef c, CFDictionaryRef m) { return 0; } CFArrayRef IOHIDEventSystemClientCopyServices(CFTypeRef c) { return NULL; }
CFTypeRef IOHIDServiceClientCopyProperty(CFTypeRef s, CFStringRef k) { return NULL; } CFTypeRef IOHIDServiceClientCopyEvent(CFTypeRef s, int64_t type, int32_t opt, int64_t t) { return NULL; } double IOHIDEventGetFloatValue(CFTypeRef e, int32_t field) { return 0; }
CFDictionaryRef IOReportCopyChannelsInGroup(CFStringRef g, CFStringRef s, uint64_t a, uint64_t b, uint64_t c) { return NULL; } void IOReportMergeChannels(CFDictionaryRef a, CFDictionaryRef b, CFTypeRef n) {}
CFTypeRef IOReportCreateSubscription(void *a, CFMutableDictionaryRef c, CFMutableDictionaryRef *d, uint64_t id, CFTypeRef o) { if (d) *d = NULL; return NULL; } CFDictionaryRef IOReportCreateSamples(CFTypeRef s, CFMutableDictionaryRef c, CFTypeRef o) { return NULL; } CFDictionaryRef IOReportCreateSamplesDelta(CFDictionaryRef a, CFDictionaryRef b, CFTypeRef o) { return NULL; }
CFStringRef IOReportChannelGetGroup(CFDictionaryRef c) { return NULL; } CFStringRef IOReportChannelGetSubGroup(CFDictionaryRef c) { return NULL; } CFStringRef IOReportChannelGetChannelName(CFDictionaryRef c) { return NULL; } CFStringRef IOReportChannelGetUnitLabel(CFDictionaryRef c) { return NULL; }
int IOReportStateGetCount(CFDictionaryRef c) { return 0; } CFStringRef IOReportStateGetNameForIndex(CFDictionaryRef c, int i) { return NULL; } int64_t IOReportStateGetResidency(CFDictionaryRef c, int i) { return 0; } int64_t IOReportSimpleGetIntegerValue(CFDictionaryRef c, int i) { return 0; }
int IOPMCopyCPUPowerStatus(CFDictionaryRef *d) { *d = NULL; return kIOReturnNotFound; }
int IOPMGetThermalWarningLevel(uint32_t *level) { return kIOReturnNotFound; }   /* "not published" */

/* IOPowerSources: the info blob is the list of sources itself, each source its description */
CFTypeRef IOPSCopyPowerSourcesInfo(void) {
    struct dstats s; memset(&s, 0, sizeof s);
    _scion_stats(&s);
    NSMutableArray *a = [NSMutableArray array];
    if (s.bat_percent >= 0)
        [a addObject:@{ @"Name": @"InternalBattery-0", @"Type": @"InternalBattery", @"Transport Type": @"Internal",
                        @"Is Present": @YES, @"Current Capacity": @(s.bat_percent), @"Max Capacity": @100,
                        @"Is Charging": @(s.bat_charging != 0), @"Is Charged": @(s.bat_ac && s.bat_percent >= 100),
                        @"Power Source State": s.bat_ac ? @"AC Power" : @"Battery Power",
                        @"Time to Empty": @(s.bat_ac || s.bat_minutes < 0 ? -1 : s.bat_minutes), @"Time to Full Charge": @-1,
                        @"BatteryHealth": @"Good" }];
    return (CFTypeRef)[a copy];
}
CFArrayRef IOPSCopyPowerSourcesList(CFTypeRef blob) { return blob ? (CFArrayRef)CFRetain(blob) : NULL; }
CFDictionaryRef IOPSGetPowerSourceDescription(CFTypeRef blob, CFTypeRef ps) { return (CFDictionaryRef)ps; }
int IOPSGetBatteryWarningLevel(void) { return 1; }   /* kIOPSLowBatteryWarningNone: the host gives its own */
CFStringRef IOPSGetProvidingPowerSourceType(CFTypeRef blob) {
    struct dstats s; memset(&s, 0, sizeof s);
    _scion_stats(&s);
    return (CFStringRef)(s.bat_percent < 0 || s.bat_ac ? @"AC Power" : @"Battery Power");
}

/* the Swift overlay (libswiftIOKit): kIOReturnNotPrivileged as an Int32 getter (no arguments, so the C convention) */
int32_t mw_kIOReturnNotPrivileged(void) __asm__("_$s5IOKit22kIOReturnNotPrivilegeds5Int32Vvg");
int32_t mw_kIOReturnNotPrivileged(void) { return (int32_t)0xe00002c1; }

int32_t mw_kIOReturnBadArgument(void) __asm__("_$s5IOKit20kIOReturnBadArguments5Int32Vvg");
int32_t mw_kIOReturnBadArgument(void) { return (int32_t)0xe00002c2; }
int32_t mw_kIOReturnNotFound(void) __asm__("_$s5IOKit17kIOReturnNotFounds5Int32Vvg");
int32_t mw_kIOReturnNotFound(void) { return kIOReturnNotFound; }

/* ======================================================================= IOSurface (its property keys and limits)
 * ponytail: there are no surfaces yet (IOSurfaceCreate and the rest), only what apps ask before making one: Telegram rounds
 * its frame sizes with these at launch.
 * The keys are the strings IOSurface's own are; rows align to 64 bytes, as on Apple Silicon (a multiple of Intel's 16). */
typedef const struct __CFString *CFStringRef_;
NSString *const kIOSurfaceAllocSize = @"IOSurfaceAllocSize", *const kIOSurfaceWidth = @"IOSurfaceWidth",
    *const kIOSurfaceHeight = @"IOSurfaceHeight", *const kIOSurfaceBytesPerRow = @"IOSurfaceBytesPerRow",
    *const kIOSurfaceBytesPerElement = @"IOSurfaceBytesPerElement", *const kIOSurfaceElementWidth = @"IOSurfaceElementWidth",
    *const kIOSurfaceElementHeight = @"IOSurfaceElementHeight", *const kIOSurfaceOffset = @"IOSurfaceOffset",
    *const kIOSurfacePlaneInfo = @"IOSurfacePlaneInfo", *const kIOSurfacePlaneWidth = @"IOSurfacePlaneWidth",
    *const kIOSurfacePlaneHeight = @"IOSurfacePlaneHeight", *const kIOSurfacePlaneBytesPerRow = @"IOSurfacePlaneBytesPerRow",
    *const kIOSurfacePlaneOffset = @"IOSurfacePlaneOffset", *const kIOSurfacePlaneSize = @"IOSurfacePlaneSize",
    *const kIOSurfacePlaneBase = @"IOSurfacePlaneBase", *const kIOSurfacePlaneBytesPerElement = @"IOSurfacePlaneBytesPerElement",
    *const kIOSurfacePlaneElementWidth = @"IOSurfacePlaneElementWidth", *const kIOSurfacePlaneElementHeight = @"IOSurfacePlaneElementHeight",
    *const kIOSurfaceCacheMode = @"IOSurfaceCacheMode", *const kIOSurfaceIsGlobal = @"IOSurfaceIsGlobal",
    *const kIOSurfacePixelFormat = @"IOSurfacePixelFormat", *const kIOSurfacePixelSizeCastingAllowed = @"IOSurfacePixelSizeCastingAllowed",
    *const kIOSurfaceName = @"IOSurfaceName", *const kIOSurfaceColorSpace = @"IOSurfaceColorSpace";
static BOOL is_row(NSString *p) { return [p isEqualToString:kIOSurfaceBytesPerRow] || [p isEqualToString:kIOSurfacePlaneBytesPerRow]; }
size_t IOSurfaceGetPropertyAlignment(NSString *property) { return is_row(property) ? 64 : 1; }
size_t IOSurfaceAlignProperty(NSString *property, size_t value) {
    size_t a = IOSurfaceGetPropertyAlignment(property);
    return value > SIZE_MAX - (a - 1) ? value : (value + a - 1) / a * a;
}
size_t IOSurfaceGetPropertyMaximum(NSString *property) {
    if ([property isEqualToString:kIOSurfaceWidth] || [property isEqualToString:kIOSurfaceHeight] ||
        [property isEqualToString:kIOSurfacePlaneWidth] || [property isEqualToString:kIOSurfacePlaneHeight]) return 16384;
    if (is_row(property)) return 16384 * 16;
    return SIZE_MAX;
}
