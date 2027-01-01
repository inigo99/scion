#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
/* collections, index sets, strings and attributes that grew an index or a cursor, against a plain model of each */
static int bad;
static void ok(BOOL x, const char *w, int k) {
    if (!x && bad++ < 8) printf("BAD %s at %d\n", w, k);
}
@interface Key : NSObject {
  @public
    int n;
}
@end
@implementation Key
- (NSUInteger)hash {
    return n % 5;
}
- (BOOL)isEqual:(id)o {
    return [o isKindOfClass:[Key class]] && ((Key *)o)->n == n;
}
@end
int main(void) {
    @autoreleasepool {
        srand(3);
        {
            NSMapTable *t = [NSMapTable strongToStrongObjectsMapTable];
            NSHashTable *h = [NSHashTable hashTableWithOptions:0];
            char in[200] = {0};
            int v[200], n = 0;
            for (int k = 0; k < 20000; k++) {
                Key *q = [Key new];
                q->n = rand() % 200;
                int i = q->n;
                if (rand() % 2) {
                    if (!in[i]) n++;
                    in[i] = 1;
                    v[i] = k;
                    [t setObject:@(k) forKey:q];
                    [h addObject:q];
                } else {
                    if (in[i]) n--;
                    in[i] = 0;
                    [t removeObjectForKey:q];
                    [h removeObject:q];
                }
                int j = rand() % 200;
                q = [Key new];
                q->n = j;
                ok(in[j] ? [[t objectForKey:q] intValue] == v[j] : ![t objectForKey:q], "map", k);
                ok([h containsObject:q] == in[j], "hash", k);
                ok((int)t.count == n && (int)h.count == n, "count", k);
            }
        }
        {
            NSMapTable *t = [NSMapTable weakToStrongObjectsMapTable];
            NSHashTable *h = [NSHashTable weakObjectsHashTable];
            NSMutableArray *live = [NSMutableArray array];
            for (int k = 0; k < 5000; k++) @autoreleasepool {
                    NSObject *o = [NSObject new];
                    [t setObject:@(k) forKey:o];
                    [h addObject:o];
                    if (k % 3 == 0) [live addObject:o];
                    if (k % 7 == 0 && live.count) [live removeObjectAtIndex:rand() % live.count];
                }
            for (NSObject *o in live) ok([t objectForKey:o] && [h containsObject:o], "weak", 0);
            ok(t.count == live.count && h.count == live.count, "weak count", (int)t.count);
        }
        {
            NSMutableIndexSet *s = [NSMutableIndexSet indexSet];
            char in[301] = {0};
            for (int k = 0; k < 20000; k++) {
                NSRange r = NSMakeRange(rand() % 290, rand() % (k % 9 ? 4 : 10));
                if (rand() % 2) {
                    [s addIndexesInRange:r];
                    memset(in + r.location, 1, r.length);
                } else {
                    [s removeIndexesInRange:r];
                    memset(in + r.location, 0, r.length);
                }
                int i = rand() % 300, g = i + 1, l = i - 1;
                while (g < 300 && !in[g]) g++;
                while (l >= 0 && !in[l]) l--;
                ok([s containsIndex:i] == in[i], "has", k);
                ok([s indexGreaterThanIndex:i] == (g < 300 ? g : NSNotFound), "after", k);
                ok([s indexLessThanIndex:i] == (l >= 0 ? l : NSNotFound), "before", k);
                int c = 0;
                for (int q = 0; q < 300; q++) c += in[q];
                ok((int)s.count == c, "index count", k);
                NSRange w = NSMakeRange(i, rand() % 5);
                if (NSMaxRange(w) < 300) {
                    BOOL all = YES;
                    for (NSUInteger q = i; q < NSMaxRange(w); q++) all &= in[q];
                    ok([s containsIndexesInRange:w] == all, "range", k);
                }
            }
        }
        {
            NSMutableAttributedString *s = [NSMutableAttributedString new];
            NSMutableString *m = [NSMutableString string];
            NSMutableArray *a = [NSMutableArray array];
            for (int k = 0; k < 6000; k++) @autoreleasepool {
                    NSUInteger n = m.length, at = rand() % (n + 1), w_ = rand() % (k % 40 ? 5 : 400), len = MIN(n - at, w_);
                    int kind = rand() % 4, c = rand() % 3;
                    NSRange r = NSMakeRange(at, len);
                    if (kind == 0) {
                        NSUInteger src = len ? at : at ? at - 1 : 0;
                        id was = n ? a[src] : @-1;
                        [s replaceCharactersInRange:r withString:@"xyz"];
                        [m replaceCharactersInRange:r withString:@"xyz"];
                        [a replaceObjectsInRange:r withObjectsFromArray:@[ was, was, was ]];
                    } else if (kind == 1) {
                        NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:@"ab" attributes:@{@"c" : @(c)}];
                        [t appendAttributedString:[[NSAttributedString alloc] initWithString:@"d" attributes:@{@"c" : @(1)}]];
                        [s replaceCharactersInRange:r withAttributedString:t];
                        [m replaceCharactersInRange:r withString:@"abd"];
                        [a replaceObjectsInRange:r withObjectsFromArray:@[ @(c), @(c), @1 ]];
                    } else if (kind == 2) {
                        [s setAttributes:@{@"c" : @(c)} range:r];
                        for (NSUInteger i = at; i < at + len; i++) a[i] = @(c);
                    } else if (k % 3 == 0) {
                        [s deleteCharactersInRange:r];
                        [m deleteCharactersInRange:r];
                        [a removeObjectsInRange:r];
                    }
                    ok([s.string isEqual:m] && s.length == a.count, "text", k);
                    if (k % 10 == 0) {
                        NSUInteger i = 0;
                        __block NSUInteger seen = 0;
                        [s enumerateAttributesInRange:NSMakeRange(0, s.length)
                                              options:0
                                           usingBlock:^(NSDictionary *d, NSRange q, BOOL *x) {
                                             ok(q.location == seen, "run order", k);
                                             seen = NSMaxRange(q);
                                           }];
                        ok(seen == s.length, "runs", k);
                        for (; i < a.count; i++) {
                            NSRange e;
                            id v = [s attributesAtIndex:i effectiveRange:&e][@"c"] ?: @-1;
                            ok([v isEqual:a[i]] && NSLocationInRange(i, e), "attr", k);
                            ok((!e.location || ![a[e.location - 1] isEqual:v]) && (NSMaxRange(e) == a.count || ![a[NSMaxRange(e)] isEqual:v]), "longest", k);
                        }
                    }
                }
        }
        {
            NSMutableString *big = [NSMutableString string];
            for (int i = 0; i < 3000; i++) [big appendFormat:@"%c", (char)('a' + rand() % 3)];
            for (int k = 0; k < 3000; k++) {
                int L = 1 + rand() % 5;
                NSString *p = [big substringWithRange:NSMakeRange(rand() % 2990, L)];
                NSUInteger at = rand() % 3000, len = rand() % (3000 - at + 1);
                NSStringCompareOptions o =
                    (rand() % 2 ? NSBackwardsSearch : 0) | (rand() % 4 ? 0 : NSAnchoredSearch) | (rand() % 2 ? NSCaseInsensitiveSearch : 0);
                if (o & NSCaseInsensitiveSearch) p = p.uppercaseString;
                NSUInteger want = NSNotFound;
                const char *b = big.UTF8String, *q = p.lowercaseString.UTF8String;
                if ((NSUInteger)L <= len) {
                    for (NSUInteger i = at; i + L <= at + len; i++) {
                        if (o & NSAnchoredSearch && i != (o & NSBackwardsSearch ? at + len - L : at)) continue;
                        if (!strncmp(b + i, q, L)) {
                            want = i;
                            if (!(o & NSBackwardsSearch)) break;
                        }
                    }
                }
                ok([big rangeOfString:p options:o range:NSMakeRange(at, len)].location == want, "search", k);
            }
            ok([[@"a-b--c" stringByReplacingOccurrencesOfString:@"-" withString:@"--"] isEqual:@"a--b----c"], "replace", 0);
            ok([[@"aaa" stringByReplacingOccurrencesOfString:@"aa" withString:@""] isEqual:@"a"], "replace", 1);
            ok([@"x,y,,z" componentsSeparatedByString:@","].count == 4, "split", 0);
            ok([@"\u00e9t\u00e9" hasPrefix:@"\u00e9"] && [@"abc" hasSuffix:@"bc"] && ![@"abc" hasSuffix:@"ab"] && ![@"a" hasPrefix:@"ab"], "ends", 0);
        }
        {
            NSNotificationCenter *c = [NSNotificationCenter new];
            __block int n = 0;
            id a = [c addObserverForName:@"n" object:nil queue:nil usingBlock:^(NSNotification *x) { n++; }],
               b = [c addObserverForName:nil object:nil queue:nil usingBlock:^(NSNotification *x) { n += 10; }];
            [c postNotificationName:@"n" object:nil];
            ok(n == 11, "post", n);
            [c postNotificationName:@"o" object:nil];
            ok(n == 21, "any", n);
            [c removeObserver:a];
            [c postNotificationName:@"n" object:nil];
            ok(n == 31, "removed", n);
            [c removeObserver:b];
            [c postNotificationName:@"n" object:nil];
            ok(n == 31, "none", n);
            Key *k = [Key new];
            [c addObserver:k selector:@selector(hash) name:@"n" object:nil];
            [c removeObserver:k name:@"other" object:nil];
            [c removeObserver:k name:@"n" object:@"no"];
            [c removeObserver:k];
        }

        /* and quick: with a search through all of them these took minutes */
        {
            NSDate *from = [NSDate date];
            NSMapTable *t = [NSMapTable weakToStrongObjectsMapTable];
            NSMutableArray *live = [NSMutableArray array];
            for (int i = 0; i < 20000; i++) {
                NSObject *o = [NSObject new];
                [live addObject:o];
                [t setObject:@(i) forKey:o];
            }
            for (NSObject *o in live) [t objectForKey:o];
            NSMutableAttributedString *s = [NSMutableAttributedString new];
            for (int i = 0; i < 20000; i++) [s appendAttributedString:[[NSAttributedString alloc] initWithString:@"ab" attributes:@{@"c" : @(i)}]];
            for (int i = 0; i < 20000; i++) [s attributesAtIndex:i * 2 effectiveRange:NULL];
            NSMutableDictionary *d = [NSMutableDictionary dictionary];
            for (int i = 0; i < 20000; i++) d[@(i * 4096)] = @(i);
            ok(-from.timeIntervalSinceNow < 10, "slow", (int)-from.timeIntervalSinceNow);
        }
        printf(bad ? "GROWS BAD\n" : "GROWS OK\n");
        return bad != 0;
    }
}
