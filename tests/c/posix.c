/* what command-line programs ask of libSystem beyond files and threads: names, users, aligned memory, malloc zones, a duplicated kqueue,
 * waitid, symbolic links, iconv, strptime. Prints POSIX OK. */
#include <sys/mman.h>
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <iconv.h>
#include <malloc/malloc.h>
#include <poll.h>
#include <pthread.h>
#include <pwd.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
extern char **environ;
static int g_quit;
static void *busy(void *a) { while (!g_quit) { void *m = mmap(0, 16384, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0); if (m != MAP_FAILED) munmap(m, 16384); } return 0; }
int main(int argc, char **argv) {
    int fails = 0;
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); fails++; } } while (0)
    if (argc > 1) return 7;
    struct utsname u; char h[256];
    CHECK(!uname(&u) && !strcmp(u.sysname, "Darwin") && !gethostname(h, sizeof h) && *h && !strcmp(h, u.nodename));
    CHECK(getppid() > 0 && getegid() == getgid());
    struct group g, *gr = 0; CHECK(!getgrnam_r("staff", &g, h, sizeof h, &gr) && gr && gr->gr_gid == 20 && !strcmp(gr->gr_name, "staff"));
    /* memory given back is given back whole: what stayed of each block ended by filling the mappings that Linux allows (65530) */
    for (int i = 0; i < 140000; i++) {
        size_t n = i < 70000 ? 100 : 300001; char *m = mmap(0, n, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
        if (m != MAP_FAILED) m[n - 1] = 1;
        if (m == MAP_FAILED || munmap(m, n)) { printf("FAIL: no memory after %d blocks\n", i); fails++; break; }
    }
    /* a fork while another thread is at work: the child waited for ever for a lock that thread had (Windows has no fork) */
    pthread_t worker; pthread_create(&worker, 0, busy, 0);
    for (int i = 0; i < 400; i++) { int st = 1; pid_t p = fork(); if (p < 0) break; if (!p) { char b[20]; void *m = mmap(0, 16384, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0); snprintf(b, sizeof b, "%.1f", i * 1.5); munmap(m, 16384); _exit(!*b); } waitpid(p, &st, 0); if (st) { CHECK(!"a child of a busy program"); break; } }
    g_quit = 1; pthread_join(worker, 0);
    /* aligned blocks: freed, grown and measured like any other */
    for (int i = 0; i < 20000; i++) {
        size_t al = 16u << (i % 9), n = 1 + (size_t)(i * 37 % 9000); char *p = 0;
        if (posix_memalign((void **)&p, al, n) || (uintptr_t)p & (al - 1) || malloc_size(p) < n) { CHECK(!"aligned"); break; }
        memset(p, i, n); if (i & 1) { p = realloc(p, n * 2); if (p[n - 1] != (char)i) { CHECK(!"grown"); break; } }
        free(p);
    }
    malloc_zone_t *z = malloc_default_zone(); char *q = z->malloc(z, 100); CHECK(q && z->size(z, q) >= 100); z->free(z, q);
    /* a kqueue goes on through its duplicate */
    int kq = kqueue(), two = fcntl(kq, F_DUPFD_CLOEXEC, 0); struct kevent e, got; struct timespec soon = {5, 0};
    EV_SET(&e, 1, EVFILT_USER, EV_ADD | EV_CLEAR, 0, 0, (void *)9); CHECK(two >= 0 && !kevent(kq, &e, 1, 0, 0, 0)); close(kq);
    EV_SET(&e, 1, EVFILT_USER, 0, NOTE_TRIGGER, 0, (void *)9); CHECK(!kevent(two, &e, 1, 0, 0, 0) && kevent(two, 0, 0, &got, 1, &soon) == 1 && got.udata == (void *)9); close(two);
    /* a pipe in a kqueue: quiet, then something to read, then its end */
    int pp[2]; char one; struct timespec none = {0, 20000000}; CHECK(!pipe(pp) && (kq = kqueue()) >= 0);
    EV_SET(&e, (uintptr_t)pp[0], EVFILT_READ, EV_ADD, 0, 0, 0); CHECK(!kevent(kq, &e, 1, 0, 0, 0) && kevent(kq, 0, 0, &got, 1, &none) == 0);
    struct pollfd pf = {pp[0], POLLIN, 0}; CHECK(poll(&pf, 1, 20) == 0);
    write(pp[1], "x", 1); CHECK(poll(&pf, 1, 5000) == 1 && pf.revents == POLLIN); CHECK(kevent(kq, 0, 0, &got, 1, &soon) == 1 && got.ident == (uintptr_t)pp[0] && got.data == 1); read(pp[0], &one, 1);
    close(pp[1]); CHECK(kevent(kq, 0, 0, &got, 1, &soon) == 1 && got.flags & EV_EOF); close(pp[0]); close(kq);
    /* a child looked at, and then waited for */
    int pid, st = 0; char *av[] = {argv[0], "child", 0}; siginfo_t si;
    CHECK(!posix_spawn(&pid, argv[0], 0, 0, av, environ));
    CHECK(!waitid(P_PID, (id_t)pid, &si, WEXITED | WNOWAIT) && si.si_pid == pid && si.si_status == 7);
    CHECK(waitpid(pid, &st, 0) == pid && WIFEXITED(st) && WEXITSTATUS(st) == 7);
    struct rlimit l; CHECK(!getrlimit(RLIMIT_AS, &l) && l.rlim_cur == RLIM_INFINITY);
    /* files */
    char d[] = "/tmp/posixXXXXXX", a[64], b[64], t[64]; ssize_t n; CHECK(mkdtemp(d) != 0);
    snprintf(a, sizeof a, "%s/a", d); snprintf(b, sizeof b, "%s/b", d); int f = open(a, O_CREAT | O_WRONLY, 0644); write(f, "x", 1); struct flock k = {.l_type = F_WRLCK};
    CHECK(!fcntl(f, F_GETLK, &k) && k.l_type == F_UNLCK); close(f);
    CHECK(readlink(a, t, sizeof t) == -1 && errno == EINVAL && readlink("/no/such", t, sizeof t) == -1 && errno == ENOENT);
    if (!symlink("a", b)) { n = readlink(b, t, sizeof t); CHECK(n == 1 ? *t == 'a' : n == -1); unlink(b); }   /* (links are not read on Windows) */
    unlink(a); rmdir(d);
    f = open("/System/Library/CoreServices/SystemVersion.plist", O_RDONLY); n = read(f, h, sizeof h - 1); CHECK(n > 100); close(f);
    /* text and dates */
    iconv_t c = iconv_open("UTF-16LE", "UTF-8"); char in[] = "\xc3\xb1\xf0\x9f\x8c\xb1", out[16], *i = in, *o = out; size_t il = 6, ol = sizeof out;
    CHECK(c != (iconv_t)-1 && iconv(c, &i, &il, &o, &ol) == 0 && ol == 10 && !memcmp(out, "\xf1\x00\x3c\xd8\x31\xdf", 6)); iconv_close(c);
    c = iconv_open("ASCII", "UTF-8"); i = in; il = 6; o = out; ol = sizeof out; CHECK(iconv(c, &i, &il, &o, &ol) == (size_t)-1 && errno == EILSEQ); iconv_close(c);
    struct tm m = {0}; char *end = strptime("Sat, 26 Dec 2026 01:02:03 PM", "%a, %d %b %Y %I:%M:%S %p", &m);
    CHECK(end && !*end && m.tm_year == 126 && m.tm_mon == 11 && m.tm_mday == 26 && m.tm_hour == 13 && m.tm_sec == 3 && m.tm_wday == 6 && m.tm_yday == 359);
    CHECK(!strptime("2026-13-01", "%F", &m));
    CHECK(!strcmp(strerror(EBADF), "Bad file descriptor"));
    printf(fails ? "POSIX FAIL\n" : "POSIX OK\n");
    return fails;
}
