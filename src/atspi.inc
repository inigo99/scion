/* atspi.inc — AT-SPI, which Orca and the other assistive programs of a Linux desktop read (part of ui_linux.cpp). Each window's tree comes from the
 * guest (ax.h); here it is a set of D-Bus objects on the accessibility bus. Nothing starts until the desktop says that one is in use.
 * ponytail: no org.a11y.atspi.Cache (libatspi asks each object instead), no text attributes, one selection */
namespace atspi {
static const char *XML =
    "<node><interface name='org.a11y.atspi.Accessible'>"
    "<property name='Name' type='s' access='read'/><property name='Description' type='s' access='read'/><property name='Parent' type='(so)' access='read'/>"
    "<property name='ChildCount' type='i' access='read'/><property name='Locale' type='s' access='read'/><property name='AccessibleId' type='s' access='read'/><property name='HelpText' type='s' access='read'/>"
    "<method name='GetChildAtIndex'><arg type='i' direction='in'/><arg type='(so)' direction='out'/></method><method name='GetChildren'><arg type='a(so)' direction='out'/></method>"
    "<method name='GetIndexInParent'><arg type='i' direction='out'/></method><method name='GetRelationSet'><arg type='a(ua(so))' direction='out'/></method>"
    "<method name='GetRole'><arg type='u' direction='out'/></method><method name='GetRoleName'><arg type='s' direction='out'/></method><method name='GetLocalizedRoleName'><arg type='s' direction='out'/></method>"
    "<method name='GetState'><arg type='au' direction='out'/></method><method name='GetAttributes'><arg type='a{ss}' direction='out'/></method>"
    "<method name='GetApplication'><arg type='(so)' direction='out'/></method><method name='GetInterfaces'><arg type='as' direction='out'/></method></interface>"
    "<interface name='org.a11y.atspi.Application'><property name='ToolkitName' type='s' access='read'/><property name='Version' type='s' access='read'/><property name='AtspiVersion' type='s' access='read'/>"
    "<property name='Id' type='i' access='readwrite'/><method name='GetLocale'><arg type='u' direction='in'/><arg type='s' direction='out'/></method></interface>"
    "<interface name='org.a11y.atspi.Component'><method name='Contains'><arg type='i' direction='in'/><arg type='i' direction='in'/><arg type='u' direction='in'/><arg type='b' direction='out'/></method>"
    "<method name='GetAccessibleAtPoint'><arg type='i' direction='in'/><arg type='i' direction='in'/><arg type='u' direction='in'/><arg type='(so)' direction='out'/></method>"
    "<method name='GetExtents'><arg type='u' direction='in'/><arg type='(iiii)' direction='out'/></method><method name='GetPosition'><arg type='u' direction='in'/><arg type='i' direction='out'/><arg type='i' direction='out'/></method>"
    "<method name='GetSize'><arg type='i' direction='out'/><arg type='i' direction='out'/></method><method name='GetLayer'><arg type='u' direction='out'/></method>"
    "<method name='GetMDIZOrder'><arg type='n' direction='out'/></method><method name='GetAlpha'><arg type='d' direction='out'/></method><method name='GrabFocus'><arg type='b' direction='out'/></method></interface>"
    "<interface name='org.a11y.atspi.Action'><property name='NActions' type='i' access='read'/><method name='GetDescription'><arg type='i' direction='in'/><arg type='s' direction='out'/></method>"
    "<method name='GetName'><arg type='i' direction='in'/><arg type='s' direction='out'/></method><method name='GetLocalizedName'><arg type='i' direction='in'/><arg type='s' direction='out'/></method>"
    "<method name='GetKeyBinding'><arg type='i' direction='in'/><arg type='s' direction='out'/></method><method name='GetActions'><arg type='a(sss)' direction='out'/></method>"
    "<method name='DoAction'><arg type='i' direction='in'/><arg type='b' direction='out'/></method></interface>"
    "<interface name='org.a11y.atspi.Value'><property name='MinimumValue' type='d' access='read'/><property name='MaximumValue' type='d' access='read'/><property name='MinimumIncrement' type='d' access='read'/>"
    "<property name='CurrentValue' type='d' access='readwrite'/></interface>"
    "<interface name='org.a11y.atspi.EditableText'><method name='SetTextContents'><arg type='s' direction='in'/><arg type='b' direction='out'/></method></interface>"
    "<interface name='org.a11y.atspi.Text'><property name='CharacterCount' type='i' access='read'/><property name='CaretOffset' type='i' access='read'/>"
    "<method name='GetText'><arg type='i' direction='in'/><arg type='i' direction='in'/><arg type='s' direction='out'/></method><method name='SetCaretOffset'><arg type='i' direction='in'/><arg type='b' direction='out'/></method>"
    "<method name='GetTextAtOffset'><arg type='i' direction='in'/><arg type='u' direction='in'/><arg type='s' direction='out'/><arg type='i' direction='out'/><arg type='i' direction='out'/></method>"
    "<method name='GetStringAtOffset'><arg type='i' direction='in'/><arg type='u' direction='in'/><arg type='s' direction='out'/><arg type='i' direction='out'/><arg type='i' direction='out'/></method>"
    "<method name='GetCharacterAtOffset'><arg type='i' direction='in'/><arg type='i' direction='out'/></method><method name='GetNSelections'><arg type='i' direction='out'/></method>"
    "<method name='GetSelection'><arg type='i' direction='in'/><arg type='i' direction='out'/><arg type='i' direction='out'/></method>"
    "<method name='GetAttributeRun'><arg type='i' direction='in'/><arg type='b' direction='in'/><arg type='a{ss}' direction='out'/><arg type='i' direction='out'/><arg type='i' direction='out'/></method>"
    "<method name='GetDefaultAttributes'><arg type='a{ss}' direction='out'/></method></interface></node>";

static const char *ROOT = "/org/a11y/atspi/accessible/root", *BASE = "/org/a11y/atspi/accessible", *NONE = "/org/a11y/atspi/null";
static std::mutex mu; static std::map<uint32_t, AxTree> trees;   /* window id -> what it shows */
static void *bus, *info; static std::string me, desktop_name, desktop_path = NONE; static int app_id;
static std::atomic<bool> wanted{false};

struct Ref { uint32_t win = 0; uint64_t node = 0; };   /* neither: the app; no node: the window */
static std::string path_of(uint32_t w, uint64_t n) { return !w ? ROOT : std::string(BASE) + "/w" + std::to_string(w) + (n ? "_" + std::to_string(n) : ""); }
static bool ref_of(const char *path, Ref &r) {   /* path: a whole one, or its last part */
    const char *s = strrchr(path, '/'); s = s ? s + 1 : path; if (!strcmp(s, "root")) { r = {}; return true; }
    unsigned w = 0; unsigned long long n = 0; int k = sscanf(s, "w%u_%llu", &w, &n); if (k < 1 || !w) return false;
    r = {w, k > 1 ? n : 0}; return true;
}
static size_t chars(const std::string &s) { size_t n = 0; for (unsigned char c : s) n += (c & 0xC0) != 0x80; return n; }
static size_t byte_at(const std::string &s, size_t c) { size_t i = 0; while (i < s.size() && c) { i++; while (i < s.size() && ((unsigned char)s[i] & 0xC0) == 0x80) i++; c--; } return i; }
static std::string cut(const std::string &s, long a, long b) { long n = (long)chars(s); if (b < 0 || b > n) b = n; a = std::max(0l, std::min(a, b)); size_t x = byte_at(s, (size_t)a); return s.substr(x, byte_at(s, (size_t)b) - x); }

static uint32_t role(const AxNode *n) {   /* AtspiRole */
    if (!n) return 23; /* frame */
    switch (n->role) {
    case UI_AXR_TEXT: return 29; case UI_AXR_BUTTON: return 43; case UI_AXR_CHECK: return 7; case UI_AXR_RADIO: return 44; case UI_AXR_EDIT: return n->flags & UI_AXF_SECRET ? 40 : n->flags & UI_AXF_LINES ? 61 : 79;
    case UI_AXR_SLIDER: return 51; case UI_AXR_PROGRESS: return 42; case UI_AXR_IMAGE: return 27; case UI_AXR_POPUP: return 11; case UI_AXR_LIST: return 31; case UI_AXR_ROW: return 32; case UI_AXR_SWITCH: return 62;
    case UI_AXR_LINK: return 88; case UI_AXR_HEADING: return 83;
    }
    return 39; /* panel */
}
static const char *role_name(uint32_t r) {
    switch (r) { case 75: return "application"; case 23: return "frame"; case 29: return "label"; case 43: return "push button"; case 7: return "check box"; case 44: return "radio button"; case 40: return "password text"; case 61: return "text";
    case 79: return "entry"; case 51: return "slider"; case 42: return "progress bar"; case 27: return "image"; case 11: return "combo box"; case 31: return "list"; case 32: return "list item"; case 62: return "toggle button"; case 88: return "link"; case 83: return "heading"; }
    return "panel";
}
static uint64_t state(const AxNode *n, bool active) {   /* AtspiStateType bits */
    auto b = [](int i) { return 1ull << i; };
    uint64_t s = b(8) | b(24) | b(25) | b(30);   /* enabled, sensitive, showing, visible */
    if (!n) return s | (active ? b(1) : 0);
    if (n->flags & UI_AXF_DISABLED) s &= ~(b(8) | b(24));
    if (n->flags & UI_AXF_FOCUSABLE) s |= b(11);
    if (n->flags & UI_AXF_FOCUSED) s |= b(11) | b(12);
    if (n->role == UI_AXR_CHECK || n->role == UI_AXR_RADIO || n->role == UI_AXR_SWITCH) s |= b(41);
    if (n->flags & UI_AXF_ON) s |= n->role == UI_AXR_SWITCH ? b(4) | b(20) : b(4);
    if (n->flags & UI_AXF_MIXED) s |= b(32);
    if (n->role == UI_AXR_ROW) s |= b(22);
    if (n->flags & UI_AXF_SELECTED) s |= b(23);
    if (n->role == UI_AXR_EDIT) s |= (n->flags & UI_AXF_READONLY ? b(43) : b(7)) | (n->flags & UI_AXF_LINES ? b(17) : b(26));
    return s;
}
static bool ranged(const AxNode *n) { return n && (n->role == UI_AXR_SLIDER || n->role == UI_AXR_PROGRESS); }
static bool texted(const AxNode *n) { return n && (n->role == UI_AXR_EDIT || n->role == UI_AXR_TEXT || n->role == UI_AXR_HEADING); }
static const std::string &text_of(const AxNode &n) { return n.role == UI_AXR_EDIT ? n.value : n.name; }
static bool has(const Ref &r, const AxNode *n, const std::string &i) {
    if (i == "Accessible") return true;
    if (i == "Application") return !r.win;
    if (i == "Component") return r.win != 0;
    if (i == "Action") return n && (n->flags & UI_AXF_PRESS);
    if (i == "Value") return ranged(n);
    if (i == "Text") return texted(n);
    return i == "EditableText" && n && n->role == UI_AXR_EDIT && !(n->flags & UI_AXF_READONLY);
}
static void request(uint32_t win, uint32_t what, uint64_t id, const std::string *text = nullptr) {
    if (text) { std::lock_guard<std::mutex> l(g_dropmu); g_ax_texts.push_back(*text); }
    MwEvent e{}; e.type = UI_EV_AX; e.window = win; e.a = what; e.x = (int32_t)(uint32_t)id; e.y = (int32_t)(uint32_t)(id >> 32); push(e);
}
static void extents(const Ref &r, const AxNode *n, uint32_t how, int *o) {   /* 0: of the screen, 1: of the window, 2: of the parent (answered as 1) */
    MwWindowInfo i{}; on_ui(UI_WINDOW_INFO, r.win, (A)&i);
    o[0] = (n ? n->x : 0) + (how ? 0 : i.x); o[1] = (n ? n->y : 0) + (how ? 0 : i.y); o[2] = n ? n->w : i.w; o[3] = n ? n->h : i.h;
}
using namespace gio;
static void *so(const std::string &p) { return vnew("(so)", me.c_str(), p.c_str()); }
static void *refs(const std::vector<std::string> &v) { void *b = bnew("a(so)"); for (auto &p : v) badd(b, so(p)); void *r = bend(b); bunref(b); return r; }
static void *none_ss() { void *b = bnew("a{ss}"), *r = bend(b); bunref(b); return r; }
static std::vector<std::string> children(const Ref &r, const AxTree *t) {   /* (mu held) */
    std::vector<std::string> v;
    if (!r.win) { for (auto &[w, x] : trees) v.push_back(path_of(w, 0)); return v; }
    if (t) for (int i : t->kids(r.node ? t->at.at(r.node) : -1)) v.push_back(path_of(r.win, t->n[(size_t)i].id));
    return v;
}
static int index_of(const Ref &r, const AxNode *n) { if (n) return n->index; int i = 0; for (auto &[w, x] : trees) { if (w == r.win) return i; i++; } return -1; }

static void method(void *, const char *, const char *path, const char *iface, const char *name, void *args, void *inv, void *) {
    Ref r; std::string m = name; const AxNode *n = nullptr; const AxTree *t = nullptr; AxNode copy;
    std::unique_lock<std::mutex> l(mu);
    bool ok = ref_of(path, r); if (ok && r.win) { auto i = trees.find(r.win); if (i == trees.end()) ok = false; else { t = &i->second; if (r.node) { if (const AxNode *x = t->find(r.node)) { copy = *x; n = &copy; } else ok = false; } } }
    if (!ok) { if (m == "GetState") ret(inv, vnew("(@au)", vnew("au", nullptr))); else if (m == "GetInterfaces") ret(inv, vnew("(as)", nullptr)); else err_reply(inv, "org.freedesktop.DBus.Error.UnknownObject", "it is gone"); return; }
    if (m == "GetChildAtIndex") { int i = 0; vget(args, "(i)", &i); auto c = children(r, t); ret(inv, vnew("(@(so))", i >= 0 && i < (int)c.size() ? so(c[(size_t)i]) : vnew("(so)", "", NONE))); return; }
    if (m == "GetChildren") { auto c = children(r, t); ret(inv, vnew("(@a(so))", refs(c))); return; }
    if (m == "GetIndexInParent") { ret(inv, vnew("(i)", r.win ? index_of(r, n) : -1)); return; }
    if (m == "GetAccessibleAtPoint") {   /* the deepest there */
        int x, y; uint32_t how; vget(args, "(iiu)", &x, &y, &how); std::string p = path_of(r.win, r.node); AxTree c = *t; l.unlock();
        int o[4]; extents({r.win, 0}, nullptr, how, o); x -= o[0]; y -= o[1]; long best = -1;
        for (auto &k : c.n) if (x >= k.x && y >= k.y && x < k.x + k.w && y < k.y + k.h && (best < 0 || (long)k.w * k.h <= best)) { best = (long)k.w * k.h; p = path_of(r.win, k.id); }
        ret(inv, vnew("(@(so))", so(p))); return;
    }
    l.unlock();
    if (m == "GetRelationSet") { ret(inv, vnew("(a(ua(so)))", nullptr)); return; }
    if (m == "GetRole") { ret(inv, vnew("(u)", r.win ? role(n) : 75u)); return; }
    if (m == "GetRoleName" || m == "GetLocalizedRoleName") { ret(inv, vnew("(s)", role_name(r.win ? role(n) : 75))); return; }
    if (m == "GetState") { MwWindowInfo i{}; if (r.win && !n) on_ui(UI_WINDOW_INFO, r.win, (A)&i); uint64_t s = state(n, i.key); void *b = bnew("au"); badd(b, vnew("u", (uint32_t)s)); badd(b, vnew("u", (uint32_t)(s >> 32))); ret(inv, vnew("(@au)", bend(b))); bunref(b); return; }
    if (m == "GetAttributes" || m == "GetDefaultAttributes") { ret(inv, vnew("(@a{ss})", none_ss())); return; }
    if (m == "GetApplication") { ret(inv, vnew("(@(so))", so(ROOT))); return; }
    if (m == "GetInterfaces") { void *b = bnew("as"); for (const char *i : {"Accessible", "Application", "Component", "Action", "Value", "Text", "EditableText"}) if (has(r, n, i)) badd(b, vstring((std::string("org.a11y.atspi.") + i).c_str())); ret(inv, vnew("(@as)", bend(b))); bunref(b); return; }
    if (m == "GetLocale") { ret(inv, vnew("(s)", "")); return; }
    if (m == "Contains") { int x, y, o[4]; uint32_t how; vget(args, "(iiu)", &x, &y, &how); extents(r, n, how, o); ret(inv, vnew("(b)", x >= o[0] && y >= o[1] && x < o[0] + o[2] && y < o[1] + o[3])); return; }
    if (m == "GetExtents" || m == "GetPosition" || m == "GetSize") {
        uint32_t how = 0; if (m != "GetSize") vget(args, "(u)", &how); int o[4]; extents(r, n, how, o);
        ret(inv, m == "GetExtents" ? vnew("((iiii))", o[0], o[1], o[2], o[3]) : m == "GetPosition" ? vnew("(ii)", o[0], o[1]) : vnew("(ii)", o[2], o[3])); return;
    }
    if (m == "GetLayer") { ret(inv, vnew("(u)", n ? 3u : 7u)); return; }
    if (m == "GetMDIZOrder") { ret(inv, vnew("(n)", 0)); return; }
    if (m == "GetAlpha") { ret(inv, vnew("(d)", 1.0)); return; }
    if (m == "GrabFocus") { if (n) request(r.win, UI_AX_FOCUS, r.node); ret(inv, vnew("(b)", n != nullptr)); return; }
    std::string f = iface;
    if (f == "org.a11y.atspi.Action") {
        if (m == "DoAction") { if (n) request(r.win, UI_AX_PRESS, r.node); ret(inv, vnew("(b)", n != nullptr)); }
        else if (m == "GetActions") { void *b = bnew("a(sss)"); badd(b, vnew("(sss)", "click", "", "")); ret(inv, vnew("(@a(sss))", bend(b))); bunref(b); }
        else ret(inv, vnew("(s)", m == "GetName" || m == "GetLocalizedName" ? "click" : ""));
        return;
    }
    if (m == "SetTextContents") { char *s = nullptr; vget(args, "(&s)", &s); std::string v = s ? s : ""; if (n) request(r.win, UI_AX_SET, r.node, &v); ret(inv, vnew("(b)", n != nullptr)); return; }
    if (n && f == "org.a11y.atspi.Text") {
        const std::string &s = text_of(*n); long len = (long)chars(s);
        if (m == "GetText") { int a, b; vget(args, "(ii)", &a, &b); ret(inv, vnew("(s)", cut(s, a, b).c_str())); return; }
        if (m == "SetCaretOffset") { ret(inv, vnew("(b)", 0)); return; }
        if (m == "GetCharacterAtOffset") { int a; vget(args, "(i)", &a); std::string c = a >= 0 && a < len ? cut(s, a, a + 1) : ""; const unsigned char *p = (const unsigned char *)c.c_str(); ret(inv, vnew("(i)", *p ? (int)next_cp(p) : 0)); return; }
        if (m == "GetNSelections") { ret(inv, vnew("(i)", n->sel ? 1 : 0)); return; }
        if (m == "GetSelection") { ret(inv, vnew("(ii)", (int)n->caret, (int)(n->caret + n->sel))); return; }
        if (m == "GetAttributeRun") { ret(inv, vnew("(@a{ss}ii)", none_ss(), 0, (int)len)); return; }
        /* GetStringAtOffset's 0 character, 1 word, 2 sentence, 3 line, 4 paragraph; GetTextAtOffset's 0 character, 1-2 word, 3-4 sentence, 5-6 line */
        int o; uint32_t g; vget(args, "(iu)", &o, &g); if (m == "GetTextAtOffset") g = g == 0 ? 0 : g <= 2 ? 1 : 3;
        long a = std::max(0, std::min(o, (int)len)), b = a; auto at = [&](long i) { std::string c = cut(s, i, i + 1); return c.empty() ? ' ' : c[0]; };
        if (g == 0) b = std::min(len, a + 1);
        else { auto stop = [&](long i) { char c = at(i); return g == 1 ? c == ' ' || c == '\n' : c == '\n'; };
               while (a > 0 && !stop(a - 1)) a--; while (b < len && !stop(b)) b++; if (b < len) b++; }
        ret(inv, vnew("(sii)", cut(s, a, b).c_str(), (int)a, (int)b)); return;
    }
    err_reply(inv, "org.freedesktop.DBus.Error.UnknownMethod", name);
}
static void *get_property(void *, const char *, const char *path, const char *, const char *name, void **, void *) {
    Ref r; std::string p = name; const AxNode *n = nullptr; const AxTree *t = nullptr; std::lock_guard<std::mutex> l(mu);
    if (!ref_of(path, r)) return nullptr;
    if (r.win) { auto i = trees.find(r.win); if (i == trees.end()) return nullptr; t = &i->second; if (r.node && !(n = t->find(r.node))) return nullptr; }
    if (p == "Name") return vstring(n ? n->name.c_str() : t ? t->title.c_str() : trees.empty() ? "Scion" : trees.begin()->second.app.c_str());
    if (p == "Description" || p == "HelpText") return vstring(n ? (n->role == UI_AXR_POPUP && p == "Description" && !n->value.empty() ? n->value : n->help).c_str() : "");
    if (p == "Parent") return !r.win ? vnew("(so)", desktop_name.c_str(), desktop_path.c_str()) : so(!n ? ROOT : path_of(r.win, n->parent < 0 ? 0 : t->n[(size_t)n->parent].id));
    if (p == "ChildCount") return vint((int)children(r, t).size());
    if (p == "Locale" || p == "AccessibleId") return vstring("");
    if (p == "ToolkitName") return vstring("Scion");
    if (p == "Version") return vstring("1");
    if (p == "AtspiVersion") return vstring("2.1");
    if (p == "Id") return vint(app_id);
    if (p == "NActions") return vint(1);
    if (p == "MinimumValue" || p == "MaximumValue") return vnew("d", n ? p[1] == 'i' ? n->lo : n->hi : 0.0);
    if (p == "MinimumIncrement") return vnew("d", 0.0);
    if (p == "CurrentValue") return vnew("d", n ? atof(n->value.c_str()) : 0.0);
    if (p == "CharacterCount") return vint(n ? (int)chars(text_of(*n)) : 0);
    if (p == "CaretOffset") return vint(n && n->flags & UI_AXF_FOCUSED ? (int)(n->caret + n->sel) : -1);
    return nullptr;
}
static int set_property(void *, const char *, const char *path, const char *, const char *name, void *v, void **, void *) {
    if (!strcmp(name, "Id")) { app_id = vgetint(v); return 1; }
    Ref r; if (strcmp(name, "CurrentValue") || !ref_of(path, r) || !r.node) return 0;
    double d = 0; vget(v, "d", &d); std::string s = std::to_string(d); request(r.win, UI_AX_SET, r.node, &s); return 1;
}
struct VT { decltype(&method) call; decltype(&get_property) get; decltype(&set_property) set; void *pad[8]; };
static const VT vtable = {method, get_property, set_property, {}};
struct SVT { char **(*enumerate)(void *, const char *, const char *, void *); void **(*introspect)(void *, const char *, const char *, const char *, void *); const VT *(*dispatch)(void *, const char *, const char *, const char *, const char *, void **, void *); void *pad[8]; };
static const char *IFACES[] = {"org.a11y.atspi.Accessible", "org.a11y.atspi.Application", "org.a11y.atspi.Component", "org.a11y.atspi.Action", "org.a11y.atspi.Value", "org.a11y.atspi.Text", "org.a11y.atspi.EditableText"};
static const SVT subtree = {
    [](void *, const char *, const char *, void *) -> char ** { return (char **)g_malloc0_(sizeof(char *)); },
    [](void *, const char *, const char *, const char *node, void *) -> void ** {   /* the interfaces a node has */
        Ref r; if (!node || !ref_of(node, r)) return nullptr;
        AxNode c; const AxNode *n = nullptr; { std::lock_guard<std::mutex> l(mu); auto i = trees.find(r.win); if (r.node && i != trees.end()) if (const AxNode *x = i->second.find(r.node)) { c = *x; n = &c; } }
        void **out = (void **)g_malloc0_(sizeof(void *) * 8); int k = 0; for (const char *i : IFACES) if (has(r, n, i + 15)) out[k++] = iface_ref(node_iface(info, i));
        return out;
    },
    [](void *, const char *, const char *, const char *, const char *, void **, void *) -> const VT * { return &vtable; }, {}};

static void event(const std::string &path, const char *kind, const char *name, const char *detail, int a, int b, void *any = nullptr) {
    void *none = bnew("a{sv}"); std::string i = std::string("org.a11y.atspi.Event.") + kind;
    emit(bus, nullptr, path.c_str(), i.c_str(), name, vnew("(siiv@a{sv})", detail, a, b, any ? any : vint(0), bend(none)), nullptr); bunref(none);
}
/* a window's tree is new: what changed, as events (called from the guest's thread: GDBus takes signals from any) */
static void changed(uint32_t win, const std::string &text) {
    AxTree t = ax_parse(text), old; bool fresh; { std::lock_guard<std::mutex> l(mu); auto i = trees.find(win); fresh = i == trees.end(); if (!fresh) old = i->second; if (text.empty()) trees.erase(win); else trees[win] = t; }
    if (!bus) return;
    if (text.empty()) { if (!fresh) { event(path_of(win, 0), "Window", "Destroy", "", 0, 0, vstring(old.title.c_str())); event(ROOT, "Object", "ChildrenChanged", "remove", 0, 0, so(path_of(win, 0))); } return; }
    if (fresh) { event(ROOT, "Object", "ChildrenChanged", "add", 0, 0, so(path_of(win, 0))); event(path_of(win, 0), "Window", "Create", "", 0, 0, vstring(t.title.c_str())); }
    else if (old.title != t.title) event(path_of(win, 0), "Object", "PropertyChange", "accessible-name", 0, 0, vstring(t.title.c_str()));
    for (auto &n : t.n) {
        std::string p = path_of(win, n.id); const AxNode *o = old.find(n.id);
        if (!o) { if (!fresh) event(path_of(win, n.parent < 0 ? 0 : t.n[(size_t)n.parent].id), "Object", "ChildrenChanged", "add", n.index, 0, so(p)); continue; }
        if (o->name != n.name) event(p, "Object", "PropertyChange", "accessible-name", 0, 0, vstring(n.name.c_str()));
        uint32_t d = o->flags ^ n.flags;
        if (d & UI_AXF_ON) event(p, "Object", "StateChanged", "checked", !!(n.flags & UI_AXF_ON), 0);
        if (d & UI_AXF_SELECTED) event(p, "Object", "StateChanged", "selected", !!(n.flags & UI_AXF_SELECTED), 0);
        if (d & UI_AXF_DISABLED) event(p, "Object", "StateChanged", "sensitive", !(n.flags & UI_AXF_DISABLED), 0);
        if (ranged(&n) && o->value != n.value) event(p, "Object", "PropertyChange", "accessible-value", 0, 0, vnew("d", atof(n.value.c_str())));
        if (n.role == UI_AXR_EDIT && o->value != n.value) {   /* what was taken out and put in */
            size_t a = 0, x = o->value.size(), y = n.value.size(); while (a < x && a < y && o->value[a] == n.value[a]) a++; while (a && a < n.value.size() && ((unsigned char)n.value[a] & 0xC0) == 0x80) a--;
            while (x > a && y > a && o->value[x - 1] == n.value[y - 1] && ((unsigned char)n.value[y - 1] & 0xC0) != 0x80) x--, y--;
            std::string out = o->value.substr(a, x - a), in = n.value.substr(a, y - a); int at = (int)chars(n.value.substr(0, a));
            if (!out.empty()) event(p, "Object", "TextChanged", "delete", at, (int)chars(out), vstring(out.c_str()));
            if (!in.empty()) event(p, "Object", "TextChanged", "insert", at, (int)chars(in), vstring(in.c_str()));
        }
        if (n.role == UI_AXR_EDIT && n.flags & UI_AXF_FOCUSED && (o->caret != n.caret || o->sel != n.sel)) { event(p, "Object", "TextCaretMoved", "", (int)(n.caret + n.sel), 0); if (o->sel || n.sel) event(p, "Object", "TextSelectionChanged", "", 0, 0); }
    }
    if (!fresh) for (auto &o : old.n) if (!t.find(o.id)) event(path_of(win, o.parent < 0 ? 0 : old.n[(size_t)o.parent].id), "Object", "ChildrenChanged", "remove", o.index, 0, so(path_of(win, o.id)));
    uint64_t was = old.focus < 0 ? 0 : old.n[(size_t)old.focus].id, now = t.focus < 0 ? 0 : t.n[(size_t)t.focus].id;
    if (was != now) { if (was && t.find(was)) event(path_of(win, was), "Object", "StateChanged", "focused", 0, 0); if (now) event(path_of(win, now), "Object", "StateChanged", "focused", 1, 0); }
}
static void window_active(uint32_t win, bool on) {   /* its window got the keyboard, or lost it */
    if (!bus) return;
    std::string title; uint64_t f = 0; { std::lock_guard<std::mutex> l(mu); auto i = trees.find(win); if (i == trees.end()) return; title = i->second.title; if (i->second.focus >= 0) f = i->second.n[(size_t)i->second.focus].id; }
    event(path_of(win, 0), "Window", on ? "Activate" : "Deactivate", "", 0, 0, vstring(title.c_str())); event(path_of(win, 0), "Object", "StateChanged", "active", on, 0);
    if (on && f) event(path_of(win, f), "Object", "StateChanged", "focused", 1, 0);
}
static void say(const std::string &s) { if (bus) event(ROOT, "Object", "Announcement", "", 1, 0, vstring(s.c_str())); }

static void join() {   /* the accessibility bus, and the registry there (this thread's context serves the calls) */
    if (wanted.exchange(true)) return;
    void *err = nullptr, *session = bus_get(2, nullptr, nullptr); if (!session) return;
    void *r = call(session, "org.a11y.Bus", "/org/a11y/bus", "org.a11y.Bus", "GetAddress", nullptr, nullptr, 0, 5000, nullptr, nullptr); if (!r) return;
    char *addr = nullptr; vget(r, "(&s)", &addr); void *b = bus_address(addr, 1 | 8 /* a client of a message bus */, nullptr, nullptr, nullptr); vunref(r); if (!b) return;
    me = unique(b); info = node_new(XML, nullptr); if (!info || !register_subtree(b, BASE, &subtree, 1 /* nodes that enumerate does not tell of */, nullptr, nullptr, nullptr)) return;
    r = call(b, "org.a11y.atspi.Registry", ROOT, "org.a11y.atspi.Socket", "Embed", vnew("(@(so))", so(ROOT)), nullptr, 0, 5000, nullptr, &err);
    if (!r) { if (err) err_free(err); return; }
    char *n = nullptr, *p = nullptr; vget(r, "((&s&o))", &n, &p); if (n) desktop_name = n; if (p) desktop_path = p; vunref(r);
    bus = b; request(0, UI_AX_WANT, 0);
}
static bool in_use(void *session) {
    bool on = false;
    for (const char *p : {"ScreenReaderEnabled", "IsEnabled"}) {
        void *r = call(session, "org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Get", vnew("(ss)", "org.a11y.Status", p), nullptr, 0, 2000, nullptr, nullptr);
        if (r) { void *v = nullptr; int b = 0; vget(r, "(v)", &v); vget(v, "b", &b); vunref(v); vunref(r); on |= b != 0; }
    }
    return on;
}
static void start() {   /* once, when the app has a window */
    static std::once_flag once;
    std::call_once(once, [] { std::thread([] {
        if (getenv("SCION_NO_A11Y") || !load()) return;
        void *ctx = ctx_new(); ctx_push(ctx); void *session = bus_get(2, nullptr, nullptr); if (!session) return;
        sub(session, "org.a11y.Bus", "org.freedesktop.DBus.Properties", "PropertiesChanged", "/org/a11y/bus", "org.a11y.Status", 0,
            [](void *s, const char *, const char *, const char *, const char *, void *, void *) { if (in_use(s)) join(); }, nullptr, nullptr);
        if (in_use(session)) join();
        loop_run(loop_new(ctx, 0));
    }).detach(); });
}
}   // namespace atspi
