// JavaScriptCore: the C API (classes, functions, exceptions, typed arrays) and the Objective-C one (blocks, JSExport, promises, exceptions). Prints "JSC OK".
#import <JavaScriptCore/JavaScriptCore.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
static int bad;
#define OK(...) do { if (!(__VA_ARGS__)) { bad++; printf("line %d: %s\n", __LINE__, #__VA_ARGS__); } } while (0)

static int finals; static double held = 5;
static void fin(JSObjectRef o) { if (JSObjectGetPrivate(o) == &held) finals++; }
static JSValueRef get_n(JSContextRef c, JSObjectRef o, JSStringRef n, JSValueRef *e) { return JSValueMakeNumber(c, *(double *)JSObjectGetPrivate(o)); }
static bool set_n(JSContextRef c, JSObjectRef o, JSStringRef n, JSValueRef v, JSValueRef *e) { *(double *)JSObjectGetPrivate(o) = JSValueToNumber(c, v, e); return true; }
static JSValueRef twice(JSContextRef c, JSObjectRef f, JSObjectRef self, size_t n, const JSValueRef a[], JSValueRef *e) { return JSValueMakeNumber(c, 2 * (n ? JSValueToNumber(c, a[0], e) : *(double *)JSObjectGetPrivate(self))); }
static JSValueRef fail(JSContextRef c, JSObjectRef f, JSObjectRef self, size_t n, const JSValueRef a[], JSValueRef *e) { JSStringRef s = JSStringCreateWithUTF8CString("no way"); JSValueRef v = JSValueMakeString(c, s); JSStringRelease(s); *e = JSObjectMakeError(c, 1, &v, NULL); return NULL; }
static JSStringRef S(const char *s) { return JSStringCreateWithUTF8CString(s); }   // the test lets them go
static const char *text(JSContextRef c, JSValueRef v) { static char b[4][256]; static int k; char *p = b[k++ & 3]; JSStringRef s = JSValueToStringCopy(c, v, NULL); p[0] = 0; if (s) { JSStringGetUTF8CString(s, p, 256); JSStringRelease(s); } return p; }

static void c_api(void) {
    JSGlobalContextRef c = JSGlobalContextCreate(NULL); JSValueRef e = NULL;
    OK(JSValueToNumber(c, JSEvaluateScript(c, S("[1,2,3].map(x => x * 2).reduce((a, b) => a + b)"), NULL, NULL, 1, &e), NULL) == 12 && !e);
    OK(!JSEvaluateScript(c, S("let x = ;"), NULL, S("a.js"), 1, &e) && e && strstr(text(c, e), "SyntaxError")); e = NULL;
    OK(!JSCheckScriptSyntax(c, S("if ("), NULL, 1, NULL) && JSCheckScriptSyntax(c, S("throw 1"), NULL, 1, NULL));
    JSStaticValue vals[] = {{"n", get_n, set_n, kJSPropertyAttributeDontDelete}, {0}}; JSStaticFunction fns[] = {{"twice", twice, kJSPropertyAttributeNone}, {0}};
    JSClassDefinition d = kJSClassDefinitionEmpty; d.className = "Held"; d.staticValues = vals; d.staticFunctions = fns; d.finalize = fin; JSClassRef k = JSClassCreate(&d);
    JSObjectRef g = JSContextGetGlobalObject(c), o = JSObjectMake(c, k, &held); OK(JSValueIsObjectOfClass(c, o, k) && !JSValueIsObjectOfClass(c, g, k));
    JSObjectSetProperty(c, g, S("held"), o, kJSPropertyAttributeNone, NULL); JSObjectSetProperty(c, g, S("fail"), JSObjectMakeFunctionWithCallback(c, S("fail"), fail), kJSPropertyAttributeNone, NULL);
    OK(!strcmp(text(c, JSEvaluateScript(c, S("held.n += 2; held.extra = 'x'; [held.n, held.twice(), held.twice(4), held.extra, 'n' in held, typeof held.none, Object.keys(held)].join()"), NULL, NULL, 1, &e)), "7,14,8,x,true,undefined,extra,twice,n"));
    OK(held == 7); if (e) printf("%s\n", text(c, e));
    OK(!strcmp(text(c, JSEvaluateScript(c, S("try { fail() } catch (e) { e.message + (e instanceof Error) }"), NULL, NULL, 1, NULL)), "no waytrue"));
    JSObjectSetProperty(c, g, S("Held"), JSObjectMakeConstructor(c, k, NULL), 0, NULL);
    OK(JSContextGetGlobalObject(c) == g && JSValueToBoolean(c, JSEvaluateScript(c, S("held instanceof Held"), NULL, NULL, 1, &e)));
    JSObjectRef arr = JSObjectMakeTypedArray(c, kJSTypedArrayTypeFloat32Array, 4, NULL); ((float *)JSObjectGetTypedArrayBytesPtr(c, arr, NULL))[2] = 1.5f; OK(JSValueToNumber(c, JSObjectGetPropertyAtIndex(c, arr, 2, NULL), NULL) == 1.5 && JSObjectGetTypedArrayByteLength(c, arr, NULL) == 16 && JSValueGetTypedArrayType(c, arr, NULL) == kJSTypedArrayTypeFloat32Array);
    JSPropertyNameArrayRef names = JSObjectCopyPropertyNames(c, (JSObjectRef)JSEvaluateScript(c, S("({b: 1, a: 2})"), NULL, NULL, 1, NULL)); OK(JSPropertyNameArrayGetCount(names) == 2 && JSStringIsEqualToUTF8CString(JSPropertyNameArrayGetNameAtIndex(names, 0), "b")); JSPropertyNameArrayRelease(names);
    JSStringRef j = JSValueCreateJSONString(c, JSValueMakeFromJSONString(c, S("{\"a\": [1, \"\\u00f1\\ud83d\\ude00\"]}")), 0, NULL); char b[64]; OK(JSStringGetUTF8CString(j, b, 64) == 19 && !strcmp(b, "{\"a\":[1,\"ñ😀\"]}")); OK(JSStringGetUTF8CString(j, b, 13) == 12);
    OK(!JSEvaluateScript(c, S("(function f() { f() })()"), NULL, NULL, 1, &e) && strstr(text(c, e), "RangeError"));   // the stack's end is an exception, not a crash
    JSClassRelease(k); JSGlobalContextRelease(c); OK(finals == 1);
}

@protocol PointExport <JSExport>
@property double x;
@property (readonly, getter=isBig) BOOL big;
@property (copy) NSString *label;
- (instancetype)initWithX:(double)x;
- (double)plus:(double)a times:(int)b;
- (NSString *)join:(NSArray *)parts;
+ (id)origin;
JSExportAs(move, - (void)moveBy:(double)d animated:(BOOL)f);
@end
@interface Spot : NSObject <PointExport> - (void)hidden; @end
@implementation Spot @synthesize x = _x, label = _label;
- (instancetype)initWithX:(double)x { if ((self = [super init])) _x = x; return self; }
- (BOOL)isBig { return _x > 100; }
- (double)plus:(double)a times:(int)b { return _x + a * b; }
- (NSString *)join:(NSArray *)p { return [p componentsJoinedByString:@"-"]; }
+ (id)origin { return [[Spot alloc] initWithX:0]; }
- (void)moveBy:(double)d animated:(BOOL)f { if (f) _x += d; }
- (void)hidden {}
@end

static void objc_api(void) {
    JSContext *x = [JSContext new]; x.name = @"test"; __block NSString *err = nil; x.exceptionHandler = ^(JSContext *c, JSValue *e) { err = e.toString; };
    OK([[x evaluateScript:@"({a: [1, 'b', null, true], d: new Date(5000), n: {k: 2.5}})"].toDictionary isEqual:(@{@"a": @[@1, @"b", [NSNull null], @YES], @"d": [NSDate dateWithTimeIntervalSince1970:5], @"n": @{@"k": @2.5}})]);
    x[@"add"] = ^(int a, double b) { return a + b; }; x[@"up"] = ^(NSString *s) { return s.uppercaseString; }; x[@"ctx"] = ^{ return @([JSContext currentContext] == x && [JSContext currentArguments].count == 2); };
    x[@"boom"] = ^{ JSContext *c = [JSContext currentContext]; c.exception = [JSValue valueWithNewErrorFromMessage:@"boom" inContext:c]; }; x[@"run"] = ^(JSValue *f) { return [f callWithArguments:@[@3]]; };
    OK([[x evaluateScript:@"[add(2, 0.5), up('ñandú'), ctx(1, 2), run(v => v * v)].join()"].toString isEqual:@"2.5,ÑANDÚ,1,9"]);
    OK([[x evaluateScript:@"try { boom(); 'no' } catch (e) { e.message }"].toString isEqual:@"boom"] && !err);
    OK([x evaluateScript:@"nothing.here"].isUndefined && [err hasPrefix:@"ReferenceError"]); err = nil;
    x[@"Spot"] = [Spot class]; Spot *p = [[Spot alloc] initWithX:3]; x[@"p"] = p;
    NSString *r = [x evaluateScript:@"p.x += 2; p.label = 'l'; p.move(10, true); let q = new Spot(7); [p.x, p.big, p.plusTimes(1, 2), p.join(['a', 1]), p.label, typeof p.hidden, q.x, p instanceof Spot, Spot.origin().x].join()"].toString; if (![r isEqual:@"15,false,17,a-1,l,undefined,7,true,0"]) { bad++; printf("export: %s (%s)\n", r.UTF8String, err.UTF8String); }
    OK(p.x == 15 && [x[@"p"] toObject] == p); [x evaluateScript:@"Spot.prototype.plusTimes.call({}, 1, 2)"]; OK([err hasPrefix:@"TypeError"]); err = nil;
    JSValue *o = [JSValue valueWithObject:@{@"list": @[@1, @2], @"s": @"t"} inContext:x]; o[@"list"][2] = @"z"; OK([[o[@"list"] toArray] isEqual:(@[@1, @2, @"z"])] && [o[@"list"][@"length"] toInt32] == 3 && [o hasProperty:@"s"] && [o deleteProperty:@"s"] && ![o hasProperty:@"s"]);
    OK(CGRectEqualToRect([JSValue valueWithRect:CGRectMake(1, 2, 3, 4) inContext:x].toRect, CGRectMake(1, 2, 3, 4)) && [[x[@"Math"] invokeMethod:@"max" withArguments:@[@4, @9]] toInt32] == 9);
    __block int got = 0; x[@"done"] = ^(int v) { got = v; }; [x evaluateScript:@"(async () => { const v = await new Promise(r => r(4)); done(v + 1) })()"]; OK(got == 5);
    [x evaluateScript:@"let keep; function wait() { return new Promise(r => { keep = r }) } wait().then(v => done(v)); keep(8)"]; OK(got == 8);
    JSManagedValue *m = [JSManagedValue managedValueWithValue:o]; OK([m.value isEqualToObject:o]); OK([o isInstanceOf:x[@"Object"]] && [[JSValue valueWithInt32:1 inContext:x] isEqualWithTypeCoercionToObject:@"1"]);
    x = nil;
}
int main(void) {
    c_api();
    @autoreleasepool { objc_api(); }
    dispatch_queue_t q = dispatch_queue_create("js", NULL);
    dispatch_sync(q, ^{ @autoreleasepool { OK([[[JSContext new] evaluateScript:@"'a,b'.replace(/(\\w),(\\w)/u, '$2$1')"].toString isEqual:@"ba"]); } });
    printf(bad ? "JSC FAILED %d\n" : "JSC OK\n", bad); return bad;
}
