/* nibmore.m — what compiled nibs say of the less common objects: sliders, steppers, switches, segments, date pickers, grids,
 * text views, attributed text and formatters. (The common ones are in nib.m.) */
#import "internal.h"
NSDictionary *mw_cell_nib(id cell);   /* nib.m */
@interface NSView (MWNibDecode) - (void)_mwDecodeNib:(NSCoder *)c; @end

@implementation NSSlider (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = mw_cell_nib([c decodeObjectForKey:@"NSCell"]); if (!a) return;
    self.minValue = [a[@"NSMinValue"] doubleValue]; if (a[@"NSMaxValue"]) self.maxValue = [a[@"NSMaxValue"] doubleValue];
    self.numberOfTickMarks = [a[@"NSNumberOfTickMarks"] integerValue]; self.tickMarkPosition = [a[@"NSTickMarkPosition"] integerValue]; self.allowsTickMarkValuesOnly = [a[@"NSAllowsTickMarkValuesOnly"] boolValue];
    self.vertical = [a[@"NSVertical"] boolValue]; self.altIncrementValue = [a[@"NSAltIncValue"] doubleValue]; self.doubleValue = [a[@"NSValue"] doubleValue];
}
@end
@implementation NSStepper (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = mw_cell_nib([c decodeObjectForKey:@"NSCell"]); if (!a) return;
    self.minValue = [a[@"NSMinValue"] doubleValue]; if (a[@"NSMaxValue"]) self.maxValue = [a[@"NSMaxValue"] doubleValue]; if (a[@"NSIncrement"]) self.increment = [a[@"NSIncrement"] doubleValue];
    self.valueWraps = [a[@"NSValueWraps"] boolValue]; self.autorepeat = [a[@"NSAutorepeat"] boolValue]; self.doubleValue = [a[@"NSValue"] doubleValue];
}
@end
@implementation NSSwitch (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c { [super _mwDecodeNib:c]; id v = [c decodeObjectForKey:@"NSControlContents"]; if ([v respondsToSelector:@selector(integerValue)]) self.state = [v integerValue]; }
@end
@implementation NSDatePicker (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    NSDictionary *a = mw_cell_nib([c decodeObjectForKey:@"NSCell"]); if (!a) return;
    self.bezeled = YES; self.drawsBackground = [a[@"NSDrawsBackground"] boolValue];
    if (a[@"NSDatePickerElements"]) self.datePickerElements = [a[@"NSDatePickerElements"] integerValue];
    self.datePickerStyle = [a[@"NSDatePickerType"] integerValue]; self.datePickerMode = [a[@"NSDatePickerMode"] integerValue];
    for (NSString *k in @[@"minDate", @"maxDate", @"timeZone"]) { id v = a[[k isEqual:@"minDate"] ? @"NSMinDate" : [k isEqual:@"maxDate"] ? @"NSMaxDate" : @"NSTimeZone"]; if (v && v != [NSNull null]) [self setValue:v forKey:k]; }
    if ([a[@"NSContents"] isKindOfClass:[NSDate class]]) self.dateValue = a[@"NSContents"];
}
@end

/* ---------------- grids: rows and columns, whose cells hold the views */
@interface NSGridCell (MWNibLines) - (void)_mwSetColumn:(NSGridColumn *)c row:(NSGridRow *)r; - (void)_mwMergeInto:(NSGridCell *)head; @end
@interface NSGridView (MWNibLines) - (void)_mwTakeRows:(NSArray *)rows columns:(NSArray *)cols cells:(NSArray *)cells; @end
@implementation NSGridCell (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    NSView *v = [c decodeObjectForKey:@"NSGrid_content"]; if ([v isKindOfClass:[NSView class]]) self.contentView = v;
    self.xPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_xPlacement"]; self.yPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_yPlacement"]; self.rowAlignment = (NSGridRowAlignment)[c decodeIntegerForKey:@"NSGrid_alignment"];
    id head = [c decodeObjectForKey:@"NSGrid_mergeHead"]; if (head) [self _mwMergeInto:head];
    return self;
}
@end
static CGFloat line_size(double v) { return v > 0 && v < 1e-30 ? NSGridViewSizeForContent : v; }   /* the smallest float there is means "as its contents" */
@implementation NSGridRow (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    self.yPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_yPlacement"]; self.rowAlignment = (NSGridRowAlignment)[c decodeIntegerForKey:@"NSGrid_alignment"]; self.height = line_size([c decodeDoubleForKey:@"NSGrid_height"]);
    self.topPadding = [c decodeDoubleForKey:@"NSGrid_topPadding"]; self.bottomPadding = [c decodeDoubleForKey:@"NSGrid_bottomPadding"]; self.hidden = [c decodeBoolForKey:@"NSGrid_hidden"];
    objc_setAssociatedObject(self, "mw_cells", [c decodeObjectForKey:@"NSGrid_cells"], OBJC_ASSOCIATION_RETAIN);
    return self;
}
@end
@implementation NSGridColumn (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    self.xPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_xPlacement"]; self.width = line_size([c decodeDoubleForKey:@"NSGrid_width"]);
    self.leadingPadding = [c decodeDoubleForKey:@"NSGrid_leadingPadding"]; self.trailingPadding = [c decodeDoubleForKey:@"NSGrid_trailingPadding"]; self.hidden = [c decodeBoolForKey:@"NSGrid_hidden"];
    return self;
}
@end
@implementation NSGridView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    self.rowSpacing = [c decodeDoubleForKey:@"NSGrid_rowSpacing"]; self.columnSpacing = [c decodeDoubleForKey:@"NSGrid_columnSpacing"];
    self.xPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_xPlacement"]; self.yPlacement = (NSGridCellPlacement)[c decodeIntegerForKey:@"NSGrid_yPlacement"]; self.rowAlignment = (NSGridRowAlignment)[c decodeIntegerForKey:@"NSGrid_alignment"];
    NSArray *rows = [c decodeObjectForKey:@"NSGrid_rows"], *cols = [c decodeObjectForKey:@"NSGrid_columns"]; NSMutableArray *cells = [NSMutableArray array];
    for (NSGridRow *r in rows) {
        NSArray *a = objc_getAssociatedObject(r, "mw_cells"); if ([a count] != [cols count]) return;
        [cells addObject:a]; NSUInteger i = 0; for (NSGridCell *k in a) [k _mwSetColumn:cols[i++] row:r];
        objc_setAssociatedObject(r, "mw_cells", nil, OBJC_ASSOCIATION_RETAIN);
    }
    if ([rows count]) [self _mwTakeRows:rows columns:cols cells:cells];
}
@end

/* ---------------- text */
@implementation NSAttributedString (MWNib)
/* NSAttributes: one dictionary for all of it, or a list of them and NSAttributeInfo, pairs of (length, which one) written 7 bits at a time */
- (instancetype)initWithCoder:(NSCoder *)c {
    id s = [c decodeObjectForKey:@"NSString"], a = [c decodeObjectForKey:@"NSAttributes"]; NSData *runs = [c decodeObjectForKey:@"NSAttributeInfo"];
    if ([s isKindOfClass:[NSAttributedString class]]) s = [s string];
    NSMutableAttributedString *m = [[[NSMutableAttributedString alloc] initWithString:s ?: @""] autorelease]; NSUInteger n = m.length;
    if ([a isKindOfClass:[NSDictionary class]]) { if (n) [m addAttributes:a range:NSMakeRange(0, n)]; }
    else if ([a isKindOfClass:[NSArray class]] && runs) {
        const uint8_t *p = runs.bytes, *end = p + runs.length; NSUInteger at = 0;
        while (p < end && at < n) {
            NSUInteger v[2] = {0, 0};
            for (int i = 0; i < 2; i++) for (int shift = 0; p < end; shift += 7) { v[i] |= (NSUInteger)(*p & 0x7f) << shift; if (!(*p++ & 0x80)) break; }
            NSUInteger len = MIN(v[0], n - at); if (!len) break;
            if (v[1] < [a count] && [a[v[1]] isKindOfClass:[NSDictionary class]]) [m addAttributes:a[v[1]] range:NSMakeRange(at, len)];
            at += len;
        }
    }
    return [self initWithAttributedString:m];
}
@end
/* a text view's text is in its container's layout manager's storage; the pieces themselves are the view's own */
@implementation NSLayoutManager (MWNib) - (instancetype)initWithCoder:(NSCoder *)c { if ((self = [self init])) objc_setAssociatedObject(self, "mw_nib_text", [c decodeObjectForKey:@"NSTextStorage"], OBJC_ASSOCIATION_RETAIN); return self; } @end
@implementation NSTextContainer (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    id lm = [c decodeObjectForKey:@"NSLayoutManager"]; objc_setAssociatedObject(self, "mw_nib_text", lm ? objc_getAssociatedObject(lm, "mw_nib_text") : nil, OBJC_ASSOCIATION_RETAIN); return self;
}
@end
@interface NSTextViewSharedData : NSObject { @public uint32_t flags; NSColor *background, *caret; } @end
@implementation NSTextViewSharedData
- (instancetype)initWithCoder:(NSCoder *)c { flags = (uint32_t)[c decodeInt64ForKey:@"NSFlags"]; background = [[c decodeObjectForKey:@"NSBackgroundColor"] retain]; caret = [[c decodeObjectForKey:@"NSInsertionColor"] retain]; return self; }
- (void)dealloc { [background release]; [caret release]; [super dealloc]; }
@end
@implementation NSTextView (MWNib)
- (void)_mwDecodeNib:(NSCoder *)c {
    [super _mwDecodeNib:c];
    id text = objc_getAssociatedObject([c decodeObjectForKey:@"NSTextContainer"] ?: self, "mw_nib_text"); NSTextViewSharedData *d = [c decodeObjectForKey:@"NSSharedData"];
    if ([text isKindOfClass:[NSAttributedString class]] && [text length]) { [self.textStorage setAttributedString:text]; self.typingAttributes = [text attributesAtIndex:0 effectiveRange:NULL]; }
    if ([d isKindOfClass:[NSTextViewSharedData class]]) {
        self.selectable = (d->flags & 1) != 0; self.editable = (d->flags & 2) != 0; self.richText = (d->flags & 4) != 0; self.allowsUndo = (d->flags & 0x400) != 0; self.drawsBackground = (d->flags & 0x800) != 0;
        if ([d->background isKindOfClass:[NSColor class]]) self.backgroundColor = d->background;
    }
}
@end

/* ---------------- formatters: their settings are a dictionary of properties */
static void take_settings(id f, NSDictionary *a) { for (NSString *k in a) @try { [f setValue:a[k] == [NSNull null] ? nil : a[k] forKey:k]; } @catch (NSException *e) { } }
@implementation NSNumberFormatter (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    NSMutableDictionary *a = [[[c decodeObjectForKey:@"NS.attributes"] mutableCopy] autorelease]; id style = a[@"numberStyle"];
    if (style) { self.numberStyle = [style unsignedIntegerValue]; [a removeObjectForKey:@"numberStyle"]; }   /* it sets the others */
    take_settings(self, a); return self;
}
@end
@implementation NSDateFormatter (MWNib)
- (instancetype)initWithCoder:(NSCoder *)c {
    if (!(self = [self init])) return nil;
    NSDictionary *a = [c decodeObjectForKey:@"NS.attributes"]; NSString *f = [c decodeObjectForKey:@"NS.format"];
    if (f.length && !a[@"dateStyle"] && !a[@"timeStyle"]) self.dateFormat = f;
    take_settings(self, a); return self;
}
@end
@interface NSDecimalNumberPlaceholder : NSObject @end
@implementation NSDecimalNumberPlaceholder   /* a decimal number, by the name of the class that archives it */
- (instancetype)initWithCoder:(NSCoder *)c {
    NSUInteger n = 0; const uint8_t *m = [c decodeBytesForKey:@"NS.mantissa" returnedLength:&n]; NSInteger len = [c decodeIntegerForKey:@"NS.length"]; BOOL big = [c decodeIntegerForKey:@"NS.mantissa.bo"] != 1, neg = [c decodeBoolForKey:@"NS.negative"];
    [self release];
    if (!len) return (id)[neg ? [NSDecimalNumber notANumber] : [NSDecimalNumber zero] retain];
    double v = 0; for (NSInteger i = MIN(len, (NSInteger)n / 2) - 1; i >= 0; i--) v = v * 65536 + (big ? m[2 * i] << 8 | m[2 * i + 1] : m[2 * i + 1] << 8 | m[2 * i]);   /* ponytail: to a double's 15 digits: these are limits of fields */
    return (id)[[NSDecimalNumber decimalNumberWithString:[NSString stringWithFormat:@"%s%.0fE%ld", neg ? "-" : "", v, (long)(int8_t)[c decodeIntegerForKey:@"NS.exponent"]]] retain];
}
@end
