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

/* the other dimensions of Foundation, each unit with how many of its base unit it is (the definitions of the International System, and NIST's for the rest) */
#define D(name, sym, k, z) + (id)name { static id u; if (!u) u = [[self alloc] initWithSymbol:@sym converter:[[[NSUnitConverterLinear alloc] initWithCoefficient:k constant:z] autorelease]]; return u; }
@implementation NSUnitTemperature + (instancetype)baseUnit { return [self kelvin]; }
    D(kelvin, "K", 1.0, 0) D(celsius, "°C", 1.0, 273.15) D(fahrenheit, "°F", 0.5555555555555556, 255.3722222222222)
@end
@implementation NSUnitLength + (instancetype)baseUnit { return [self meters]; }
    D(megameters, "Mm", 1000000.0, 0) D(kilometers, "km", 1000.0, 0) D(hectometers, "hm", 100.0, 0) D(decameters, "dam", 10.0, 0) D(meters, "m", 1.0, 0)
    D(decimeters, "dm", 0.1, 0) D(centimeters, "cm", 0.01, 0) D(millimeters, "mm", 0.001, 0) D(micrometers, "µm", 1e-06, 0) D(nanometers, "nm", 1e-09, 0)
    D(picometers, "pm", 1e-12, 0) D(inches, "in", 0.0254, 0) D(feet, "ft", 0.3048, 0) D(yards, "yd", 0.9144, 0) D(miles, "mi", 1609.344, 0)
    D(scandinavianMiles, "smi", 10000.0, 0) D(lightyears, "ly", 9460730472580800.0, 0) D(nauticalMiles, "NM", 1852.0, 0) D(fathoms, "ftm", 1.8288, 0)
    D(furlongs, "fur", 201.168, 0) D(astronomicalUnits, "ua", 149597870700.0, 0) D(parsecs, "pc", 3.085677581491367e+16, 0)
@end
@implementation NSUnitArea + (instancetype)baseUnit { return [self squareMeters]; }
    D(squareMegameters, "Mm²", 1000000000000.0, 0) D(squareKilometers, "km²", 1000000.0, 0) D(squareMeters, "m²", 1.0, 0) D(squareCentimeters, "cm²", 0.0001, 0)
    D(squareMillimeters, "mm²", 1e-06, 0) D(squareMicrometers, "µm²", 1e-12, 0) D(squareNanometers, "nm²", 1e-18, 0) D(squareInches, "in²", 0.00064516, 0)
    D(squareFeet, "ft²", 0.09290304, 0) D(squareYards, "yd²", 0.83612736, 0) D(squareMiles, "mi²", 2589988.110336, 0) D(acres, "ac", 4046.8564224, 0)
    D(ares, "a", 100.0, 0) D(hectares, "ha", 10000.0, 0)
@end
@implementation NSUnitVolume + (instancetype)baseUnit { return [self liters]; }
    D(megaliters, "ML", 1000000.0, 0) D(kiloliters, "kL", 1000.0, 0) D(liters, "L", 1.0, 0) D(deciliters, "dL", 0.1, 0) D(centiliters, "cL", 0.01, 0)
    D(milliliters, "mL", 0.001, 0) D(cubicKilometers, "km³", 1000000000000.0, 0) D(cubicMeters, "m³", 1000.0, 0) D(cubicDecimeters, "dm³", 1.0, 0)
    D(cubicCentimeters, "cm³", 0.001, 0) D(cubicMillimeters, "mm³", 1e-06, 0) D(cubicInches, "in³", 0.016387064, 0) D(cubicFeet, "ft³", 28.316846592, 0)
    D(cubicYards, "yd³", 764.554857984, 0) D(cubicMiles, "mi³", 4168181825440.5796, 0) D(acreFeet, "af", 1233481.83754752, 0) D(bushels, "bsh", 35.23907016688, 0)
    D(teaspoons, "tsp", 0.00492892159375, 0) D(tablespoons, "tbsp", 0.01478676478125, 0) D(fluidOunces, "fl oz", 0.0295735295625, 0) D(cups, "cup", 0.24, 0)
    D(pints, "pt", 0.473176473, 0) D(quarts, "qt", 0.946352946, 0) D(gallons, "gal", 3.785411784, 0) D(imperialTeaspoons, "tsp Imperial", 0.00591938802083, 0)
    D(imperialTablespoons, "tbsp Imperial", 0.0177581640625, 0) D(imperialFluidOunces, "fl oz Imperial", 0.0284130625, 0)
    D(imperialPints, "pt Imperial", 0.56826125, 0) D(imperialQuarts, "qt Imperial", 1.1365225, 0) D(imperialGallons, "gal Imperial", 4.54609, 0)
    D(metricCups, "metric cup", 0.25, 0)
@end
@implementation NSUnitMass + (instancetype)baseUnit { return [self kilograms]; }
    D(kilograms, "kg", 1.0, 0) D(grams, "g", 0.001, 0) D(decigrams, "dg", 0.0001, 0) D(centigrams, "cg", 1e-05, 0) D(milligrams, "mg", 1e-06, 0)
    D(micrograms, "µg", 1e-09, 0) D(nanograms, "ng", 1.0000000000000002e-12, 0) D(picograms, "pg", 1e-15, 0) D(ounces, "oz", 0.028349523125, 0)
    D(poundsMass, "lb", 0.45359237, 0) D(stones, "st", 6.35029318, 0) D(metricTons, "t", 1000.0, 0) D(shortTons, "ton", 907.18474, 0) D(carats, "ct", 0.0002, 0)
    D(ouncesTroy, "oz t", 0.0311034768, 0) D(slugs, "slug", 14.593902937206, 0)
@end
@implementation NSUnitSpeed + (instancetype)baseUnit { return [self metersPerSecond]; }
    D(metersPerSecond, "m/s", 1.0, 0) D(kilometersPerHour, "km/h", 0.2777777777777778, 0) D(milesPerHour, "mph", 0.44704, 0) D(knots, "kn", 0.5144444444444445, 0)
@end
@implementation NSUnitAcceleration + (instancetype)baseUnit { return [self metersPerSecondSquared]; }
    D(metersPerSecondSquared, "m/s²", 1.0, 0) D(gravity, "g", 9.80665, 0)
@end
@implementation NSUnitDuration + (instancetype)baseUnit { return [self seconds]; }
    D(hours, "hr", 3600.0, 0) D(minutes, "min", 60.0, 0) D(seconds, "s", 1.0, 0) D(milliseconds, "ms", 0.001, 0) D(microseconds, "µs", 1e-06, 0)
    D(nanoseconds, "ns", 1e-09, 0) D(picoseconds, "ps", 1e-12, 0)
@end
@implementation NSUnitAngle + (instancetype)baseUnit { return [self degrees]; }
    D(degrees, "°", 1.0, 0) D(arcMinutes, "ʹ", 0.016666666666666666, 0) D(arcSeconds, "ʺ", 0.0002777777777777778, 0) D(radians, "rad", 57.29577951308232, 0)
    D(gradians, "grad", 0.9, 0) D(revolutions, "rev", 360.0, 0)
@end
@implementation NSUnitFrequency + (instancetype)baseUnit { return [self hertz]; }
    D(terahertz, "THz", 1000000000000.0, 0) D(gigahertz, "GHz", 1000000000.0, 0) D(megahertz, "MHz", 1000000.0, 0) D(kilohertz, "kHz", 1000.0, 0)
    D(hertz, "Hz", 1.0, 0) D(millihertz, "mHz", 0.001, 0) D(microhertz, "µHz", 1e-06, 0) D(nanohertz, "nHz", 1e-09, 0) D(framesPerSecond, "fps", 1.0, 0)
@end
@implementation NSUnitPower + (instancetype)baseUnit { return [self watts]; }
    D(terawatts, "TW", 1000000000000.0, 0) D(gigawatts, "GW", 1000000000.0, 0) D(megawatts, "MW", 1000000.0, 0) D(kilowatts, "kW", 1000.0, 0) D(watts, "W", 1.0, 0)
    D(milliwatts, "mW", 0.001, 0) D(microwatts, "µW", 1e-06, 0) D(nanowatts, "nW", 1e-09, 0) D(picowatts, "pW", 1e-12, 0) D(femtowatts, "fW", 1e-15, 0)
    D(horsepower, "hp", 745.6998715822702, 0)
@end
@implementation NSUnitEnergy + (instancetype)baseUnit { return [self joules]; }
    D(kilojoules, "kJ", 1000.0, 0) D(joules, "J", 1.0, 0) D(kilocalories, "kCal", 4184.0, 0) D(calories, "cal", 4.184, 0) D(kilowattHours, "kWh", 3600000.0, 0)
@end
@implementation NSUnitPressure + (instancetype)baseUnit { return [self newtonsPerMetersSquared]; }
    D(newtonsPerMetersSquared, "N/m²", 1.0, 0) D(gigapascals, "GPa", 1000000000.0, 0) D(megapascals, "MPa", 1000000.0, 0) D(kilopascals, "kPa", 1000.0, 0)
    D(hectopascals, "hPa", 100.0, 0) D(inchesOfMercury, "inHg", 3386.39, 0) D(bars, "bar", 100000.0, 0) D(millibars, "mbar", 100.0, 0)
    D(millimetersOfMercury, "mmHg", 133.322, 0) D(poundsForcePerSquareInch, "psi", 6894.76, 0)
@end
@implementation NSUnitElectricCurrent + (instancetype)baseUnit { return [self amperes]; }
    D(megaamperes, "MA", 1000000.0, 0) D(kiloamperes, "kA", 1000.0, 0) D(amperes, "A", 1.0, 0) D(milliamperes, "mA", 0.001, 0) D(microamperes, "µA", 1e-06, 0)
@end
@implementation NSUnitElectricPotentialDifference + (instancetype)baseUnit { return [self volts]; }
    D(megavolts, "MV", 1000000.0, 0) D(kilovolts, "kV", 1000.0, 0) D(volts, "V", 1.0, 0) D(millivolts, "mV", 0.001, 0) D(microvolts, "µV", 1e-06, 0)
@end
@implementation NSUnitElectricResistance + (instancetype)baseUnit { return [self ohms]; }
    D(megaohms, "MΩ", 1000000.0, 0) D(kiloohms, "kΩ", 1000.0, 0) D(ohms, "Ω", 1.0, 0) D(milliohms, "mΩ", 0.001, 0) D(microohms, "µΩ", 1e-06, 0)
@end
@implementation NSUnitElectricCharge + (instancetype)baseUnit { return [self coulombs]; }
    D(coulombs, "C", 1.0, 0) D(megaampereHours, "MAh", 3600000000.0, 0) D(kiloampereHours, "kAh", 3600000.0, 0) D(ampereHours, "Ah", 3600.0, 0)
    D(milliampereHours, "mAh", 3.6, 0) D(microampereHours, "µAh", 0.0036, 0)
@end
@implementation NSUnitIlluminance + (instancetype)baseUnit { return [self lux]; }
    D(lux, "lx", 1.0, 0)
@end
@implementation NSUnitConcentrationMass + (instancetype)baseUnit { return [self gramsPerLiter]; }
    D(gramsPerLiter, "g/L", 1.0, 0) D(milligramsPerDeciliter, "mg/dL", 0.01, 0)
@end
@implementation NSUnitDispersion + (instancetype)baseUnit { return [self partsPerMillion]; }
    D(partsPerMillion, "ppm", 1.0, 0)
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
    BOOL heat = [[m unit] isKindOfClass:[NSUnitTemperature class]];   /* in the degrees of the place, unless the one given is asked for */
    if (heat && !(_options & NSMeasurementFormatterUnitOptionsProvidedUnit)) m = [m measurementByConvertingToUnit:[@[@"US", @"BS", @"BZ", @"KY", @"PW"] containsObject:[_locale countryCode] ?: @""] ? [NSUnitTemperature fahrenheit] : [NSUnitTemperature celsius]];
    if (heat) return [NSString stringWithFormat:@"%@%@", [_numbers stringFromNumber:@([m doubleValue])], _options & NSMeasurementFormatterUnitOptionsTemperatureWithoutUnit ? @"°" : [self stringFromUnit:[m unit]]];
    return [NSString stringWithFormat:@"%@ %@", [_numbers stringFromNumber:@([m doubleValue])], [self stringFromUnit:[m unit]]];
}
- (NSString *)stringForObjectValue:(id)o { return [o isKindOfClass:[NSMeasurement class]] ? [self stringFromMeasurement:o] : nil; }
@end
