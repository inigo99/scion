/* units.m — NSUnit, NSMeasurement and NSMeasurementFormatter, with the units of information storage.
 * ponytail: the other dimensions (length, mass, temperature…) when an app asks for them; a unit is always written as its symbol. */
#include "internal.h"
@implementation NSUnitConverter
- (double)baseUnitValueFromValue:(double)v { return v; }
- (double)valueFromBaseUnitValue:(double)v { return v; }
@end
@implementation NSUnitConverterLinear { double _a, _b; }
- (instancetype)initWithCoefficient:(double)a { return [self initWithCoefficient:a constant:0]; }
- (instancetype)initWithCoefficient:(double)a constant:(double)b { if ((self = [super init])) { _a = a; _b = b; } return self; }
- (double)coefficient { return _a; }
- (double)constant { return _b; }
- (double)baseUnitValueFromValue:(double)v { return v * _a + _b; }
- (double)valueFromBaseUnitValue:(double)v { return (v - _b) / _a; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[NSUnitConverterLinear class]] && [o coefficient] == _a && [o constant] == _b; }
- (NSUInteger)hash { return (NSUInteger)_a; }
@end

@implementation NSUnit { NSString *_symbol; }
- (instancetype)initWithSymbol:(NSString *)s { if ((self = [super init])) _symbol = [s copy]; return self; }
- (void)dealloc { [_symbol release]; [super dealloc]; }
- (NSString *)symbol { return _symbol; }
- (id)copyWithZone:(void *)z { return [self retain]; }
- (BOOL)isEqual:(id)o { return o == self || ([o class] == [self class] && [[o symbol] isEqualToString:_symbol]); }
- (NSUInteger)hash { return [_symbol hash]; }
- (NSString *)description { return [NSString stringWithFormat:@"<%s: %p> %@", class_getName([self class]), self, _symbol]; }
@end
@implementation NSDimension { NSUnitConverter *_converter; }
- (instancetype)initWithSymbol:(NSString *)s converter:(NSUnitConverter *)c { if ((self = [super initWithSymbol:s])) _converter = [c retain]; return self; }
- (void)dealloc { [_converter release]; [super dealloc]; }
- (NSUnitConverter *)converter { return _converter; }
+ (instancetype)baseUnit { [NSException raise:NSInvalidArgumentException format:@"%s must override +baseUnit", class_getName(self)]; return nil; }
- (BOOL)isEqual:(id)o { return o == self || ([super isEqual:o] && [_converter isEqual:[o converter]]); }
@end
@implementation NSUnitInformationStorage
#define U(name, sym, bits) + (NSUnitInformationStorage *)name { static NSUnitInformationStorage *u; \
    if (!u) u = [[self alloc] initWithSymbol:@sym converter:[[[NSUnitConverterLinear alloc] initWithCoefficient:bits] autorelease]]; return u; }
U(bits, "bit", 1) U(bytes, "B", 8) U(nibbles, "nibble", 4)
U(kilobits, "kb", 1e3) U(kilobytes, "kB", 1e3 * 8)
U(megabits, "Mb", 1e6) U(megabytes, "MB", 1e6 * 8)
U(gigabits, "Gb", 1e9) U(gigabytes, "GB", 1e9 * 8)
U(terabits, "Tb", 1e12) U(terabytes, "TB", 1e12 * 8)
U(petabits, "Pb", 1e15) U(petabytes, "PB", 1e15 * 8)
U(exabits, "Eb", 1e18) U(exabytes, "EB", 1e18 * 8)
U(zettabits, "Zb", 1e21) U(zettabytes, "ZB", 1e21 * 8)
U(yottabits, "Yb", 1e24) U(yottabytes, "YB", 1e24 * 8)
U(kibibits, "Kib", 0x1p10) U(kibibytes, "KiB", 0x1p10 * 8)
U(mebibits, "Mib", 0x1p20) U(mebibytes, "MiB", 0x1p20 * 8)
U(gibibits, "Gib", 0x1p30) U(gibibytes, "GiB", 0x1p30 * 8)
U(tebibits, "Tib", 0x1p40) U(tebibytes, "TiB", 0x1p40 * 8)
U(pebibits, "Pib", 0x1p50) U(pebibytes, "PiB", 0x1p50 * 8)
U(exbibits, "Eib", 0x1p60) U(exbibytes, "EiB", 0x1p60 * 8)
U(zebibits, "Zib", 0x1p70) U(zebibytes, "ZiB", 0x1p70 * 8)
U(yobibits, "Yib", 0x1p80) U(yobibytes, "YiB", 0x1p80 * 8)
+ (instancetype)baseUnit { return (id)[self bits]; }
@end

@implementation NSMeasurement { double _value; NSUnit *_unit; }
- (instancetype)initWithDoubleValue:(double)v unit:(NSUnit *)u { if ((self = [super init])) { _value = v; _unit = [u retain]; } return self; }
- (void)dealloc { [_unit release]; [super dealloc]; }
- (double)doubleValue { return _value; }
- (NSUnit *)unit { return _unit; }
- (id)copyWithZone:(void *)z { return [self retain]; }
- (BOOL)canBeConvertedToUnit:(NSUnit *)u {
    return [_unit isEqual:u] || ([_unit isKindOfClass:[NSDimension class]] && [u isKindOfClass:[NSDimension class]] && [[[_unit class] baseUnit] isEqual:[[u class] baseUnit]]);
}
- (NSMeasurement *)measurementByConvertingToUnit:(NSUnit *)u {
    if (![self canBeConvertedToUnit:u]) [NSException raise:NSInvalidArgumentException format:@"Cannot convert measurements of differing unit types! self: %@ unit: %@", _unit, u];
    double v = [_unit isEqual:u] ? _value : [[(NSDimension *)u converter] valueFromBaseUnitValue:[[(NSDimension *)_unit converter] baseUnitValueFromValue:_value]];
    return [[[NSMeasurement alloc] initWithDoubleValue:v unit:u] autorelease];
}
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[NSMeasurement class]] && [o doubleValue] == _value && [[o unit] isEqual:_unit]; }
- (NSUInteger)hash { return (NSUInteger)_value ^ [_unit hash]; }
- (NSString *)description { return [NSString stringWithFormat:@"%g %@", _value, [_unit symbol]]; }
@end

@implementation NSMeasurementFormatter
@synthesize unitOptions = _options, unitStyle = _style, locale = _locale, numberFormatter = _numbers;
- (instancetype)init {
    if ((self = [super init])) { _style = NSFormattingUnitStyleMedium; _locale = [[NSLocale currentLocale] retain]; _numbers = [NSNumberFormatter new]; _numbers.numberStyle = NSNumberFormatterDecimalStyle; }
    return self;
}
- (void)dealloc { [_locale release]; [_numbers release]; [super dealloc]; }
- (NSString *)stringFromUnit:(NSUnit *)u { return [u symbol]; }
- (NSString *)stringFromMeasurement:(NSMeasurement *)m {
    if ((_options & NSMeasurementFormatterUnitOptionsNaturalScale) && [[m unit] isKindOfClass:[NSUnitInformationStorage class]]) {
        /* the largest decimal unit of bytes with a whole part */
        NSUnit *u[] = {[NSUnitInformationStorage bytes], [NSUnitInformationStorage kilobytes], [NSUnitInformationStorage megabytes], [NSUnitInformationStorage gigabytes],
                       [NSUnitInformationStorage terabytes], [NSUnitInformationStorage petabytes]};
        int i = 0;
        for (m = [m measurementByConvertingToUnit:u[0]]; i < 5 && __builtin_fabs([m doubleValue]) >= 1000; ) m = [m measurementByConvertingToUnit:u[++i]];
    }
    return [NSString stringWithFormat:@"%@ %@", [_numbers stringFromNumber:@([m doubleValue])], [self stringFromUnit:[m unit]]];
}
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSMeasurement class]] ? [self stringFromMeasurement:o] : nil; }
@end
