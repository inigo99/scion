/* dragout.h: a drag that leaves the app's windows for another program's: files, or a text. For ui.cpp (OLE) and ui_linux.cpp (XDND 5).
 * mw_drag_out (UI_DRAG_OUT): 0 is the pointer over a window of this program, 1 begin, 2 forget it. It ends with UI_EV_DRAG_END: what the other
 * program did (NSDragOperation), or ~0: the pointer came back to a window of ours, and the app goes on with its own drag. */
enum { DRAG_COPY = 1, DRAG_LINK = 2, DRAG_GENERIC = 4, DRAG_MOVE = 16 };
static std::atomic<bool> g_dragging_out{false}, g_drag_forget{false};
static void drag_out_ended(uint32_t op) { g_dragging_out = false; MwEvent m{}; m.type = UI_EV_DRAG_END; m.a = op; push(m); }
#ifdef _WIN32
static bool over_own() { POINT p; DWORD pid = 0; if (!GetCursorPos(&p)) return true; HWND h = WindowFromPoint(p); if (h) GetWindowThreadProcessId(h, &pid); return pid == GetCurrentProcessId(); }
struct DragSource final : IDropSource {
    bool back = false;
    HRESULT QueryInterface(REFIID i, void **o) override { if (i == IID_IUnknown || i == IID_IDropSource) { *o = this; return S_OK; } *o = nullptr; return E_NOINTERFACE; }
    ULONG AddRef() override { return 1; } ULONG Release() override { return 1; }   /* (on the stack) */
    HRESULT QueryContinueDrag(BOOL esc, DWORD keys) override {
        if (esc || g_drag_forget) return DRAGDROP_S_CANCEL;
        if (over_own()) { back = true; return DRAGDROP_S_CANCEL; }
        return keys & MK_LBUTTON ? S_OK : DRAGDROP_S_DROP;
    }
    HRESULT GiveFeedback(DWORD) override { return DRAGDROP_S_USEDEFAULTCURSORS; }
};
struct DragData final : IDataObject {
    std::atomic<ULONG> n{1}; FORMATETC f{}; std::string bytes;
    HRESULT QueryInterface(REFIID i, void **o) override { if (i == IID_IUnknown || i == IID_IDataObject) { *o = this; AddRef(); return S_OK; } *o = nullptr; return E_NOINTERFACE; }
    ULONG AddRef() override { return ++n; } ULONG Release() override { ULONG r = --n; if (!r) delete this; return r; }
    HRESULT QueryGetData(FORMATETC *q) override { return q->cfFormat == f.cfFormat && (q->tymed & TYMED_HGLOBAL) && q->dwAspect == DVASPECT_CONTENT ? S_OK : DV_E_FORMATETC; }
    HRESULT GetData(FORMATETC *q, STGMEDIUM *m) override {
        if (QueryGetData(q) != S_OK) return DV_E_FORMATETC;
        HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, bytes.size()); if (!g) return E_OUTOFMEMORY;
        memcpy(GlobalLock(g), bytes.data(), bytes.size()); GlobalUnlock(g); *m = {}; m->tymed = TYMED_HGLOBAL; m->hGlobal = g; return S_OK;
    }
    HRESULT EnumFormatEtc(DWORD d, IEnumFORMATETC **o) override { return d == DATADIR_GET ? SHCreateStdEnumFmtEtc(1, &f, o) : E_NOTIMPL; }
    HRESULT GetDataHere(FORMATETC *, STGMEDIUM *) override { return DATA_E_FORMATETC; } HRESULT GetCanonicalFormatEtc(FORMATETC *, FORMATETC *o) override { o->ptd = nullptr; return E_NOTIMPL; }
    HRESULT SetData(FORMATETC *, STGMEDIUM *, BOOL) override { return E_NOTIMPL; } HRESULT DAdvise(FORMATETC *, DWORD, IAdviseSink *, DWORD *) override { return OLE_E_ADVISENOTSUPPORTED; }
    HRESULT DUnadvise(DWORD) override { return OLE_E_ADVISENOTSUPPORTED; } HRESULT EnumDAdvise(IEnumSTATDATA **) override { return OLE_E_ADVISENOTSUPPORTED; }
};
static std::string drag_holds(IDataObject *d) {
    FORMATETC f{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL}; STGMEDIUM m; std::string all;
    if (d->GetData(&f, &m) == S_OK) { all = files_of((HDROP)m.hGlobal); ReleaseStgMedium(&m); }
    f.cfFormat = CF_UNICODETEXT;
    if (all.empty() && d->GetData(&f, &m) == S_OK) {
        if (const wchar_t *w = (const wchar_t *)GlobalLock(m.hGlobal)) { int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr); std::string u(n > 0 ? n : 1, 0); WideCharToMultiByte(CP_UTF8, 0, w, -1, u.data(), n, nullptr, nullptr); u.resize(strlen(u.c_str())); if (!u.empty()) all = "\1" + u; GlobalUnlock(m.hGlobal); }
        ReleaseStgMedium(&m);
    }
    return all;
}
/* other programs' drags over a window of ours, one for each */
struct DropHere final : IDropTarget {
    std::atomic<ULONG> n{1}; uint32_t id; std::string what; explicit DropHere(uint32_t i) : id(i) {}
    HRESULT QueryInterface(REFIID i, void **o) override { if (i == IID_IUnknown || i == IID_IDropTarget) { *o = this; AddRef(); return S_OK; } *o = nullptr; return E_NOINTERFACE; }
    ULONG AddRef() override { return ++n; } ULONG Release() override { ULONG r = --n; if (!r) delete this; return r; }
    HRESULT say(const std::string *s, POINTL at, DWORD *e, bool drop) {
        Win *w = win_by_id(id); *e = what.empty() || !w || !w->hwnd ? DROPEFFECT_NONE : *e & DROPEFFECT_COPY ? DROPEFFECT_COPY : *e & DROPEFFECT_LINK; if (!*e) return S_OK;
        POINT p{at.x, at.y}; ScreenToClient(w->hwnd, &p); if (drop) dropped(w, what, p.x, p.y); else drag_over(w, s, p.x, p.y, false); return S_OK;
    }
    HRESULT DragEnter(IDataObject *d, DWORD, POINTL at, DWORD *e) override { what = drag_holds(d); return say(&what, at, e, false); }
    HRESULT DragOver(DWORD, POINTL at, DWORD *e) override { return say(nullptr, at, e, false); }
    HRESULT DragLeave() override { if (Win *w = win_by_id(id); w && !what.empty()) drag_over(w, nullptr, 0, 0, true); return S_OK; }
    HRESULT Drop(IDataObject *, DWORD, POINTL at, DWORD *e) override { return say(nullptr, at, e, true); }
};
struct DragJob { std::string files, text; int mask; };
/* on the UI thread, in a message of its own: DoDragDrop comes back when it is over */
static void drag_out_run(DragJob *j) {
    DragData *d = new DragData; d->f = {CF_UNICODETEXT, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
    if (!j->files.empty()) {
        d->f.cfFormat = CF_HDROP; DROPFILES h{}; h.pFiles = sizeof h; h.fWide = TRUE; d->bytes.assign((char *)&h, sizeof h); std::wstring all;
        for (size_t a = 0; a < j->files.size();) { size_t b = j->files.find('\n', a); if (b == std::string::npos) b = j->files.size(); if (b > a) { all += darwin_to_win(j->files.substr(a, b - a).c_str(), -1).c_str(); all += L'\0'; } a = b + 1; }
        all += L'\0'; d->bytes.append((char *)all.data(), all.size() * 2);
    } else { std::wstring w = wide(j->text.c_str()); w.resize(wcslen(w.c_str())); d->bytes.assign((char *)w.c_str(), (w.size() + 1) * 2); }
    HWND had = GetCapture(); DragSource s; DWORD did = 0, can = (j->mask & (DRAG_COPY | DRAG_GENERIC) ? DROPEFFECT_COPY : 0) | (j->mask & DRAG_MOVE ? DROPEFFECT_MOVE : 0) | (j->mask & DRAG_LINK ? DROPEFFECT_LINK : 0);
    HRESULT r = DoDragDrop(d, &s, can, &did); d->Release(); delete j;
    if (s.back && had && (GetAsyncKeyState(GetSystemMetrics(SM_SWAPBUTTON) ? VK_RBUTTON : VK_LBUTTON) & 0x8000)) SetCapture(had);
    drag_out_ended(s.back ? ~0u : r != DRAGDROP_S_DROP ? 0 : did & DROPEFFECT_MOVE ? DRAG_MOVE : did & DROPEFFECT_LINK ? DRAG_LINK : did & DROPEFFECT_COPY ? DRAG_COPY : 0);
}
static A mw_drag_out(int op, const char *files, const char *text, int mask) {
    if (op == 0) return over_own();
    if (op == 2) { g_drag_forget = true; return 1; }
    if (g_dragging_out.exchange(true)) return 0;
    g_drag_forget = false; PostMessageW(g_msgwnd, WM_APP + 1, 0, (LPARAM) new DragJob{files ? files : "", text ? text : "", mask}); return 1;
}
#else
/* the window under the pointer that says it takes drags, or is ours. The button stays SDL's (X grabs the pointer for the window it went down in),
 * so the pointer is asked for. */
static Window drag_under(Display *d, int *x, int *y, unsigned *keys, bool *own, int *version) {
    static Atom aware = XInternAtom(d, "XdndAware", False), proxy = XInternAtom(d, "XdndProxy", False), pid = XInternAtom(d, "_NET_WM_PID", False);
    auto get = [&](Window w, Atom p, Atom type, long *v) { Atom t; int f; unsigned long n, rest; unsigned char *s = nullptr; bool ok = XGetWindowProperty(d, w, p, 0, 1, False, type, &t, &f, &n, &rest, &s) == Success && n && f == 32; if (ok) *v = *(long *)s; if (s) XFree(s); return ok; };
    Window root = DefaultRootWindow(d), r, c, w = root; int wx, wy; *own = false; *version = 0;
    if (!XQueryPointer(d, root, &r, &c, x, y, &wx, &wy, keys)) return 0;
    for (long v; XTranslateCoordinates(d, root, w, *x, *y, &wx, &wy, &c) && c;) {
        w = c; if (get(w, pid, XA_CARDINAL, &v) && v == getpid()) { *own = true; return w; }
        if (get(w, aware, XA_ATOM, &v)) { *version = (int)(v < 5 ? v : 5); return w; }
        if (get(w, proxy, XA_WINDOW, &v)) { Window p = (Window)v; if (get(p, aware, XA_ATOM, &v)) { *version = (int)(v < 5 ? v : 5); return p; } }
    }
    return 0;
}
static void drag_out_run(std::string files, std::string text, int mask) {
    Display *d = XOpenDisplay(nullptr); if (!d) { drag_out_ended(0); return; }
    auto atom = [&](const char *n) { return XInternAtom(d, n, False); };
    const Atom enter = atom("XdndEnter"), position = atom("XdndPosition"), status = atom("XdndStatus"), leave = atom("XdndLeave"), drop = atom("XdndDrop"), finished = atom("XdndFinished"), selection = atom("XdndSelection"),
        copy = atom("XdndActionCopy"), move = atom("XdndActionMove"), link = atom("XdndActionLink"), targets = atom("TARGETS"), uris = atom("text/uri-list"), utf8 = atom("UTF8_STRING"), plain = atom("text/plain;charset=utf-8");
    std::string data = text; Atom types[3] = {plain, utf8, atom("text/plain")};
    if (!files.empty()) {
        data.clear(); types[0] = uris; types[1] = types[2] = None; static const char hex[] = "0123456789ABCDEF";
        for (size_t a = 0; a < files.size();) {
            size_t b = files.find('\n', a); if (b == std::string::npos) b = files.size();
            if (b > a) { data += "file://"; for (size_t i = a; i < b; i++) { unsigned char c = (unsigned char)files[i]; if (isalnum(c) || strchr("/-_.~", c)) data += (char)c; else { data += '%'; data += hex[c >> 4]; data += hex[c & 15]; } } data += "\r\n"; }
            a = b + 1;
        }
    }
    Window me = XCreateSimpleWindow(d, DefaultRootWindow(d), -10, -10, 1, 1, 0, 0, 0), over = 0; XSetSelectionOwner(d, selection, me, CurrentTime);
    auto send = [&](Window w, Atom type, long b, long c, long e, long f) { XEvent m{}; m.xclient.type = ClientMessage; m.xclient.display = d; m.xclient.window = w; m.xclient.message_type = type; m.xclient.format = 32;
        m.xclient.data.l[0] = (long)me; m.xclient.data.l[1] = b; m.xclient.data.l[2] = c; m.xclient.data.l[3] = e; m.xclient.data.l[4] = f; XSendEvent(d, w, False, 0, &m); };
    auto now = [] { return std::chrono::steady_clock::now(); }; auto asked = now(), dropped_at = asked;
    bool takes = false, waiting = false, dropping = false; Atom action = copy; uint32_t result = 0; int lx = -1, ly = -1;
    for (bool end = false; !end;) {
        while (XPending(d)) {
            XEvent e; XNextEvent(d, &e);
            if (e.type == SelectionRequest) {
                XSelectionRequestEvent &q = e.xselectionrequest; XEvent a{}; a.xselection.type = SelectionNotify; a.xselection.display = d; a.xselection.requestor = q.requestor; a.xselection.selection = q.selection; a.xselection.target = q.target; a.xselection.time = q.time;
                Atom p = q.property ? q.property : q.target; a.xselection.property = p;
                if (q.target == targets) { Atom all[4] = {targets, types[0], types[1], types[2]}; XChangeProperty(d, q.requestor, p, XA_ATOM, 32, PropModeReplace, (unsigned char *)all, types[1] ? 4 : 2); }
                else if (q.target && (q.target == types[0] || q.target == types[1] || q.target == types[2])) XChangeProperty(d, q.requestor, p, q.target, 8, PropModeReplace, (const unsigned char *)data.data(), (int)data.size());   /* ponytail: no INCR: up to what the X server takes at once */
                else a.xselection.property = None;
                XSendEvent(d, q.requestor, False, 0, &a);
            } else if (e.type == ClientMessage && e.xclient.message_type == status && (Window)e.xclient.data.l[0] == over) { waiting = false; takes = e.xclient.data.l[1] & 1; if (takes && e.xclient.data.l[4]) action = (Atom)e.xclient.data.l[4]; }
            else if (e.type == ClientMessage && e.xclient.message_type == finished && dropping) { end = true; Atom a = e.xclient.data.l[2] ? (Atom)e.xclient.data.l[2] : action; result = e.xclient.data.l[1] & 1 || !e.xclient.data.l[1] ? (a == move ? DRAG_MOVE : a == link ? DRAG_LINK : DRAG_COPY) : 0; }
        }
        if (dropping) { if (now() - dropped_at > std::chrono::seconds(5)) { result = action == move ? DRAG_MOVE : DRAG_COPY; break; } XFlush(d); SDL_Delay(5); continue; }   /* (some never say that they have done) */
        int x, y, version; unsigned keys = 0; bool own; Window w = drag_under(d, &x, &y, &keys, &own, &version);
        if (own || g_drag_forget) { if (over) send(over, leave, 0, 0, 0, 0); result = own && !g_drag_forget ? ~0u : 0; break; }
        if (w != over) { if (over) send(over, leave, 0, 0, 0, 0); over = w; takes = waiting = false; lx = -1; if (w) send(w, enter, (long)version << 24, (long)types[0], (long)types[1], (long)types[2]); }
        bool up = !(keys & Button1Mask);
        if (w && !up && (waiting ? now() - asked > std::chrono::seconds(1) : x != lx || y != ly)) {
            Atom want = (mask & DRAG_MOVE) && ((keys & ShiftMask) || !(mask & (DRAG_COPY | DRAG_GENERIC))) ? move : mask & (DRAG_COPY | DRAG_GENERIC) ? copy : link;
            send(w, position, 0, (long)x << 16 | y, CurrentTime, (long)want); action = want; waiting = true; asked = now(); lx = x; ly = y;
        }
        if (up) {
            if (w && waiting && now() - asked < std::chrono::milliseconds(500)) { XFlush(d); SDL_Delay(5); continue; }   /* what it says of the last place */
            if (!w || !takes) { if (w) send(w, leave, 0, 0, 0, 0); break; }
            send(w, drop, 0, CurrentTime, 0, 0); dropping = true; dropped_at = now();
        }
        XFlush(d); SDL_Delay(10);
    }
    XDestroyWindow(d, me); XCloseDisplay(d); drag_out_ended(result);
}
static A mw_drag_out(int op, const char *files, const char *text, int mask) {
    if (op == 2) { g_drag_forget = true; return 1; }
    if (op == 0) { static std::mutex m; std::lock_guard<std::mutex> l(m); static Display *d = XOpenDisplay(nullptr); int x, y, v; unsigned k; bool own = true; if (d) drag_under(d, &x, &y, &k, &own, &v); return own; }
    if (g_dragging_out.exchange(true)) return 0;
    g_drag_forget = false; std::thread(drag_out_run, std::string(files ? files : ""), std::string(text ? text : ""), mask).detach(); return 1;
}
#endif
