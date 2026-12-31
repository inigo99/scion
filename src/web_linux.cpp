/* web_linux.cpp — WKWebView's pages, with WebKitGTK (web.h). It is loaded when a program shows a page, and is not a requirement of Scion: with dlopen, so these
 * are the functions used of it, declared by hand from its documentation and GTK's (the ABI of GTK 3 is frozen).
 * A page is painted in a window that is never on the screen (GtkOffscreenWindow); what changes goes to the program as pixels, one picture at a time ("ack").
 * ponytail: the pixels go through the socket, 3 MB for a window of 1000 x 800; shared memory if that is ever seen to be slow */
#include "web.h"
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>
#include <map>
#include <mutex>
#include <string>
#include <vector>
typedef std::vector<std::string> Msg;
static bool put(int fd, const void *p, size_t n) { while (n) { ssize_t k = send(fd, p, n, MSG_NOSIGNAL); if (k < 0 && errno == EINTR) continue; if (k <= 0) return false; p = (const char *)p + k; n -= (size_t)k; } return true; }
static bool take(int fd, void *p, size_t n) { while (n) { ssize_t k = read(fd, p, n); if (k < 0 && errno == EINTR) continue; if (k <= 0) return false; p = (char *)p + k; n -= (size_t)k; } return true; }

/* ======================================================================= the program's side */
static int g_sock = -1; static std::mutex g_sendmu;
static const char *const LIBS[] = {"libwebkit2gtk-4.1.so.0", "libwebkit2gtk-4.0.so.37"};
int64_t web_op(int op, uint64_t a, uint64_t b) {
    static bool other;   /* no WebKitGTK, or SCION_WEB_BROWSER names the browser: web_cdp.cpp */
    if (const char *e = getenv("SCION_WEB_BROWSER"); op == WEB_OPEN && e && *e) return other = cdp_op(op, a, b);
    if (other) return cdp_op(op, a, b);
    if (op == WEB_OPEN) {
        static std::once_flag once; std::call_once(once, [] {
            int s[2]; if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, s)) return; int big = 4 << 20; for (int f : s) setsockopt(f, SOL_SOCKET, SO_SNDBUF, &big, sizeof big);
            char self[4096]; ssize_t n = readlink("/proc/self/exe", self, sizeof self - 1); if (n <= 0) return; self[n] = 0; pid_t mine = getpid(), p = fork(); if (p < 0) return;
            if (!p) { prctl(PR_SET_PDEATHSIG, SIGKILL); if (getppid() != mine) _exit(1); dup2(s[1], 3); fcntl(3, F_SETFD, 0); sigset_t none; sigemptyset(&none); sigprocmask(SIG_SETMASK, &none, nullptr); execl(self, self, "--web-view", (char *)nullptr); _exit(127); }
            close(s[1]); char yes = 0; if (take(s[0], &yes, 1) && yes == 'y') g_sock = s[0]; else { close(s[0]); waitpid(p, nullptr, 0); }
        });
        return g_sock >= 0 || (other = cdp_op(op, a, b));
    }
    if (g_sock < 0) return 0;
    if (op == WEB_SEND) { std::lock_guard<std::mutex> l(g_sendmu); uint32_t n = (uint32_t)b; return put(g_sock, &n, 4) && put(g_sock, (const void *)a, b); }
    if (op == WEB_NEXT) { uint32_t n; if (!take(g_sock, &n, 4) || !n || n > 1u << 30) return 0; void *p = malloc(n); if (!p || !take(g_sock, p, n)) { free(p); return 0; } *(void **)a = p; return n; }
    return 0;
}

/* ======================================================================= WebKitGTK's functions */
typedef void *P; typedef const char *S; typedef void (*Fn)(void); struct Err { uint32_t domain; int code; char *message; }; struct Rgba { double r, g, b, a; };
#define ALL(X) \
    X(int, gtk_init_check, (int *, char ***)) X(void, gtk_main, (void)) X(P, gtk_offscreen_window_new, (void)) X(P, gtk_settings_get_default, ()) X(P, gtk_offscreen_window_get_surface, (P)) X(void, gtk_container_add, (P, P)) X(void, gtk_widget_show_all, (P)) \
    X(void, gtk_widget_set_size_request, (P, int, int)) X(void, gtk_window_resize, (P, int, int)) X(void, gtk_window_set_default_size, (P, int, int)) X(void, gtk_widget_destroy, (P)) X(void, gtk_widget_grab_focus, (P)) X(P, gtk_widget_get_window, (P)) X(int, gtk_widget_event, (P, P)) X(void, gtk_widget_queue_draw, (P)) \
    X(void, gtk_widget_set_app_paintable, (P, int)) X(void, gtk_widget_set_visual, (P, P)) X(P, gdk_screen_get_default, (void)) X(P, gdk_screen_get_rgba_visual, (P)) \
    X(P, gdk_event_new, (int)) X(void, gdk_event_free, (P)) X(void, gdk_event_set_device, (P, P)) X(P, gdk_display_get_default, (void)) X(P, gdk_display_get_default_seat, (P)) X(P, gdk_seat_get_pointer, (P)) X(P, gdk_seat_get_keyboard, (P)) X(P, gdk_keymap_get_for_display, (P)) X(int, gdk_keymap_get_entries_for_keyval, (P, unsigned, P *, int *)) X(unsigned, gdk_unicode_to_keyval, (uint32_t)) \
    X(P, cairo_image_surface_create, (int, int, int)) X(P, cairo_create, (P)) X(void, cairo_set_source_surface, (P, P, double, double)) X(void, cairo_set_operator, (P, int)) X(void, cairo_paint, (P)) X(void, cairo_destroy, (P)) X(void, cairo_surface_flush, (P)) X(void, cairo_surface_destroy, (P)) X(unsigned char *, cairo_image_surface_get_data, (P)) X(int, cairo_image_surface_get_stride, (P)) \
    X(P, g_object_new, (size_t, S, ...)) X(P, g_object_ref, (P)) X(P, g_object_ref_sink, (P)) X(void, g_object_unref, (P)) X(void, g_object_set, (P, S, ...)) X(unsigned long, g_signal_connect_data, (P, S, Fn, P, P, int)) X(void, g_free, (P)) X(void, g_error_free, (Err *)) X(unsigned, g_idle_add, (int (*)(P), P)) X(P, g_io_channel_unix_new, (int)) X(unsigned, g_io_add_watch, (P, int, int (*)(P, int, P), P)) \
    X(P, g_bytes_new, (const void *, size_t)) X(void, g_bytes_unref, (P)) X(P, g_memory_input_stream_new_from_bytes, (P)) X(P, g_error_new_literal, (uint32_t, int, S)) X(uint32_t, g_quark_from_string, (S)) \
    X(size_t, webkit_web_view_get_type, (void)) X(P, webkit_website_data_manager_new, (S, ...)) X(P, webkit_website_data_manager_new_ephemeral, (void)) X(P, webkit_web_context_new_with_website_data_manager, (P)) X(P, webkit_web_context_get_cookie_manager, (P)) X(void, webkit_cookie_manager_set_persistent_storage, (P, S, int)) X(P, webkit_web_context_get_security_manager, (P)) X(void, webkit_security_manager_register_uri_scheme_as_secure, (P, S)) X(void, webkit_security_manager_register_uri_scheme_as_cors_enabled, (P, S)) \
    X(void, webkit_web_context_register_uri_scheme, (P, S, void (*)(P, P), P, P)) X(P, webkit_uri_scheme_request_get_web_view, (P)) X(S, webkit_uri_scheme_request_get_uri, (P)) X(S, webkit_uri_scheme_request_get_http_method, (P)) X(void, webkit_uri_scheme_request_finish_error, (P, P)) X(P, webkit_uri_scheme_response_new, (P, int64_t)) X(void, webkit_uri_scheme_response_set_status, (P, unsigned, S)) X(void, webkit_uri_scheme_response_set_content_type, (P, S)) X(void, webkit_uri_scheme_response_set_http_headers, (P, P)) X(void, webkit_uri_scheme_request_finish_with_response, (P, P)) \
    X(P, webkit_user_content_manager_new, (void)) X(void, webkit_user_content_manager_add_script, (P, P)) X(void, webkit_user_content_manager_remove_all_scripts, (P)) X(P, webkit_user_script_new, (S, int, int, P, P)) X(P, webkit_user_script_new_for_world, (S, int, int, S, P, P)) X(int, webkit_user_content_manager_register_script_message_handler_with_reply, (P, S, S)) X(void, webkit_user_content_manager_unregister_script_message_handler_in_world, (P, S, S)) \
    X(void, webkit_script_message_reply_return_value, (P, P)) X(void, webkit_script_message_reply_return_error_message, (P, S)) X(P, webkit_script_message_reply_ref, (P)) X(void, webkit_script_message_reply_unref, (P)) X(P, jsc_value_new_from_json, (P, S)) X(P, jsc_value_new_undefined, (P)) X(P, jsc_value_get_context, (P)) X(char *, jsc_value_to_json, (P, unsigned)) \
    X(void, webkit_web_view_load_html, (P, S, S)) X(void, webkit_web_view_load_bytes, (P, P, S, S, S)) X(void, webkit_web_view_load_request, (P, P)) X(P, webkit_uri_request_new, (S)) X(P, webkit_uri_request_get_http_headers, (P)) X(S, webkit_uri_request_get_uri, (P)) X(S, webkit_uri_request_get_http_method, (P)) X(void, webkit_web_view_set_zoom_level, (P, double)) X(void, webkit_web_view_set_background_color, (P, const Rgba *)) \
    X(P, webkit_web_view_get_settings, (P)) X(void, webkit_settings_set_user_agent, (P, S)) X(void, webkit_settings_set_user_agent_with_application_details, (P, S, S)) X(S, webkit_web_view_get_uri, (P)) X(S, webkit_web_view_get_title, (P)) X(double, webkit_web_view_get_estimated_load_progress, (P)) X(int, webkit_web_view_can_go_back, (P)) X(int, webkit_web_view_can_go_forward, (P)) X(void, webkit_web_view_go_back, (P)) X(void, webkit_web_view_go_forward, (P)) X(void, webkit_web_view_reload, (P)) X(void, webkit_web_view_reload_bypass_cache, (P)) X(void, webkit_web_view_stop_loading, (P)) \
    X(void, webkit_web_view_evaluate_javascript, (P, S, ssize_t, S, S, P, void (*)(P, P, P), P)) X(P, webkit_web_view_evaluate_javascript_finish, (P, P, Err **)) X(void, webkit_web_view_call_async_javascript_function, (P, S, ssize_t, P, S, S, P, void (*)(P, P, P), P)) X(P, webkit_web_view_call_async_javascript_function_finish, (P, P, Err **)) X(void, webkit_web_view_execute_editing_command, (P, S)) \
    X(P, webkit_navigation_policy_decision_get_navigation_action, (P)) X(P, webkit_navigation_action_get_request, (P)) X(int, webkit_navigation_action_get_navigation_type, (P)) X(unsigned, webkit_navigation_action_get_mouse_button, (P)) X(unsigned, webkit_navigation_action_get_modifiers, (P)) X(P, webkit_response_policy_decision_get_response, (P)) X(P, webkit_response_policy_decision_get_request, (P)) X(int, webkit_response_policy_decision_is_mime_type_supported, (P)) X(S, webkit_uri_response_get_uri, (P)) X(S, webkit_uri_response_get_mime_type, (P)) X(unsigned, webkit_uri_response_get_status_code, (P)) X(void, webkit_policy_decision_use, (P)) X(void, webkit_policy_decision_ignore, (P)) \
    X(int, webkit_hit_test_result_context_is_link, (P)) X(int, webkit_hit_test_result_context_is_editable, (P)) X(int, webkit_hit_test_result_context_is_selection, (P)) X(int, webkit_hit_test_result_context_is_image, (P)) X(S, webkit_hit_test_result_get_link_uri, (P)) X(S, webkit_hit_test_result_get_image_uri, (P)) \
    X(P, webkit_script_dialog_ref, (P)) X(void, webkit_script_dialog_unref, (P)) X(void, webkit_script_dialog_close, (P)) X(int, webkit_script_dialog_get_dialog_type, (P)) X(S, webkit_script_dialog_get_message, (P)) X(void, webkit_script_dialog_confirm_set_confirmed, (P, int)) X(S, webkit_script_dialog_prompt_get_default_text, (P)) X(void, webkit_script_dialog_prompt_set_text, (P, S)) \
    X(unsigned, webkit_option_menu_get_n_items, (P)) X(P, webkit_option_menu_get_item, (P, unsigned)) X(void, webkit_option_menu_activate_item, (P, unsigned)) X(void, webkit_option_menu_close, (P)) X(S, webkit_option_menu_item_get_label, (P)) X(int, webkit_option_menu_item_is_group_label, (P)) X(int, webkit_option_menu_item_is_enabled, (P)) X(int, webkit_option_menu_item_is_selected, (P)) \
    X(P, webkit_web_view_get_find_controller, (P)) X(void, webkit_find_controller_search, (P, S, uint32_t, unsigned)) X(void, webkit_find_controller_search_finish, (P)) \
    X(P, soup_message_headers_new, (int)) X(void, soup_message_headers_append, (P, S, S)) X(void, soup_message_headers_replace, (P, S, S))
#define DECLARE(r, n, a) static r (*n) a;
ALL(DECLARE)
#undef DECLARE
static bool load(void) {
    P lib = nullptr; for (S n : LIBS) if (!lib) lib = dlopen(n, RTLD_NOW | RTLD_GLOBAL); if (!lib) return false; bool ok = true;
#define FIND(r, n, a) if (!(n = (r (*) a)dlsym(RTLD_DEFAULT, #n))) { fprintf(stderr, "[scion] this WebKitGTK is too old for web pages: it has no " #n "\n"); ok = false; }
    ALL(FIND)
#undef FIND
    return ok;
}

/* ======================================================================= the views */
struct View { int id, w, h; double zoom = 1; P win, web, ucm, ctx; bool busy = false, idle = false, focused = false; int x0 = 0, y0 = 0, x1 = 0, y1 = 0; std::vector<std::pair<std::string, std::string>> handlers; int cursor = -1; };
struct Ask { View *v; P p; int kind; P js; };   /* something of WebKit's that waits for the program's answer */
static std::map<int, View *> g_views; static std::map<int, Ask> g_asks; static int g_ask; static std::map<std::string, P> g_contexts; static std::map<P, std::vector<std::string>> g_schemes;
static void say(const Msg &m) { size_t n = 0; for (auto &f : m) n += 4 + f.size(); std::string b; b.reserve(n + 4); uint32_t k = (uint32_t)n; b.append((char *)&k, 4); for (auto &f : m) { k = (uint32_t)f.size(); b.append((char *)&k, 4); b += f; } if (!put(3, b.data(), b.size())) _exit(0); }
static std::string str(S s) { return s ? s : ""; }
static std::string num(double v) { char b[40]; snprintf(b, sizeof b, "%.15g", v); return b; }
static int ask(View *v, P p, int kind) { g_asks[++g_ask] = {v, p, kind, nullptr}; return g_ask; }
enum { ASK_POLICY, ASK_DIALOG, ASK_OPTIONS, ASK_REPLY, ASK_SCHEME };
static void on(P o, S sig, void *f, P data) { g_signal_connect_data(o, sig, (Fn)f, data, nullptr, 0); }

/* "frame" id W H x y w h pixels (RGBA, premultiplied) */
static int paint(P d) {
    View *v = (View *)d; v->idle = false; if (v->busy || v->x1 <= v->x0 || v->y1 <= v->y0) return 0; P s = gtk_offscreen_window_get_surface(v->win); if (!s) return 0;
    int x = std::max(0, v->x0), y = std::max(0, v->y0), w = std::min(v->w, v->x1) - x, h = std::min(v->h, v->y1) - y; v->x0 = v->y0 = 1 << 30; v->x1 = v->y1 = 0; if (w <= 0 || h <= 0) return 0;
    P im = cairo_image_surface_create(0, w, h), c = cairo_create(im); cairo_set_operator(c, 1); cairo_set_source_surface(c, s, -x, -y); cairo_paint(c); cairo_destroy(c); cairo_surface_flush(im);
    std::string px((size_t)w * (size_t)h * 4, 0); const unsigned char *q = cairo_image_surface_get_data(im); int st = cairo_image_surface_get_stride(im);
    for (int j = 0; j < h; j++) { const unsigned char *a = q + (size_t)j * (size_t)st; unsigned char *o = (unsigned char *)&px[(size_t)j * (size_t)w * 4]; for (int i = 0; i < w; i++, a += 4, o += 4) { o[0] = a[2]; o[1] = a[1]; o[2] = a[0]; o[3] = a[3]; } }
    cairo_surface_destroy(im); v->busy = true; say({"frame", num(v->id), num(v->w), num(v->h), num(x), num(y), num(w), num(h), px}); return 0;
}
static void later(View *v) { if (!v->idle && !v->busy && v->x1 > v->x0) { v->idle = true; g_idle_add(paint, v); } }
struct Expose { int type; P window; signed char sent; int x, y, w, h; };
static int damaged(P, Expose *e, View *v) { v->x0 = std::min(v->x0, e->x); v->y0 = std::min(v->y0, e->y); v->x1 = std::max(v->x1, e->x + e->w); v->y1 = std::max(v->y1, e->y + e->h); later(v); return 0; }

static void state(View *v) { say({"state", num(v->id), str(webkit_web_view_get_uri(v->web)), str(webkit_web_view_get_title(v->web)), num(webkit_web_view_get_estimated_load_progress(v->web)), num(webkit_web_view_can_go_back(v->web)), num(webkit_web_view_can_go_forward(v->web))}); }
static void changed(P, P, View *v) { state(v); }
static void loaded(P, int ev, View *v) { state(v); say({"load", num(v->id), num(ev)}); }
static int failed(P, int ev, S uri, Err *e, View *v) { say({"fail", num(v->id), num(ev), str(uri), num(e->code), str(e->message)}); return 1; }
/* "policy" id ask kind(0 navigation, 1 new window, 2 response) uri method type button modifiers mime status shown */
static int policy(P, P d, int kind, View *v) {
    g_object_ref(d); int k = ask(v, d, ASK_POLICY);
    if (kind == 2) { P r = webkit_response_policy_decision_get_response(d); say({"policy", num(v->id), num(k), "2", str(webkit_uri_response_get_uri(r)), "GET", "-1", "0", "0", str(webkit_uri_response_get_mime_type(r)), num(webkit_uri_response_get_status_code(r)), num(webkit_response_policy_decision_is_mime_type_supported(d))}); return 1; }
    P a = webkit_navigation_policy_decision_get_navigation_action(d), r = webkit_navigation_action_get_request(a); int t = webkit_navigation_action_get_navigation_type(a);
    say({"policy", num(v->id), num(k), num(kind), str(webkit_uri_request_get_uri(r)), str(webkit_uri_request_get_http_method(r)), num(t == 5 ? -1 : t), num(webkit_navigation_action_get_mouse_button(a)), num(webkit_navigation_action_get_modifiers(a)), "", "0", "1"}); return 1;
}
static P none(P, P, P) { return nullptr; }
static int context(P, P, P, P hit, View *v) { say({"context", num(v->id), num(webkit_hit_test_result_context_is_editable(hit)), num(webkit_hit_test_result_context_is_selection(hit)), webkit_hit_test_result_context_is_link(hit) ? str(webkit_hit_test_result_get_link_uri(hit)) : "", webkit_hit_test_result_context_is_image(hit) ? str(webkit_hit_test_result_get_image_uri(hit)) : ""}); return 1; }
static void target(P, P hit, unsigned, View *v) { int c = webkit_hit_test_result_context_is_link(hit) ? 1 : webkit_hit_test_result_context_is_editable(hit) ? 2 : 0; if (c != v->cursor) { v->cursor = c; say({"cursor", num(v->id), num(c)}); } }
static int dialog(P, P d, View *v) { int t = webkit_script_dialog_get_dialog_type(d); say({"dialog", num(v->id), num(ask(v, webkit_script_dialog_ref(d), ASK_DIALOG)), num(t), str(webkit_script_dialog_get_message(d)), t == 2 ? str(webkit_script_dialog_prompt_get_default_text(d)) : ""}); return 1; }
struct Rect { int x, y, w, h; };
static int options(P, P m, P, Rect *r, View *v) {   /* a <select>: "options" id ask x y, then for each its label and what it is */
    g_object_ref(m); Msg o = {"options", num(v->id), num(ask(v, m, ASK_OPTIONS)), num(r->x), num(r->y + r->h)}; unsigned n = webkit_option_menu_get_n_items(m);
    for (unsigned i = 0; i < n; i++) { P it = webkit_option_menu_get_item(m, i); o.push_back(str(webkit_option_menu_item_get_label(it))); o.push_back(webkit_option_menu_item_is_group_label(it) ? "g" : !webkit_option_menu_item_is_enabled(it) ? "d" : webkit_option_menu_item_is_selected(it) ? "s" : "-"); } say(o); return 1;
}
static void closed(P, View *v) { say({"closed", num(v->id)}); }
static void crashed(P, int, View *v) { say({"crashed", num(v->id)}); }
static void found(P, unsigned n, View *v) { say({"found", num(v->id), num(n)}); }
static void lost(P, View *v) { say({"found", num(v->id), "0"}); }
static void scheme(P r, P) {   /* "scheme" id ask uri method */
    View *v = nullptr; P w = webkit_uri_scheme_request_get_web_view(r); for (auto &i : g_views) if (i.second->web == w) v = i.second;
    if (!v) { P e = g_error_new_literal(g_quark_from_string("scion"), 1, "its view is gone"); webkit_uri_scheme_request_finish_error(r, e); g_error_free((Err *)e); return; }
    g_object_ref(r); say({"scheme", num(v->id), num(ask(v, r, ASK_SCHEME)), str(webkit_uri_scheme_request_get_uri(r)), str(webkit_uri_scheme_request_get_http_method(r))});
}
struct Handler { View *v; std::string name, world; };
static std::string json(P v) { char *s = v ? jsc_value_to_json(v, 0) : nullptr; std::string r = str(s); g_free(s); return r; }   /* "": undefined */
static int message(P, P value, P reply, Handler *h) { webkit_script_message_reply_ref(reply); int k = ask(h->v, reply, ASK_REPLY); g_asks[k].js = g_object_ref(jsc_value_get_context(value)); say({"message", num(h->v->id), num(k), h->name, h->world, json(value)}); return 1; }

static S or_null(const std::string &s) { return s.empty() ? nullptr : s.c_str(); }
/* "content" id, then "s" source at-the-end only-the-main-frame world for a script, and "h" name world for a handler: all there are, each time */
static void content(View *v, const Msg &m) {
    webkit_user_content_manager_remove_all_scripts(v->ucm); std::vector<std::pair<std::string, std::string>> now;
    for (size_t i = 2; i < m.size();) {
        if (m[i] == "s" && i + 4 < m.size()) { int end = atoi(m[i + 2].c_str()), frames = atoi(m[i + 3].c_str()); P s = m[i + 4].empty() ? webkit_user_script_new(m[i + 1].c_str(), frames, end, nullptr, nullptr) : webkit_user_script_new_for_world(m[i + 1].c_str(), frames, end, m[i + 4].c_str(), nullptr, nullptr); webkit_user_content_manager_add_script(v->ucm, s); i += 5; }
        else if (m[i] == "h" && i + 2 < m.size()) { now.push_back({m[i + 1], m[i + 2]}); i += 3; } else break;
    }
    for (auto &h : v->handlers) { bool keep = false; for (auto &n : now) keep |= n == h; if (!keep) webkit_user_content_manager_unregister_script_message_handler_in_world(v->ucm, h.first.c_str(), or_null(h.second)); }
    for (auto &n : now) { bool had = false; for (auto &h : v->handlers) had |= n == h; if (had) continue; static std::map<std::string, bool> wired; std::string k = num(v->id) + "/" + n.first + "/" + n.second; if (!wired[k]) { wired[k] = true; bool one = true; for (auto &h : v->handlers) one &= h.first != n.first; if (one) on(v->ucm, ("script-message-with-reply-received::" + n.first).c_str(), (void *)message, new Handler{v, n.first, n.second}); } webkit_user_content_manager_register_script_message_handler_with_reply(v->ucm, n.first.c_str(), or_null(n.second)); }
    v->handlers = now;
}
static void backdrop(View *v, bool clear) { Rgba c = {1, 1, 1, clear ? 0. : 1.}; if (clear) c = {0, 0, 0, 0}; webkit_web_view_set_background_color(v->web, &c); gtk_widget_queue_draw(v->web); }
/* what pages ask with prefers-color-scheme: GTK's own setting, for every view of the program */
static void prefer_dark(bool on) { g_object_set(gtk_settings_get_default(), "gtk-application-prefer-dark-theme", on ? 1 : 0, nullptr); }
/* "new" id w h zoom directory("": nothing is kept) look(1 clear, 2 dark) agent appname, then the schemes that the program answers */
static void make(const Msg &m) {
    if (m.size() < 9) return; View *v = new View; v->id = atoi(m[1].c_str()); v->w = std::max(1, atoi(m[2].c_str())); v->h = std::max(1, atoi(m[3].c_str())); v->zoom = atof(m[4].c_str()); const std::string &dir = m[5];
    P &c = g_contexts[dir]; if (!c) { P dm = dir.empty() ? webkit_website_data_manager_new_ephemeral() : webkit_website_data_manager_new("base-data-directory", dir.c_str(), "base-cache-directory", (dir + "/Cache").c_str(), nullptr); c = webkit_web_context_new_with_website_data_manager(dm); if (!dir.empty()) webkit_cookie_manager_set_persistent_storage(webkit_web_context_get_cookie_manager(c), (dir + "/cookies.sqlite").c_str(), 1); }
    for (size_t i = 9; i < m.size(); i++) { auto &k = g_schemes[c]; bool had = false; for (auto &s : k) had |= s == m[i]; if (had) continue; k.push_back(m[i]); webkit_web_context_register_uri_scheme(c, m[i].c_str(), scheme, nullptr, nullptr); P sm = webkit_web_context_get_security_manager(c); webkit_security_manager_register_uri_scheme_as_secure(sm, m[i].c_str()); webkit_security_manager_register_uri_scheme_as_cors_enabled(sm, m[i].c_str()); }
    v->ctx = c; v->ucm = webkit_user_content_manager_new(); v->web = g_object_new(webkit_web_view_get_type(), "web-context", c, "user-content-manager", v->ucm, nullptr); v->win = gtk_offscreen_window_new();
    P s = webkit_web_view_get_settings(v->web); g_object_set(s, "enable-developer-extras", 0, "allow-file-access-from-file-urls", 1, "allow-universal-access-from-file-urls", 1, "hardware-acceleration-policy", 2, "javascript-can-access-clipboard", 1, nullptr);
    if (!m[7].empty()) webkit_settings_set_user_agent(s, m[7].c_str()); else if (!m[8].empty()) { size_t k = m[8].find('/'); std::string n = m[8].substr(0, k), ver = k == std::string::npos ? "" : m[8].substr(k + 1); webkit_settings_set_user_agent_with_application_details(s, n.c_str(), or_null(ver)); }
    P vis = gdk_screen_get_rgba_visual(gdk_screen_get_default()); if (vis) gtk_widget_set_visual(v->win, vis); gtk_widget_set_app_paintable(v->win, 1); if (atoi(m[6].c_str()) & 1) backdrop(v, true); prefer_dark(atoi(m[6].c_str()) & 2);
    webkit_web_view_set_zoom_level(v->web, v->zoom); gtk_window_set_default_size(v->win, v->w, v->h); gtk_widget_set_size_request(v->web, v->w, v->h); gtk_container_add(v->win, v->web);
    on(v->win, "damage-event", (void *)damaged, v); on(v->web, "load-changed", (void *)loaded, v); on(v->web, "load-failed", (void *)failed, v); on(v->web, "decide-policy", (void *)policy, v); on(v->web, "create", (void *)none, v); on(v->web, "context-menu", (void *)context, v); on(v->web, "mouse-target-changed", (void *)target, v); on(v->web, "script-dialog", (void *)dialog, v); on(v->web, "show-option-menu", (void *)options, v); on(v->web, "close", (void *)closed, v); on(v->web, "web-process-terminated", (void *)crashed, v);
    for (S k : {"notify::title", "notify::uri", "notify::estimated-load-progress"}) on(v->web, k, (void *)changed, v); P fc = webkit_web_view_get_find_controller(v->web); on(fc, "found-text", (void *)found, v); on(fc, "failed-to-find-text", (void *)lost, v);
    g_views[v->id] = v; gtk_widget_show_all(v->win); gtk_widget_grab_focus(v->web);
}

/* ======================================================================= the mouse and the keys */
struct EvButton { int type; P window; signed char sent; uint32_t time; double x, y; double *axes; unsigned state, button; P device; double rx, ry; };
struct EvMotion { int type; P window; signed char sent; uint32_t time; double x, y; double *axes; unsigned state; short hint; P device; double rx, ry; };
struct EvScroll { int type; P window; signed char sent; uint32_t time; double x, y; unsigned state; int dir; P device; double rx, ry, dx, dy; unsigned stop : 1; };
struct EvKey { int type; P window; signed char sent; uint32_t time; unsigned state, keyval; int length; char *string; uint16_t code; uint8_t group; unsigned modifier : 1; };
struct EvCrossing { int type; P window; signed char sent; P sub; uint32_t time; double x, y, rx, ry; int mode, detail, focus; unsigned state; };
struct EvFocus { int type; P window; signed char sent; short in; };
static uint32_t now(void) { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (uint32_t)(t.tv_sec * 1000 + t.tv_nsec / 1000000); }
static P event(View *v, int type, bool key) { P e = gdk_event_new(type); EvFocus *f = (EvFocus *)e; f->window = g_object_ref(gtk_widget_get_window(v->web)); f->sent = 1; P seat = gdk_display_get_default_seat(gdk_display_get_default()); P d = seat ? (key ? gdk_seat_get_keyboard(seat) : gdk_seat_get_pointer(seat)) : nullptr; if (d) gdk_event_set_device(e, d); return e; }
static void send(View *v, P e) { gtk_widget_event(v->web, e); gdk_event_free(e); }
static void focus(View *v, bool in) { if (v->focused == in) return; v->focused = in; for (P w : {v->win, v->web}) { P e = event(v, 12, true); EvFocus *f = (EvFocus *)e; if (w == v->win) { g_object_unref(f->window); f->window = g_object_ref(gtk_widget_get_window(w)); } f->in = in; gtk_widget_event(w, e); gdk_event_free(e); } }

static void done(P web, P res, P d) {   /* "result" id ask ok json-or-message */
    auto *k = (std::pair<int, int> *)d; Err *e = nullptr; P r = (k->second < 0 ? webkit_web_view_call_async_javascript_function_finish : webkit_web_view_evaluate_javascript_finish)(web, res, &e);
    say({"result", num(k->first), num(abs(k->second)), e ? "0" : "1", e ? str(e->message) : json(r)}); if (e) g_error_free(e); if (r) g_object_unref(r); delete k;
}
static void answer(const Msg &m) {   /* "answer" ask ...: what the program says of what it was asked */
    auto i = m.size() > 2 ? g_asks.find(atoi(m[1].c_str())) : g_asks.end(); if (i == g_asks.end()) return; Ask a = i->second; g_asks.erase(i); bool yes = m[2] == "1"; std::string more = m.size() > 3 ? m[3] : "";
    if (a.kind == ASK_POLICY) { yes ? webkit_policy_decision_use(a.p) : webkit_policy_decision_ignore(a.p); g_object_unref(a.p); }
    else if (a.kind == ASK_DIALOG) { int t = webkit_script_dialog_get_dialog_type(a.p); if (t == 1 || t == 3) webkit_script_dialog_confirm_set_confirmed(a.p, yes); else if (t == 2 && yes) webkit_script_dialog_prompt_set_text(a.p, more.c_str()); webkit_script_dialog_close(a.p); webkit_script_dialog_unref(a.p); }
    else if (a.kind == ASK_OPTIONS) { if (yes) webkit_option_menu_activate_item(a.p, (unsigned)atoi(more.c_str())); webkit_option_menu_close(a.p); g_object_unref(a.p); }
    else if (a.kind == ASK_REPLY) { if (yes) { P v = more.empty() ? jsc_value_new_undefined(a.js) : jsc_value_new_from_json(a.js, more.c_str()); webkit_script_message_reply_return_value(a.p, v); g_object_unref(v); } else webkit_script_message_reply_return_error_message(a.p, more.c_str()); webkit_script_message_reply_unref(a.p); g_object_unref(a.js); }
    else if (a.kind == ASK_SCHEME) {   /* 1 status type body, then names and values of headers; or 0 message */
        if (yes && m.size() > 5) { P b = g_bytes_new(m[5].data(), m[5].size()), s = g_memory_input_stream_new_from_bytes(b), r = webkit_uri_scheme_response_new(s, (int64_t)m[5].size()); webkit_uri_scheme_response_set_status(r, (unsigned)atoi(more.c_str()), nullptr); if (!m[4].empty()) webkit_uri_scheme_response_set_content_type(r, m[4].c_str()); if (m.size() > 7) { P h = soup_message_headers_new(1); for (size_t k = 6; k + 1 < m.size(); k += 2) soup_message_headers_append(h, m[k].c_str(), m[k + 1].c_str()); webkit_uri_scheme_response_set_http_headers(r, h); } webkit_uri_scheme_request_finish_with_response(a.p, r); g_object_unref(r); g_object_unref(s); g_bytes_unref(b); }
        else { P e = g_error_new_literal(g_quark_from_string("scion"), 1, more.c_str()); webkit_uri_scheme_request_finish_error(a.p, e); g_error_free((Err *)e); } g_object_unref(a.p);
    }
}
static void command(const Msg &m) {
    if (m.empty()) return; const std::string &op = m[0]; if (op == "new") { make(m); return; } if (op == "answer") { answer(m); return; } if (m.size() < 2) return;
    auto it = g_views.find(atoi(m[1].c_str())); if (it == g_views.end()) return; View *v = it->second; auto s = [&](size_t i) -> const std::string & { static const std::string e; return i < m.size() ? m[i] : e; }; auto d = [&](size_t i) { return atof(s(i).c_str()); };
    if (op == "ack") { v->busy = false; later(v); }
    else if (op == "move") { EvMotion *e = (EvMotion *)event(v, 3, false); e->time = now(); e->x = e->rx = d(2); e->y = e->ry = d(3); e->state = (unsigned)d(4); send(v, e); }
    else if (op == "button") { gtk_widget_grab_focus(v->web); int clicks = (int)d(7); EvButton *e = (EvButton *)event(v, d(2) != 0 ? (clicks == 2 ? 5 : clicks >= 3 ? 6 : 4) : 7, false); e->time = now(); e->x = e->rx = d(3); e->y = e->ry = d(4); e->button = (unsigned)d(5); e->state = (unsigned)d(6); send(v, e); }
    else if (op == "scroll") { EvScroll *e = (EvScroll *)event(v, 31, false); e->time = now(); e->x = e->rx = d(2); e->y = e->ry = d(3); e->dir = 4; e->dx = d(4); e->dy = d(5); e->state = (unsigned)d(6); send(v, e); }
    else if (op == "leave") { EvCrossing *e = (EvCrossing *)event(v, 11, false); e->time = now(); e->x = e->y = -1; send(v, e); }
    else if (op == "key") {   /* "key" id down keysym(0: of the character) character modifiers */
        EvKey *e = (EvKey *)event(v, d(2) != 0 ? 8 : 9, true); e->time = now(); e->keyval = (unsigned)d(3); if (!e->keyval) e->keyval = gdk_unicode_to_keyval((uint32_t)d(4)); e->state = (unsigned)d(5); struct K { unsigned code; int group, level; } *k = nullptr; int n = 0; if (gdk_keymap_get_entries_for_keyval(gdk_keymap_get_for_display(gdk_display_get_default()), e->keyval, (P *)&k, &n) && n) { e->code = (uint16_t)k[0].code; e->group = (uint8_t)k[0].group; } g_free(k); focus(v, true); send(v, e);
    }
    else if (op == "focus") focus(v, d(2) != 0);
    else if (op == "size") { v->w = std::max(1, (int)d(2)); v->h = std::max(1, (int)d(3)); if (d(4) > 0 && d(4) != v->zoom) webkit_web_view_set_zoom_level(v->web, v->zoom = d(4)); gtk_widget_set_size_request(v->web, v->w, v->h); gtk_window_resize(v->win, v->w, v->h); gtk_widget_queue_draw(v->web); }
    else if (op == "content") content(v, m);
    else if (op == "html") webkit_web_view_load_html(v->web, s(2).c_str(), or_null(s(3)));
    else if (op == "bytes") { P b = g_bytes_new(s(2).data(), s(2).size()); webkit_web_view_load_bytes(v->web, b, or_null(s(3)), or_null(s(4)), or_null(s(5))); g_bytes_unref(b); }
    else if (op == "request") { P r = webkit_uri_request_new(s(2).c_str()); P h = webkit_uri_request_get_http_headers(r); if (h) for (size_t i = 3; i + 1 < m.size(); i += 2) soup_message_headers_replace(h, m[i].c_str(), m[i + 1].c_str()); webkit_web_view_load_request(v->web, r); g_object_unref(r); }
    else if (op == "eval") webkit_web_view_evaluate_javascript(v->web, s(4).c_str(), (ssize_t)s(4).size(), or_null(s(3)), nullptr, nullptr, done, new std::pair<int, int>(v->id, atoi(s(2).c_str())));
    else if (op == "call") webkit_web_view_call_async_javascript_function(v->web, s(4).c_str(), (ssize_t)s(4).size(), nullptr, or_null(s(3)), nullptr, nullptr, done, new std::pair<int, int>(v->id, -atoi(s(2).c_str())));
    else if (op == "go") { const std::string &w = s(2); if (w == "back") webkit_web_view_go_back(v->web); else if (w == "forward") webkit_web_view_go_forward(v->web); else if (w == "reload") webkit_web_view_reload(v->web); else if (w == "origin") webkit_web_view_reload_bypass_cache(v->web); else if (w == "stop") webkit_web_view_stop_loading(v->web); }
    else if (op == "edit") webkit_web_view_execute_editing_command(v->web, s(2).c_str());
    else if (op == "agent") { P t = webkit_web_view_get_settings(v->web); webkit_settings_set_user_agent(t, or_null(s(2))); }
    else if (op == "clear") backdrop(v, d(2) != 0);
    else if (op == "dark") prefer_dark(d(2) != 0);
    else if (op == "find") { P f = webkit_web_view_get_find_controller(v->web); if (s(2).empty()) webkit_find_controller_search_finish(f); else webkit_find_controller_search(f, s(2).c_str(), (uint32_t)d(3), 1000); }
    else if (op == "end") {
        for (auto i = g_asks.begin(); i != g_asks.end();) { int k = i->first; bool mine = i->second.v == v; ++i; if (mine) answer({"answer", num(k), "0", "its view is gone"}); }
        g_views.erase(it); gtk_widget_destroy(v->win);   /* ponytail: the few bytes of the view stay, signals may still come */
    }
}
static int incoming(P, int cond, P) {
    uint32_t n; if ((cond & ~1) && !(cond & 1)) _exit(0); if (!take(3, &n, 4) || n > 1u << 30) _exit(0); std::string b(n, 0); if (!take(3, &b[0], n)) _exit(0);
    Msg m; for (size_t i = 0; i + 4 <= n;) { uint32_t k; memcpy(&k, &b[i], 4); i += 4; if (k > n - i) break; m.emplace_back(b, i, k); i += k; } command(m); return 1;
}
int web_view_main(void) {
    setenv("GDK_SCALE", "1", 1); setenv("GDK_DPI_SCALE", "1", 1); setenv("WEBKIT_DISABLE_COMPOSITING_MODE", "1", 0); setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", 0); setenv("NO_AT_BRIDGE", "1", 1);
    signal(SIGPIPE, SIG_IGN); if (!load() || !gtk_init_check(nullptr, nullptr)) return 1;
    /* a window that is not on the screen has no window of the X server's: what GTK asks of it is an error, and would end the process */
    if (auto x = (int (*(*)(int (*)(void *, void *)))(void *, void *))dlsym(RTLD_DEFAULT, "XSetErrorHandler")) x([](void *, void *) { return 0; });
    if (!put(3, "y", 1)) return 1; g_io_add_watch(g_io_channel_unix_new(3), 1 | 8 | 16, incoming, nullptr); gtk_main(); return 0;
}
