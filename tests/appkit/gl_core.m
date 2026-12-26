/* OpenGL with shaders, as Alacritty and others set it up: a context without NSOpenGLView, made current before it has a view, its functions
 * found by name; a program, a buffer, a triangle, and the pixels it left. Skipped where the driver is older than 3.3. */
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdio.h>
@interface NSOpenGLPixelFormat : NSObject - (instancetype)initWithAttributes:(const uint32_t *)a; - (void)getValues:(int *)v forAttribute:(uint32_t)a forVirtualScreen:(int)s; @end
@interface NSOpenGLContext : NSObject + (NSOpenGLContext *)currentContext; - (instancetype)initWithFormat:(id)f shareContext:(id)s; - (void)setView:(NSView *)v; - (void)makeCurrentContext; - (void)flushBuffer; @end
void glClearColor(float, float, float, float); void glClear(unsigned); void glViewport(int, int, int, int); void glDrawArrays(unsigned, int, int);
#define F(r, n, ...) static r (*n)(__VA_ARGS__);
#define FUNCTIONS(F) F(const unsigned char *, glGetString, unsigned) F(unsigned, glGetError, void) F(unsigned, glCreateShader, unsigned) F(void, glShaderSource, unsigned, int, const char *const *, const int *) \
    F(void, glCompileShader, unsigned) F(void, glGetShaderiv, unsigned, unsigned, int *) F(unsigned, glCreateProgram, void) F(void, glAttachShader, unsigned, unsigned) F(void, glLinkProgram, unsigned) F(void, glUseProgram, unsigned) \
    F(int, glGetUniformLocation, unsigned, const char *) F(void, glUniform4f, int, float, float, float, float) F(void, glGenVertexArrays, int, unsigned *) F(void, glBindVertexArray, unsigned) F(void, glGenBuffers, int, unsigned *) \
    F(void, glBindBuffer, unsigned, unsigned) F(void, glBufferData, unsigned, long, const void *, unsigned) F(void, glVertexAttribPointer, unsigned, int, unsigned, unsigned char, int, const void *) F(void, glEnableVertexAttribArray, unsigned) \
    F(void, glReadPixels, int, int, int, int, unsigned, unsigned, void *)
FUNCTIONS(F)
static int fails;
#define CHECK(c, what) do { if (!(c)) { printf("FAIL %s\n", what); fails++; } } while (0)
static unsigned shader(unsigned kind, const char *text) { unsigned s = glCreateShader(kind); int ok = 0; glShaderSource(s, 1, &text, 0); glCompileShader(s); glGetShaderiv(s, 0x8B81, &ok); CHECK(ok, text); return s; }
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(80, 80, 200, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO]; [w orderFront:nil];
        uint32_t a[] = {99, 0x3200, 5, 11, 8, 0}; int v = 0; NSOpenGLPixelFormat *f = [[NSOpenGLPixelFormat alloc] initWithAttributes:a]; [f getValues:&v forAttribute:99 forVirtualScreen:0]; CHECK(v == 0x3200, "the profile asked for");
        NSOpenGLContext *c = [[NSOpenGLContext alloc] initWithFormat:f shareContext:nil]; [c makeCurrentContext]; [c setView:w.contentView]; CHECK([NSOpenGLContext currentContext] == c, "the current context");
#define L(r, n, ...) CHECK((n = (r (*)(__VA_ARGS__))dlsym(RTLD_DEFAULT, #n)) != 0, #n);
        FUNCTIONS(L)
        const char *version = (const char *)glGetString(0x1F02);
        if (!version || atof(version) < 3.3) { printf("SKIP OpenGL %s\n", version ?: "none"); return 77; }
        unsigned p = glCreateProgram(), o; glAttachShader(p, shader(0x8B31, "#version 330 core\nlayout(location = 0) in vec2 at; void main() { gl_Position = vec4(at, 0, 1); }"));
        glAttachShader(p, shader(0x8B30, "#version 330 core\nuniform vec4 color; out vec4 pixel; void main() { pixel = color; }")); glLinkProgram(p); glUseProgram(p); glUniform4f(glGetUniformLocation(p, "color"), 0, 1, 0.2, 1);
        const float t[] = {-1, -1, 3, -1, -1, 3}; glGenVertexArrays(1, &o); glBindVertexArray(o); glGenBuffers(1, &o); glBindBuffer(0x8892, o); glBufferData(0x8892, sizeof t, t, 0x88E4); glVertexAttribPointer(0, 2, 0x1406, 0, 8, 0); glEnableVertexAttribArray(0);
        glViewport(0, 0, 200, 100); glClearColor(1, 0, 0, 1); glClear(0x4000); glDrawArrays(4, 0, 3); unsigned char px[4] = {0}; glReadPixels(100, 50, 1, 1, 0x1908, 0x1401, px);
        CHECK(px[0] == 0 && px[1] == 255 && px[2] == 51, "the triangle's color"); CHECK(!glGetError(), "no error"); [c flushBuffer];
        printf(fails ? "GL CORE FAIL (%d)\n" : "GL CORE OK\n", fails);
    }
    return fails != 0;
}
