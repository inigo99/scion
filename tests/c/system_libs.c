/* What programs link from macOS's own open-source libraries (ICU, SQLite, zlib, bzip2, terminfo) and the BSD and Mach calls that
 * come with them: regular expressions, glob, MD5, kqueue, message ports, descriptors sent to another process. */
#include <assert.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <fnmatch.h>
#include <glob.h>
#include <mach/mach.h>
#include <regex.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#define CHECK(x) do { if (!(x)) { printf("FAIL line %d: %s\n", __LINE__, #x); bad++; } } while (0)
static int bad;

typedef uint16_t UChar; typedef int UErrorCode;
extern const char *u_errorName(UErrorCode); void u_getVersion(uint8_t v[4]); int32_t u_strToUpper(UChar *, int32_t, const UChar *, int32_t, const char *, UErrorCode *);
void *ucol_open(const char *, UErrorCode *); int ucol_strcoll(void *, const UChar *, int32_t, const UChar *, int32_t); void ucol_close(void *);
int sqlite3_open(const char *, void **); int sqlite3_exec(void *, const char *, int (*)(void *, int, char **, char **), void *, char **); int sqlite3_close(void *);
unsigned long compressBound(unsigned long); int compress(uint8_t *, unsigned long *, const uint8_t *, unsigned long); int uncompress(uint8_t *, unsigned long *, const uint8_t *, unsigned long);
int BZ2_bzBuffToBuffCompress(char *, unsigned *, char *, unsigned, int, int, int); int BZ2_bzBuffToBuffDecompress(char *, unsigned *, char *, unsigned, int, int);
int setupterm(const char *, int, int *); int tigetnum(const char *); int tigetflag(const char *); char *tigetstr(const char *);
int CC_MD5_Init(void *); int CC_MD5_Update(void *, const void *, uint32_t); int CC_MD5_Final(uint8_t *, void *);

static int row(void *ctx, int n, char **v, char **names) { strcpy(ctx, v[0]); return 0; }
int main(void) {
    UErrorCode e = 0; uint8_t ver[4]; u_getVersion(ver); CHECK(ver[0] >= 78);
    UChar up[8], i[] = {'i', 's', 0}; CHECK(u_strToUpper(up, 8, i, -1, "tr", &e) == 2 && up[0] == 0x130 && e <= 0);   /* a Turkish dotted I: ICU has its data */
    void *col = ucol_open("es", &e); UChar n[] = {'n', 'z', 0}, ene[] = {0xf1, 'a', 0}; CHECK(col && ucol_strcoll(col, n, -1, ene, -1) == -1); ucol_close(col);   /* in Spanish, nz comes before ña */

    void *db = 0; char out[32] = ""; CHECK(!sqlite3_open(":memory:", &db));
    CHECK(!sqlite3_exec(db, "create table u(i text default (uuid())); insert into u default values; select length(i) || substr(i, 15, 1) || (uuid_str(uuid_blob(i)) = i) from u;", row, out, 0) && !strcmp(out, "3641"));   /* as macOS's */
    CHECK(!sqlite3_exec(db, "create virtual table t using fts5(x); insert into t values('the quick fox'); select count(*) from t where t match 'quick';", row, out, 0) && !strcmp(out, "1")); sqlite3_close(db);

    uint8_t in[4096], z[8192], back[4096]; for (int k = 0; k < 4096; k++) in[k] = (uint8_t)(k % 7);
    unsigned long zn = sizeof z, bn = sizeof back; CHECK(!compress(z, &zn, in, sizeof in) && zn < 200 && !uncompress(back, &bn, z, zn) && bn == 4096 && !memcmp(in, back, 4096));
    unsigned bz = sizeof z, bb = sizeof back; CHECK(!BZ2_bzBuffToBuffCompress((char *)z, &bz, (char *)in, sizeof in, 9, 0, 0) && !BZ2_bzBuffToBuffDecompress((char *)back, &bb, (char *)z, bz, 0, 0) && bb == 4096 && !memcmp(in, back, 4096));

    int err = 0; CHECK(!setupterm("xterm-256color", 1, &err) && err == 1); CHECK(tigetnum("colors") == 256); CHECK(tigetflag("am") == 1); CHECK(tigetstr("cup") && strstr(tigetstr("cup"), "%i%p1%d")); CHECK(tigetnum("nonsense") == -2);
    err = 5; CHECK(setupterm("no-such-terminal", 1, &err) == -1 && err == 0);

    regex_t r; regmatch_t m[2]; CHECK(!regcomp(&r, "b(o+)k", REG_EXTENDED | REG_ICASE)); CHECK(!regexec(&r, "a BOOOk", 2, m, 0) && m[1].rm_so == 3 && m[1].rm_eo == 6); CHECK(regexec(&r, "bk", 0, 0, 0) == REG_NOMATCH); regfree(&r);
    CHECK(!fnmatch("*.[ch]", "main.c", 0)); CHECK(fnmatch("*.c", "a/b.c", FNM_PATHNAME) == FNM_NOMATCH);
    char dir[] = "/tmp/scion-libs-XXXXXX", p[128]; CHECK(mkdtemp(dir)); for (int k = 0; k < 3; k++) { snprintf(p, sizeof p, "%s/f%d.txt", dir, k); close(open(p, O_CREAT | O_WRONLY, 0600)); }
    glob_t g = {0}; snprintf(p, sizeof p, "%s/f*.txt", dir); CHECK(!glob(p, 0, 0, &g) && g.gl_pathc == 3 && strstr(g.gl_pathv[2], "f2.txt")); for (size_t k = 0; k < g.gl_pathc; k++) unlink(g.gl_pathv[k]); globfree(&g); rmdir(dir);
    uint64_t c[24]; uint8_t md[16]; CC_MD5_Init(c); CC_MD5_Update(c, "abc", 3); CC_MD5_Final(md, c); CHECK(md[0] == 0x90 && md[1] == 0x01 && md[15] == 0x72);

    /* kqueue: a user event and a timer */
    int kq = kqueue(); struct kevent k[2], ev; EV_SET(&k[0], 1, EVFILT_USER, EV_ADD | EV_CLEAR, 0, 0, 0); EV_SET(&k[1], 2, EVFILT_TIMER, EV_ADD | EV_ONESHOT, 0, 20, 0); CHECK(!kevent(kq, k, 2, 0, 0, 0));
    EV_SET(&k[0], 1, EVFILT_USER, 0, NOTE_TRIGGER, 0, 0); CHECK(!kevent(kq, k, 1, 0, 0, 0)); CHECK(kevent(kq, 0, 0, &ev, 1, 0) == 1 && ev.ident == 1); CHECK(kevent(kq, 0, 0, &ev, 1, 0) == 1 && ev.ident == 2 && ev.filter == EVFILT_TIMER); close(kq);

    /* XML: read, asked with XPath, changed and written */
    extern void *xmlReadMemory(const char *, int, const char *, const char *, int), *xmlXPathNewContext(void *), *xmlXPathEvalExpression(const char *, void *), *xmlDocGetRootElement(void *), *xmlNewTextChild(void *, void *, const char *, const char *); extern void xmlDocDumpMemory(void *, char **, int *);
    const char *x = "<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><a><b n=\"1\"/><b n=\"2\">\xF1</b></a>"; void *doc = xmlReadMemory(x, (int)strlen(x), 0, 0, 0); CHECK(doc);
    if (doc) { struct { int type; char pad[12]; int boolean; double number; } *r = xmlXPathEvalExpression("sum(//b/@n)", xmlXPathNewContext(doc)); CHECK(r && r->type == 3 && r->number == 3); xmlNewTextChild(xmlDocGetRootElement(doc), 0, "c", "<&>"); char *o = 0; int n = 0; xmlDocDumpMemory(doc, &o, &n); CHECK(o && strstr(o, "\xF1</b><c>&lt;&amp;&gt;</c></a>")); }

    /* a message to a port of this process, and the port that every process has */
    mach_port_t port = 0, boot = 0; struct { mach_msg_header_t h; int v; char trailer[64]; } msg = {0}; mach_port_type_t type = 0;
    CHECK(!mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &port));
    msg.h.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_MAKE_SEND, 0); msg.h.msgh_remote_port = port; msg.h.msgh_size = sizeof msg.h + 4; msg.h.msgh_id = 7; msg.v = 42;
    CHECK(!mach_msg(&msg.h, MACH_SEND_MSG, msg.h.msgh_size, 0, 0, 0, 0)); memset(&msg, 0, sizeof msg);
    CHECK(!mach_msg(&msg.h, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof msg, port, 1000, 0) && msg.v == 42 && msg.h.msgh_id == 7);
    mach_port_t set = 0; CHECK(!mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_PORT_SET, &set) && !mach_port_move_member(mach_task_self(), port, set)); memset(&msg, 0, sizeof msg);   /* and through a set of ports, as crash reporters wait */
    msg.h.msgh_bits = MACH_MSGH_BITS(MACH_MSG_TYPE_MAKE_SEND, 0); msg.h.msgh_remote_port = port; msg.h.msgh_size = sizeof msg.h + 4; msg.v = 43; CHECK(!mach_msg(&msg.h, MACH_SEND_MSG, msg.h.msgh_size, 0, 0, 0, 0)); memset(&msg, 0, sizeof msg);
    CHECK(!mach_msg(&msg.h, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, sizeof msg, set, 1000, 0) && msg.v == 43 && msg.h.msgh_local_port == port);
    CHECK(!task_get_special_port(mach_task_self(), TASK_BOOTSTRAP_PORT, &boot) && !mach_port_type(mach_task_self(), boot, &type) && !(type & MACH_PORT_TYPE_DEAD_NAME) && type);

    /* a suspended queue keeps its work, and an inactive one starts with nothing running */
    for (int con = 0; con < 2; con++) {
        __block int done = 0; dispatch_queue_t q = dispatch_queue_create("q", con ? DISPATCH_QUEUE_CONCURRENT : 0); dispatch_group_t gr = dispatch_group_create();
        dispatch_suspend(q); dispatch_suspend(q); for (int k = 0; k < 5; k++) dispatch_group_async(gr, q, ^{ __sync_fetch_and_add(&done, 1); });
        dispatch_resume(q); usleep(30000); CHECK(done == 0); dispatch_resume(q); dispatch_group_wait(gr, DISPATCH_TIME_FOREVER); CHECK(done == 5);
        dispatch_queue_t late = dispatch_queue_create("late", dispatch_queue_attr_make_initially_inactive(con ? DISPATCH_QUEUE_CONCURRENT : 0));
        dispatch_group_async(gr, late, ^{ __sync_fetch_and_add(&done, 1); }); usleep(30000); CHECK(done == 5); dispatch_activate(late); dispatch_group_wait(gr, DISPATCH_TIME_FOREVER); CHECK(done == 6);
    }

    /* a pipe's end goes to a child through a socket, as a terminal's does in iTerm2 */
    int sv[2], pp[2]; char b[8] = ""; pid_t pid = -1;
    if (!socketpair(AF_UNIX, SOCK_STREAM, 0, sv) && !pipe(pp) && (pid = fork()) >= 0) {
        struct iovec io = {b, 1}; union { struct cmsghdr h; char space[CMSG_SPACE(sizeof(int))]; } cb = {0}; struct msghdr mh = {0}; mh.msg_iov = &io; mh.msg_iovlen = 1; mh.msg_control = &cb; mh.msg_controllen = sizeof cb;
        if (!pid) { int fd = -1; if (recvmsg(sv[1], &mh, 0) == 1 && CMSG_FIRSTHDR(&mh)) { memcpy(&fd, CMSG_DATA(CMSG_FIRSTHDR(&mh)), sizeof fd); write(fd, "passed", 6); } _exit(fd < 0); }
        struct cmsghdr *h = CMSG_FIRSTHDR(&mh); h->cmsg_level = SOL_SOCKET; h->cmsg_type = SCM_RIGHTS; h->cmsg_len = CMSG_LEN(sizeof(int)); memcpy(CMSG_DATA(h), &pp[1], sizeof(int));
        CHECK(sendmsg(sv[0], &mh, 0) == 1); int st = 1; waitpid(pid, &st, 0); CHECK(st == 0); CHECK(read(pp[0], b, 6) == 6 && !memcmp(b, "passed", 6));
    } else printf("(no fork here: passing a descriptor is not checked)\n");
    puts(bad ? "SYSTEM LIBS FAIL" : "SYSTEM LIBS OK"); return bad != 0;
}
