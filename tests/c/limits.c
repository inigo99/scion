/* printf's precision, sizes that are more than memory, dispatch_apply on several threads and @synchronized's lock, which goes when it is let go */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
int objc_sync_enter(void *), objc_sync_exit(void *); void dispatch_apply_f(size_t, void *, void *, void (*)(void *, size_t)); int pthread_main_np(void); int usleep(unsigned); void *dispatch_get_global_queue(long, unsigned long), *dispatch_queue_create(const char *, void *);
#include <pthread.h>
#include <stdint.h>
static int bad, others, inside, most, order; static char seen[1000]; static long count; static void *thing;
static void turn(void *c, size_t i) { seen[i]++; if (!pthread_main_np()) __atomic_fetch_add(&others, 1, __ATOMIC_RELAXED); int n = __atomic_add_fetch(&inside, 1, __ATOMIC_SEQ_CST); if (n > 1) most = n; if (i < 20) usleep(2000); __atomic_sub_fetch(&inside, 1, __ATOMIC_SEQ_CST); }
static void nested(void *c, size_t i) { dispatch_apply_f(50, 0, c, c); }
static void one(void *c, size_t i) { __atomic_fetch_add(&count, 1, __ATOMIC_RELAXED); }
static void inorder(void *c, size_t i) { if (order != (int)i) bad++, puts("BAD order"); order++; }
static void *locks(void *a) { for (int i = 0; i < 20000; i++) { objc_sync_enter(thing); objc_sync_enter(thing); count++; objc_sync_exit(thing); objc_sync_exit(thing); } return 0; }
 static void is(const char*got,const char*want){ if(strcmp(got,want)){printf("BAD [%s] want [%s]\n",got,want);bad++;} }
#define C(want,...) do{char b[300];snprintf(b,300,__VA_ARGS__);is(b,want);}while(0)
int main(void) { C("007","%.3d",7);C("-007","%.3d",-7);C("  007","%05.3d",7);C("007  ","%-5.3d",7);C("+007","%+.3d",7);C("","%.0d",0);C("","%.0u",0);C("0x00ff","%#.4x",255);C("017","%#o",15);C("0017","%#.4o",15);C("0","%#.0o",0);C("7","%.*d",-3,7);C("00007","%05d",7);C("-0007","%05d",-7);C("0x0","%p",(void*)0);
 char*b=malloc(5000);int n=snprintf(b,5000,"%.3000d",7);if(n!=3000||b[2999]!='7'||b[0]!='0')bad++,puts("BAD long d");n=snprintf(b,5000,"%.3000x",255);if(n!=3000||b[2999]!='f')bad++,puts("BAD long x");n=snprintf(b,5000,"%.900f",1.5);if(n!=902)bad++,printf("BAD f %d\n",n);n=snprintf(b,5000,"%.3f",1e300);if(n!=305)bad++,printf("BAD 1e300 %d\n",n);
 void*p; if(posix_memalign(&p,64,(size_t)-32)==0)bad++,puts("BAD memalign"); void *volatile q=realloc(malloc(8),(size_t)-16); if(q)bad++,puts("BAD realloc"); q=aligned_alloc(4096,(size_t)-4096); if(q)bad++,puts("BAD aligned_alloc");
 dispatch_apply_f(1000, dispatch_get_global_queue(0, 0), 0, turn); for (int i = 0; i < 1000; i++) if (seen[i] != 1) { bad++; puts("BAD apply"); break; } if (!others || most < 2) bad++, puts("BAD apply: one thread"); if (inside) bad++, puts("BAD apply came back early");
 dispatch_apply_f(20, 0, one, nested); if (count != 1000) bad++, puts("BAD nested apply"); dispatch_apply_f(9, dispatch_queue_create("s", 0), 0, inorder); dispatch_apply_f(0, 0, 0, inorder); if (order != 9) bad++, puts("BAD serial apply");
 count = 0; thing = malloc(64); pthread_t t[4]; for (int i = 0; i < 4; i++) pthread_create(&t[i], 0, locks, 0); for (int i = 0; i < 4; i++) pthread_join(t[i], 0); if (count != 80000) bad++, printf("BAD lock %ld\n", count); if (objc_sync_exit(thing) != -1) bad++, puts("BAD exit without enter");
 puts(bad?"LIMITS FAIL":"LIMITS OK"); return bad; }
