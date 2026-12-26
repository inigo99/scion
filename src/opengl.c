#include <stdint.h>
#include <stddef.h>
extern void *memcpy(void *, const void *, size_t);
#include "uibridge.h"
#include "glcalls.h"
int64_t _scion_ui(int,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
/* Commands are consumed in order on the calling thread. Client arrays remain
 * pointers until the draw that consumes them. Matrix values are copied. */
/* ponytail: the guest submits GL commands from one rendering thread. */
static struct gl_command commands[4096];
static unsigned count;
void _scion_gl_flush(void) {
    if (count) { _scion_ui(MW_GL_BATCH, (uintptr_t)commands, count, 0, 0, 0); count = 0; }
}
static void enqueue(unsigned op, const void *data, unsigned size) {
    if (count == 4096) _scion_gl_flush();
    struct gl_command *c = &commands[count++];
    c->op = op;
    memcpy(c->data, data, size);
}
void gluPerspective(double f, double a, double n, double z) {
    double args[] = {f, a, n, z};
    enqueue(24, args, sizeof args);
}
void glBegin(uint32_t a0) { struct gl_Begin s = {a0}; enqueue(0, &s, sizeof s); }
void glBlendFunc(uint32_t a0,uint32_t a1) { struct gl_BlendFunc s = {a0,a1}; enqueue(1, &s, sizeof s); }
void glClear(uint32_t a0) { struct gl_Clear s = {a0}; enqueue(2, &s, sizeof s); }
void glClearColor(float a0,float a1,float a2,float a3) { struct gl_ClearColor s = {a0,a1,a2,a3}; enqueue(3, &s, sizeof s); }
void glColor3f(float a0,float a1,float a2) { struct gl_Color3f s = {a0,a1,a2}; enqueue(4, &s, sizeof s); }
void glColorPointer(int32_t a0,uint32_t a1,int32_t a2,const void * a3) { struct gl_ColorPointer s = {a0,a1,a2,a3}; enqueue(5, &s, sizeof s); }
void glDisable(uint32_t a0) { struct gl_Disable s = {a0}; enqueue(6, &s, sizeof s); }
void glDisableClientState(uint32_t a0) { struct gl_DisableClientState s = {a0}; enqueue(7, &s, sizeof s); }
void glDrawArrays(uint32_t a0,int32_t a1,int32_t a2) { struct gl_DrawArrays s = {a0,a1,a2}; enqueue(8, &s, sizeof s); _scion_gl_flush(); }
void glDrawElements(uint32_t a0,int32_t a1,uint32_t a2,const void * a3) { struct gl_DrawElements s = {a0,a1,a2,a3}; enqueue(9, &s, sizeof s); _scion_gl_flush(); }
void glEnable(uint32_t a0) { struct gl_Enable s = {a0}; enqueue(10, &s, sizeof s); }
void glEnableClientState(uint32_t a0) { struct gl_EnableClientState s = {a0}; enqueue(11, &s, sizeof s); }
void glEnd(void) { struct gl_End s = {0}; enqueue(12, &s, sizeof s); _scion_gl_flush(); }
void glLoadIdentity(void) { struct gl_LoadIdentity s = {0}; enqueue(13, &s, sizeof s); }
void glMatrixMode(uint32_t a0) { struct gl_MatrixMode s = {a0}; enqueue(14, &s, sizeof s); }
void glMultMatrixd(const void * a0) { if (!a0) return; if (count == 4096) _scion_gl_flush(); struct gl_command *c = &commands[count++]; c->op = 15; memcpy(c->data, a0, 16 * sizeof(double)); }
void glPopMatrix(void) { struct gl_PopMatrix s = {0}; enqueue(16, &s, sizeof s); }
void glPushMatrix(void) { struct gl_PushMatrix s = {0}; enqueue(17, &s, sizeof s); }
void glScalef(float a0,float a1,float a2) { struct gl_Scalef s = {a0,a1,a2}; enqueue(18, &s, sizeof s); }
void glTranslatef(float a0,float a1,float a2) { struct gl_Translatef s = {a0,a1,a2}; enqueue(19, &s, sizeof s); }
void glVertex2f(float a0,float a1) { struct gl_Vertex2f s = {a0,a1}; enqueue(20, &s, sizeof s); }
void glVertex3f(float a0,float a1,float a2) { struct gl_Vertex3f s = {a0,a1,a2}; enqueue(21, &s, sizeof s); }
void glVertexPointer(int32_t a0,uint32_t a1,int32_t a2,const void * a3) { struct gl_VertexPointer s = {a0,a1,a2,a3}; enqueue(22, &s, sizeof s); }
void glViewport(int32_t a0,int32_t a1,int32_t a2,int32_t a3) { struct gl_Viewport s = {a0,a1,a2,a3}; enqueue(23, &s, sizeof s); }

/* the rest of OpenGL up to 3.3: each call goes to the host with its arguments in eight bytes each */
typedef uint8_t u8; typedef int8_t i8; typedef uint16_t u16; typedef int16_t i16; typedef uint32_t u32; typedef int32_t i32; typedef uint64_t u64; typedef int64_t i64;
typedef float f32; typedef double f64; typedef void *ptr;
enum {
#define G(r, n, ...) CORE_##n,
#include "glcore.h"
#undef G
};
static int64_t call(unsigned op, const uint64_t *s) { _scion_gl_flush(); return _scion_ui(MW_GL_CALL, op, (uintptr_t)s, 0, 0, 0); }
#define G(r, n, ...) GL_PICK(__VA_ARGS__)(r, n __VA_OPT__(,) __VA_ARGS__)
#define GL_PICK(...) GL_PICK_(0 __VA_OPT__(,) __VA_ARGS__, G11, G10, G9, G8, G7, G6, G5, G4, G3, G2, G1, G0)
#define GL_PICK_(z, a, b, c, d, e, f, g, h, i, j, k, N, ...) N
#define G0(r, n) r gl##n(void) { uint64_t s[1] = {0};  return (r)call(CORE_##n, s); }
#define G1(r, n, Ta) r gl##n(Ta a) { uint64_t s[1] = {0}; memcpy(&s[0], &a, sizeof a); return (r)call(CORE_##n, s); }
#define G2(r, n, Ta, Tb) r gl##n(Ta a, Tb b) { uint64_t s[2] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); return (r)call(CORE_##n, s); }
#define G3(r, n, Ta, Tb, Tc) r gl##n(Ta a, Tb b, Tc c) { uint64_t s[3] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); return (r)call(CORE_##n, s); }
#define G4(r, n, Ta, Tb, Tc, Td) r gl##n(Ta a, Tb b, Tc c, Td d) { uint64_t s[4] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); return (r)call(CORE_##n, s); }
#define G5(r, n, Ta, Tb, Tc, Td, Te) r gl##n(Ta a, Tb b, Tc c, Td d, Te e) { uint64_t s[5] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); return (r)call(CORE_##n, s); }
#define G6(r, n, Ta, Tb, Tc, Td, Te, Tf) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f) { uint64_t s[6] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); return (r)call(CORE_##n, s); }
#define G7(r, n, Ta, Tb, Tc, Td, Te, Tf, Tg) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f, Tg g) { uint64_t s[7] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); memcpy(&s[6], &g, sizeof g); return (r)call(CORE_##n, s); }
#define G8(r, n, Ta, Tb, Tc, Td, Te, Tf, Tg, Th) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f, Tg g, Th h) { uint64_t s[8] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); memcpy(&s[6], &g, sizeof g); memcpy(&s[7], &h, sizeof h); return (r)call(CORE_##n, s); }
#define G9(r, n, Ta, Tb, Tc, Td, Te, Tf, Tg, Th, Ti) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f, Tg g, Th h, Ti i) { uint64_t s[9] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); memcpy(&s[6], &g, sizeof g); memcpy(&s[7], &h, sizeof h); memcpy(&s[8], &i, sizeof i); return (r)call(CORE_##n, s); }
#define G10(r, n, Ta, Tb, Tc, Td, Te, Tf, Tg, Th, Ti, Tj) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f, Tg g, Th h, Ti i, Tj j) { uint64_t s[10] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); memcpy(&s[6], &g, sizeof g); memcpy(&s[7], &h, sizeof h); memcpy(&s[8], &i, sizeof i); memcpy(&s[9], &j, sizeof j); return (r)call(CORE_##n, s); }
#define G11(r, n, Ta, Tb, Tc, Td, Te, Tf, Tg, Th, Ti, Tj, Tk) r gl##n(Ta a, Tb b, Tc c, Td d, Te e, Tf f, Tg g, Th h, Ti i, Tj j, Tk k) { uint64_t s[11] = {0}; memcpy(&s[0], &a, sizeof a); memcpy(&s[1], &b, sizeof b); memcpy(&s[2], &c, sizeof c); memcpy(&s[3], &d, sizeof d); memcpy(&s[4], &e, sizeof e); memcpy(&s[5], &f, sizeof f); memcpy(&s[6], &g, sizeof g); memcpy(&s[7], &h, sizeof h); memcpy(&s[8], &i, sizeof i); memcpy(&s[9], &j, sizeof j); memcpy(&s[10], &k, sizeof k); return (r)call(CORE_##n, s); }
#include "glcore.h"
