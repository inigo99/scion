/* Concurrent queues of the program's: barriers run alone and in order, readers together; queues that share a target do not overlap. */
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <unistd.h>
#include <stdatomic.h>
static int bad; static atomic_int readers, most, writers, inside; static long plain;
#define CHECK(c) do { if (!(c)) { printf("line %d: %s (%d, %ld, %d)\n", __LINE__, #c, bad, plain, (int)most); bad = 1; } } while (0)
int main(void) {
    dispatch_queue_t q = dispatch_queue_create("rw", DISPATCH_QUEUE_CONCURRENT); dispatch_group_t g = dispatch_group_create();
    for (int i = 0; i < 400; i++) {
        dispatch_group_enter(g);
        if (i % 4 == 0) dispatch_barrier_async(q, ^{ if (atomic_fetch_add(&writers, 1) || readers) bad = 2; plain++; usleep(50); atomic_fetch_sub(&writers, 1); dispatch_group_leave(g); });
        else dispatch_async(q, ^{ atomic_fetch_add(&readers, 1); if (writers) bad = 3; usleep(200); atomic_fetch_sub(&readers, 1); dispatch_group_leave(g); });
    }
    __block long seen = 0; dispatch_sync(q, ^{ seen = plain; }); CHECK(seen == 100);   /* it was asked for after all the writers */
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(!bad && plain == 100);
    for (int i = 0; i < 2; i++) dispatch_group_async(g, q, ^{ atomic_fetch_add(&most, 1); for (int k = 0; k < 10000 && most < 2; k++) usleep(1000); });   /* two readers do run together */
    dispatch_time_t since = dispatch_time(0, 0); dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(dispatch_time(0, 0) - since < 9 * NSEC_PER_SEC);

    /* from many threads at once */
    for (int i = 0; i < 8; i++) dispatch_group_async(g, dispatch_get_global_queue(0, 0), ^{ for (int k = 0; k < 500; k++) { dispatch_barrier_sync(q, ^{ if (atomic_fetch_add(&inside, 1)) bad = 4; plain++; atomic_fetch_sub(&inside, 1); }); dispatch_sync(q, ^{ if (inside) bad = 5; }); } });
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(!bad && plain == 4100);

    /* two queues on one target, one of them concurrent: never two items at once */
    dispatch_queue_t t = dispatch_queue_create("target", NULL), a = dispatch_queue_create("a", DISPATCH_QUEUE_CONCURRENT), b = dispatch_queue_create("b", NULL); dispatch_set_target_queue(a, t); dispatch_set_target_queue(b, t);
    static char key; dispatch_queue_set_specific(t, &key, &key, NULL); plain = 0;
    for (int i = 0; i < 300; i++) dispatch_group_async(g, i & 1 ? a : b, ^{ if (atomic_fetch_add(&inside, 1)) bad = 6; if (dispatch_get_specific(&key) != &key) bad = 7; plain++; usleep(20); atomic_fetch_sub(&inside, 1); });
    dispatch_sync(a, ^{ if (atomic_fetch_add(&inside, 1)) bad = 8; atomic_fetch_sub(&inside, 1); }); dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(!bad && plain == 300);

    /* suspended: nothing runs, then all of it, the barrier in its place */
    plain = 0; dispatch_suspend(q); for (int i = 0; i < 3; i++) dispatch_group_async(g, q, ^{ usleep(1000); atomic_fetch_add(&inside, 1); }); dispatch_group_enter(g); dispatch_barrier_async(q, ^{ plain = inside; dispatch_group_leave(g); });
    usleep(20000); CHECK(inside == 0); dispatch_resume(q); dispatch_group_wait(g, DISPATCH_TIME_FOREVER); CHECK(plain == 3);
    if (bad > 1) printf("bad %d\n", bad);
    puts(bad ? "BARRIER FAIL" : "BARRIER OK"); return bad != 0;
}
