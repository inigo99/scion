// NSRuleEditor: rows from a delegate's criteria, compound rows, the predicate they make, rows bound to objects; and what this round added beside it:
// a search field's button, a field's own cell, a button that shows only its image. Prints "RULEEDITOR OK".
#import <AppKit/AppKit.h>
#include <stdio.h>
enum { NSAndPredicateType = 1, NSOrPredicateType = 2, NSEqualToPredicateOperatorType = 4 };
@interface NSExpression : NSObject + (instancetype)expressionForConstantValue:(id)v; + (instancetype)expressionForKeyPath:(NSString *)k; @end
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)
@interface D : NSObject <NSRuleEditorDelegate> { @public int changes, sent; } @end
@implementation D
- (NSInteger)ruleEditor:(NSRuleEditor *)e numberOfChildrenForCriterion:(id)c withRowType:(NSRuleEditorRowType)t { if (t == NSRuleEditorRowTypeCompound) return c ? 0 : 2; return !c ? 2 : [c isEqual:@"name"] || [c isEqual:@"size"] ? 1 : [c isEqual:@"is"] ? 1 : 0; }
- (id)ruleEditor:(NSRuleEditor *)e child:(NSInteger)i forCriterion:(id)c withRowType:(NSRuleEditorRowType)t { if (t == NSRuleEditorRowTypeCompound) return i ? @"any" : @"all"; return !c ? (i ? @"size" : @"name") : [c isEqual:@"is"] ? @"value" : @"is"; }
- (id)ruleEditor:(NSRuleEditor *)e displayValueForCriterion:(id)c inRow:(NSInteger)r { return c; }
- (NSDictionary *)ruleEditor:(NSRuleEditor *)e predicatePartsForCriterion:(id)c withDisplayValue:(id)v inRow:(NSInteger)r {
    if ([c isEqual:@"all"] || [c isEqual:@"any"]) return @{NSRuleEditorPredicateCompoundType: @([c isEqual:@"any"] ? NSOrPredicateType : NSAndPredicateType)};
    if ([c isEqual:@"is"]) return @{NSRuleEditorPredicateOperatorType: @(NSEqualToPredicateOperatorType)};
    return [c isEqual:@"value"] ? @{NSRuleEditorPredicateRightExpression: [NSExpression expressionForConstantValue:@"x"]} : @{NSRuleEditorPredicateLeftExpression: [NSExpression expressionForKeyPath:c]};
}
- (void)ruleEditorRowsDidChange:(NSNotification *)n { changes++; }
- (void)go:(id)s { sent++; }
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication]; D *d = [D new]; NSRuleEditor *e = [[NSRuleEditor alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)]; e.delegate = d; e.nestingMode = NSRuleEditorNestingModeCompound; e.canRemoveAllRows = YES;
        [e insertRowAtIndex:0 withType:NSRuleEditorRowTypeCompound asSubrowOfRow:-1 animate:NO]; [e insertRowAtIndex:1 withType:NSRuleEditorRowTypeSimple asSubrowOfRow:0 animate:NO]; [e insertRowAtIndex:2 withType:NSRuleEditorRowTypeSimple asSubrowOfRow:0 animate:NO];
        [e setCriteria:@[@"size", @"is", @"value"] andDisplayValues:@[@"size", @"is", @"value"] forRowAtIndex:2]; [e reloadPredicate];
        OK(e.numberOfRows == 3 && [e rowTypeForRow:0] == NSRuleEditorRowTypeCompound && [e parentRowForRow:2] == 0 && [[e subrowIndexesForRow:0] isEqual:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)]] && d->changes >= 3);
        NSPredicate *p = e.predicate; OK([p evaluateWithObject:@{@"name": @"x", @"size": @"x"}] && ![p evaluateWithObject:@{@"name": @"x", @"size": @"y"}]);
        [e removeRowAtIndex:2]; OK(e.numberOfRows == 2 && [e.predicate evaluateWithObject:@{@"name": @"x", @"size": @"y"}]); [e removeRowsAtIndexes:[NSIndexSet indexSetWithIndex:0] includeSubrows:YES]; OK(e.numberOfRows == 0);

        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; NSSearchField *s = [[NSSearchField alloc] initWithFrame:NSMakeRect(10, 10, 200, 22)]; [w.contentView addSubview:s];
        s.stringValue = @"abc"; s.target = d; s.action = @selector(go:); NSEvent *ev = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(199, 21) modifierFlags:0 timestamp:0 windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]; [s mouseDown:ev]; OK(s.stringValue.length == 0 && d->sent == 1);
        NSTextField *t = [NSTextField wrappingLabelWithString:@"one two three four five six seven eight nine ten"]; NSSize one = [t.cell cellSize], many = [t.cell cellSizeForBounds:NSMakeRect(0, 0, 80, 1e6)]; OK(t.font && many.width <= 80 && many.height > one.height * 2 && t.cell == t.cell);
        t.maximumNumberOfLines = 2; OK([t.cell cellSizeForBounds:NSMakeRect(0, 0, 80, 1e6)].height < one.height * 2.6); ((NSTextFieldCell *)t.cell).stringValue = @"new"; OK([t.stringValue isEqual:@"new"]);
        NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 40, 20)]; b.image = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)]; OK(b.imagePosition == NSImageOnly && [NSButton buttonWithTitle:@"a" image:b.image target:nil action:NULL].imagePosition == NSImageLeading);
    }
    printf(bad ? "RULEEDITOR FAILED %d\n" : "RULEEDITOR OK\n", bad); return bad;
}
