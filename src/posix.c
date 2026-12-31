/* posix.c — the POSIX and BSD calls of libSystem that command-line programs (Rust, Go, Haskell, C) import beyond what libsystem.c, libc.c
 * and stubs.c have: names of the machine and the process, users and groups, files by directory descriptor, malloc zones, network
 * interfaces, iconv, strptime. Compiled against the Darwin headers, for the struct layouts. */
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fenv.h>
#include <grp.h>
#include <iconv.h>
#include <ifaddrs.h>
#include <limits.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <math.h>
#include <net/if.h>
#include <netinet/in.h>
#include <pthread.h>
#include <pwd.h>
#include <signal.h>
#include <stdbool.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/times.h>
#include <sys/uio.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <utime.h>

struct dnetif { char name[16]; uint32_t index, flags, family, prefix, scope, wifi; uint8_t addr[16]; uint64_t in, out; };   /* hostcalls.h */
extern int64_t scion_interfaces(struct dnetif *r, int64_t max), scion_hostname(char *b, size_t n), scion_getppid(void); /* libsystem.c */
static int no(int e) { errno = e; return -1; }

/* ---------------- the machine and the process ---------------- */
int gethostname(char *b, size_t n) { return scion_hostname(b, n) < 0 ? no(EFAULT) : 0; }
int uname(struct utsname *u) {
    memset(u, 0, sizeof *u);
    strcpy(u->sysname, "Darwin"); strcpy(u->release, "23.6.0"); gethostname(u->nodename, sizeof u->nodename);
#ifdef __x86_64__
    strcpy(u->machine, "x86_64"); strcpy(u->version, "Darwin Kernel Version 23.6.0: root:xnu-10063.141.2~1/RELEASE_X86_64");
#else
    strcpy(u->machine, "arm64"); strcpy(u->version, "Darwin Kernel Version 23.6.0: root:xnu-10063.141.2~1/RELEASE_ARM64_T8103");
#endif
    return 0;
}
int gethostuuid(uuid_t id, const struct timespec *wait) {   /* the same every time on this machine: from its name */
    char h[256] = ""; gethostname(h, sizeof h);
    uint64_t v = 0xcbf29ce484222325ull;
    for (int i = 0; i < 16; i++) { for (char *c = h; *c; c++) v = (v ^ (unsigned char)*c) * 0x100000001b3ull; v = (v ^ (unsigned)i) * 0x100000001b3ull; id[i] = (unsigned char)(v >> 32); }
    id[6] = (id[6] & 0x0f) | 0x40; id[8] = (id[8] & 0x3f) | 0x80;
    return 0;
}
pid_t getppid(void) { return (pid_t)scion_getppid(); }
pid_t getpgrp(void) { return getpgid(0); }
pid_t getsid(pid_t p) { return getpgid(p); }   /* ponytail: a session is taken to be its first group */
int killpg(pid_t g, int sig) { return kill(-g, sig); }
int getpriority(int which, id_t who) { errno = 0; return 0; }
int setpriority(int which, id_t who, int prio) { return 0; }
int nice(int n) { return 0; }
mode_t umask(mode_t m) { static mode_t now = 022; return __atomic_exchange_n(&now, m & 0777, __ATOMIC_RELAXED); }   /* ponytail: remembered; the host's own applies */
int ptrace(int req, pid_t p, caddr_t a, int d) { return req == 31 /* PT_DENY_ATTACH */ ? 0 : no(ENOTSUP); }
int syscall(int n, ...) { return no(ENOSYS); }   /* by number: not a stable interface on macOS either */
int proc_listpids(uint32_t type, uint32_t info, void *buf, int size) {   /* only this process is seen */
    if (buf && size >= 4) *(int *)buf = getpid();
    return 4;
}
int responsibility_spawnattrs_setdisclaim(void *attr, int on) { return 0; }
clock_t times(struct tms *t) {   /* in ticks of 1/100 s */
    struct rusage r; getrusage(RUSAGE_SELF, &r); memset(t, 0, sizeof *t);
    t->tms_utime = (clock_t)(r.ru_utime.tv_sec * 100 + r.ru_utime.tv_usec / 10000);
    t->tms_stime = (clock_t)(r.ru_stime.tv_sec * 100 + r.ru_stime.tv_usec / 10000);
    return (clock_t)(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 10000000);
}
clock_t clock(void) { struct rusage r; getrusage(RUSAGE_SELF, &r); return (clock_t)((r.ru_utime.tv_sec + r.ru_stime.tv_sec) * 1000000ll + r.ru_utime.tv_usec + r.ru_stime.tv_usec); }
kern_return_t host_get_clock_service(host_t h, clock_id_t id, clock_serv_t *s) { *s = 0x7000 + (unsigned)id; return KERN_SUCCESS; }
kern_return_t clock_get_time(clock_serv_t s, mach_timespec_t *t) {
    uint64_t n = clock_gettime_nsec_np(s == 0x7000 + CALENDAR_CLOCK ? CLOCK_REALTIME : CLOCK_MONOTONIC);
    t->tv_sec = (unsigned)(n / 1000000000); t->tv_nsec = (int)(n % 1000000000);
    return KERN_SUCCESS;
}
#undef mach_task_self
mach_port_t mach_task_self(void) { return mach_task_self_; }   /* programs look it up by name (dlsym) */
kern_return_t mach_vm_map(vm_map_t t, mach_vm_address_t *a, mach_vm_size_t n, mach_vm_offset_t mask, int fl, mem_entry_name_port_t obj, memory_object_offset_t off,
                          boolean_t copy, vm_prot_t cur, vm_prot_t max, vm_inherit_t inh) {
    extern kern_return_t mach_vm_allocate(vm_map_t, mach_vm_address_t *, mach_vm_size_t, int), mach_vm_deallocate(vm_map_t, mach_vm_address_t, mach_vm_size_t),
        mach_vm_protect(vm_map_t, mach_vm_address_t, mach_vm_size_t, boolean_t, vm_prot_t);
    if (obj) return KERN_INVALID_ARGUMENT;   /* ponytail: no memory entries */
    mach_vm_address_t p = *a; kern_return_t r;
    if (!mask || !(fl & VM_FLAGS_ANYWHERE)) { if ((r = mach_vm_allocate(t, &p, n, fl))) return r; }
    else {   /* aligned: a larger piece, without its ends */
        n = (n + 16383) & ~16383ull;
        if ((r = mach_vm_allocate(t, &p, n + mask + 1, fl))) return r;
        mach_vm_address_t q = (p + mask) & ~mask;
        if (q > p) mach_vm_deallocate(t, p, q - p);
        if (p + mask + 1 > q) mach_vm_deallocate(t, q + n, p + mask + 1 - q);
        p = q;
    }
    *a = p;
    return cur == (VM_PROT_READ | VM_PROT_WRITE) ? KERN_SUCCESS : mach_vm_protect(t, p, n, 0, cur);
}

/* Security, without a keychain or a trust store of the program's own */
int SecRandomCopyBytes(const void *r, size_t n, void *b) { arc4random_buf(b, n); return 0; }
const void *kSecRandomDefault = 0;
int SecTrustSettingsCopyCertificates(int domain, const void **out) { *out = 0; return -25263 /* errSecNoTrustSettings */; }
int SecTrustSettingsCopyTrustSettings(const void *c, int domain, const void **out) { *out = 0; return -25300 /* errSecItemNotFound */; }
#define NO_KEYCHAIN(f) int f() { return -25291; }   /* errSecNotAvailable */
NO_KEYCHAIN(SecKeychainAddGenericPassword) NO_KEYCHAIN(SecKeychainCopyDomainDefault) NO_KEYCHAIN(SecKeychainFindGenericPassword)
NO_KEYCHAIN(SecKeychainItemDelete) NO_KEYCHAIN(SecKeychainItemModifyAttributesAndData)
int SecKeychainItemFreeContent(void *attrs, void *data) { return 0; }

/* ---------------- users and groups: this user (501, in staff) and root, as in stubs.c ---------------- */
gid_t getegid(void) { return getgid(); }
int seteuid(uid_t u) { return u == geteuid() ? 0 : no(EPERM); }
int setegid(gid_t g) { return g == getegid() ? 0 : no(EPERM); }
int getgroups(int n, gid_t *g) { if (n) g[0] = getgid(); return 1; }
int getgrouplist(const char *name, int base, int *g, int *n) { int room = *n; *n = 1; if (room < 1) return -1; g[0] = base; return 0; }
int initgroups(const char *name, int base) { return no(EPERM); }
struct group *getgrnam(const char *n) { return !strcmp(n, "staff") ? getgrgid(20) : !strcmp(n, "wheel") ? getgrgid(0) : 0; }
static int group_r(struct group *g, struct group *out, char *b, size_t n, struct group **res) {
    *res = 0; if (!g) return 0;
    size_t l = strlen(g->gr_name) + 1, pad = -(uintptr_t)b & 7;
    if (pad + 8 + l + 2 > n) return ERANGE;
    *out = *g; out->gr_mem = (char **)(b + pad); out->gr_mem[0] = 0;
    out->gr_name = strcpy(b + pad + 8, g->gr_name); out->gr_passwd = strcpy(b + pad + 8 + l, "*");
    *res = out; return 0;
}
int getgrgid_r(gid_t id, struct group *g, char *b, size_t n, struct group **res) { return group_r(getgrgid(id), g, b, n, res); }
int getgrnam_r(const char *name, struct group *g, char *b, size_t n, struct group **res) { return group_r(getgrnam(name), g, b, n, res); }
static int gr_at, pw_at;
void setgrent(void) { gr_at = 0; }
void endgrent(void) { gr_at = 0; }
struct group *getgrent(void) { return gr_at++ == 0 ? getgrgid(0) : gr_at == 2 ? getgrgid(20) : 0; }
void setpwent(void) { pw_at = 0; }
void endpwent(void) { pw_at = 0; }
struct passwd *getpwent(void) { return pw_at++ == 0 ? getpwuid(0) : pw_at == 2 ? getpwuid(501) : 0; }
char *getlogin(void) { struct passwd *p = getpwuid(getuid()); return p ? p->pw_name : 0; }
int getlogin_r(char *b, size_t n) { char *l = getlogin(); if (strlen(l) >= n) return ERANGE; strcpy(b, l); return 0; }

/* ---------------- files ---------------- */
/* PATH from the directory fd, as the calls ending in "at" take it */
static const char *from(int fd, const char *path, char *b) {
    if (*path == '/' || fd == AT_FDCWD) return path;
    if (fcntl(fd, F_GETPATH, b)) return 0;
    size_t l = strlen(b); if (l + strlen(path) + 2 > PATH_MAX) { errno = ENAMETOOLONG; return 0; }
    b[l] = '/'; strcpy(b + l + 1, path); return b;
}
ssize_t readlinkat(int fd, const char *p, char *out, size_t n) { char b[PATH_MAX]; return (p = from(fd, p, b)) ? readlink(p, out, n) : -1; }
int symlinkat(const char *to, int fd, const char *p) { char b[PATH_MAX]; return (p = from(fd, p, b)) ? symlink(to, p) : -1; }
int chown(const char *p, uid_t u, gid_t g) { return access(p, F_OK); }   /* ponytail: owners are the host's */
int fchownat(int fd, const char *p, uid_t u, gid_t g, int fl) { char b[PATH_MAX]; return (p = from(fd, p, b)) ? 0 : -1; }
int creat(const char *p, mode_t m) { return open(p, O_WRONLY | O_CREAT | O_TRUNC, m); }
int utime(const char *p, const struct utimbuf *t) { struct timeval v[2] = {{0}}; if (t) { v[0].tv_sec = t->actime; v[1].tv_sec = t->modtime; } return utimes(p, t ? v : 0); }
int lutimes(const char *p, const struct timeval t[2]) { struct stat s; return lstat(p, &s) ? -1 : S_ISLNK(s.st_mode) ? 0 : utimes(p, t); }   /* ponytail: a link's own times are left as they are */
int setattrlist(const char *p, void *a, void *b, size_t n, uint32_t o) { return no(ENOTSUP); }
int fsetattrlist(int fd, void *a, void *b, size_t n, uint32_t o) { return no(ENOTSUP); }
int getattrlistbulk(int fd, void *a, void *b, size_t n, uint64_t o) { return no(ENOTSUP); }
int fsctl(const char *p, unsigned long req, void *d, unsigned o) { return no(ENOTSUP); }
int mknod(const char *p, mode_t m, dev_t d) { return no(EPERM); }
int mkfifo(const char *p, mode_t m) { return no(ENOTSUP); }   /* ponytail: no named pipes (Windows has none in its file system) */
long fpathconf(int fd, int name) {
    switch (name) {
    case _PC_LINK_MAX: return 32767; case _PC_MAX_CANON: case _PC_MAX_INPUT: return 1024; case _PC_NAME_MAX: return 255; case _PC_PATH_MAX: return PATH_MAX;
    case _PC_PIPE_BUF: return 512; case _PC_CHOWN_RESTRICTED: case _PC_NO_TRUNC: case _PC_CASE_PRESERVING: return 1; case _PC_FILESIZEBITS: return 64;
    }
    return no(EINVAL);
}
long pathconf(const char *p, int name) { return fpathconf(-1, name); }
ssize_t readv(int fd, const struct iovec *v, int n) {
    ssize_t t = 0;
    for (int i = 0; i < n; i++) { ssize_t r = v[i].iov_len ? read(fd, v[i].iov_base, v[i].iov_len) : 0; if (r < 0) return t ? t : -1; t += r; if ((size_t)r < v[i].iov_len) break; }
    return t;
}
ssize_t preadv(int fd, const struct iovec *v, int n, off_t o) {
    ssize_t t = 0;
    for (int i = 0; i < n; i++) { ssize_t r = pread(fd, v[i].iov_base, v[i].iov_len, o + t); if (r < 0) return t ? t : -1; t += r; if ((size_t)r < v[i].iov_len) break; }
    return t;
}
ssize_t pwritev(int fd, const struct iovec *v, int n, off_t o) {
    ssize_t t = 0;
    for (int i = 0; i < n; i++) { ssize_t r = pwrite(fd, v[i].iov_base, v[i].iov_len, o + t); if (r < 0) return t ? t : -1; t += r; if ((size_t)r < v[i].iov_len) break; }
    return t;
}
long telldir(DIR *d) { return (long)lseek(dirfd(d), 0, SEEK_CUR); }
void seekdir(DIR *d, long at) { lseek(dirfd(d), at, SEEK_SET); }
FILE *tmpfile(void) {
    char b[PATH_MAX]; const char *t = getenv("TMPDIR"); snprintf(b, sizeof b, "%s/tmp.XXXXXXXX", t && *t ? t : "/tmp");
    int fd = mkstemp(b); if (fd < 0) return 0;
    unlink(b); return fdopen(fd, "w+");
}
FILE *fopen_ext(const char *p, const char *m) __asm("_fopen$DARWIN_EXTSN");
FILE *fopen_ext(const char *p, const char *m) { return fopen(p, m); }
FILE *fdopen_ext(int fd, const char *m) __asm("_fdopen$DARWIN_EXTSN");
FILE *fdopen_ext(int fd, const char *m) { return fdopen(fd, m); }
int msync(void *a, size_t n, int fl) { return 0; }   /* a shared mapping reaches its file by itself */
extern void scion_copy_xattrs(const char *from, const char *to);   /* libc_ext.c */
/* copyfile(3): the contents, the mode and the extended attributes (ponytail: access lists and times are not kept) */
int fcopyfile(int from, int to, void *state, uint32_t fl) {
    if (!(fl & (8 | 1 << 24))) return 0;   /* COPYFILE_DATA, COPYFILE_CLONE */
    char *b = malloc(1 << 17); ssize_t n = b ? 0 : no(ENOMEM);
    if (b) while ((n = read(from, b, 1 << 17)) > 0) for (ssize_t o = 0, w; o < n; o += w) if ((w = write(to, b + o, (size_t)(n - o))) < 0) { n = -1; goto out; }
out: free(b); return n < 0 ? -1 : 0;
}
int copyfile(const char *from, const char *to, void *state, uint32_t fl) {
    int a = open(from, O_RDONLY), b, r; if (a < 0) return -1;
    if (fl & 1 << 21) unlink(to);   /* COPYFILE_UNLINK */
    int data = (fl & (8 | 1 << 24)) != 0; struct stat st;   /* metadata alone leaves what `to` holds as it is */
    if ((b = open(to, O_WRONLY | O_CREAT | (data ? O_TRUNC : 0) | (fl & 1 << 17 ? O_EXCL : 0), 0666)) < 0) { r = errno; close(a); return no(r); }
    r = fcopyfile(a, b, state, fl); int e = errno;
    if (!r && fl & (2 | 1 << 24) && !fstat(a, &st)) fchmod(b, st.st_mode & 07777);   /* COPYFILE_STAT */
    close(a); close(b); if (!r && fl & (4 | 1 << 24)) scion_copy_xattrs(from, to);   /* COPYFILE_XATTR */
    errno = e; return r;
}
/* sections of the program itself, at the address in its file (callers add the slide) */
extern const struct mach_header_64 *_dyld_get_image_header(uint32_t); extern intptr_t _dyld_get_image_vmaddr_slide(uint32_t);
extern uint8_t *getsectiondata(const struct mach_header_64 *, const char *, const char *, unsigned long *);
const struct mach_header_64 *_NSGetMachExecuteHeader(void) { return _dyld_get_image_header(0); }
char *getsectdata(const char *seg, const char *sect, unsigned long *n) { uint8_t *p = getsectiondata(_dyld_get_image_header(0), seg, sect, n); return p ? (char *)p - _dyld_get_image_vmaddr_slide(0) : 0; }

/* a section by its names, in the load commands of a 64-bit image (there are no 32-bit ones) */
const struct section_64 *getsectbynamefromheader_64(const struct mach_header_64 *mh, const char *seg, const char *sect) {
    const uint8_t *p = (const uint8_t *)(mh + 1);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct segment_command_64 *g = (const void *)p; p += g->cmdsize;
        if (g->cmd != LC_SEGMENT_64) continue;
        const struct section_64 *s = (const void *)(g + 1);
        for (uint32_t k = 0; k < g->nsects; k++) if (!strncmp(s[k].segname, seg, 16) && !strncmp(s[k].sectname, sect, 16)) return &s[k];
    }
    return 0;
}
const void *getsectbynamefromheader(const void *mh, const char *seg, const char *sect) { return 0; }
const struct segment_command_64 *getsegbyname(const char *name) {
    const struct mach_header_64 *h = _dyld_get_image_header(0); const struct load_command *c = (const void *)(h + 1);
    for (uint32_t i = 0; i < h->ncmds; i++, c = (const void *)((const char *)c + c->cmdsize))
        if (c->cmd == LC_SEGMENT_64 && !strncmp(((const struct segment_command_64 *)c)->segname, name, 16)) return (const void *)c;
    return 0;
}
int munlock(const void *a, size_t n) { return 0; }
/* POSIX shared memory: a file with that name, which other programs of the machine open too */
static const char *shm_file(const char *n, char *b) { while (*n == '/') n++; if (!*n || strchr(n, '/') || strlen(n) > 200) { errno = EINVAL; return 0; } snprintf(b, 256, "/tmp/.scion-shm-%s", n); return b; }
int shm_open(const char *n, int fl, ...) { char b[256]; return shm_file(n, b) ? open(b, fl, 0600) : -1; }
int shm_unlink(const char *n) { char b[256]; return shm_file(n, b) ? unlink(b) : -1; }
int semctl(int id, int n, int cmd, ...) { return no(ENOSYS); }
int semop(int id, void *ops, size_t n) { return no(ENOSYS); }

int openat_nc(int fd, const char *p, int fl, ...) __asm("_openat$NOCANCEL");
int openat_nc(int fd, const char *p, int fl, ...) { va_list a; va_start(a, fl); int m = fl & O_CREAT ? va_arg(a, int) : 0; va_end(a); return openat(fd, p, fl, m); }

/* ---------------- signals and children ---------------- */
#undef sigfillset
int sigfillset(sigset_t *s) { *s = ~0u; return 0; }
int sigpending(sigset_t *s) { *s = 0; return 0; }
int siginterrupt(int sig, int on) { return 0; }
int sigsuspend(const sigset_t *s) { pause(); return no(EINTR); }
int sigwait(const sigset_t *s, int *sig) { for (;;) sleep(1 << 30); }   /* ponytail: signals go to their handlers: a thread that waits for them just waits */
/* fork: ponytail: the handlers are not run (Scion's own locks are the ones that matter here, and fork() sees to them) */
int pthread_atfork(void (*before)(void), void (*parent)(void), void (*child)(void)) { return 0; }
int pthread_condattr_init(pthread_condattr_t *a) { memset(a, 0, sizeof *a); return 0; }
int pthread_condattr_destroy(pthread_condattr_t *a) { return 0; }
int pthread_getschedparam(pthread_t t, int *policy, struct sched_param *p) { *policy = SCHED_OTHER; p->sched_priority = 31; return 0; }
/* waitid over waitpid: a child looked at with WNOWAIT was in fact waited for, and waitpid (libsystem.c) gives it again */
extern void scion_unwait(int pid, int st);
int waitid(idtype_t how, id_t id, siginfo_t *si, int opt) {
    int st = 0, p = waitpid(how == P_PID ? (pid_t)id : how == P_PGID ? -(pid_t)id : -1, &st, (opt & WNOHANG) | (opt & WSTOPPED ? WUNTRACED : 0));
    if (p < 0) return -1;
    if (si) memset(si, 0, sizeof *si);
    if (!p) return 0;
    if (si) {
        si->si_signo = SIGCHLD; si->si_pid = p; si->si_uid = getuid();
        si->si_code = WIFEXITED(st) ? CLD_EXITED : WIFSTOPPED(st) ? CLD_STOPPED : WCOREDUMP(st) ? CLD_DUMPED : CLD_KILLED;
        si->si_status = WIFEXITED(st) ? WEXITSTATUS(st) : WIFSTOPPED(st) ? WSTOPSIG(st) : WTERMSIG(st);
    }
    if (opt & WNOWAIT) scion_unwait(p, st);
    return 0;
}

/* ---------------- malloc zones: there is one, and every zone made is it ---------------- */
malloc_zone_t *malloc_create_zone(vm_size_t n, unsigned fl) { return malloc_default_zone(); }
void malloc_destroy_zone(malloc_zone_t *z) {}   /* ponytail: what was left in it stays */
void malloc_set_zone_name(malloc_zone_t *z, const char *n) {}
const char *malloc_get_zone_name(malloc_zone_t *z) { return "DefaultMallocZone"; }
void *malloc_zone_malloc(malloc_zone_t *z, size_t n) { return malloc(n); }
void *malloc_zone_calloc(malloc_zone_t *z, size_t k, size_t n) { return calloc(k, n); }
void *malloc_zone_valloc(malloc_zone_t *z, size_t n) { void *p = 0; return posix_memalign(&p, 16384, n) ? 0 : p; }
void *malloc_zone_realloc(malloc_zone_t *z, void *p, size_t n) { return realloc(p, n); }
void *malloc_zone_memalign(malloc_zone_t *z, size_t a, size_t n) { void *p = 0; return posix_memalign(&p, a, n) ? 0 : p; }
void malloc_zone_free(malloc_zone_t *z, void *p) { free(p); }
static size_t zone_size(malloc_zone_t *z, const void *p) { return malloc_size(p); }
static unsigned zone_many(malloc_zone_t *z, size_t n, void **out, unsigned k) { unsigned i = 0; while (i < k && (out[i] = malloc(n))) i++; return i; }
static void zone_free_many(malloc_zone_t *z, void **p, unsigned k) { while (k--) free(p[k]); }
static void zone_free_sized(malloc_zone_t *z, void *p, size_t n) { free(p); }
static size_t zone_relief(malloc_zone_t *z, size_t goal) { return 0; }
static malloc_zone_t zone = {.size = zone_size, .malloc = malloc_zone_malloc, .calloc = malloc_zone_calloc, .valloc = malloc_zone_valloc, .free = malloc_zone_free, .realloc = malloc_zone_realloc,
    .destroy = malloc_destroy_zone, .zone_name = "DefaultMallocZone", .batch_malloc = zone_many, .batch_free = zone_free_many, .version = 8, .memalign = malloc_zone_memalign,
    .free_definite_size = zone_free_sized, .pressure_relief = zone_relief};
malloc_zone_t *malloc_default_zone(void) { return &zone; }
void malloc_zone_statistics(malloc_zone_t *z, malloc_statistics_t *s) { memset(s, 0, sizeof *s); }   /* ponytail: nothing is counted */
malloc_zone_t *malloc_zone_from_ptr(const void *p) { return p ? &zone : 0; }   /* ponytail: every pointer is said to come from it */

/* ---------------- network interfaces: the host's (net.cpp), each with its link entry, as Darwin lists them ---------------- */
struct sockaddr_dl { unsigned char sdl_len, sdl_family; unsigned short sdl_index; unsigned char sdl_type, sdl_nlen, sdl_alen, sdl_slen; char sdl_data[12]; };
struct ifone { struct ifaddrs i; char name[16]; union { struct sockaddr_dl dl; struct sockaddr_in v4; struct sockaddr_in6 v6; } a, m, bc; struct if_data d; };
int getifaddrs(struct ifaddrs **out) {
    struct dnetif r[64]; int64_t n = scion_interfaces(r, 64); struct ifaddrs **at = out; *out = 0;
    for (int64_t k = 0; k < n; k++) {
        struct ifone *o = calloc(1, sizeof *o); if (!o) return no(ENOMEM); strcpy(o->name, r[k].name); o->i.ifa_name = o->name; o->i.ifa_flags = r[k].flags; o->i.ifa_addr = (struct sockaddr *)&o->a; *at = &o->i; at = &o->i.ifa_next; int loop = r[k].flags & IFF_LOOPBACK;
        if (!r[k].family) {
            size_t l = strlen(o->name); o->a.dl.sdl_len = sizeof o->a.dl; o->a.dl.sdl_family = AF_LINK; o->a.dl.sdl_index = (unsigned short)r[k].index; o->a.dl.sdl_type = loop ? 0x18 : 6; o->a.dl.sdl_nlen = (unsigned char)l; o->a.dl.sdl_alen = loop ? 0 : 6;
            memcpy(o->a.dl.sdl_data, o->name, l); if (!loop && l + 6 <= sizeof o->a.dl.sdl_data) memcpy(o->a.dl.sdl_data + l, r[k].addr, 6);
            o->d.ifi_type = loop ? 0x18 : r[k].wifi ? 0x47 : 6; o->d.ifi_mtu = loop ? 16384 : 1500; o->d.ifi_ibytes = (uint32_t)r[k].in; o->d.ifi_obytes = (uint32_t)r[k].out; o->i.ifa_data = &o->d;   /* 0x47: IFT_IEEE80211 */
        } else if (r[k].family == 4) {
            uint32_t m = r[k].prefix ? __builtin_bswap32(~0u << (32 - r[k].prefix)) : 0; o->a.v4.sin_len = sizeof o->a.v4; o->a.v4.sin_family = AF_INET; memcpy(&o->a.v4.sin_addr, r[k].addr, 4); o->m.v4 = o->bc.v4 = o->a.v4; o->m.v4.sin_addr.s_addr = m; o->bc.v4.sin_addr.s_addr |= ~m;
            o->i.ifa_netmask = (struct sockaddr *)&o->m; if (!loop) o->i.ifa_dstaddr = (struct sockaddr *)&o->bc;
        } else {
            o->a.v6.sin6_len = sizeof o->a.v6; o->a.v6.sin6_family = AF_INET6; memcpy(&o->a.v6.sin6_addr, r[k].addr, 16); o->a.v6.sin6_scope_id = r[k].scope; o->m.v6.sin6_len = sizeof o->m.v6; o->m.v6.sin6_family = AF_INET6;
            for (uint32_t b = 0; b < r[k].prefix; b++) ((uint8_t *)&o->m.v6.sin6_addr)[b / 8] |= (uint8_t)(0x80 >> b % 8); o->i.ifa_netmask = (struct sockaddr *)&o->m;
        }
    }
    return 0;
}
void freeifaddrs(struct ifaddrs *i) { while (i) { struct ifaddrs *n = i->ifa_next; free(i); i = n; } }
unsigned if_nametoindex(const char *n) { struct dnetif r[64]; int64_t c = scion_interfaces(r, 64); for (int64_t k = 0; k < c; k++) if (!strcmp(r[k].name, n)) return r[k].index; errno = ENXIO; return 0; }
char *if_indextoname(unsigned i, char *b) { struct dnetif r[64]; int64_t c = scion_interfaces(r, 64); for (int64_t k = 0; k < c; k++) if (r[k].index == i) return strcpy(b, r[k].name); errno = ENXIO; return 0; }
#undef htonl
#undef htons
#undef ntohl
#undef ntohs
uint32_t htonl(uint32_t v) { return __builtin_bswap32(v); }
uint16_t htons(uint16_t v) { return __builtin_bswap16(v); }
uint32_t ntohl(uint32_t v) { return __builtin_bswap32(v); }
uint16_t ntohs(uint16_t v) { return __builtin_bswap16(v); }
int res_9_ninit(void *s) { return -1; }   /* ponytail: no raw DNS queries: programs fall back to getaddrinfo */
void res_9_nclose(void *s) {}
int res_9_nsearch(void *s, const char *n, int c, int t, unsigned char *b, int l) { return -1; }

/* ---------------- numbers ---------------- */
int __math_errhandling(void) { return MATH_ERREXCEPT; }
double nexttoward(double x, long double y) { return nextafter(x, (double)y); }
double scalb(double x, double n) { return scalbn(x, (int)n); }
double scalbln(double x, long n) { return scalbn(x, n > 5000 ? 5000 : n < -5000 ? -5000 : (int)n); }
double difftime(time_t a, time_t b) { return (double)(a - b); }
div_t div(int a, int b) { return (div_t){a / b, a % b}; }
void srandomdev(void) { srandom(arc4random()); }
/* ponytail: the exceptions' flags are not kept; the four rounding modes are not offered */
int feclearexcept(int e) { return 0; }
int feraiseexcept(int e) { return 0; }
int fetestexcept(int e) { return 0; }
int fegetround(void) { return FE_TONEAREST; }
int fesetround(int r) { return r == FE_TONEAREST ? 0 : -1; }
int fegetenv(fenv_t *e) { memset(e, 0, sizeof *e); return 0; }
int fesetenv(const fenv_t *e) { return 0; }
int feholdexcept(fenv_t *e) { return fegetenv(e); }
int feupdateenv(const fenv_t *e) { return 0; }

/* ---------------- dates ---------------- */
char *ctime_r(const time_t *t, char *b) { struct tm m; localtime_r(t, &m); strftime(b, 26, "%a %b %e %H:%M:%S %Y\n", &m); return b; }
static const char *pick(const char *s, const char *names, int k, int *out) {   /* names: full names one after another; the first three letters do too */
    for (int i = 0; i < k; i++, names += strlen(names) + 1) {
        size_t l = strlen(names); if (strncasecmp(s, names, l)) { l = 3; if (strncasecmp(s, names, 3)) continue; }
        *out = i; return s + l;
    }
    return 0;
}
static const char *digits(const char *s, int max, int lo, int hi, int *out) {
    while (*s == ' ') s++;
    int v = 0, n = 0; for (; n < max && *s >= '0' && *s <= '9'; n++) v = v * 10 + *s++ - '0';
    if (!n || v < lo || v > hi) return 0;
    *out = v; return s;
}
char *strptime_l(const char *restrict s, const char *restrict f, struct tm *restrict t, void *l) { return strptime(s, f, t); }
char *strptime(const char *restrict s, const char *restrict f, struct tm *restrict t) {
    static const char D[] = "Sunday\0Monday\0Tuesday\0Wednesday\0Thursday\0Friday\0Saturday", M[] = "January\0February\0March\0April\0May\0June\0July\0August\0September\0October\0November\0December";
    int v, pm = -1, century = -1, year = -1, md = 0, wd = 0, yd = 0;
    for (; *f; f++) {
        if (*f == ' ' || (*f >= '\t' && *f <= '\r')) { while (*s == ' ' || (*s >= '\t' && *s <= '\r')) s++; continue; }
        if (*f != '%') { if (*s++ != *f) return 0; continue; }
        if (*++f == 'E' || *f == 'O') f++;
        const char *sub = 0;
        switch (*f) {
        case '%': if (*s++ != '%') return 0; break;
        case 'a': case 'A': if (!(s = pick(s, D, 7, &t->tm_wday))) return 0; wd = 1; break;
        case 'b': case 'B': case 'h': if (!(s = pick(s, M, 12, &t->tm_mon))) return 0; md = 1; break;
        case 'd': case 'e': if (!(s = digits(s, 2, 1, 31, &t->tm_mday))) return 0; md = 1; break;
        case 'H': case 'k': if (!(s = digits(s, 2, 0, 23, &t->tm_hour))) return 0; break;
        case 'I': case 'l': if (!(s = digits(s, 2, 1, 12, &t->tm_hour))) return 0; t->tm_hour %= 12; break;
        case 'j': if (!(s = digits(s, 3, 1, 366, &t->tm_yday))) return 0; t->tm_yday--; yd = 1; break;
        case 'm': if (!(s = digits(s, 2, 1, 12, &t->tm_mon))) return 0; t->tm_mon--; md = 1; break;
        case 'M': if (!(s = digits(s, 2, 0, 59, &t->tm_min))) return 0; break;
        case 'S': if (!(s = digits(s, 2, 0, 60, &t->tm_sec))) return 0; break;
        case 'p': if (!strncasecmp(s, "am", 2)) pm = 0; else if (!strncasecmp(s, "pm", 2)) pm = 1; else return 0; s += 2; break;
        case 'U': case 'W': if (!(s = digits(s, 2, 0, 53, &v))) return 0; break;   /* read, and of no effect: as on macOS */
        case 'u': if (!(s = digits(s, 1, 1, 7, &t->tm_wday))) return 0; t->tm_wday %= 7; wd = 1; break;
        case 'w': if (!(s = digits(s, 1, 0, 6, &t->tm_wday))) return 0; wd = 1; break;
        case 'C': if (!(s = digits(s, 2, 0, 99, &century))) return 0; break;
        case 'y': if (!(s = digits(s, 2, 0, 99, &year))) return 0; break;
        case 'Y': if (!(s = digits(s, 4, 0, 9999, &v))) return 0; t->tm_year = v - 1900; md = 1; break;
        case 'n': case 't': while (*s == ' ' || (*s >= '\t' && *s <= '\r')) s++; break;
        case 's': { char *e; time_t x = strtoll(s, &e, 10); if (e == s) return 0; localtime_r(&x, t); s = e; break; }
        case 'z': {
            if (*s == 'Z') { s++; t->tm_gmtoff = 0; break; }
            int sign = *s == '-' ? -1 : 1, h, m; if (*s != '+' && *s != '-') return 0;
            if (!(s = digits(s + 1, 2, 0, 14, &h))) return 0;
            if (*s == ':') s++;
            if (!(s = digits(s, 2, 0, 59, &m))) return 0;
            t->tm_gmtoff = sign * (h * 3600 + m * 60); break;
        }
        case 'Z': if (!strncmp(s, "GMT", 3) || !strncmp(s, "UTC", 3)) s += 3; else return 0; break;
        case 'D': sub = "%m/%d/%y"; break; case 'x': sub = "%m/%d/%y"; break; case 'F': sub = "%Y-%m-%d"; break; case 'R': sub = "%H:%M"; break;
        case 'T': case 'X': sub = "%H:%M:%S"; break; case 'r': sub = "%I:%M:%S %p"; break; case 'c': sub = "%a %b %e %H:%M:%S %Y"; break;
        default: return 0;
        }
        if (sub) { if (!(s = strptime(s, sub, t))) return 0; md = *f != 'R' && *f != 'T' && *f != 'X' && *f != 'r' ? 1 : md; }
    }
    if (pm == 1) t->tm_hour += 12;
    if (year >= 0) { t->tm_year = century >= 0 ? century * 100 + year - 1900 : year < 69 ? year + 100 : year; md = 1; }
    else if (century >= 0) t->tm_year = century * 100 - 1900 + (t->tm_year % 100);
    if (md && !yd && t->tm_mday) {   /* the day of the week and of the year follow from the date */
        struct tm c = {.tm_year = t->tm_year, .tm_mon = t->tm_mon, .tm_mday = t->tm_mday, .tm_hour = 12}; time_t x = timegm(&c); gmtime_r(&x, &c);
        if (!wd) t->tm_wday = c.tm_wday;
        t->tm_yday = c.tm_yday;
    }
    return (char *)s;
}

/* ---------------- iconv: Unicode's encodings, Latin-1 and ASCII ---------------- */
enum { E_ASCII, E_LATIN1, E_UTF8, E_16LE, E_16BE, E_16, E_32LE, E_32BE, E_32, E_NONE };
struct conv { int from, to, translit, ignore, started; };
static int enc_of(const char *n, struct conv *c) {
    static const struct { const char *n; int e; } t[] = {{"UTF8", E_UTF8}, {"ASCII", E_ASCII}, {"USASCII", E_ASCII}, {"ANSIX341968", E_ASCII}, {"646", E_ASCII}, {"ISO88591", E_LATIN1}, {"LATIN1", E_LATIN1},
        {"UTF16LE", E_16LE}, {"UTF16BE", E_16BE}, {"UTF16", E_16}, {"UCS2", E_16}, {"UTF32LE", E_32LE}, {"UTF32BE", E_32BE}, {"UTF32", E_32}, {"UCS4LE", E_32LE}, {"UCS4", E_32BE}, {"WCHART", E_32LE}};
    char b[24]; int k = 0;
    if (!*n || !strcasecmp(n, "char")) return E_UTF8;
    for (; *n && !(n[0] == '/' && n[1] == '/') && k < 23; n++) if (*n != '-' && *n != '_' && *n != ' ' && *n != '.') b[k++] = (char)(*n >= 'a' && *n <= 'z' ? *n - 32 : *n);
    b[k] = 0;
    if (strcasestr(n, "//TRANSLIT")) c->translit = 1;
    if (strcasestr(n, "//IGNORE")) c->ignore = 1;
    for (size_t i = 0; i < sizeof t / sizeof *t; i++) if (!strcmp(b, t[i].n)) return t[i].e;
    return E_NONE;
}
iconv_t iconv_open(const char *to, const char *from) {
    struct conv *c = calloc(1, sizeof *c), no_flags = {0}; if (!c) return (iconv_t)-1;
    c->to = enc_of(to, c); c->from = enc_of(from, &no_flags);
    if (c->to == E_NONE || c->from == E_NONE) { free(c); errno = EINVAL; return (iconv_t)-1; }
    return (iconv_t)c;
}
int iconv_close(iconv_t c) { free(c); return 0; }
/* one character: its length, 0 when it is cut short, -1 when it is not one */
static int get(int e, const unsigned char *s, size_t n, uint32_t *u) {
    if (e <= E_LATIN1) { *u = *s; return e == E_ASCII && *s > 127 ? -1 : 1; }
    if (e == E_UTF8) {
        int k = *s < 0x80 ? 1 : *s >= 0xC2 && *s < 0xE0 ? 2 : (*s & 0xF0) == 0xE0 ? 3 : *s >= 0xF0 && *s < 0xF5 ? 4 : -1;
        if (k == -1) return -1;
        *u = k == 1 ? *s : *s & (0x7F >> k);
        for (int i = 1; i < k; i++) { if ((size_t)i >= n) return 0; if ((s[i] & 0xC0) != 0x80) return -1; *u = *u << 6 | (s[i] & 0x3F); }
        return (k == 3 && (*u < 0x800 || (*u >= 0xD800 && *u < 0xE000))) || (k == 4 && (*u < 0x10000 || *u > 0x10FFFF)) ? -1 : k;
    }
    if (e <= E_16BE) {
        if (n < 2) return 0;
#define W16(p) (e == E_16LE ? (uint32_t)((p)[0] | (p)[1] << 8) : (uint32_t)((p)[1] | (p)[0] << 8))
        uint32_t a = W16(s); if (a < 0xD800 || a > 0xDFFF) { *u = a; return 2; }
        if (a > 0xDBFF) return -1; if (n < 4) return 0;
        uint32_t b = W16(s + 2); if (b < 0xDC00 || b > 0xDFFF) return -1;
        *u = 0x10000 + ((a - 0xD800) << 10) + (b - 0xDC00); return 4;
    }
    if (n < 4) return 0;
    *u = e == E_32LE ? (uint32_t)s[0] | (uint32_t)s[1] << 8 | (uint32_t)s[2] << 16 | (uint32_t)s[3] << 24 : (uint32_t)s[3] | (uint32_t)s[2] << 8 | (uint32_t)s[1] << 16 | (uint32_t)s[0] << 24;
    return *u > 0x10FFFF || (*u >= 0xD800 && *u < 0xE000) ? -1 : 4;
}
static int put(int e, uint32_t u, unsigned char *b) {   /* its length, or -1 when the encoding lacks it */
    if (e <= E_LATIN1) { *b = (unsigned char)u; return u > (e == E_ASCII ? 127u : 255u) ? -1 : 1; }
    if (e == E_UTF8) {
        if (u < 0x80) { *b = (unsigned char)u; return 1; }
        int k = u < 0x800 ? 2 : u < 0x10000 ? 3 : 4;
        for (int i = k - 1; i; i--, u >>= 6) b[i] = (unsigned char)(0x80 | (u & 0x3F));
        b[0] = (unsigned char)((0xF00 >> k) | u); return k;
    }
    if (e <= E_16BE) {
        uint32_t w[2] = {u, 0}; int k = 1; if (u > 0xFFFF) { u -= 0x10000; w[0] = 0xD800 + (u >> 10); w[1] = 0xDC00 + (u & 0x3FF); k = 2; }
        for (int i = 0; i < k; i++) { b[2 * i + (e == E_16BE)] = (unsigned char)w[i]; b[2 * i + (e != E_16BE)] = (unsigned char)(w[i] >> 8); }
        return 2 * k;
    }
    for (int i = 0; i < 4; i++) b[e == E_32LE ? i : 3 - i] = (unsigned char)(u >> 8 * i);
    return 4;
}
size_t iconv(iconv_t cd, char **restrict in, size_t *restrict inn, char **restrict out, size_t *restrict outn) {
    struct conv *c = (struct conv *)cd; size_t odd = 0;
    if (!in || !*in) { c->started = 0; return 0; }
    while (*inn) {
        const unsigned char *s = (const unsigned char *)*in; uint32_t u; unsigned char b[8];
        if (!(c->started & 1) && (c->from == E_16 || c->from == E_32)) {   /* the mark at the start says the order; big-endian without one */
            int w = c->from == E_16 ? 2 : 4; if (*inn < (size_t)w) { errno = EINVAL; return (size_t)-1; }
            int le = s[0] == 0xFF && s[1] == 0xFE, be = w == 2 ? s[0] == 0xFE && s[1] == 0xFF : !s[0] && !s[1] && s[2] == 0xFE && s[3] == 0xFF;
            c->from = w == 2 ? (le ? E_16LE : E_16BE) : (le ? E_32LE : E_32BE); c->started |= 1;
            if (le || be) { *in += w; *inn -= (size_t)w; continue; }
        }
        int k = get(c->from, s, *inn, &u);
        if (!k) { errno = EINVAL; return (size_t)-1; }
        if (k < 0) { if (!c->ignore) { errno = EILSEQ; return (size_t)-1; } ++*in; --*inn; continue; }
        if (!(c->started & 2) && (c->to == E_16 || c->to == E_32)) {   /* and one is written: big-endian, as macOS's */
            int to = c->to == E_16 ? E_16BE : E_32BE, m = put(to, 0xFEFF, b); if (*outn < (size_t)m) { errno = E2BIG; return (size_t)-1; }
            memcpy(*out, b, (size_t)m); *out += m; *outn -= (size_t)m; c->to = to; c->started |= 2;
        }
        int m = put(c->to, u, b);
        if (m < 0) { if (c->translit) { m = put(c->to, '?', b); odd++; } else if (c->ignore) m = 0; else { errno = EILSEQ; return (size_t)-1; } }
        if (*outn < (size_t)m) { errno = E2BIG; return (size_t)-1; }
        memcpy(*out, b, (size_t)m); *out += m; *outn -= (size_t)m; *in += k; *inn -= (size_t)k;
    }
    return odd;
}
const char *locale_charset(void) { return "UTF-8"; }

/* ---------------- libcurl: there, and without a network (zellij links it, to download plugins) ----------------
 * ponytail: every transfer fails at once; the host's libcurl behind a host call when a program needs more */
struct curl_version { int age; const char *version; unsigned num; const char *host; int features; const char *ssl; long sslnum; const char *libz; const char *const *protocols; const char *ares; int aresnum; const char *idn; int iconv; const char *ssh; void *more[24]; };
struct curl_version *curl_version_info(int age) {
    static const char *const protocols[] = {"http", "https", 0};
    static struct curl_version v = {3, "8.7.1", 0x080701, "x86_64-apple-darwin23.0", 1 << 2 | 1 << 7, "(SecureTransport)", 0, "1.2.12", protocols, 0, 0, 0, 0, 0, {0}};
    return &v;
}
int curl_global_init(long fl) { return 0; }
void *curl_easy_init(void) { return calloc(1, 16); }
void curl_easy_cleanup(void *c) { free(c); }
int curl_easy_setopt(void *c, int o, ...) { return 0; }
int curl_easy_getinfo(void *c, int i, ...) { return 48; }   /* CURLE_UNKNOWN_OPTION */
int curl_easy_pause(void *c, int m) { return 0; }
const char *curl_easy_strerror(int e) { return e ? "Scion has no libcurl for programs yet" : "No error"; }
struct curl_slist { char *data; struct curl_slist *next; };
struct curl_slist *curl_slist_append(struct curl_slist *l, const char *s) {
    struct curl_slist *n = calloc(1, sizeof *n), **p = &l; n->data = strdup(s); while (*p) p = &(*p)->next; *p = n; return l;
}
void curl_slist_free_all(struct curl_slist *l) { while (l) { struct curl_slist *n = l->next; free(l->data); free(l); l = n; } }
void curl_formfree(void *f) {}
void *curl_multi_init(void) { return calloc(1, 16); }
int curl_multi_cleanup(void *m) { free(m); return 0; }
int curl_multi_setopt(void *m, int o, ...) { return 0; }
int curl_multi_add_handle(void *m, void *e) { return 4; }   /* CURLM_INTERNAL_ERROR */
int curl_multi_remove_handle(void *m, void *e) { return 0; }
void *curl_multi_info_read(void *m, int *left) { *left = 0; return 0; }
int curl_multi_socket_action(void *m, int s, int ev, int *running) { *running = 0; return 0; }
const char *curl_multi_strerror(int e) { return curl_easy_strerror(e); }

/* ---------------- small ones that older programs use ---------------- */
#include <inttypes.h>
#include <search.h>
struct tnode { const void *key; struct tnode *l, *r; };   /* ponytail: a plain binary tree, not a balanced one */
void *tsearch(const void *k, void **root, int (*cmp)(const void *, const void *)) {
    struct tnode **p = (struct tnode **)root; if (!p) return 0;
    while (*p) { int c = cmp(k, (*p)->key); if (!c) return *p; p = c < 0 ? &(*p)->l : &(*p)->r; }
    if ((*p = calloc(1, sizeof **p))) (*p)->key = k;
    return *p;
}
void *tfind(const void *k, void *const *root, int (*cmp)(const void *, const void *)) { struct tnode *n = root ? *root : 0; while (n) { int c = cmp(k, n->key); if (!c) break; n = c < 0 ? n->l : n->r; } return n; }
void *tdelete(const void *restrict k, void **restrict root, int (*cmp)(const void *, const void *)) {   /* gives the parent */
    struct tnode **p = (struct tnode **)root, *up = p ? *p : 0, *n; int c; if (!p) return 0;
    while (*p && (c = cmp(k, (*p)->key))) { up = *p; p = c < 0 ? &(*p)->l : &(*p)->r; }
    if (!(n = *p)) return 0;
    if (!n->l) *p = n->r; else if (!n->r) *p = n->l;
    else { struct tnode **q = &n->r; while ((*q)->l) q = &(*q)->l; struct tnode *m = *q; *q = m->r; m->l = n->l; m->r = n->r; *p = m; }
    free(n); return up;
}
intmax_t strtoimax(const char *restrict s, char **restrict e, int b) { return strtoll(s, e, b); } uintmax_t strtoumax(const char *restrict s, char **restrict e, int b) { return strtoull(s, e, b); }
lldiv_t lldiv(long long a, long long b) { return (lldiv_t){a / b, a % b}; } int fls(int x) { return x ? 32 - __builtin_clz((unsigned)x) : 0; } int flsl(long x) { return x ? 64 - __builtin_clzl((unsigned long)x) : 0; }
char *ctime(const time_t *t) { static char b[26]; return ctime_r(t, b); } int fpurge(FILE *f) { return 0; }
char *mach_error_string(mach_error_t e); void mach_error(const char *s, mach_error_t e) { fprintf(stderr, "%s: %s\n", s, mach_error_string(e)); }
/* signposts: marks for Instruments, and nobody is measuring */
bool os_signpost_enabled(void *log) { return 0; } uint64_t os_signpost_id_generate(void *log) { static uint64_t n; return ++n; } void _os_signpost_emit_with_name_impl(void *dso, void *log, uint8_t t, uint64_t id, const char *name, const char *f, uint8_t *b, uint32_t n) {}
bool os_trace_debug_enabled(void) { return 0; } void _os_trace_with_buffer(void *dso, const char *m, uint8_t t, const void *b, size_t n, void *payload) {}
