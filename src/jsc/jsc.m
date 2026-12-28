/* jsc.m — JavaScriptCore.framework over QuickJS (libquickjs.dylib, build_libs.sh): the C API and, on the same values, the
 * Objective-C one with JSExport and blocks. MRC.
 * QuickJS counts references; the C API hands out references that a collector finds on the stack. A JSValueRef is here a `box`
 * that holds a value: those made while JavaScript calls native code go when that call returns, unless protected. */
#import <JavaScriptCore/JavaScriptCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <math.h>
#define JSValue QValue
#define JSContext QContext
#include "quickjs.h"
#undef JSValue
#undef JSContext
#undef JSValueConst
#undef JS_MKPTR
#undef JS_MKVAL
#define JSValueConst QValue
#define JS_MKPTR(tag, p) (QValue){(JSValueUnion){.ptr = p}, tag}
#define JS_MKVAL(tag, val) (QValue){(JSValueUnion){.uint64 = (uint32_t)(val)}, tag}
void *_Block_copy(const void *); void _Block_release(const void *);

typedef struct box { QValue v; int protect; bool temp; struct box *next; } box;
typedef struct OpaqueJSContextGroup { int refs, depth; JSRuntime *rt; pthread_mutex_t lock; JSClassID obj, fun, nat; box **tab; size_t cap, n; box **temp; size_t ntemp, ctemp; id vm; } Group;
typedef struct proto { const void *key; QValue v; struct proto *next; } proto;
typedef struct OpaqueJSContext { int refs; Group *g; QContext *q; JSStringRef name; bool inspect; id objc; proto *protos; NSMapTable *wrappers; } Ctx;
struct OpaqueJSString { int refs; size_t n; JSChar c[]; };
struct OpaqueJSClass { int refs; JSClassDefinition d; };
struct OpaqueJSPropertyNameArray { int refs; size_t n; JSStringRef *v; };
struct OpaqueJSPropertyNameAccumulator { size_t n, cap; JSStringRef *v; };
typedef struct { JSClassRef c; void *priv; id obj; } data;   /* behind an object of a JSClassRef (or, obj, a native one) */
#define CTX(c) ((Ctx *)(c))
#define BOX(r) ((box *)(r))
#define OWN(q) ((Ctx *)JS_GetContextOpaque(q))

/* ===================================================================== entering the engine */
/* ponytail: one lock per group, kept during calls to native code (Apple's lets go of it there): two threads that wait for each other through it would stop */
static void enter(Ctx *c) {
    Group *g = c->g; pthread_mutex_lock(&g->lock);
    if (g->depth++) return;
    char here; size_t left = (size_t)(&here - ((char *)pthread_get_stackaddr_np(pthread_self()) - pthread_get_stacksize_np(pthread_self())));
    JS_SetMaxStackSize(g->rt, left > 4u << 20 ? 4u << 20 : left > 256 << 10 ? left - (128 << 10) : left / 2); JS_UpdateStackTop(g->rt);
}
static void leave(Ctx *c) {   /* promises go on when the last call from outside ends */
    Group *g = c->g;
    if (g->depth == 1) { QContext *q; int r; while ((r = JS_ExecutePendingJob(g->rt, &q))) if (r < 0) JS_FreeValue(q, JS_GetException(q)); }
    g->depth--; pthread_mutex_unlock(&g->lock);
}
static size_t slot(Group *g, void *p) { size_t h = ((uintptr_t)p >> 4) * 0x9E3779B97F4A7C15ull; return h >> 20 & (g->cap - 1); }
/* takes the value over. An object has one box, so that references to it compare equal */
static box *box_of(Group *g, QValue v) {
    if (JS_IsObject(v)) for (box *b = g->tab[slot(g, JS_VALUE_GET_PTR(v))]; b; b = b->next) if (JS_IsObject(b->v) && JS_VALUE_GET_PTR(b->v) == JS_VALUE_GET_PTR(v)) { JS_FreeValueRT(g->rt, v); return b; }
    if (g->n > g->cap * 2) {
        size_t old = g->cap; box **t = g->tab; g->cap *= 4; g->tab = calloc(g->cap, sizeof(box *));
        for (size_t i = 0; i < old; i++) for (box *b = t[i], *n; b; b = n) { n = b->next; size_t s = slot(g, JS_IsObject(b->v) ? JS_VALUE_GET_PTR(b->v) : (void *)b); b->next = g->tab[s]; g->tab[s] = b; }
        free(t);
    }
    box *b = calloc(1, sizeof *b); b->v = v; size_t s = slot(g, JS_IsObject(v) ? JS_VALUE_GET_PTR(v) : (void *)b); b->next = g->tab[s]; g->tab[s] = b; g->n++;
    /* ponytail: what a program makes outside a call from JavaScript stays until its group ends; Apple's looks for it on the stack */
    if (g->depth > 1) { if (g->ntemp == g->ctemp) g->temp = realloc(g->temp, (g->ctemp = g->ctemp ? g->ctemp * 2 : 64) * sizeof(box *)); b->temp = true; g->temp[g->ntemp++] = b; }
    return b;
}
static void unbox(Group *g, box *b) {
    box **p = &g->tab[slot(g, JS_IsObject(b->v) ? JS_VALUE_GET_PTR(b->v) : (void *)b)]; while (*p && *p != b) p = &(*p)->next;
    if (*p) *p = b->next; g->n--; QValue v = b->v; free(b); JS_FreeValueRT(g->rt, v);
}
static void drop_temp(Group *g, size_t to) { while (g->ntemp > to) { box *b = g->temp[--g->ntemp]; b->temp = false; if (!b->protect) unbox(g, b); } }
static JSValueRef out(Ctx *c, QValue v) { return (JSValueRef)box_of(c->g, v); }
static QValue in(Ctx *c, JSValueRef r) { return r ? JS_DupValue(c->q, BOX(r)->v) : JS_NULL; }
static bool threw(Ctx *c, QValue v, JSValueRef *e) { if (!JS_IsException(v)) return false; QValue x = JS_GetException(c->q); if (e) *e = out(c, x); else JS_FreeValue(c->q, x); return true; }
static JSValueRef ret(Ctx *c, QValue v, JSValueRef *e) { JSValueRef r = threw(c, v, e) ? NULL : out(c, v); leave(c); return r; }
static bool yes(Ctx *c, int r, JSValueRef *e) { if (r < 0) threw(c, JS_EXCEPTION, e); leave(c); return r > 0; }

/* ===================================================================== strings */
JSStringRef JSStringCreateWithCharacters(const JSChar *s, size_t n) { JSStringRef r = malloc(sizeof *r + n * 2 + 2); r->refs = 1; r->n = n; if (n) memcpy(r->c, s, n * 2); r->c[n] = 0; return r; }
JSStringRef JSStringCreateWithCFString(CFStringRef s) { NSUInteger n = [(NSString *)s length]; JSStringRef r = malloc(sizeof *r + n * 2 + 2); r->refs = 1; r->n = n; [(NSString *)s getCharacters:r->c range:NSMakeRange(0, n)]; r->c[n] = 0; return r; }
CFStringRef JSStringCopyCFString(CFAllocatorRef a, JSStringRef s) { return (CFStringRef)[[NSString alloc] initWithCharacters:s->c length:s->n]; }
JSStringRef JSStringCreateWithUTF8CString(const char *s) { @autoreleasepool { return JSStringCreateWithCFString((CFStringRef)(s ? [NSString stringWithUTF8String:s] ?: @"" : @"")); } }
JSStringRef JSStringRetain(JSStringRef s) { if (s) __sync_fetch_and_add(&s->refs, 1); return s; }
void JSStringRelease(JSStringRef s) { if (s && __sync_sub_and_fetch(&s->refs, 1) == 0) free(s); }
size_t JSStringGetLength(JSStringRef s) { return s ? s->n : 0; }
const JSChar *JSStringGetCharactersPtr(JSStringRef s) { return s ? s->c : NULL; }
size_t JSStringGetMaximumUTF8CStringSize(JSStringRef s) { return s->n * 3 + 1; }
static size_t utf8(JSStringRef s, char *b, size_t cap) {   /* whole characters only, and the zero, which is counted */
    size_t k = 0; if (!cap) return 0;
    for (size_t i = 0; i < s->n; i++) {
        uint32_t c = s->c[i]; if (c >> 10 == 0x36 && i + 1 < s->n && s->c[i + 1] >> 10 == 0x37) c = 0x10000 + ((c & 0x3FF) << 10) + (s->c[++i] & 0x3FF); else if (c >> 11 == 0x1B) c = 0xFFFD;
        int n = c < 0x80 ? 1 : c < 0x800 ? 2 : c < 0x10000 ? 3 : 4; if (k + n >= cap) break;
        if (n == 1) b[k] = (char)c; else { for (int j = n - 1; j; j--, c >>= 6) b[k + j] = (char)(0x80 | (c & 0x3F)); b[k] = (char)((0xF00 >> n & 0xFF) | c); }
        k += n;
    }
    b[k] = 0; return k + 1;
}
size_t JSStringGetUTF8CString(JSStringRef s, char *b, size_t cap) { return s && b ? utf8(s, b, cap) : 0; }
bool JSStringIsEqual(JSStringRef a, JSStringRef b) { return a == b || (a && b && a->n == b->n && !memcmp(a->c, b->c, a->n * 2)); }
bool JSStringIsEqualToUTF8CString(JSStringRef a, const char *b) { JSStringRef s = JSStringCreateWithUTF8CString(b); bool r = JSStringIsEqual(a, s); JSStringRelease(s); return r; }
static char *cstr(JSStringRef s, size_t *n) { size_t cap = s ? s->n * 3 + 1 : 1; char *b = malloc(cap); b[0] = 0; size_t k = s ? utf8(s, b, cap) - 1 : 0; if (n) *n = k; return b; }
static QValue qstr(Ctx *c, JSStringRef s) { return s ? JS_NewStringUTF16(c->q, s->c, s->n) : JS_NewString(c->q, ""); }
static JSAtom atom(Ctx *c, JSStringRef s) { QValue v = qstr(c, s); JSAtom a = JS_ValueToAtom(c->q, v); JS_FreeValue(c->q, v); return a; }
static JSStringRef from_q(Ctx *c, QValue v) { size_t n; const uint16_t *s = JS_ToCStringLenUTF16(c->q, &n, v); if (!s) return NULL; JSStringRef r = JSStringCreateWithCharacters(s, n); JS_FreeCStringUTF16(c->q, s); return r; }
static JSStringRef from_atom(Ctx *c, JSAtom a) { QValue v = JS_AtomToString(c->q, a); JSStringRef r = from_q(c, v); JS_FreeValue(c->q, v); return r; }

/* ===================================================================== groups and contexts */
static JSClassExoticMethods exotic;
static void obj_final(JSRuntime *rt, JSValueConst v);
static QValue obj_call(QContext *q, JSValueConst f, JSValueConst self, int n, JSValueConst *a, int flags);
JSContextGroupRef JSContextGroupCreate(void) {
    Group *g = calloc(1, sizeof *g); g->refs = 1; g->rt = JS_NewRuntime(); g->tab = calloc(g->cap = 256, sizeof(box *));
    pthread_mutexattr_t a; pthread_mutexattr_init(&a); pthread_mutexattr_settype(&a, PTHREAD_MUTEX_RECURSIVE); pthread_mutex_init(&g->lock, &a);
    JS_NewClassID(g->rt, &g->obj); JS_NewClassID(g->rt, &g->fun); JS_NewClassID(g->rt, &g->nat);
    JS_NewClass(g->rt, g->obj, &(JSClassDef){"CallbackObject", .finalizer = obj_final, .exotic = &exotic});
    JS_NewClass(g->rt, g->fun, &(JSClassDef){"CallbackFunction", .finalizer = obj_final, .call = obj_call, .exotic = &exotic});
    JS_NewClass(g->rt, g->nat, &(JSClassDef){"NativeObject", .finalizer = obj_final});
    return g;
}
JSContextGroupRef JSContextGroupRetain(JSContextGroupRef g) { __sync_fetch_and_add(&((Group *)g)->refs, 1); return g; }
void JSContextGroupRelease(JSContextGroupRef r) {
    Group *g = (Group *)r; if (!g || __sync_sub_and_fetch(&g->refs, 1)) return;
    pthread_mutex_lock(&g->lock); g->depth = 1; box **t = g->tab; g->tab = calloc(g->cap, sizeof(box *)); g->n = 0;
    for (size_t i = 0; i < g->cap; i++) for (box *b = t[i], *n; b; b = n) { n = b->next; JS_FreeValueRT(g->rt, b->v); free(b); }
    free(t); JS_RunGC(g->rt); JS_FreeRuntime(g->rt); pthread_mutex_unlock(&g->lock); pthread_mutex_destroy(&g->lock); free(g->tab); free(g->temp); free(g);
}
static QValue make(Ctx *c, JSClassRef k, void *priv, bool fun);
JSGlobalContextRef JSGlobalContextCreateInGroup(JSContextGroupRef group, JSClassRef k) {
    Ctx *c = calloc(1, sizeof *c); c->refs = 1; c->g = group ? (Group *)JSContextGroupRetain(group) : (Group *)JSContextGroupCreate();
    pthread_mutex_lock(&c->g->lock); c->q = JS_NewContext(c->g->rt); JS_SetContextOpaque(c->q, c); pthread_mutex_unlock(&c->g->lock);
    enter(c);
    static const char con[] = "Object.defineProperty(globalThis,'console',{writable:true,configurable:true,value:{}});for(const k of ['log','info','warn','error','debug','assert','time','timeEnd','trace','dir','count','group','groupEnd','table','clear'])console[k]=function(){}";
    JS_FreeValue(c->q, JS_Eval(c->q, con, sizeof con - 1, "", 0));   /* as on a Mac, where what it says goes to the inspector */
    if (k) { QValue gl = JS_GetGlobalObject(c->q), p = make(c, k, NULL, false); JS_SetPrototype(c->q, gl, p); JS_FreeValue(c->q, p); JS_FreeValue(c->q, gl); }   /* the class's values and functions, through the prototype */
    leave(c); return (JSGlobalContextRef)c;
}
JSGlobalContextRef JSGlobalContextCreate(JSClassRef k) { return JSGlobalContextCreateInGroup(NULL, k); }
JSGlobalContextRef JSGlobalContextRetain(JSGlobalContextRef c) { __sync_fetch_and_add(&CTX(c)->refs, 1); return c; }
void JSGlobalContextRelease(JSGlobalContextRef r) {
    Ctx *c = CTX(r); if (!c || __sync_sub_and_fetch(&c->refs, 1)) return;
    Group *g = c->g; pthread_mutex_lock(&g->lock); g->depth++;
    for (proto *p = c->protos, *n; p; p = n) { n = p->next; JS_FreeValue(c->q, p->v); free(p); }
    c->protos = NULL;
    /* the realm lives on in what is left of it (a box, a value of another context): its functions find no Ctx then */
    JS_SetContextOpaque(c->q, NULL); JS_FreeContext(c->q); JS_RunGC(g->rt);
    g->depth--; pthread_mutex_unlock(&g->lock); [c->wrappers release]; JSStringRelease(c->name); free(c); JSContextGroupRelease(g);
}
JSObjectRef JSContextGetGlobalObject(JSContextRef c) { enter(CTX(c)); return (JSObjectRef)ret(CTX(c), JS_GetGlobalObject(CTX(c)->q), NULL); }
JSContextGroupRef JSContextGetGroup(JSContextRef c) { return CTX(c)->g; }
JSGlobalContextRef JSContextGetGlobalContext(JSContextRef c) { return (JSGlobalContextRef)c; }
JSStringRef JSGlobalContextCopyName(JSGlobalContextRef c) { return JSStringRetain(CTX(c)->name); }
void JSGlobalContextSetName(JSGlobalContextRef c, JSStringRef n) { JSStringRetain(n); JSStringRelease(CTX(c)->name); CTX(c)->name = n; }
bool JSGlobalContextIsInspectable(JSGlobalContextRef c) { return CTX(c)->inspect; }
void JSGlobalContextSetInspectable(JSGlobalContextRef c, bool f) { CTX(c)->inspect = f; }
void JSGarbageCollect(JSContextRef c) { if (!c) return; enter(CTX(c)); JS_RunGC(CTX(c)->g->rt); leave(CTX(c)); }

static QValue eval(Ctx *c, JSStringRef s, JSValueRef self, JSStringRef url, int line, int flags) {
    size_t n; char *t = cstr(s, &n), *u = cstr(url, NULL); JSEvalOptions o = {JS_EVAL_OPTIONS_VERSION, JS_EVAL_TYPE_GLOBAL | flags, u, line > 0 ? line : 1};
    QValue th = self ? in(c, self) : JS_GetGlobalObject(c->q), v = JS_EvalThis2(c->q, th, t, n, &o);
    JS_FreeValue(c->q, th); free(t); free(u); return v;
}
JSValueRef JSEvaluateScript(JSContextRef r, JSStringRef s, JSObjectRef self, JSStringRef url, int line, JSValueRef *e) { Ctx *c = CTX(r); enter(c); return ret(c, eval(c, s, self, url, line, 0), e); }
bool JSCheckScriptSyntax(JSContextRef r, JSStringRef s, JSStringRef url, int line, JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue v = eval(c, s, NULL, url, line, JS_EVAL_FLAG_COMPILE_ONLY); bool ok = !threw(c, v, e); if (ok) JS_FreeValue(c->q, v); leave(c); return ok; }

/* ===================================================================== values */
static JSType type_of(QValue v) { return JS_IsUndefined(v) || JS_IsUninitialized(v) ? kJSTypeUndefined : JS_IsNull(v) ? kJSTypeNull : JS_IsBool(v) ? kJSTypeBoolean : JS_IsNumber(v) ? kJSTypeNumber : JS_IsString(v) ? kJSTypeString : JS_IsSymbol(v) ? kJSTypeSymbol : JS_IsBigInt(v) ? kJSTypeBigInt : kJSTypeObject; }
JSType JSValueGetType(JSContextRef c, JSValueRef v) { return v ? type_of(BOX(v)->v) : kJSTypeNull; }
#define IS(n) bool JSValueIs##n(JSContextRef c, JSValueRef v) { return JSValueGetType(c, v) == kJSType##n; }
IS(Undefined) IS(Null) IS(Boolean) IS(Number) IS(String) IS(Symbol) IS(BigInt) IS(Object)
bool JSValueIsArray(JSContextRef c, JSValueRef v) { return v && JS_IsArray(BOX(v)->v); }
bool JSValueIsDate(JSContextRef c, JSValueRef v) { return v && JS_IsDate(BOX(v)->v); }
bool JSValueIsEqual(JSContextRef r, JSValueRef a, JSValueRef b, JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue x = in(c, a), y = in(c, b); int k = JS_IsEqual(c->q, x, y); JS_FreeValue(c->q, x); JS_FreeValue(c->q, y); return yes(c, k, e); }
bool JSValueIsStrictEqual(JSContextRef r, JSValueRef a, JSValueRef b) { Ctx *c = CTX(r); enter(c); QValue x = in(c, a), y = in(c, b); bool k = JS_IsStrictEqual(c->q, x, y); JS_FreeValue(c->q, x); JS_FreeValue(c->q, y); leave(c); return k; }
bool JSValueIsInstanceOfConstructor(JSContextRef r, JSValueRef v, JSObjectRef k, JSValueRef *e) { Ctx *c = CTX(r); enter(c); return yes(c, JS_IsInstanceOf(c->q, BOX(v)->v, BOX(k)->v), e); }
#define MAKE(expr) { Ctx *c = CTX(r); enter(c); return ret(c, expr, NULL); }
JSValueRef JSValueMakeUndefined(JSContextRef r) MAKE(JS_UNDEFINED)
JSValueRef JSValueMakeNull(JSContextRef r) MAKE(JS_NULL)
JSValueRef JSValueMakeBoolean(JSContextRef r, bool b) MAKE(JS_NewBool(c->q, b))
JSValueRef JSValueMakeNumber(JSContextRef r, double d) MAKE(JS_NewNumber(c->q, d))
JSValueRef JSValueMakeString(JSContextRef r, JSStringRef s) MAKE(qstr(c, s))
static QValue parse(Ctx *c, JSStringRef s) { size_t n; char *t = cstr(s, &n); QValue v = JS_ParseJSON(c->q, t, n, ""); free(t); return v; }
JSValueRef JSValueMakeFromJSONString(JSContextRef r, JSStringRef s) MAKE(parse(c, s))
static QValue symbol(Ctx *c, JSStringRef s) { char *t = cstr(s, NULL); QValue v = JS_NewSymbol(c->q, t, false); free(t); return v; }
JSValueRef JSValueMakeSymbol(JSContextRef r, JSStringRef s) MAKE(symbol(c, s))
JSStringRef JSValueCreateJSONString(JSContextRef r, JSValueRef v, unsigned indent, JSValueRef *e) {
    Ctx *c = CTX(r); enter(c); QValue x = in(c, v), j = JS_JSONStringify(c->q, x, JS_UNDEFINED, JS_NewInt32(c->q, (int)indent)); JS_FreeValue(c->q, x);
    JSStringRef s = threw(c, j, e) || JS_IsUndefined(j) ? NULL : from_q(c, j); JS_FreeValue(c->q, j); leave(c); return s;
}
bool JSValueToBoolean(JSContextRef r, JSValueRef v) { return v && JS_ToBool(CTX(r)->q, BOX(v)->v) > 0; }
double JSValueToNumber(JSContextRef r, JSValueRef v, JSValueRef *e) { Ctx *c = CTX(r); double d = NAN; enter(c); QValue x = in(c, v); if (JS_ToFloat64(c->q, &d, x) < 0) { threw(c, JS_EXCEPTION, e); d = NAN; } JS_FreeValue(c->q, x); leave(c); return d; }
JSStringRef JSValueToStringCopy(JSContextRef r, JSValueRef v, JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue x = in(c, v); JSStringRef s = from_q(c, x); if (!s) threw(c, JS_EXCEPTION, e); JS_FreeValue(c->q, x); leave(c); return s; }
JSObjectRef JSValueToObject(JSContextRef r, JSValueRef v, JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue x = in(c, v), o = JS_ToObject(c->q, x); JS_FreeValue(c->q, x); return (JSObjectRef)ret(c, o, e); }
void JSValueProtect(JSContextRef r, JSValueRef v) { if (!v) return; enter(CTX(r)); BOX(v)->protect++; leave(CTX(r)); }
void JSValueUnprotect(JSContextRef r, JSValueRef v) { if (!v) return; enter(CTX(r)); if (BOX(v)->protect > 0 && !--BOX(v)->protect && !BOX(v)->temp) unbox(CTX(r)->g, BOX(v)); leave(CTX(r)); }

/* ===================================================================== classes and objects */
const JSClassDefinition kJSClassDefinitionEmpty = {0};
JSClassRef JSClassRetain(JSClassRef k) { if (k) __sync_fetch_and_add(&k->refs, 1); return k; }
void JSClassRelease(JSClassRef k) {
    if (!k || __sync_sub_and_fetch(&k->refs, 1)) return;
    if (k->d.staticValues) { for (const JSStaticValue *v = k->d.staticValues; v->name; v++) free((char *)v->name); free((void *)k->d.staticValues); }
    if (k->d.staticFunctions) { for (const JSStaticFunction *v = k->d.staticFunctions; v->name; v++) free((char *)v->name); free((void *)k->d.staticFunctions); }
    free((char *)k->d.className); JSClassRelease(k->d.parentClass); free(k);
}
JSClassRef JSClassCreate(const JSClassDefinition *d) {
    JSClassRef k = calloc(1, sizeof *k); k->refs = 1; k->d = *d; k->d.className = strdup(d->className ?: "Object"); JSClassRetain(k->d.parentClass);
    if (d->staticValues) { size_t n = 0; while (d->staticValues[n].name) n++; JSStaticValue *v = calloc(n + 1, sizeof *v); for (size_t i = 0; i < n; i++) { v[i] = d->staticValues[i]; v[i].name = strdup(v[i].name); } k->d.staticValues = v; }
    if (d->staticFunctions) { size_t n = 0; while (d->staticFunctions[n].name) n++; JSStaticFunction *v = calloc(n + 1, sizeof *v); for (size_t i = 0; i < n; i++) { v[i] = d->staticFunctions[i]; v[i].name = strdup(v[i].name); } k->d.staticFunctions = v; }
    return k;
}
static data *data_of(QValue v) { JSClassID id; if (!JS_IsObject(v)) return NULL; void *p = JS_GetAnyOpaque(v, &id); if (!p) return NULL; const char *n = NULL; (void)n; return p; }
static data *mine(Group *g, QValue v) { JSClassID id = JS_GetClassID(v); return JS_IsObject(v) && (id == g->obj || id == g->fun || id == g->nat) ? JS_GetOpaque(v, id) : NULL; }
static QValue class_proto(Ctx *c, JSClassRef k) {   /* borrowed: what instances have in common, for instanceof */
    for (proto *p = c->protos; p; p = p->next) if (p->key == k) return p->v;
    proto *p = calloc(1, sizeof *p); p->key = JSClassRetain(k);   /* kept with the context */
    if (k->d.parentClass) p->v = JS_NewObjectProto(c->q, class_proto(c, k->d.parentClass)); else p->v = JS_NewObject(c->q);
    p->next = c->protos; c->protos = p; return p->v;
}
static void init(Ctx *c, JSClassRef k, box *b) { if (!k) return; init(c, k->d.parentClass, b); if (k->d.initialize) k->d.initialize((JSContextRef)c, (JSObjectRef)b); }
static QValue make(Ctx *c, JSClassRef k, void *priv, bool fun) {
    if (!k) return JS_NewObject(c->q);
    for (JSClassRef p = k; p; p = p->d.parentClass) if (p->d.callAsFunction || p->d.callAsConstructor) fun = true;
    QValue pr = fun && !k->d.staticFunctions && !k->d.staticValues ? JS_GetFunctionProto(c->q) : JS_DupValue(c->q, class_proto(c, k)), v = JS_NewObjectProtoClass(c->q, pr, fun ? c->g->fun : c->g->obj); JS_FreeValue(c->q, pr);
    data *d = calloc(1, sizeof *d); d->c = JSClassRetain(k); d->priv = priv; JS_SetOpaque(v, d);
    for (JSClassRef p = k; p; p = p->d.parentClass) if (p->d.callAsConstructor) { JS_SetConstructorBit(c->q, v, true); break; }
    init(c, k, box_of(c->g, JS_DupValue(c->q, v))); return v;
}
static void obj_final(JSRuntime *rt, JSValueConst v) {
    JSClassID id; data *d = JS_GetAnyOpaque(v, &id); if (!d) return;
    box b = {v}; for (JSClassRef k = d->c; k; k = k->d.parentClass) if (k->d.finalize) k->d.finalize((JSObjectRef)&b);
    if (d->obj) { if (class_isMetaClass(object_getClass(d->obj))) ; else [d->obj autorelease]; }   /* later: its dealloc could come back here */
    JSClassRelease(d->c); free(d);
}
void *JSObjectGetPrivate(JSObjectRef o) { data *d = o ? data_of(BOX(o)->v) : NULL; return d ? d->priv : NULL; }
bool JSObjectSetPrivate(JSObjectRef o, void *p) { data *d = o ? data_of(BOX(o)->v) : NULL; if (d) d->priv = p; return d != NULL; }
bool JSValueIsObjectOfClass(JSContextRef c, JSValueRef v, JSClassRef k) { data *d = v ? mine(CTX(c)->g, BOX(v)->v) : NULL; for (JSClassRef p = d ? d->c : NULL; p; p = p->d.parentClass) if (p == k) return true; return false; }
JSObjectRef JSObjectMake(JSContextRef r, JSClassRef k, void *priv) { Ctx *c = CTX(r); enter(c); return (JSObjectRef)ret(c, make(c, k, priv, false), NULL); }

/* what native code gives back to JavaScript: the value, or its exception */
static QValue back(Ctx *c, JSValueRef r, JSValueRef e, size_t mark) { QValue v = e ? JS_Throw(c->q, in(c, e)) : r ? in(c, r) : JS_UNDEFINED; drop_temp(c->g, mark); return v; }
static QValue obj_call(QContext *q, JSValueConst f, JSValueConst self, int n, JSValueConst *a, int flags) {
    Ctx *c = OWN(q); data *d = c ? mine(c->g, f) : NULL; if (!d) return JS_ThrowTypeError(q, "not a function");
    size_t mark = c->g->ntemp; c->g->depth += 2; JSValueRef e = NULL, r = NULL, args[n + 1]; bool found = false;
    for (int i = 0; i < n; i++) args[i] = out(c, JS_DupValue(q, a[i]));
    JSObjectRef fo = (JSObjectRef)out(c, JS_DupValue(q, f));
    for (JSClassRef k = d->c; k && !found; k = k->d.parentClass) {
        if (flags & JS_CALL_FLAG_CONSTRUCTOR) { if ((found = k->d.callAsConstructor != NULL)) r = k->d.callAsConstructor((JSContextRef)c, fo, n, args, &e); }
        else if ((found = k->d.callAsFunction != NULL)) { QValue t = JS_IsObject(self) ? JS_DupValue(q, self) : JS_GetGlobalObject(q); r = k->d.callAsFunction((JSContextRef)c, fo, (JSObjectRef)out(c, t), n, args, &e); }
    }
    QValue v = found ? back(c, r, e, mark) : (drop_temp(c->g, mark), JS_ThrowTypeError(q, "not a function")); c->g->depth -= 2; return v;
}
static QValue function(Ctx *c, const char *name, JSObjectCallAsFunctionCallback cb) {
    JSClassDefinition d = {.className = name, .callAsFunction = cb}; JSClassRef k = JSClassCreate(&d); QValue v = make(c, k, NULL, true); JSClassRelease(k);
    JS_DefinePropertyValueStr(c->q, v, "name", JS_NewString(c->q, name), JS_PROP_CONFIGURABLE); return v;
}
static int flags_of(JSPropertyAttributes a) { return (a & kJSPropertyAttributeReadOnly ? 0 : JS_PROP_WRITABLE) | (a & kJSPropertyAttributeDontEnum ? 0 : JS_PROP_ENUMERABLE) | (a & kJSPropertyAttributeDontDelete ? 0 : JS_PROP_CONFIGURABLE); }
/* the class's values and functions; the object's own properties have been looked at before */
static int x_get(QContext *q, JSPropertyDescriptor *desc, JSValueConst o, JSAtom a) {
    Ctx *c = OWN(q); data *d = c ? mine(c->g, o) : NULL; if (!d || !d->c) return 0;
    QValue nv = JS_AtomToValue(q, a); bool str = !JS_IsSymbol(nv); JS_FreeValue(q, nv); if (!str) return 0;
    size_t mark = c->g->ntemp; c->g->depth += 2; JSStringRef s = from_atom(c, a); char *name = cstr(s, NULL); JSObjectRef ob = (JSObjectRef)out(c, JS_DupValue(q, o)); JSValueRef r = NULL, e = NULL; int found = 0, fl = JS_PROP_C_W_E; QValue v = JS_UNDEFINED;
    for (JSClassRef k = d->c; k && !found && !e; k = k->d.parentClass) {
        if (k->d.hasProperty && !k->d.hasProperty((JSContextRef)c, ob, s)) ; else if (k->d.getProperty) { r = k->d.getProperty((JSContextRef)c, ob, s, &e); found = r != NULL; } else if (k->d.hasProperty) found = 1;
        if (!found && !e && k->d.staticValues) for (const JSStaticValue *t = k->d.staticValues; t->name && !found; t++) if (t->getProperty && !strcmp(t->name, name)) { r = t->getProperty((JSContextRef)c, ob, s, &e); found = r != NULL; fl = flags_of(t->attributes); }
        if (!found && !e && k->d.staticFunctions) for (const JSStaticFunction *t = k->d.staticFunctions; t->name && !found; t++) if (t->callAsFunction && !strcmp(t->name, name)) { v = function(c, name, t->callAsFunction); JS_DefinePropertyValue(q, o, a, JS_DupValue(q, v), flags_of(t->attributes) | JS_PROP_NO_EXOTIC); found = 2; fl = flags_of(t->attributes); }
    }
    if (found < 2) v = back(c, r, e, mark); else drop_temp(c->g, mark);
    c->g->depth -= 2; JSStringRelease(s); free(name); if (JS_IsException(v)) return -1;
    if (found && desc) *desc = (JSPropertyDescriptor){fl, v, JS_UNDEFINED, JS_UNDEFINED}; else JS_FreeValue(q, v);
    return found != 0;
}
static int x_set(QContext *q, JSValueConst o, JSAtom a, JSValueConst val, JSValueConst recv, int flags) {
    Ctx *c = OWN(q); data *d = c ? mine(c->g, o) : NULL; QValue nv = JS_AtomToValue(q, a); bool str = !JS_IsSymbol(nv), done = false; JS_FreeValue(q, nv);
    if (d && d->c && str) {
        size_t mark = c->g->ntemp; c->g->depth += 2; JSStringRef s = from_atom(c, a); char *name = cstr(s, NULL); JSObjectRef ob = (JSObjectRef)out(c, JS_DupValue(q, o)); JSValueRef v = out(c, JS_DupValue(q, val)), e = NULL;
        for (JSClassRef k = d->c; k && !done && !e; k = k->d.parentClass) {
            if (k->d.setProperty) done = k->d.setProperty((JSContextRef)c, ob, s, v, &e);
            if (!done && !e && k->d.staticValues) for (const JSStaticValue *t = k->d.staticValues; t->name && !done; t++) if (!strcmp(t->name, name)) { if (t->attributes & kJSPropertyAttributeReadOnly) done = true; else if (t->setProperty) done = t->setProperty((JSContextRef)c, ob, s, v, &e); }
        }
        JSStringRelease(s); free(name); QValue x = back(c, NULL, e, mark); c->g->depth -= 2; if (JS_IsException(x)) return -1;
    }
    return done ? 1 : JS_DefinePropertyValue(q, recv, a, JS_DupValue(q, val), JS_PROP_C_W_E | JS_PROP_NO_EXOTIC);
}
static int x_del(QContext *q, JSValueConst o, JSAtom a) {
    Ctx *c = OWN(q); data *d = c ? mine(c->g, o) : NULL; if (!d || !d->c) return 1;
    size_t mark = c->g->ntemp; c->g->depth += 2; JSStringRef s = from_atom(c, a); JSValueRef e = NULL; JSObjectRef ob = (JSObjectRef)out(c, JS_DupValue(q, o)); bool done = false;
    for (JSClassRef k = d->c; s && k && !done && !e; k = k->d.parentClass) if (k->d.deleteProperty) done = k->d.deleteProperty((JSContextRef)c, ob, s, &e);
    JSStringRelease(s); QValue x = back(c, NULL, e, mark); c->g->depth -= 2; return JS_IsException(x) ? -1 : 1;
}
void JSPropertyNameAccumulatorAddName(JSPropertyNameAccumulatorRef a, JSStringRef s) { if (a->n == a->cap) a->v = realloc(a->v, (a->cap = a->cap ? a->cap * 2 : 16) * sizeof *a->v); a->v[a->n++] = JSStringRetain(s); }
static int x_names(QContext *q, JSPropertyEnum **tab, uint32_t *n, JSValueConst o) {
    Ctx *c = OWN(q); data *d = c ? mine(c->g, o) : NULL; struct OpaqueJSPropertyNameAccumulator a = {0}; *tab = NULL; *n = 0; if (!d || !d->c) return 0;
    size_t mark = c->g->ntemp; c->g->depth += 2; JSObjectRef ob = (JSObjectRef)out(c, JS_DupValue(q, o));
    for (JSClassRef k = d->c; k; k = k->d.parentClass) {
        if (k->d.getPropertyNames) k->d.getPropertyNames((JSContextRef)c, ob, &a);
        if (k->d.staticValues) for (const JSStaticValue *t = k->d.staticValues; t->name; t++) if (!(t->attributes & kJSPropertyAttributeDontEnum)) { JSStringRef s = JSStringCreateWithUTF8CString(t->name); JSPropertyNameAccumulatorAddName(&a, s); JSStringRelease(s); }
    }
    drop_temp(c->g, mark); c->g->depth -= 2;
    if (a.n) { *tab = js_malloc(q, a.n * sizeof **tab); for (size_t i = 0; i < a.n; i++) { (*tab)[i] = (JSPropertyEnum){true, atom(c, a.v[i])}; JSStringRelease(a.v[i]); } *n = (uint32_t)a.n; free(a.v); }
    return 0;
}
static JSClassExoticMethods exotic = {.get_own_property = x_get, .get_own_property_names = x_names, .delete_property = x_del, .set_property = x_set};

JSObjectRef JSObjectMakeFunctionWithCallback(JSContextRef r, JSStringRef name, JSObjectCallAsFunctionCallback cb) { Ctx *c = CTX(r); enter(c); char *n = cstr(name, NULL); QValue v = function(c, n, cb); free(n); return (JSObjectRef)ret(c, v, NULL); }
static JSObjectRef plain_new(JSContextRef c, JSObjectRef f, size_t n, const JSValueRef a[], JSValueRef *e) { data *d = data_of(BOX(f)->v); return JSObjectMake(c, d ? d->priv : NULL, NULL); }
JSObjectRef JSObjectMakeConstructor(JSContextRef r, JSClassRef k, JSObjectCallAsConstructorCallback cb) {
    Ctx *c = CTX(r); enter(c); JSClassDefinition d = {.className = k ? k->d.className : "Object", .callAsConstructor = cb ?: plain_new}; JSClassRef f = JSClassCreate(&d); QValue v = make(c, f, JSClassRetain(k), true); JSClassRelease(f);
    if (k) { QValue p = class_proto(c, k); JS_DefinePropertyValueStr(c->q, v, "prototype", JS_DupValue(c->q, p), 0); JS_DefinePropertyValueStr(c->q, p, "constructor", JS_DupValue(c->q, v), JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE); }
    return (JSObjectRef)ret(c, v, NULL);
}
static QValue construct(Ctx *c, const char *name, size_t n, const JSValueRef a[]) {
    QValue g = JS_GetGlobalObject(c->q), f = JS_GetPropertyStr(c->q, g, name), v[n + 1]; for (size_t i = 0; i < n; i++) v[i] = BOX(a[i])->v;
    QValue o = JS_CallConstructor(c->q, f, (int)n, v); JS_FreeValue(c->q, f); JS_FreeValue(c->q, g); return o;
}
#define NEW(api, name) JSObjectRef api(JSContextRef r, size_t n, const JSValueRef a[], JSValueRef *e) { Ctx *c = CTX(r); enter(c); return (JSObjectRef)ret(c, construct(c, name, n, a), e); }
NEW(JSObjectMakeDate, "Date") NEW(JSObjectMakeError, "Error") NEW(JSObjectMakeRegExp, "RegExp")
JSObjectRef JSObjectMakeArray(JSContextRef r, size_t n, const JSValueRef a[], JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue v = JS_NewArray(c->q); for (size_t i = 0; i < n; i++) JS_SetPropertyUint32(c->q, v, (uint32_t)i, in(c, a[i])); return (JSObjectRef)ret(c, v, e); }
JSObjectRef JSObjectMakeDeferredPromise(JSContextRef r, JSObjectRef *ok, JSObjectRef *no, JSValueRef *e) { Ctx *c = CTX(r); enter(c); QValue f[2], p = JS_NewPromiseCapability(c->q, f); if (!JS_IsException(p)) { JSValueRef a = out(c, f[0]), b = out(c, f[1]); if (ok) *ok = (JSObjectRef)a; if (no) *no = (JSObjectRef)b; } return (JSObjectRef)ret(c, p, e); }
JSObjectRef JSObjectMakeFunction(JSContextRef r, JSStringRef name, unsigned n, const JSStringRef par[], JSStringRef body, JSStringRef url, int line, JSValueRef *e) {
    @autoreleasepool {
        NSMutableString *s = [NSMutableString stringWithString:@"(function "]; NSString *(^t)(JSStringRef) = ^(JSStringRef x) { return [(NSString *)JSStringCopyCFString(NULL, x) autorelease]; };
        if (name) [s appendString:t(name)]; [s appendString:@"("]; for (unsigned i = 0; i < n; i++) { if (i) [s appendString:@","]; [s appendString:t(par[i])]; } [s appendString:@") {\n"]; if (body) [s appendString:t(body)]; [s appendString:@"\n})"];
        JSStringRef src = JSStringCreateWithCFString((CFStringRef)s); JSObjectRef f = (JSObjectRef)JSEvaluateScript(r, src, NULL, url, line - 1, e); JSStringRelease(src); return f;
    }
}
JSValueRef JSObjectGetPrototype(JSContextRef r, JSObjectRef o) MAKE(JS_GetPrototype(c->q, BOX(o)->v))
void JSObjectSetPrototype(JSContextRef r, JSObjectRef o, JSValueRef p) { Ctx *c = CTX(r); enter(c); yes(c, JS_SetPrototype(c->q, BOX(o)->v, BOX(p)->v), NULL); }
static QValue get(Ctx *c, JSObjectRef o, JSAtom a) { QValue v = JS_GetProperty(c->q, BOX(o)->v, a); JS_FreeAtom(c->q, a); return v; }
static int set(Ctx *c, JSObjectRef o, JSAtom a, JSValueRef v, JSPropertyAttributes at) {   /* attributes count for a property that was not there */
    int r = at && !JS_HasProperty(c->q, BOX(o)->v, a) ? JS_DefinePropertyValue(c->q, BOX(o)->v, a, in(c, v), flags_of(at) | JS_PROP_THROW) : JS_SetProperty(c->q, BOX(o)->v, a, in(c, v)); JS_FreeAtom(c->q, a); return r;
}
static int del(Ctx *c, JSObjectRef o, JSAtom a) { int r = JS_DeleteProperty(c->q, BOX(o)->v, a, 0); JS_FreeAtom(c->q, a); return r; }
static int has(Ctx *c, JSObjectRef o, JSAtom a) { int r = JS_HasProperty(c->q, BOX(o)->v, a); JS_FreeAtom(c->q, a); return r; }
#define ON Ctx *c = CTX(r); enter(c);
bool JSObjectHasProperty(JSContextRef r, JSObjectRef o, JSStringRef n) { ON return yes(c, has(c, o, atom(c, n)), NULL); }
JSValueRef JSObjectGetProperty(JSContextRef r, JSObjectRef o, JSStringRef n, JSValueRef *e) { ON return ret(c, get(c, o, atom(c, n)), e); }
void JSObjectSetProperty(JSContextRef r, JSObjectRef o, JSStringRef n, JSValueRef v, JSPropertyAttributes at, JSValueRef *e) { ON yes(c, set(c, o, atom(c, n), v, at), e); }
bool JSObjectDeleteProperty(JSContextRef r, JSObjectRef o, JSStringRef n, JSValueRef *e) { ON return yes(c, del(c, o, atom(c, n)), e); }
#define KEY JS_ValueToAtom(c->q, BOX(k)->v)
bool JSObjectHasPropertyForKey(JSContextRef r, JSObjectRef o, JSValueRef k, JSValueRef *e) { ON return yes(c, has(c, o, KEY), e); }
JSValueRef JSObjectGetPropertyForKey(JSContextRef r, JSObjectRef o, JSValueRef k, JSValueRef *e) { ON return ret(c, get(c, o, KEY), e); }
void JSObjectSetPropertyForKey(JSContextRef r, JSObjectRef o, JSValueRef k, JSValueRef v, JSPropertyAttributes at, JSValueRef *e) { ON yes(c, set(c, o, KEY, v, at), e); }
bool JSObjectDeletePropertyForKey(JSContextRef r, JSObjectRef o, JSValueRef k, JSValueRef *e) { ON return yes(c, del(c, o, KEY), e); }
JSValueRef JSObjectGetPropertyAtIndex(JSContextRef r, JSObjectRef o, unsigned i, JSValueRef *e) { ON return ret(c, JS_GetPropertyUint32(c->q, BOX(o)->v, i), e); }
void JSObjectSetPropertyAtIndex(JSContextRef r, JSObjectRef o, unsigned i, JSValueRef v, JSValueRef *e) { ON yes(c, JS_SetPropertyUint32(c->q, BOX(o)->v, i, in(c, v)), e); }
bool JSObjectIsFunction(JSContextRef r, JSObjectRef o) { return o && JS_IsFunction(CTX(r)->q, BOX(o)->v); }
bool JSObjectIsConstructor(JSContextRef r, JSObjectRef o) { return o && JS_IsConstructor(CTX(r)->q, BOX(o)->v); }
JSValueRef JSObjectCallAsFunction(JSContextRef r, JSObjectRef f, JSObjectRef self, size_t n, const JSValueRef a[], JSValueRef *e) {
    ON QValue v[n + 1], t = self ? in(c, self) : JS_GetGlobalObject(c->q); for (size_t i = 0; i < n; i++) v[i] = BOX(a[i])->v; QValue x = JS_Call(c->q, BOX(f)->v, t, (int)n, v); JS_FreeValue(c->q, t); return ret(c, x, e);
}
JSObjectRef JSObjectCallAsConstructor(JSContextRef r, JSObjectRef f, size_t n, const JSValueRef a[], JSValueRef *e) { ON QValue v[n + 1]; for (size_t i = 0; i < n; i++) v[i] = BOX(a[i])->v; return (JSObjectRef)ret(c, JS_CallConstructor(c->q, BOX(f)->v, (int)n, v), e); }
JSPropertyNameArrayRef JSObjectCopyPropertyNames(JSContextRef r, JSObjectRef o) {   /* those a for-in goes through, the prototypes' too */
    ON JSPropertyNameArrayRef a = calloc(1, sizeof *a); a->refs = 1; QValue p = JS_DupValue(c->q, BOX(o)->v);
    while (JS_IsObject(p)) {
        JSPropertyEnum *t; uint32_t n; if (JS_GetOwnPropertyNames(c->q, &t, &n, p, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) == 0) {
            a->v = realloc(a->v, (a->n + n + 1) * sizeof *a->v);
            for (uint32_t i = 0; i < n; i++) { JSStringRef s = from_atom(c, t[i].atom); bool dup = false; for (size_t j = 0; j < a->n && !dup && !JS_IsArray(p); j++) dup = JSStringIsEqual(a->v[j], s); if (dup) JSStringRelease(s); else a->v[a->n++] = s; }
            JS_FreePropertyEnum(c->q, t, n);
        } else JS_FreeValue(c->q, JS_GetException(c->q));
        QValue up = JS_GetPrototype(c->q, p); JS_FreeValue(c->q, p); p = up;
    }
    JS_FreeValue(c->q, p); leave(c); return a;
}
JSPropertyNameArrayRef JSPropertyNameArrayRetain(JSPropertyNameArrayRef a) { a->refs++; return a; }
void JSPropertyNameArrayRelease(JSPropertyNameArrayRef a) { if (!a || --a->refs) return; for (size_t i = 0; i < a->n; i++) JSStringRelease(a->v[i]); free(a->v); free(a); }
size_t JSPropertyNameArrayGetCount(JSPropertyNameArrayRef a) { return a->n; }
JSStringRef JSPropertyNameArrayGetNameAtIndex(JSPropertyNameArrayRef a, size_t i) { return a->v[i]; }

/* ===================================================================== typed arrays */
static const signed char TO_Q[] = {JS_TYPED_ARRAY_INT8, JS_TYPED_ARRAY_INT16, JS_TYPED_ARRAY_INT32, JS_TYPED_ARRAY_UINT8, JS_TYPED_ARRAY_UINT8C, JS_TYPED_ARRAY_UINT16, JS_TYPED_ARRAY_UINT32, JS_TYPED_ARRAY_FLOAT32, JS_TYPED_ARRAY_FLOAT64, -1, -1, JS_TYPED_ARRAY_BIG_INT64, JS_TYPED_ARRAY_BIG_UINT64};
JSTypedArrayType JSValueGetTypedArrayType(JSContextRef c, JSValueRef v, JSValueRef *e) {
    if (!v || !JS_IsObject(BOX(v)->v)) return kJSTypedArrayTypeNone; if (JS_IsArrayBuffer(BOX(v)->v)) return kJSTypedArrayTypeArrayBuffer;
    int t = JS_GetTypedArrayType(BOX(v)->v); if (t >= 0) for (size_t i = 0; i < sizeof TO_Q; i++) if (TO_Q[i] == t) return (JSTypedArrayType)i; return kJSTypedArrayTypeNone;
}
typedef struct { JSTypedArrayBytesDeallocator f; void *ctx; } dealloc_;
static void *bytes_free(JSRuntime *rt, void *opaque, void *p, size_t n) { dealloc_ *d = opaque; if (!n && d) { if (d->f) d->f(p, d->ctx); free(d); } return NULL; }
static QValue buffer(Ctx *c, void *p, size_t n, JSTypedArrayBytesDeallocator f, void *x) { dealloc_ *d = malloc(sizeof *d); *d = (dealloc_){f, x}; return JS_NewArrayBuffer(c->q, p, n, n, bytes_free, d, false); }
static QValue view(Ctx *c, JSTypedArrayType t, int n, QValue *a) { return t < 0 || t >= (int)sizeof TO_Q || TO_Q[t] < 0 ? JS_ThrowTypeError(c->q, "not a typed array type") : JS_NewTypedArray(c->q, n, a, TO_Q[t]); }
JSObjectRef JSObjectMakeTypedArray(JSContextRef r, JSTypedArrayType t, size_t n, JSValueRef *e) { ON QValue a[1] = {JS_NewInt64(c->q, (int64_t)n)}; return (JSObjectRef)ret(c, view(c, t, 1, a), e); }
JSObjectRef JSObjectMakeTypedArrayWithBytesNoCopy(JSContextRef r, JSTypedArrayType t, void *p, size_t n, JSTypedArrayBytesDeallocator f, void *x, JSValueRef *e) { ON QValue b = buffer(c, p, n, f, x); if (JS_IsException(b) || t == kJSTypedArrayTypeArrayBuffer) return (JSObjectRef)ret(c, b, e); QValue v = view(c, t, 1, &b); JS_FreeValue(c->q, b); return (JSObjectRef)ret(c, v, e); }
JSObjectRef JSObjectMakeTypedArrayWithArrayBuffer(JSContextRef r, JSTypedArrayType t, JSObjectRef b, JSValueRef *e) { ON return (JSObjectRef)ret(c, view(c, t, 1, &BOX(b)->v), e); }
JSObjectRef JSObjectMakeTypedArrayWithArrayBufferAndOffset(JSContextRef r, JSTypedArrayType t, JSObjectRef b, size_t off, size_t n, JSValueRef *e) { ON QValue a[3] = {BOX(b)->v, JS_NewInt64(c->q, (int64_t)off), JS_NewInt64(c->q, (int64_t)n)}; return (JSObjectRef)ret(c, view(c, t, 3, a), e); }
JSObjectRef JSObjectMakeArrayBufferWithBytesNoCopy(JSContextRef r, void *p, size_t n, JSTypedArrayBytesDeallocator f, void *x, JSValueRef *e) { ON return (JSObjectRef)ret(c, buffer(c, p, n, f, x), e); }
/* a view's place in its buffer; the buffer is alive as long as the view is */
static bool span(Ctx *c, JSObjectRef o, uint8_t **p, size_t *off, size_t *len, size_t *each, JSValueRef *e) {
    QValue b = JS_GetTypedArrayBuffer(c->q, BOX(o)->v, off, len, each); if (threw(c, b, e)) return false; size_t n; *p = JS_GetArrayBuffer(c->q, &n, b); JS_FreeValue(c->q, b); return true;
}
#define SPAN(t, want) { ON uint8_t *p; size_t off = 0, len = 0, each = 1; t v = 0; if (span(c, o, &p, &off, &len, &each, e)) v = (want); leave(c); return v; }
void *JSObjectGetTypedArrayBytesPtr(JSContextRef r, JSObjectRef o, JSValueRef *e) SPAN(void *, p)   /* the buffer's start, as Apple's */
size_t JSObjectGetTypedArrayLength(JSContextRef r, JSObjectRef o, JSValueRef *e) SPAN(size_t, each ? len / each : 0)
size_t JSObjectGetTypedArrayByteLength(JSContextRef r, JSObjectRef o, JSValueRef *e) SPAN(size_t, len)
size_t JSObjectGetTypedArrayByteOffset(JSContextRef r, JSObjectRef o, JSValueRef *e) SPAN(size_t, off)
JSObjectRef JSObjectGetTypedArrayBuffer(JSContextRef r, JSObjectRef o, JSValueRef *e) { ON size_t a, b, k; return (JSObjectRef)ret(c, JS_GetTypedArrayBuffer(c->q, BOX(o)->v, &a, &b, &k), e); }
void *JSObjectGetArrayBufferBytesPtr(JSContextRef r, JSObjectRef o, JSValueRef *e) { ON size_t n; uint8_t *p = JS_GetArrayBuffer(c->q, &n, BOX(o)->v); if (!p && JS_HasException(c->q)) threw(c, JS_EXCEPTION, e); leave(c); return p; }
size_t JSObjectGetArrayBufferByteLength(JSContextRef r, JSObjectRef o, JSValueRef *e) { ON size_t n = 0; if (!JS_GetArrayBuffer(c->q, &n, BOX(o)->v)) { n = 0; if (JS_HasException(c->q)) threw(c, JS_EXCEPTION, e); } leave(c); return n; }

/* ===================================================================== Objective-C: values */
@interface JSVirtualMachine () { @public Group *_g; } @end
@interface JSContext () { @public Ctx *_c; JSVirtualMachine *_vm; } + (JSContext *)_of:(Ctx *)c; - (void)_threw; @end
@interface JSValue () { @public QValue _v; JSContext *_ctx; } + (JSValue *)_take:(QValue)v in:(JSContext *)c; @end
NSString *const JSPropertyDescriptorWritableKey = @"writable", *const JSPropertyDescriptorEnumerableKey = @"enumerable", *const JSPropertyDescriptorConfigurableKey = @"configurable",
    *const JSPropertyDescriptorValueKey = @"value", *const JSPropertyDescriptorGetKey = @"get", *const JSPropertyDescriptorSetKey = @"set";
static QValue wrap(JSContext *x, id o);
static NSString *str(Ctx *c, QValue v) { size_t n; const uint16_t *s = JS_ToCStringLenUTF16(c->q, &n, v); if (!s) return nil; NSString *r = [NSString stringWithCharacters:s length:n]; JS_FreeCStringUTF16(c->q, s); return r; }
static QValue to_js(JSContext *x, id o, NSMutableDictionary *seen) {
    QContext *q = x->_c->q; if (!o) return JS_UNDEFINED; if ((id)o == [NSNull null]) return JS_NULL;
    if ([o isKindOfClass:[JSValue class]]) return JS_DupValue(q, ((JSValue *)o)->_v);
    if ([o isKindOfClass:[NSString class]]) { NSUInteger n = [o length]; uint16_t *b = malloc(n * 2 + 2); [o getCharacters:b range:NSMakeRange(0, n)]; QValue v = JS_NewStringUTF16(q, b, n); free(b); return v; }
    if ([o isKindOfClass:[NSNumber class]]) { if (o == (id)kCFBooleanTrue || o == (id)kCFBooleanFalse) return JS_NewBool(q, [o boolValue]); return JS_NewNumber(q, [o doubleValue]); }
    if ([o isKindOfClass:[NSDate class]]) return JS_NewDate(q, [o timeIntervalSince1970] * 1000);
    bool arr = [o isKindOfClass:[NSArray class]]; if (!arr && ![o isKindOfClass:[NSDictionary class]]) return wrap(x, o);
    NSValue *k = [NSValue valueWithPointer:o]; if (!seen) seen = [NSMutableDictionary dictionary]; JSValue *was = seen[k]; if (was) return JS_DupValue(q, was->_v);
    QValue v = arr ? JS_NewArray(q) : JS_NewObject(q); seen[k] = [JSValue _take:JS_DupValue(q, v) in:x]; uint32_t i = 0;
    if (arr) for (id e in o) JS_SetPropertyUint32(q, v, i++, to_js(x, e, seen));
    else for (id e in o) if ([e isKindOfClass:[NSString class]]) { QValue n = to_js(x, e, nil); JSAtom a = JS_ValueToAtom(q, n); JS_FreeValue(q, n); JS_DefinePropertyValue(q, v, a, to_js(x, [o objectForKey:e], seen), JS_PROP_C_W_E); JS_FreeAtom(q, a); }
    return v;
}
static id to_objc(JSContext *x, QValue v, NSMutableDictionary *seen) {
    Ctx *c = x->_c; QContext *q = c->q;
    switch (type_of(v)) {
    case kJSTypeUndefined: return nil; case kJSTypeNull: return [NSNull null]; case kJSTypeBoolean: return [NSNumber numberWithBool:JS_ToBool(q, v) > 0];
    case kJSTypeNumber: { if (JS_VALUE_GET_TAG(v) == JS_TAG_INT) return [NSNumber numberWithInt:JS_VALUE_GET_INT(v)]; double d = 0; JS_ToFloat64(q, &d, v); return [NSNumber numberWithDouble:d]; }
    case kJSTypeString: return str(c, v); case kJSTypeSymbol: return nil;
    case kJSTypeBigInt: { NSString *s = str(c, v); return [NSNumber numberWithLongLong:[s longLongValue]]; }
    case kJSTypeObject: break;
    }
    data *d = mine(c->g, v); if (d && d->obj) return [[d->obj retain] autorelease];
    if (JS_IsDate(v)) { double t = 0; JS_ToFloat64(q, &t, v); return [NSDate dateWithTimeIntervalSince1970:t / 1000]; }
    NSValue *k = [NSValue valueWithPointer:JS_VALUE_GET_PTR(v)]; if (!seen) seen = [NSMutableDictionary dictionary]; if (seen[k]) return seen[k];
    if (JS_IsArray(v)) { NSMutableArray *a = [NSMutableArray array]; seen[k] = a; int64_t n = 0; JS_GetLength(q, v, &n); for (int64_t i = 0; i < n; i++) { QValue e = JS_GetPropertyInt64(q, v, i); [a addObject:to_objc(x, e, seen) ?: [NSNull null]]; JS_FreeValue(q, e); } return a; }
    NSMutableDictionary *m = [NSMutableDictionary dictionary]; seen[k] = m; JSPropertyEnum *t; uint32_t n;
    if (JS_GetOwnPropertyNames(q, &t, &n, v, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) < 0) return m;
    for (uint32_t i = 0; i < n; i++) { QValue e = JS_GetProperty(q, v, t[i].atom), s = JS_AtomToString(q, t[i].atom); if (JS_IsException(e)) JS_FreeValue(q, JS_GetException(q)); else { id o = to_objc(x, e, seen); if (o) m[str(c, s)] = o; } JS_FreeValue(q, e); JS_FreeValue(q, s); }
    JS_FreePropertyEnum(q, t, n); return m;
}

/* ===================================================================== Objective-C: calls from JavaScript */
typedef struct call { JSContext *x; id self, callee, args; struct call *up; } call;
static __thread call *g_call;
static const char *bare(const char *t) { while (*t && strchr("rnNoORVA", *t)) t++; return t; }
static Class named(const char *t) { const char *a = strchr(t, '"'), *b = a ? strchr(a + 1, '"') : NULL; if (!b || a != t + 1) return Nil; char n[256]; snprintf(n, sizeof n, "%.*s", (int)(b - a - 1), a + 1); n[strcspn(n, "<")] = 0; return n[0] ? objc_getClass(n) : Nil; }
/* one value as the C type `t`, into b; an object that has to stay goes to the pool */
static bool to_c(JSContext *x, QValue v, const char *t, void *b) {
    QContext *q = x->_c->q; double d = 0; t = bare(t);
#define NUM(ch, ty) case ch: if (JS_ToFloat64(q, &d, v) < 0) return false; *(ty *)b = isnan(d) || isinf(d) ? 0 : (ty)d; return true;
    switch (*t) {
    case 'c': case 'B': *(BOOL *)b = JS_ToBool(q, v) > 0; return true;
    NUM('C', unsigned char) NUM('s', short) NUM('S', unsigned short) NUM('i', int) NUM('I', unsigned) NUM('l', int) NUM('L', unsigned) NUM('q', long long) NUM('Q', unsigned long long)
    case 'f': if (JS_ToFloat64(q, &d, v) < 0) return false; *(float *)b = (float)d; return true;
    case 'd': if (JS_ToFloat64(q, &d, v) < 0) return false; *(double *)b = d; return true;
    case '#': { id o = to_objc(x, v, nil); *(Class *)b = o && class_isMetaClass(object_getClass(o)) ? (Class)o : Nil; return true; }
    case '@': {
        Class k = named(t); id o = nil; JSValue *w = [JSValue _take:JS_DupValue(q, v) in:x];
        if (t[1] == '?') { data *n = mine(x->_c->g, v); *(id *)b = n ? n->obj : nil; return true; }
        if (!k) o = to_objc(x, v, nil); else if (k == [JSValue class]) o = w; else if (k == [NSString class]) { o = str(x->_c, v); if (!o) return false; }
        else if (JS_IsNull(v) || JS_IsUndefined(v)) o = nil; else if (k == [NSNumber class]) o = [w toNumber]; else if (k == [NSDate class]) o = [w toDate]; else if (k == [NSArray class]) o = [w toArray]; else if (k == [NSDictionary class]) o = [w toDictionary];
        else { o = to_objc(x, v, nil); if (o && ![o isKindOfClass:k]) { JS_ThrowTypeError(q, "Argument does not match Objective-C Class"); return false; } }
        *(id *)b = o; return true;
    }
    case '{': {
        JSValue *w = [JSValue _take:JS_DupValue(q, v) in:x];
        if (!strncmp(t, "{CGRect", 7) || !strncmp(t, "{_NSRect", 8)) { *(CGRect *)b = [w toRect]; return true; } if (!strncmp(t, "{CGPoint", 8) || !strncmp(t, "{_NSPoint", 9)) { *(CGPoint *)b = [w toPoint]; return true; }
        if (!strncmp(t, "{CGSize", 7) || !strncmp(t, "{_NSSize", 8)) { *(CGSize *)b = [w toSize]; return true; } if (!strncmp(t, "{_NSRange", 9)) { *(NSRange *)b = [w toRange]; return true; }
    } }
    JS_ThrowTypeError(q, "a type that JavaScript cannot pass"); return false;
}
static QValue from_c(JSContext *x, const char *t, void *b) {
    QContext *q = x->_c->q; t = bare(t);
#define RET(ch, ty) case ch: return JS_NewNumber(q, (double)*(ty *)b);
    switch (*t) {
    case 'v': return JS_UNDEFINED; case 'c': case 'B': return JS_NewBool(q, *(BOOL *)b != 0); case '@': case '#': return to_js(x, *(id *)b, nil);
    RET('C', unsigned char) RET('s', short) RET('S', unsigned short) RET('i', int) RET('I', unsigned) RET('l', int) RET('L', unsigned) RET('q', long long) RET('Q', unsigned long long) RET('f', float) RET('d', double)
    case '{': {
        JSValue *w = !strncmp(t, "{CGRect", 7) || !strncmp(t, "{_NSRect", 8) ? [JSValue valueWithRect:*(CGRect *)b inContext:x] : !strncmp(t, "{CGPoint", 8) || !strncmp(t, "{_NSPoint", 9) ? [JSValue valueWithPoint:*(CGPoint *)b inContext:x]
            : !strncmp(t, "{CGSize", 7) || !strncmp(t, "{_NSSize", 8) ? [JSValue valueWithSize:*(CGSize *)b inContext:x] : !strncmp(t, "{_NSRange", 9) ? [JSValue valueWithRange:*(NSRange *)b inContext:x] : nil;
        if (w) return JS_DupValue(q, w->_v);
    } }
    return JS_UNDEFINED;
}
/* a block (sel NULL) or a method, with the arguments that JavaScript gives */
static QValue run(Ctx *c, id target, SEL sel, const char *types, JSValueConst f, JSValueConst self, int n, JSValueConst *a, bool init) {
    @autoreleasepool {
        JSContext *x = [JSContext _of:c]; QContext *q = c->q; NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:types]; if (!sig) return JS_ThrowTypeError(q, "a native function without a signature");
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig]; int first = sel ? 2 : 1; [inv setArgument:&target atIndex:0]; if (sel) [inv setSelector:sel];
        size_t mark = c->g->ntemp; c->g->depth += 2; call me = {x, nil, nil, nil, g_call}; NSMutableArray *args = [NSMutableArray array]; bool ok = true; QValue r = JS_EXCEPTION;
        for (int i = 0; i < n; i++) [args addObject:[JSValue _take:JS_DupValue(q, a[i]) in:x]];
        me.args = args; me.self = [JSValue _take:JS_DupValue(q, self) in:x]; me.callee = [JSValue _take:JS_DupValue(q, f) in:x];
        for (int i = first; ok && i < (int)sig.numberOfArguments; i++) { char b[64] __attribute__((aligned(16))) = {0}; ok = to_c(x, i - first < n ? a[i - first] : JS_UNDEFINED, [sig getArgumentTypeAtIndex:i], b); if (ok) [inv setArgument:b atIndex:i]; }
        if (ok) {
            JSValue *old = [x.exception retain]; x.exception = nil; g_call = &me;
            if (sel) [inv invokeWithTarget:target]; else [(id)inv invokeUsingIMP:((IMP *)target)[2]];   /* a block's code is its third word */
            g_call = me.up; JSValue *e = x.exception;
            char b[64] __attribute__((aligned(16))) = {0}; [inv getReturnValue:b];
            r = e ? JS_Throw(q, JS_DupValue(q, e->_v)) : from_c(x, sig.methodReturnType, b); if (init) [*(id *)b release];
            x.exception = old; [old release];
        }
        drop_temp(c->g, mark); c->g->depth -= 2; return r;
    }
}
typedef struct { SEL sel; char *types; Class cls; bool klass; } method;
static id native(Ctx *c, JSValueConst v) { data *d = mine(c->g, v); return d ? d->obj : nil; }
static QValue call_method(QContext *q, JSValueConst self, int n, JSValueConst *a, int magic, void *opaque) {
    Ctx *c = OWN(q); method *m = opaque; id o = c ? native(c, self) : nil;
    if (!o || (m->klass ? !class_isMetaClass(object_getClass(o)) : ![o isKindOfClass:m->cls])) return JS_ThrowTypeError(q, "self type check failed for Objective-C instance method");
    return run(c, o, m->sel, m->types, self, self, n, a, false);
}
static void method_free(void *p) { free(((method *)p)->types); free(p); }
static QValue method_value(Ctx *c, const char *name, SEL sel, const char *types, Class cls, bool klass) { method *m = malloc(sizeof *m); *m = (method){sel, strdup(types), cls, klass}; NSMethodSignature *s = [NSMethodSignature signatureWithObjCTypes:types]; return JS_NewCClosure(c->q, call_method, name, method_free, s ? (int)s.numberOfArguments - 2 : 0, 0, m); }
static QValue call_block(QContext *q, JSValueConst self, int n, JSValueConst *a, int magic, void *opaque) {
    Ctx *c = OWN(q); struct { void *isa; int flags, res; void *fn; struct { unsigned long res, size; } *d; } *b = opaque; if (!c) return JS_UNDEFINED;
    const char *sig = b->flags & 1 << 30 ? *(const char **)((char *)b->d + 16 + (b->flags & 1 << 25 ? 16 : 0)) : NULL;
    return sig ? run(c, (id)b, NULL, sig, JS_UNDEFINED, self, n, a, false) : JS_ThrowTypeError(q, "a block without a signature");
}
/* setObject:forKeyedSubscript: -> setObject + ForKeyedSubscript */
static NSString *js_name(NSString *sel) { NSArray *p = [sel componentsSeparatedByString:@":"]; NSMutableString *s = [NSMutableString stringWithString:p[0]]; for (NSUInteger i = 1; i < p.count; i++) if ([p[i] length]) { [s appendString:[[p[i] substringToIndex:1] uppercaseString]]; [s appendString:[p[i] substringFromIndex:1]]; } return s; }
static void define(Ctx *c, QValue on, NSString *name, QValue v) { JS_DefinePropertyValueStr(c->q, on, name.UTF8String, v, JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE); }
static void export_protocol(Ctx *c, Class k, Protocol *p, QValue on, bool klass, NSMutableSet *done) {
    if (!protocol_conformsToProtocol(p, @protocol(JSExport)) || p == @protocol(JSExport)) return;
    unsigned n; NSMutableSet *acc = [NSMutableSet set]; NSMutableDictionary *as = [NSMutableDictionary dictionary];
    if (!klass) {
        objc_property_t *pr = protocol_copyPropertyList(p, &n);
        for (unsigned i = 0; i < n; i++) {
            NSString *name = [NSString stringWithUTF8String:property_getName(pr[i])]; char *g = property_copyAttributeValue(pr[i], "G"), *s = property_copyAttributeValue(pr[i], "S"), *t = property_copyAttributeValue(pr[i], "T"), *ro = property_copyAttributeValue(pr[i], "R");
            NSString *gs = g ? [NSString stringWithUTF8String:g] : name, *ss = s ? [NSString stringWithUTF8String:s] : [NSString stringWithFormat:@"set%@%@:", [[name substringToIndex:1] uppercaseString], [name substringFromIndex:1]]; [acc addObject:gs]; if (!ro) [acc addObject:ss];
            if (![done containsObject:name]) { [done addObject:name]; char gt[600], st[600]; snprintf(gt, sizeof gt, "%s@:", t); snprintf(st, sizeof st, "v@:%s", t);
                QValue gv = method_value(c, name.UTF8String, NSSelectorFromString(gs), gt, k, false), sv = ro ? JS_UNDEFINED : method_value(c, name.UTF8String, NSSelectorFromString(ss), st, k, false); JSAtom a = JS_NewAtom(c->q, name.UTF8String);
                JS_DefinePropertyGetSet(c->q, on, a, gv, sv, JS_PROP_C_W_E); JS_FreeAtom(c->q, a); }
            free(g); free(s); free(t); free(ro);
        }
        free(pr);
    }
    for (int req = 0; req < 2; req++) {   /* the optional ones first: JSExportAs puts the names there */
        struct objc_method_description *m = protocol_copyMethodDescriptionList(p, req, !klass, &n);
        for (unsigned i = 0; i < n; i++) {
            NSString *sel = NSStringFromSelector(m[i].name); NSRange r = [sel rangeOfString:@"__JS_EXPORT_AS__"]; if (r.length) { as[[sel substringToIndex:r.location]] = [[sel substringFromIndex:NSMaxRange(r)] stringByReplacingOccurrencesOfString:@":" withString:@""]; continue; }
            NSString *name = as[sel] ?: js_name(sel); if ([acc containsObject:sel] || [done containsObject:name] || (!klass && [sel hasPrefix:@"init"])) continue; [done addObject:name];
            define(c, on, name, method_value(c, name.UTF8String, m[i].name, _protocol_getMethodTypeEncoding(p, m[i].name, req, !klass) ?: m[i].types, k, klass));
        }
        free(m);
    }
    Protocol **up = protocol_copyProtocolList(p, &n); for (unsigned i = 0; i < n; i++) export_protocol(c, k, up[i], on, klass, done); free(up);
}
static void export_class(Ctx *c, Class k, QValue on, bool klass) { unsigned n; NSMutableSet *done = [NSMutableSet set]; Protocol **p = class_copyProtocolList(k, &n); for (unsigned i = 0; i < n; i++) export_protocol(c, k, p[i], on, klass, done); free(p); }
static QValue objc_proto(JSContext *x, Class k) {   /* borrowed */
    Ctx *c = x->_c; for (proto *p = c->protos; p; p = p->next) if (p->key == k) return p->v;
    Class up = class_getSuperclass(k); QValue base = up ? objc_proto(x, up) : JS_UNDEFINED; proto *p = calloc(1, sizeof *p); p->key = k; p->v = up ? JS_NewObjectProto(c->q, base) : JS_NewObject(c->q); p->next = c->protos; c->protos = p;
    export_class(c, k, p->v, false); QValue ctor = wrap(x, (id)k); JS_DefinePropertyValueStr(c->q, p->v, "constructor", ctor, JS_PROP_CONFIGURABLE | JS_PROP_WRITABLE); return p->v;
}
static JSObjectRef class_new(JSContextRef r, JSObjectRef f, size_t n, const JSValueRef a[], JSValueRef *e) {
    Ctx *c = CTX(r); Class k = (Class)native(c, BOX(f)->v); SEL sel = NULL; const char *types = NULL; QValue v[n + 1]; for (size_t i = 0; i < n; i++) v[i] = BOX(a[i])->v;
    for (Class s = k; s && !sel; s = class_getSuperclass(s)) {
        unsigned m, d; Protocol **p = class_copyProtocolList(s, &m);
        for (unsigned i = 0; i < m && !sel; i++) for (int req = 0; req < 2 && !sel && protocol_conformsToProtocol(p[i], @protocol(JSExport)); req++) {
            struct objc_method_description *l = protocol_copyMethodDescriptionList(p[i], req, YES, &d);
            for (unsigned j = 0; j < d && !sel; j++) if (!strncmp(sel_getName(l[j].name), "init", 4) && !strstr(sel_getName(l[j].name), "__JS_EXPORT")) { sel = l[j].name; types = _protocol_getMethodTypeEncoding(p[i], sel, req, YES) ?: l[j].types; }
            free(l);
        }
        free(p);
    }
    if (!sel) { JS_ThrowTypeError(c->q, "%s is not a constructor", class_getName(k)); threw(c, JS_EXCEPTION, e); return NULL; }
    QValue o = run(c, [k alloc], sel, types, BOX(f)->v, JS_UNDEFINED, (int)n, v, true); return threw(c, o, e) ? NULL : (JSObjectRef)out(c, o);
}
static JSClassRef class_class(void) { static JSClassRef k; if (!k) { JSClassDefinition d = {.className = "Function", .callAsConstructor = class_new}; k = JSClassCreate(&d); } return k; }
extern void *_NSConcreteStackBlock[32], *_NSConcreteMallocBlock[32], *_NSConcreteGlobalBlock[32];
static bool is_block(id o) { void *k = object_getClass(o); return k == _NSConcreteStackBlock || k == _NSConcreteMallocBlock || k == _NSConcreteGlobalBlock; }
static void block_free(void *b) { _Block_release(b); }
static QValue wrap(JSContext *x, id o) {
    Ctx *c = x->_c; QValue v; if (is_block(o)) return JS_NewCClosure(c->q, call_block, "", block_free, 0, 0, _Block_copy(o));
    bool klass = class_isMetaClass(object_getClass(o));
    if (klass) for (proto *p = c->protos; p; p = p->next) if (p->key == (char *)o + 1) return JS_DupValue(c->q, p->v);
    if (klass) {
        v = make(c, class_class(), NULL, true); mine(c->g, v)->obj = o; proto *p = calloc(1, sizeof *p); p->key = (char *)o + 1; p->v = JS_DupValue(c->q, v); p->next = c->protos; c->protos = p;
        export_class(c, (Class)o, v, true); JS_DefinePropertyValueStr(c->q, v, "name", JS_NewString(c->q, class_getName((Class)o)), JS_PROP_CONFIGURABLE); JS_DefinePropertyValueStr(c->q, v, "prototype", JS_DupValue(c->q, objc_proto(x, (Class)o)), 0);
        return v;
    }
    v = JS_NewObjectProtoClass(c->q, objc_proto(x, [o class]), c->g->nat); data *d = calloc(1, sizeof *d); d->obj = [o retain]; JS_SetOpaque(v, d);
    return v;   /* ponytail: an object that crosses twice has two wrappers, unequal to each other; a weak table from object to wrapper would join them */
}

/* ===================================================================== Objective-C: the classes */
@implementation JSVirtualMachine
- (instancetype)init { if ((self = [super init])) _g = (Group *)JSContextGroupCreate(); return self; }
- (void)dealloc { JSContextGroupRelease(_g); [super dealloc]; }
/* ponytail: JSManagedValue holds its value (see there), so the machine has no graph to keep */
- (void)addManagedReference:(id)o withOwner:(id)w {}
- (void)removeManagedReference:(id)o withOwner:(id)w {}
@end

@implementation JSContext
@synthesize exception = _exception, exceptionHandler = _handler;
- (instancetype)_with:(Ctx *)c vm:(JSVirtualMachine *)vm { if ((self = [super init])) { _c = c; c->objc = self; _vm = [vm retain]; } return self; }
- (instancetype)init { return [self initWithVirtualMachine:[[[JSVirtualMachine alloc] init] autorelease]]; }
- (instancetype)initWithVirtualMachine:(JSVirtualMachine *)vm { return [self _with:CTX(JSGlobalContextCreateInGroup(vm->_g, NULL)) vm:vm]; }
+ (JSContext *)_of:(Ctx *)c {
    if (c->objc) return [[(id)c->objc retain] autorelease];
    JSVirtualMachine *vm = [[JSVirtualMachine alloc] init]; JSContextGroupRelease(vm->_g); vm->_g = (Group *)JSContextGroupRetain(c->g);
    JSGlobalContextRetain((JSGlobalContextRef)c); JSContext *x = [[self alloc] _with:c vm:vm]; [vm release]; return [x autorelease];
}
+ (JSContext *)contextWithJSGlobalContextRef:(JSGlobalContextRef)r { return r ? [self _of:CTX(r)] : nil; }
- (void)dealloc { [_exception release]; [_handler release]; if (_c) { _c->objc = nil; JSGlobalContextRelease((JSGlobalContextRef)_c); } [_vm release]; [super dealloc]; }
- (JSVirtualMachine *)virtualMachine { return _vm; }
- (JSGlobalContextRef)JSGlobalContextRef { return (JSGlobalContextRef)_c; }
- (JSValue *)globalObject { enter(_c); JSValue *v = [JSValue _take:JS_GetGlobalObject(_c->q) in:self]; leave(_c); return v; }
/* what a call from native code threw: to the handler, or kept in `exception` */
- (void)_threw { JSValue *e = [JSValue _take:JS_GetException(_c->q) in:self]; if (_handler) _handler(self, e); else self.exception = e; }
- (JSValue *)evaluateScript:(NSString *)s { return [self evaluateScript:s withSourceURL:nil]; }
- (JSValue *)evaluateScript:(NSString *)s withSourceURL:(NSURL *)u {
    JSStringRef t = JSStringCreateWithCFString((CFStringRef)(s ?: @"")), w = u ? JSStringCreateWithCFString((CFStringRef)u.absoluteString) : NULL; enter(_c); JSValue *v = [JSValue _take:eval(_c, t, NULL, w, 1, 0) in:self]; leave(_c); JSStringRelease(t); JSStringRelease(w); return v;
}
- (NSString *)name { return _c->name ? [(NSString *)JSStringCopyCFString(NULL, _c->name) autorelease] : nil; }
- (void)setName:(NSString *)n { JSStringRef s = n ? JSStringCreateWithCFString((CFStringRef)n) : NULL; JSGlobalContextSetName((JSGlobalContextRef)_c, s); JSStringRelease(s); }
- (BOOL)isInspectable { return _c->inspect; }
- (void)setInspectable:(BOOL)f { _c->inspect = f; }
- (JSValue *)objectForKeyedSubscript:(id)k { return [self.globalObject valueForProperty:k]; }
- (void)setObject:(id)o forKeyedSubscript:(id)k { [self.globalObject setValue:o forProperty:k]; }
+ (JSContext *)currentContext { return g_call ? g_call->x : nil; }
+ (JSValue *)currentCallee { return g_call ? g_call->callee : nil; }
+ (JSValue *)currentThis { return g_call ? g_call->self : nil; }
+ (NSArray *)currentArguments { return g_call ? g_call->args : nil; }
@end

#define IN Ctx *c = _ctx->_c; QContext *q = c->q; enter(c);
@implementation JSValue
+ (JSValue *)_take:(QValue)v in:(JSContext *)x {   /* an exception goes to the context, and is undefined */
    if (JS_IsException(v)) { [x _threw]; v = JS_UNDEFINED; }
    JSValue *o = [[self alloc] init]; o->_v = v; o->_ctx = [x retain]; return [o autorelease];
}
- (void)dealloc { if (_ctx) { if (JS_VALUE_HAS_REF_COUNT(_v)) { Ctx *c = _ctx->_c; enter(c); JS_FreeValue(c->q, _v); leave(c); } [_ctx release]; } [super dealloc]; }
- (JSContext *)context { return _ctx; }
+ (JSValue *)valueWithObject:(id)o inContext:(JSContext *)x { enter(x->_c); JSValue *v = [self _take:to_js(x, o, nil) in:x]; leave(x->_c); return v; }
#define VALUE(sel, expr) + (JSValue *)sel inContext:(JSContext *)x { Ctx *c = x->_c; enter(c); JSValue *v = [self _take:(expr) in:x]; leave(c); return v; }
VALUE(valueWithBool:(BOOL)b, JS_NewBool(c->q, b)) VALUE(valueWithDouble:(double)d, JS_NewNumber(c->q, d)) VALUE(valueWithInt32:(int32_t)i, JS_NewInt32(c->q, i)) VALUE(valueWithUInt32:(uint32_t)i, JS_NewUint32(c->q, i))
+ (JSValue *)valueWithNewObjectInContext:(JSContext *)x { return [self valueWithObject:@{} inContext:x]; }
+ (JSValue *)valueWithNewArrayInContext:(JSContext *)x { return [self valueWithObject:@[] inContext:x]; }
+ (JSValue *)valueWithNullInContext:(JSContext *)x { return [self valueWithObject:[NSNull null] inContext:x]; }
+ (JSValue *)valueWithUndefinedInContext:(JSContext *)x { return [self valueWithObject:nil inContext:x]; }
+ (JSValue *)valueWithNewRegularExpressionFromPattern:(NSString *)p flags:(NSString *)f inContext:(JSContext *)x { return [x[@"RegExp"] constructWithArguments:@[p, f ?: @""]]; }
+ (JSValue *)valueWithNewErrorFromMessage:(NSString *)m inContext:(JSContext *)x { return [x[@"Error"] constructWithArguments:@[m]]; }
+ (JSValue *)valueWithNewPromiseInContext:(JSContext *)x fromExecutor:(void (^)(JSValue *, JSValue *))cb { Ctx *c = x->_c; enter(c); QValue f[2]; JSValue *p = [self _take:JS_NewPromiseCapability(c->q, f) in:x]; cb([self _take:f[0] in:x], [self _take:f[1] in:x]); leave(c); return p; }
+ (JSValue *)valueWithNewPromiseResolvedWithResult:(id)r inContext:(JSContext *)x { return [x[@"Promise"] invokeMethod:@"resolve" withArguments:r ? @[r] : @[]]; }
+ (JSValue *)valueWithNewPromiseRejectedWithReason:(id)r inContext:(JSContext *)x { return [x[@"Promise"] invokeMethod:@"reject" withArguments:r ? @[r] : @[]]; }
VALUE(valueWithNewSymbolFromDescription:(NSString *)s, JS_NewSymbol(c->q, s.UTF8String, false))
+ (JSValue *)valueWithPoint:(CGPoint)p inContext:(JSContext *)x { return [self valueWithObject:@{@"x": @(p.x), @"y": @(p.y)} inContext:x]; }
+ (JSValue *)valueWithSize:(CGSize)s inContext:(JSContext *)x { return [self valueWithObject:@{@"width": @(s.width), @"height": @(s.height)} inContext:x]; }
+ (JSValue *)valueWithRange:(NSRange)r inContext:(JSContext *)x { return [self valueWithObject:@{@"location": @(r.location), @"length": @(r.length)} inContext:x]; }
+ (JSValue *)valueWithRect:(CGRect)r inContext:(JSContext *)x { return [self valueWithObject:@{@"x": @(r.origin.x), @"y": @(r.origin.y), @"width": @(r.size.width), @"height": @(r.size.height)} inContext:x]; }
+ (JSValue *)valueWithJSValueRef:(JSValueRef)r inContext:(JSContext *)x { Ctx *c = x->_c; enter(c); JSValue *v = [self _take:in(c, r) in:x]; leave(c); return v; }
- (JSValueRef)JSValueRef { IN JSValueRef r = out(c, JS_DupValue(q, _v)); leave(c); return r; }
- (id)toObject { IN (void)q; id o = to_objc(_ctx, _v, nil); leave(c); return o; }
- (id)toObjectOfClass:(Class)k { id o = [self toObject]; return [o isKindOfClass:k] ? o : nil; }
- (BOOL)toBool { IN BOOL b = JS_ToBool(q, _v) > 0; leave(c); return b; }
- (double)toDouble { IN double d = NAN; if (JS_ToFloat64(q, &d, _v) < 0) { [_ctx _threw]; d = NAN; } leave(c); return d; }
- (int32_t)toInt32 { IN int32_t i = 0; if (JS_ToInt32(q, &i, _v) < 0) { [_ctx _threw]; i = 0; } leave(c); return i; }
- (uint32_t)toUInt32 { return (uint32_t)[self toInt32]; }
- (NSNumber *)toNumber { if (JS_IsBool(_v)) return [NSNumber numberWithBool:[self toBool]]; id o = JS_IsObject(_v) ? [self toObject] : nil; return [o isKindOfClass:[NSNumber class]] ? o : [NSNumber numberWithDouble:[self toDouble]]; }
- (NSString *)toString { IN (void)q; id o = native(c, _v); NSString *s = [o isKindOfClass:[NSString class]] ? o : JS_IsSymbol(_v) ? nil : str(c, _v); if (!s && JS_HasException(q)) [_ctx _threw]; leave(c); return s; }
- (NSDate *)toDate { id o = JS_IsObject(_v) ? [self toObject] : nil; return [o isKindOfClass:[NSDate class]] ? o : [NSDate dateWithTimeIntervalSince1970:[self toDouble] / 1000]; }
- (id)_container:(Class)k { id o = [self toObject]; if ([o isKindOfClass:k]) return o; if (!JS_IsNull(_v) && !JS_IsUndefined(_v) && !JS_IsObject(_v)) { enter(_ctx->_c); JS_ThrowTypeError(_ctx->_c->q, "Cannot convert primitive to %s", class_getName(k)); [_ctx _threw]; leave(_ctx->_c); } return nil; }
- (NSArray *)toArray { return [self _container:[NSArray class]]; }
- (NSDictionary *)toDictionary { return [self _container:[NSDictionary class]]; }
- (double)_num:(NSString *)k { return [[self valueForProperty:k] toDouble]; }
- (CGPoint)toPoint { return CGPointMake([self _num:@"x"], [self _num:@"y"]); }
- (CGSize)toSize { return CGSizeMake([self _num:@"width"], [self _num:@"height"]); }
- (CGRect)toRect { return (CGRect){[self toPoint], [self toSize]}; }
- (NSRange)toRange { return NSMakeRange((NSUInteger)[self _num:@"location"], (NSUInteger)[self _num:@"length"]); }
static JSAtom key(JSContext *x, id k) { QValue v = to_js(x, k, nil); JSAtom a = JS_ValueToAtom(x->_c->q, v); JS_FreeValue(x->_c->q, v); return a; }
- (JSValue *)valueForProperty:(id)k { IN JSAtom a = key(_ctx, k); JSValue *v = [JSValue _take:JS_GetProperty(q, _v, a) in:_ctx]; JS_FreeAtom(q, a); leave(c); return v; }
- (void)setValue:(id)o forProperty:(id)k { IN JSAtom a = key(_ctx, k); if (JS_SetProperty(q, _v, a, to_js(_ctx, o, nil)) < 0) [_ctx _threw]; JS_FreeAtom(q, a); leave(c); }
- (BOOL)deleteProperty:(id)k { IN JSAtom a = key(_ctx, k); int r = JS_DeleteProperty(q, _v, a, 0); if (r < 0) [_ctx _threw]; JS_FreeAtom(q, a); leave(c); return r > 0; }
- (BOOL)hasProperty:(id)k { if (!JS_IsObject(_v)) return NO; IN JSAtom a = key(_ctx, k); int r = JS_HasProperty(q, _v, a); if (r < 0) [_ctx _threw]; JS_FreeAtom(q, a); leave(c); return r > 0; }
- (void)defineProperty:(id)k descriptor:(id)d { [_ctx[@"Object"] invokeMethod:@"defineProperty" withArguments:@[self, k, d]]; }
- (JSValue *)valueAtIndex:(NSUInteger)i { IN JSValue *v = [JSValue _take:JS_GetPropertyInt64(q, _v, (int64_t)i) in:_ctx]; leave(c); return v; }
- (void)setValue:(id)o atIndex:(NSUInteger)i { IN if (JS_SetPropertyInt64(q, _v, (int64_t)i, to_js(_ctx, o, nil)) < 0) [_ctx _threw]; leave(c); }
- (BOOL)isUndefined { return JS_IsUndefined(_v); }
- (BOOL)isNull { return JS_IsNull(_v); }
- (BOOL)isBoolean { return JS_IsBool(_v); }
- (BOOL)isNumber { return JS_IsNumber(_v); }
- (BOOL)isString { return JS_IsString(_v); }
- (BOOL)isObject { return JS_IsObject(_v); }
- (BOOL)isSymbol { return JS_IsSymbol(_v); }
- (BOOL)isBigInt { return JS_IsBigInt(_v); }
- (BOOL)isArray { return JS_IsArray(_v); }
- (BOOL)isDate { return JS_IsDate(_v); }
- (BOOL)isEqualToObject:(id)o { IN QValue v = to_js(_ctx, o, nil); BOOL r = JS_IsStrictEqual(q, _v, v); JS_FreeValue(q, v); leave(c); return r; }
- (BOOL)isEqualWithTypeCoercionToObject:(id)o { IN QValue v = to_js(_ctx, o, nil); int r = JS_IsEqual(q, _v, v); if (r < 0) [_ctx _threw]; JS_FreeValue(q, v); leave(c); return r > 0; }
- (BOOL)isInstanceOf:(id)o { IN QValue v = to_js(_ctx, o, nil); int r = JS_IsInstanceOf(q, _v, v); if (r < 0) [_ctx _threw]; JS_FreeValue(q, v); leave(c); return r > 0; }
- (JSValue *)_call:(int)how name:(NSString *)name with:(NSArray *)args {
    IN int n = (int)args.count; QValue a[n + 1], r; for (int i = 0; i < n; i++) a[i] = to_js(_ctx, args[i], nil);
    if (how == 2) { JSAtom m = JS_NewAtom(q, name.UTF8String); r = JS_Invoke(q, _v, m, n, a); JS_FreeAtom(q, m); } else r = how ? JS_CallConstructor(q, _v, n, a) : JS_Call(q, _v, JS_UNDEFINED, n, a);
    for (int i = 0; i < n; i++) JS_FreeValue(q, a[i]); JSValue *v = [JSValue _take:r in:_ctx]; leave(c); return v;
}
- (JSValue *)callWithArguments:(NSArray *)a { return [self _call:0 name:nil with:a]; }
- (JSValue *)constructWithArguments:(NSArray *)a { return [self _call:1 name:nil with:a]; }
- (JSValue *)invokeMethod:(NSString *)m withArguments:(NSArray *)a { return [self _call:2 name:m with:a]; }
- (JSValue *)objectForKeyedSubscript:(id)k { return [self valueForProperty:k]; }
- (JSValue *)objectAtIndexedSubscript:(NSUInteger)i { return [self valueAtIndex:i]; }
- (void)setObject:(id)o forKeyedSubscript:(id)k { [self setValue:o forProperty:k]; }
- (void)setObject:(id)o atIndexedSubscript:(NSUInteger)i { [self setValue:o atIndex:i]; }
- (NSString *)description { return [self toString] ?: @"Symbol"; }
@end

/* ponytail: it holds its value for as long as it lives; on a Mac an object that JavaScript let go of becomes nil, and a cycle through the owner is collected */
@implementation JSManagedValue { QValue _v; Group *_g; id _x; }
+ (JSManagedValue *)managedValueWithValue:(JSValue *)v { return [[[self alloc] initWithValue:v] autorelease]; }
+ (JSManagedValue *)managedValueWithValue:(JSValue *)v andOwner:(id)o { return [self managedValueWithValue:v]; }
- (instancetype)initWithValue:(JSValue *)v { if ((self = [super init])) { _v = JS_UNDEFINED; if (v) { Ctx *c = v->_ctx->_c; _g = (Group *)JSContextGroupRetain(c->g); enter(c); _v = JS_DupValue(c->q, v->_v); leave(c); objc_storeWeak(&_x, v->_ctx); } } return self; }
- (void)dealloc { objc_storeWeak(&_x, nil); if (_g) { pthread_mutex_lock(&_g->lock); JS_FreeValueRT(_g->rt, _v); pthread_mutex_unlock(&_g->lock); JSContextGroupRelease(_g); } [super dealloc]; }
- (JSValue *)value { JSContext *x = objc_loadWeak(&_x); if (!x) return nil; enter(x->_c); JSValue *v = [JSValue _take:JS_DupValue(x->_c->q, _v) in:x]; leave(x->_c); return v; }
@end
@interface JSScript : NSObject @end
@implementation JSScript @end
