// The names programs ask sysctl for about the machine; one that does not exist is ENOENT.
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <time.h>
int main(void) {
    const char *text[] = {"hw.model", "hw.machine", "kern.ostype", "kern.osrelease", "kern.osversion", "kern.osproductversion", "kern.hostname", "machdep.cpu.brand_string"};
    const char *number[] = {"hw.ncpu", "hw.physicalcpu", "hw.logicalcpu_max", "hw.byteorder", "hw.cputype", "hw.cachelinesize"};
    char b[256]; int bad = 0, v; size_t n;
    for (int i = 0; i < 8; i++) {
        n = 0; if (sysctlbyname(text[i], NULL, &n, NULL, 0) || n < 2) { printf("no size for %s\n", text[i]); bad = 1; continue; }
        size_t want = n; n = sizeof b; if (sysctlbyname(text[i], b, &n, NULL, 0) || n != want || strlen(b) + 1 != n) { printf("bad %s\n", text[i]); bad = 1; }
    }
    for (int i = 0; i < 6; i++) { n = sizeof v; v = 0; if (sysctlbyname(number[i], &v, &n, NULL, 0) || n != 4 || v <= 0) { printf("bad %s\n", number[i]); bad = 1; } }
    n = sizeof b; if (sysctlbyname("hw.no_such_thing", b, &n, NULL, 0) != -1 || errno != ENOENT) bad = 1;
    struct timeval t = {0}; int mib[2] = {CTL_KERN, KERN_BOOTTIME}; n = sizeof t; if (sysctl(mib, 2, &t, &n, NULL, 0) || n != sizeof t || t.tv_sec <= 0 || t.tv_sec > time(NULL)) { puts("bad boot time"); bad = 1; }
    puts(bad ? "SYSCTL FAILED" : "SYSCTL OK");
    return bad;
}
