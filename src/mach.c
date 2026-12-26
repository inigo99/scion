/* mach.c — Mach ports inside one process: queues of messages between its threads, and kqueue's EVFILT_MACHPORT over them (event
 * loops wake themselves that way). There is no other task to talk to: a port that this process did not make has no receiver. */
#include <errno.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/time.h>
#include <time.h>

struct msg { struct msg *next; mach_msg_size_t n; char b[]; };
struct port { mach_port_t name, set; int is_set; struct msg *head, *tail; int kq; struct kevent64_s reg; struct port *next; };
static struct port *ports; static mach_port_t next_name = 0x10003;
static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t cv = PTHREAD_COND_INITIALIZER;
static struct port *find(mach_port_t n) { struct port *p = ports; while (p && p->name != n) p = p->next; return p; }
static struct port *ready(struct port *p) {   /* itself, or a member of this set, with something to read */
    if (!p->is_set) return p->head ? p : 0;
    for (struct port *m = ports; m; m = m->next) if (m->set == p->name && m->head) return m;
    return 0;
}

kern_return_t mach_port_allocate(ipc_space_t t, mach_port_right_t right, mach_port_name_t *name) {
    if (right != MACH_PORT_RIGHT_RECEIVE && right != MACH_PORT_RIGHT_PORT_SET) { *name = 0; return KERN_INVALID_RIGHT; }
    struct port *p = calloc(1, sizeof *p); p->kq = -1; p->is_set = right == MACH_PORT_RIGHT_PORT_SET;
    pthread_mutex_lock(&mu); *name = p->name = next_name; next_name += 0x100; p->next = ports; ports = p; pthread_mutex_unlock(&mu);
    return KERN_SUCCESS;
}
kern_return_t mach_port_construct(ipc_space_t t, mach_port_options_ptr_t o, mach_port_context_t c, mach_port_name_t *name) { return mach_port_allocate(t, MACH_PORT_RIGHT_RECEIVE, name); }
kern_return_t mach_port_insert_right(ipc_space_t t, mach_port_name_t name, mach_port_t poly, mach_msg_type_name_t type) { return KERN_SUCCESS; }   /* (one name serves for every right) */
kern_return_t mach_port_mod_refs(ipc_space_t t, mach_port_name_t name, mach_port_right_t right, mach_port_delta_t d) {
    if ((right != MACH_PORT_RIGHT_RECEIVE && right != MACH_PORT_RIGHT_PORT_SET) || d >= 0) return KERN_SUCCESS;
    pthread_mutex_lock(&mu);
    struct port **q = &ports; while (*q && (*q)->name != name) q = &(*q)->next;
    struct port *p = *q; if (p) *q = p->next;
    pthread_cond_broadcast(&cv); pthread_mutex_unlock(&mu); if (!p) return KERN_INVALID_NAME;
    while (p->head) { struct msg *m = p->head; p->head = m->next; free(m); }
    free(p); return KERN_SUCCESS;
}
kern_return_t mach_port_destroy(ipc_space_t t, mach_port_name_t name) { return mach_port_mod_refs(t, name, MACH_PORT_RIGHT_RECEIVE, -1); }
kern_return_t mach_port_destruct(ipc_space_t t, mach_port_name_t name, mach_port_delta_t d, mach_port_context_t g) { return mach_port_destroy(t, name); }
kern_return_t mach_port_set_attributes(ipc_space_t t, mach_port_name_t name, int flavor, mach_port_info_t i, mach_msg_type_number_t n) { return KERN_SUCCESS; }   /* ponytail: queues have no limit */
kern_return_t mach_port_type(ipc_space_t t, mach_port_name_t name, mach_port_type_t *type) {
    pthread_mutex_lock(&mu); struct port *p = find(name); int mine = p != 0, set = p && p->is_set; pthread_mutex_unlock(&mu);
    if (name && (name == bootstrap_port || name == mach_task_self())) { *type = MACH_PORT_TYPE_SEND; return KERN_SUCCESS; }
    *type = !mine ? 0 : set ? MACH_PORT_TYPE_PORT_SET : MACH_PORT_TYPE_SEND_RECEIVE; return mine ? KERN_SUCCESS : KERN_INVALID_NAME;
}
kern_return_t mach_port_request_notification(ipc_space_t t, mach_port_name_t name, mach_msg_id_t id, mach_port_mscount_t s, mach_port_t n, mach_msg_type_name_t type, mach_port_t *old) {
    if (old) *old = 0; return KERN_SUCCESS;   /* (every sender is this process: it never dies first) */
}

/* a queue with something in it fires the kqueue that watches the port: a user event with the port's name in it */
#define PORT_EVENT (1ull << 40)
static void fire(struct port *p) {
    if (p->set && p->head) { struct port *s = find(p->set); if (s) fire(s); }
    if (p->kq < 0 || !ready(p)) return;
    struct kevent e; EV_SET(&e, PORT_EVENT | p->name, EVFILT_USER, 0, NOTE_TRIGGER, 0, 0); kevent(p->kq, &e, 1, 0, 0, 0);
}
kern_return_t mach_port_move_member(ipc_space_t t, mach_port_name_t m, mach_port_name_t s) {   /* (s 0: out of its set) */
    pthread_mutex_lock(&mu); struct port *p = find(m), *q = s ? find(s) : 0; kern_return_t r = !p || (s && !q) ? KERN_INVALID_NAME : p->is_set || (q && !q->is_set) ? KERN_INVALID_RIGHT : KERN_SUCCESS;
    if (!r) { p->set = s; pthread_cond_broadcast(&cv); fire(p); }
    pthread_mutex_unlock(&mu); return r;
}
kern_return_t mach_port_insert_member(ipc_space_t t, mach_port_name_t m, mach_port_name_t s) { return mach_port_move_member(t, m, s); } kern_return_t mach_port_extract_member(ipc_space_t t, mach_port_name_t m, mach_port_name_t s) { return mach_port_move_member(t, m, 0); }
/* the oldest message, as its receiver sees it: the ports the other way round, and a trailer. The lock is held */
static mach_msg_return_t take(struct port *p, mach_msg_header_t *h, mach_msg_size_t room) {
    struct msg *m = p->head; if (m->n + sizeof(mach_msg_trailer_t) > room) return MACH_RCV_TOO_LARGE;
    if (!(p->head = m->next)) p->tail = 0;
    memcpy(h, m->b, m->n); free(m); mach_port_t reply = h->msgh_local_port;
    h->msgh_local_port = p->name; h->msgh_remote_port = reply;
    mach_msg_trailer_t *t = (void *)((char *)h + h->msgh_size); t->msgh_trailer_type = MACH_MSG_TRAILER_FORMAT_0; t->msgh_trailer_size = sizeof *t;
    return MACH_MSG_SUCCESS;
}
mach_msg_return_t mach_msg(mach_msg_header_t *h, mach_msg_option_t opt, mach_msg_size_t ns, mach_msg_size_t nr, mach_port_name_t rcv, mach_msg_timeout_t ms, mach_port_name_t notify) {
    mach_msg_return_t r = MACH_MSG_SUCCESS;
    pthread_mutex_lock(&mu);
    if (opt & MACH_SEND_MSG) {
        struct port *p = find(h->msgh_remote_port); if (!p) { pthread_mutex_unlock(&mu); return MACH_SEND_INVALID_DEST; }
        mach_msg_size_t n = (ns + 3) & ~3u; struct msg *m = malloc(sizeof *m + n); m->next = 0; m->n = n; memcpy(m->b, h, ns); ((mach_msg_header_t *)m->b)->msgh_size = n;
        if (p->tail) p->tail->next = m; else p->head = m;
        p->tail = m; pthread_cond_broadcast(&cv); fire(p);
    }
    if (opt & MACH_RCV_MSG) {
        struct timeval now; gettimeofday(&now, 0); long ns_ = now.tv_usec * 1000L + ms % 1000 * 1000000L; struct timespec until = {now.tv_sec + ms / 1000 + ns_ / 1000000000, ns_ % 1000000000};
        for (;;) {
            struct port *p = find(rcv); if (!p) { r = MACH_RCV_INVALID_NAME; break; }
            struct port *m = ready(p); if (m) { r = take(m, h, nr); if (r == MACH_RCV_TOO_LARGE) h->msgh_size = m->head->n; break; }
            if (!(opt & MACH_RCV_TIMEOUT)) pthread_cond_wait(&cv, &mu); else if (!ms || pthread_cond_timedwait(&cv, &mu, &until)) { r = MACH_RCV_TIMED_OUT; break; }
        }
    }
    pthread_mutex_unlock(&mu); return r;
}
mach_msg_return_t mach_msg_send(mach_msg_header_t *h) { return mach_msg(h, MACH_SEND_MSG, h->msgh_size, 0, 0, 0, 0); }
mach_msg_return_t mach_msg_receive(mach_msg_header_t *h) { return mach_msg(h, MACH_RCV_MSG, 0, h->msgh_size, h->msgh_local_port, 0, 0); }
mach_msg_return_t mach_msg_server_once(boolean_t (*demux)(mach_msg_header_t *, mach_msg_header_t *), mach_msg_size_t max, mach_port_t port, mach_msg_options_t o) {
    mach_msg_header_t *in = calloc(1, max + 64), *out = calloc(1, max + 64); mach_msg_return_t r = mach_msg(in, MACH_RCV_MSG, 0, max + 64, port, 0, 0);
    if (!r) { demux(in, out); if (out->msgh_remote_port) r = mach_msg_send(out); }
    free(in); free(out); return r;
}
mach_msg_return_t mach_msg_server(boolean_t (*demux)(mach_msg_header_t *, mach_msg_header_t *), mach_msg_size_t max, mach_port_t port, mach_msg_options_t o) {
    mach_msg_return_t r; do r = mach_msg_server_once(demux, max, port, o); while (r != MACH_RCV_INVALID_NAME); return r;
}

/* kevent64: kevent with a longer struct, and the ports of above among what it watches */
int kevent64(int kq, const struct kevent64_s *ch, int nch, struct kevent64_s *ev, int nev, unsigned fl, const struct timespec *ts) {
    static const struct timespec now = {0, 0}; struct kevent sb[32], *b = sb; int most = nch > nev ? nch : nev; if (most > 32 && !(b = malloc((size_t)most * sizeof *b))) { errno = ENOMEM; return -1; }
    for (int i = 0; i < nch; i++) {
        b[i] = (struct kevent){ch[i].ident, ch[i].filter, ch[i].flags, ch[i].fflags, ch[i].data, (void *)ch[i].udata};
        if (ch[i].filter != EVFILT_MACHPORT) continue;
        b[i].ident |= PORT_EVENT; b[i].filter = EVFILT_USER; b[i].fflags = 0; b[i].flags |= EV_CLEAR;
        pthread_mutex_lock(&mu); struct port *p = find((mach_port_t)ch[i].ident); if (p) { p->kq = ch[i].flags & EV_DELETE ? -1 : kq; p->reg = ch[i]; } pthread_mutex_unlock(&mu);
        if (!p) b[i].flags = EV_DELETE;   /* (an error: ENOENT) */
    }
    int n = 0;
    if (fl & KEVENT_FLAG_ERROR_EVENTS) {   /* the changes alone, and only what went wrong with them */
        for (int i = 0; i < nch; i++) if (kevent(kq, &b[i], 1, 0, 0, 0) < 0) { if (n >= nev) { n = -1; break; } b[n] = b[i]; b[n].flags |= EV_ERROR; b[n++].data = errno; }
    } else n = kevent(kq, b, nch, b, nev, fl & KEVENT_FLAG_IMMEDIATE ? &now : ts);
    if (nch) { pthread_mutex_lock(&mu); for (int i = 0; i < nch; i++) if (ch[i].filter == EVFILT_MACHPORT && !(ch[i].flags & EV_DELETE)) { struct port *p = find((mach_port_t)ch[i].ident); if (p) fire(p); } pthread_mutex_unlock(&mu); }
    for (int i = 0; i < n; i++) {
        ev[i] = (struct kevent64_s){b[i].ident, b[i].filter, b[i].flags, b[i].fflags, b[i].data, (uint64_t)b[i].udata, {0, 0}};
        if (b[i].filter != EVFILT_USER || !(b[i].ident & PORT_EVENT)) continue;
        ev[i].ident &= ~PORT_EVENT; ev[i].filter = EVFILT_MACHPORT; ev[i].fflags = 0; ev[i].data = (int64_t)ev[i].ident;
        pthread_mutex_lock(&mu); struct port *p = find((mach_port_t)ev[i].ident);
        if (p) {
            struct port *m = ready(p);
            if (m && p->reg.fflags & MACH_RCV_MSG && p->reg.ext[0]) { ev[i].ext[0] = p->reg.ext[0]; ev[i].data = m->name; ev[i].ext[1] = m->head->n; ev[i].fflags = (uint32_t)take(m, (void *)p->reg.ext[0], (mach_msg_size_t)p->reg.ext[1]); }
            fire(p);   /* (what is left says so again) */
        }
        pthread_mutex_unlock(&mu);
    }
    if (b != sb) free(b);
    return n;
}

/* time: the machine never sleeps as far as this clock knows (ponytail) */
uint64_t mach_continuous_time(void) { return mach_absolute_time(); }
uint64_t mach_approximate_time(void) { return mach_absolute_time(); }
uint64_t mach_continuous_approximate_time(void) { return mach_absolute_time(); }

/* crashes are not handed out as messages: programs that ask to receive them go on without */
kern_return_t task_set_exception_ports(task_t t, exception_mask_t m, mach_port_t p, exception_behavior_t b, thread_state_flavor_t f) { return KERN_SUCCESS; }
kern_return_t thread_set_exception_ports(thread_act_t t, exception_mask_t m, mach_port_t p, exception_behavior_t b, thread_state_flavor_t f) { return KERN_SUCCESS; }
kern_return_t thread_get_exception_ports(thread_act_t t, exception_mask_t m, exception_mask_array_t ms, mach_msg_type_number_t *n, exception_handler_array_t h, exception_behavior_array_t b, exception_flavor_array_t f) { *n = 0; return KERN_SUCCESS; }
kern_return_t task_get_exception_ports(task_t t, exception_mask_t m, exception_mask_array_t ms, mach_msg_type_number_t *n, exception_handler_array_t h, exception_behavior_array_t b, exception_flavor_array_t f) { *n = 0; return KERN_SUCCESS; }
kern_return_t thread_swap_exception_ports(thread_act_t t, exception_mask_t m, mach_port_t p, exception_behavior_t nb, thread_state_flavor_t nf, exception_mask_array_t ms, mach_msg_type_number_t *n, exception_handler_array_t h, exception_behavior_array_t b, exception_flavor_array_t f) { *n = 0; return KERN_SUCCESS; }
kern_return_t task_swap_exception_ports(task_t t, exception_mask_t m, mach_port_t p, exception_behavior_t nb, thread_state_flavor_t nf, exception_mask_array_t ms, mach_msg_type_number_t *n, exception_handler_array_t h, exception_behavior_array_t b, exception_flavor_array_t f) { *n = 0; return KERN_SUCCESS; }
kern_return_t exception_raise() { return KERN_FAILURE; }
kern_return_t exception_raise_state() { return KERN_FAILURE; }
kern_return_t exception_raise_state_identity() { return KERN_FAILURE; }
mach_port_t bootstrap_port = 0x707;
kern_return_t bootstrap_parent(mach_port_t b, mach_port_t *p) { *p = b; return KERN_SUCCESS; }
kern_return_t task_get_special_port(task_t t, int which, mach_port_t *p) { *p = which == TASK_BOOTSTRAP_PORT ? bootstrap_port : 0; return *p ? KERN_SUCCESS : KERN_FAILURE; }
kern_return_t task_set_special_port(task_t t, int which, mach_port_t p) { return KERN_SUCCESS; }
kern_return_t thread_switch(mach_port_name_t t, int opt, mach_msg_timeout_t ms) { struct timespec s = {0, opt == SWITCH_OPTION_WAIT ? ms * 1000000L : 0}; nanosleep(&s, 0); return KERN_SUCCESS; }
kern_return_t vm_inherit(vm_map_t t, vm_address_t a, vm_size_t n, vm_inherit_t i) { return KERN_SUCCESS; }
kern_return_t host_page_size(host_t h, vm_size_t *n) { *n = vm_page_size; return KERN_SUCCESS; }
kern_return_t mach_make_memory_entry_64(vm_map_t t, memory_object_size_t *n, memory_object_offset_t o, vm_prot_t p, mach_port_t *h, mem_entry_name_port_t parent) { return KERN_FAILURE; }
