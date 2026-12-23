/* uia.cpp — UI Automation, which Narrator, NVDA and the other assistive programs of Windows read. Each window's tree comes from the
 * guest (ax.h); here it is a provider for the window and one for each thing in it. Nothing is asked of the guest until Windows
 * asks a window for its provider (WM_GETOBJECT).
 * ponytail: no TextPattern: an edit's text is read whole (its value), not by character */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <ole2.h>
#define INITGUID
#include <initguid.h>
#include <uiautomationcore.h>
#include <uiautomationcoreapi.h>
#include <atomic>
#include <mutex>
#include "uibridge.h"
#include "ax.h"
#include "uia.h"

/* the ids of <uiautomationclient.h>, which MinGW cannot compile as C++ */
enum : int {
    UIA_AutomationFocusChangedEventId = 20005, UIA_AutomationIdPropertyId = 30011, UIA_ButtonControlTypeId = 50000, UIA_CheckBoxControlTypeId = 50002,
    UIA_ComboBoxControlTypeId = 50003, UIA_ControlTypePropertyId = 30003, UIA_CustomControlTypeId = 50025, UIA_DocumentControlTypeId = 50030,
    UIA_EditControlTypeId = 50004, UIA_FrameworkIdPropertyId = 30024, UIA_GroupControlTypeId = 50026, UIA_HasKeyboardFocusPropertyId = 30008,
    UIA_HeadingLevelPropertyId = 30173, UIA_HelpTextPropertyId = 30013, UIA_HyperlinkControlTypeId = 50005, UIA_ImageControlTypeId = 50006,
    UIA_InvokePatternId = 10000, UIA_IsContentElementPropertyId = 30017, UIA_IsControlElementPropertyId = 30016, UIA_IsEnabledPropertyId = 30010,
    UIA_IsKeyboardFocusablePropertyId = 30009, UIA_IsPasswordPropertyId = 30019, UIA_ListControlTypeId = 50008, UIA_ListItemControlTypeId = 50007,
    UIA_NamePropertyId = 30005, UIA_ProgressBarControlTypeId = 50012, UIA_ProviderDescriptionPropertyId = 30107, UIA_RadioButtonControlTypeId = 50013,
    UIA_RangeValuePatternId = 10003, UIA_RangeValueValuePropertyId = 30047, UIA_SelectionItemPatternId = 10010,
    UIA_SelectionItem_ElementSelectedEventId = 20012, UIA_SliderControlTypeId = 50015, UIA_TextControlTypeId = 50020, UIA_TogglePatternId = 10015,
    UIA_ToggleToggleStatePropertyId = 30086, UIA_ValuePatternId = 10002, UIA_ValueValuePropertyId = 30045,
};
static std::mutex g_mu;
struct Shown { AxTree t; HWND hwnd = nullptr; };
static std::map<uint32_t, Shown> g_shown;   /* window id -> what it shows */
static bool g_asked;

static std::wstring wide(const std::string &s) { int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0); std::wstring w((size_t)n, 0); MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n); return w; }
static std::string narrow(const wchar_t *w) { int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr); std::string s((size_t)(n > 0 ? n - 1 : 0), 0); if (n > 1) WideCharToMultiByte(CP_UTF8, 0, w, -1, s.data(), n, nullptr, nullptr); return s; }
static BSTR bstr(const std::string &s) { return SysAllocString(wide(s).c_str()); }
/* uiautomationcore.dll, by hand: MinGW has no import library for it */
template <class T> static T core(const char *name) { static HMODULE m = LoadLibraryW(L"uiautomationcore.dll"); return m ? (T)(void *)GetProcAddress(m, name) : nullptr; }
#define CORE(name) static const auto name##_ = core<decltype(&name)>(#name)

/* node 0: the window itself */
class Provider final : public IRawElementProviderSimple, public IRawElementProviderFragment, public IRawElementProviderFragmentRoot, public IInvokeProvider,
                       public IToggleProvider, public IValueProvider, public IRangeValueProvider, public ISelectionItemProvider {
    std::atomic<ULONG> refs{1}; const uint32_t win; const uint64_t id;
    /* a copy of what it is now, and of its tree's shape; false when it is gone */
    bool now(AxNode *n, HWND *h = nullptr) const {
        std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i == g_shown.end()) return false;
        if (h) *h = i->second.hwnd;
        if (!id) return true;
        const AxNode *x = i->second.t.find(id); if (x && n) *n = *x; return x != nullptr;
    }
    HRESULT ask(uint32_t what, const std::string *text = nullptr) { AxNode n; if (!now(&n) || !id) return UIA_E_ELEMENTNOTAVAILABLE; if (n.flags & UI_AXF_DISABLED) return UIA_E_ELEMENTNOTENABLED; mw_ax_request(win, what, id, text); return S_OK; }
public:
    Provider(uint32_t w, uint64_t n) : win(w), id(n) {}
    virtual ~Provider() {}
    IFACEMETHODIMP QueryInterface(REFIID r, void **o) override {
        if (r == IID_IUnknown || r == IID_IRawElementProviderSimple) *o = static_cast<IRawElementProviderSimple *>(this);
        else if (r == IID_IRawElementProviderFragment) *o = static_cast<IRawElementProviderFragment *>(this);
        else if (r == IID_IRawElementProviderFragmentRoot && !id) *o = static_cast<IRawElementProviderFragmentRoot *>(this);
        else if (r == IID_IInvokeProvider) *o = static_cast<IInvokeProvider *>(this);
        else if (r == IID_IToggleProvider) *o = static_cast<IToggleProvider *>(this);
        else if (r == IID_IValueProvider) *o = static_cast<IValueProvider *>(this);
        else if (r == IID_IRangeValueProvider) *o = static_cast<IRangeValueProvider *>(this);
        else if (r == IID_ISelectionItemProvider) *o = static_cast<ISelectionItemProvider *>(this);
        else { *o = nullptr; return E_NOINTERFACE; }
        AddRef(); return S_OK;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return ++refs; }
    IFACEMETHODIMP_(ULONG) Release() override { ULONG n = --refs; if (!n) delete this; return n; }
    /* IRawElementProviderSimple */
    IFACEMETHODIMP get_ProviderOptions(ProviderOptions *o) override { *o = ProviderOptions_ServerSideProvider; return S_OK; }
    IFACEMETHODIMP GetPatternProvider(PATTERNID p, IUnknown **o) override {
        *o = nullptr; AxNode n; if (!id) return S_OK; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE;
        bool toggles = n.role == UI_AXR_CHECK || n.role == UI_AXR_SWITCH, picks = n.role == UI_AXR_ROW || n.role == UI_AXR_RADIO;
        if ((p == UIA_InvokePatternId && (n.flags & UI_AXF_PRESS) && !toggles && !picks) || (p == UIA_TogglePatternId && toggles) || (p == UIA_SelectionItemPatternId && picks)
            || (p == UIA_ValuePatternId && (n.role == UI_AXR_EDIT || n.role == UI_AXR_POPUP)) || (p == UIA_RangeValuePatternId && (n.role == UI_AXR_SLIDER || (n.role == UI_AXR_PROGRESS && !n.value.empty())))) {
            *o = p == UIA_InvokePatternId ? (IUnknown *)static_cast<IInvokeProvider *>(this) : p == UIA_TogglePatternId ? (IUnknown *)static_cast<IToggleProvider *>(this) : p == UIA_SelectionItemPatternId ? (IUnknown *)static_cast<ISelectionItemProvider *>(this)
               : p == UIA_ValuePatternId ? (IUnknown *)static_cast<IValueProvider *>(this) : (IUnknown *)static_cast<IRangeValueProvider *>(this);
            AddRef();
        }
        return S_OK;
    }
    IFACEMETHODIMP GetPropertyValue(PROPERTYID p, VARIANT *v) override {
        VariantInit(v); AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE;
        auto yes = [&](bool b) { v->vt = VT_BOOL; v->boolVal = b ? VARIANT_TRUE : VARIANT_FALSE; }; auto str = [&](const std::string &s) { if (!s.empty()) { v->vt = VT_BSTR; v->bstrVal = bstr(s); } };
        if (!id) { if (p == UIA_ProviderDescriptionPropertyId) str("Scion"); return S_OK; }   /* the rest, from the window itself (the host provider) */
        switch (p) {
        case UIA_ControlTypePropertyId: {
            static const int type[] = {UIA_GroupControlTypeId, UIA_TextControlTypeId, UIA_ButtonControlTypeId, UIA_CheckBoxControlTypeId, UIA_RadioButtonControlTypeId, UIA_EditControlTypeId, UIA_SliderControlTypeId, UIA_ProgressBarControlTypeId,
                                       UIA_ImageControlTypeId, UIA_ComboBoxControlTypeId, UIA_ListControlTypeId, UIA_ListItemControlTypeId, UIA_ButtonControlTypeId, UIA_HyperlinkControlTypeId, UIA_TextControlTypeId};
            v->vt = VT_I4; v->lVal = n.role >= 0 && n.role < (int)(sizeof type / sizeof *type) ? type[n.role] : UIA_CustomControlTypeId; if (n.role == UI_AXR_EDIT && n.flags & UI_AXF_LINES) v->lVal = UIA_DocumentControlTypeId; break; }
        case UIA_NamePropertyId: str(n.name); break;
        case UIA_HelpTextPropertyId: str(n.help); break;
        case UIA_AutomationIdPropertyId: str(std::to_string(id)); break;
        case UIA_IsEnabledPropertyId: yes(!(n.flags & UI_AXF_DISABLED)); break;
        case UIA_IsKeyboardFocusablePropertyId: yes(n.flags & UI_AXF_FOCUSABLE); break;
        case UIA_HasKeyboardFocusPropertyId: yes(n.flags & UI_AXF_FOCUSED); break;
        case UIA_IsPasswordPropertyId: yes(n.flags & UI_AXF_SECRET); break;
        case UIA_IsControlElementPropertyId: case UIA_IsContentElementPropertyId: yes(n.role != UI_AXR_GROUP || !n.name.empty()); break;
        case UIA_HeadingLevelPropertyId: if (n.role == UI_AXR_HEADING) { v->vt = VT_I4; v->lVal = 80051;   /* heading 1 */ } break;
        case UIA_FrameworkIdPropertyId: str("Scion"); break;
        }
        return S_OK;
    }
    IFACEMETHODIMP get_HostRawElementProvider(IRawElementProviderSimple **o) override {
        *o = nullptr; HWND h = nullptr; if (id) return S_OK; if (!now(nullptr, &h)) return UIA_E_ELEMENTNOTAVAILABLE;
        CORE(UiaHostProviderFromHwnd); return UiaHostProviderFromHwnd_ ? UiaHostProviderFromHwnd_(h, o) : E_FAIL;
    }
    /* IRawElementProviderFragment */
    IFACEMETHODIMP Navigate(NavigateDirection d, IRawElementProviderFragment **o) override {
        *o = nullptr; std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i == g_shown.end()) return UIA_E_ELEMENTNOTAVAILABLE;
        const AxTree &t = i->second.t; int me = -1; if (id) { auto k = t.at.find(id); if (k == t.at.end()) return UIA_E_ELEMENTNOTAVAILABLE; me = k->second; }
        const std::vector<int> &kids = t.kids(me); int to = -2;
        if (d == NavigateDirection_FirstChild) { if (!kids.empty()) to = kids.front(); }
        else if (d == NavigateDirection_LastChild) { if (!kids.empty()) to = kids.back(); }
        else if (id) {
            const AxNode &n = t.n[(size_t)me]; const std::vector<int> &sib = t.kids(n.parent); int k = n.index + (d == NavigateDirection_NextSibling ? 1 : -1);
            if (d == NavigateDirection_Parent) to = n.parent; else if (k >= 0 && k < (int)sib.size()) to = sib[(size_t)k];
        }
        if (to > -2) *o = new Provider(win, to < 0 ? 0 : t.n[(size_t)to].id);
        return S_OK;
    }
    IFACEMETHODIMP GetRuntimeId(SAFEARRAY **o) override {
        *o = nullptr; if (!id) return S_OK;
        int v[4] = {UiaAppendRuntimeId, (int)win, (int)(uint32_t)(id >> 32), (int)(uint32_t)id}; SAFEARRAY *a = SafeArrayCreateVector(VT_I4, 0, 4); if (!a) return E_OUTOFMEMORY;
        for (LONG i = 0; i < 4; i++) SafeArrayPutElement(a, &i, &v[i]);
        *o = a; return S_OK;
    }
    IFACEMETHODIMP get_BoundingRectangle(UiaRect *o) override {
        *o = {}; AxNode n; HWND h; if (!now(&n, &h)) return UIA_E_ELEMENTNOTAVAILABLE; if (!id) return S_OK;
        POINT p{n.x, n.y}; ClientToScreen(h, &p); *o = {(double)p.x, (double)p.y, (double)n.w, (double)n.h}; return S_OK;
    }
    IFACEMETHODIMP GetEmbeddedFragmentRoots(SAFEARRAY **o) override { *o = nullptr; return S_OK; }
    IFACEMETHODIMP SetFocus() override { return id ? ask(UI_AX_FOCUS) : S_OK; }
    IFACEMETHODIMP get_FragmentRoot(IRawElementProviderFragmentRoot **o) override { *o = new Provider(win, 0); return S_OK; }
    /* IRawElementProviderFragmentRoot */
    IFACEMETHODIMP ElementProviderFromPoint(double x, double y, IRawElementProviderFragment **o) override {   /* the smallest thing there */
        *o = nullptr; std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i == g_shown.end()) return UIA_E_ELEMENTNOTAVAILABLE;
        POINT p{(LONG)x, (LONG)y}; ScreenToClient(i->second.hwnd, &p); uint64_t best = 0; long area = -1;
        for (auto &n : i->second.t.n) if (p.x >= n.x && p.y >= n.y && p.x < n.x + n.w && p.y < n.y + n.h && (area < 0 || (long)n.w * n.h <= area)) { area = (long)n.w * n.h; best = n.id; }
        *o = new Provider(win, best); return S_OK;
    }
    IFACEMETHODIMP GetFocus(IRawElementProviderFragment **o) override {
        *o = nullptr; std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i == g_shown.end()) return UIA_E_ELEMENTNOTAVAILABLE;
        const AxTree &t = i->second.t; if (t.focus >= 0) *o = new Provider(win, t.n[(size_t)t.focus].id);
        return S_OK;
    }
    /* the patterns */
    IFACEMETHODIMP Invoke() override { return ask(UI_AX_PRESS); }
    IFACEMETHODIMP Toggle() override { return ask(UI_AX_PRESS); }
    IFACEMETHODIMP get_ToggleState(ToggleState *s) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *s = n.flags & UI_AXF_MIXED ? ToggleState_Indeterminate : n.flags & UI_AXF_ON ? ToggleState_On : ToggleState_Off; return S_OK; }
    IFACEMETHODIMP SetValue(LPCWSTR s) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; if (n.role != UI_AXR_EDIT || n.flags & UI_AXF_READONLY) return UIA_E_INVALIDOPERATION; std::string t = narrow(s ? s : L""); return ask(UI_AX_SET, &t); }
    IFACEMETHODIMP get_Value(BSTR *s) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *s = bstr(n.value); return S_OK; }
    IFACEMETHODIMP get_IsReadOnly(WINBOOL *b) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *b = (n.role != UI_AXR_EDIT && n.role != UI_AXR_SLIDER) || n.flags & (UI_AXF_READONLY | UI_AXF_DISABLED); return S_OK; }
    IFACEMETHODIMP SetValue(double d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; if (n.role != UI_AXR_SLIDER) return UIA_E_INVALIDOPERATION; std::string t = std::to_string(d); return ask(UI_AX_SET, &t); }
    IFACEMETHODIMP get_Value(double *d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *d = atof(n.value.c_str()); return S_OK; }
    IFACEMETHODIMP get_Maximum(double *d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *d = n.hi; return S_OK; }
    IFACEMETHODIMP get_Minimum(double *d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *d = n.lo; return S_OK; }
    IFACEMETHODIMP get_LargeChange(double *d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *d = (n.hi - n.lo) / 10; return S_OK; }
    IFACEMETHODIMP get_SmallChange(double *d) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *d = (n.hi - n.lo) / 100; return S_OK; }
    IFACEMETHODIMP Select() override { return ask(UI_AX_PRESS); }
    IFACEMETHODIMP AddToSelection() override { return UIA_E_INVALIDOPERATION; }
    IFACEMETHODIMP RemoveFromSelection() override { return UIA_E_INVALIDOPERATION; }
    IFACEMETHODIMP get_IsSelected(WINBOOL *b) override { AxNode n; if (!now(&n)) return UIA_E_ELEMENTNOTAVAILABLE; *b = (n.flags & (UI_AXF_SELECTED | UI_AXF_ON)) != 0; return S_OK; }
    IFACEMETHODIMP get_SelectionContainer(IRawElementProviderSimple **o) override {
        *o = nullptr; std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i == g_shown.end()) return UIA_E_ELEMENTNOTAVAILABLE;
        const AxNode *n = i->second.t.find(id); if (n && n->parent >= 0) *o = new Provider(win, i->second.t.n[(size_t)n->parent].id); return S_OK;
    }
};

bool mw_uia_object(uint32_t win, HWND h, WPARAM wp, LPARAM lp, LRESULT *r) {   /* WM_GETOBJECT */
    if ((DWORD)lp != (DWORD)UiaRootObjectId) return false;
    CORE(UiaReturnRawElementProvider); if (!UiaReturnRawElementProvider_) return false;
    bool first; { std::lock_guard<std::mutex> l(g_mu); g_shown[win].hwnd = h; first = !g_asked; g_asked = true; }
    if (first) mw_ax_request(0, UI_AX_WANT, 0, nullptr);
    Provider *p = new Provider(win, 0); *r = UiaReturnRawElementProvider_(h, wp, lp, p); p->Release(); return true;
}
static void raise(uint32_t win, uint64_t id, EVENTID e) { CORE(UiaRaiseAutomationEvent); if (!UiaRaiseAutomationEvent_) return; Provider *p = new Provider(win, id); UiaRaiseAutomationEvent_(p, e); p->Release(); }
static void raise(uint32_t win, uint64_t id, PROPERTYID k, VARIANT was, VARIANT now) { CORE(UiaRaiseAutomationPropertyChangedEvent); if (UiaRaiseAutomationPropertyChangedEvent_) { Provider *p = new Provider(win, id); UiaRaiseAutomationPropertyChangedEvent_(p, k, was, now); p->Release(); } VariantClear(&was); VariantClear(&now); }
static VARIANT str(const std::string &s) { VARIANT v; VariantInit(&v); v.vt = VT_BSTR; v.bstrVal = bstr(s); return v; }
static VARIANT num(long n) { VARIANT v; VariantInit(&v); v.vt = VT_I4; v.lVal = n; return v; }
static VARIANT real(const std::string &s) { VARIANT v; VariantInit(&v); v.vt = VT_R8; v.dblVal = atof(s.c_str()); return v; }
static VARIANT yes(bool b) { VARIANT v; VariantInit(&v); v.vt = VT_BOOL; v.boolVal = b ? VARIANT_TRUE : VARIANT_FALSE; return v; }

void mw_uia_tree(uint32_t win, HWND h, const std::string &text) {
    AxTree t = ax_parse(text), old; { std::lock_guard<std::mutex> l(g_mu); auto &s = g_shown[win]; s.hwnd = h; old = s.t; s.t = t; }
    static const auto listening = core<BOOL(WINAPI *)()>("UiaClientsAreListening"); if (!listening || !listening()) return;
    bool shape = old.n.size() != t.n.size(); for (size_t i = 0; i < t.n.size() && !shape; i++) shape = t.n[i].id != old.n[i].id;
    if (shape) { CORE(UiaRaiseStructureChangedEvent); if (UiaRaiseStructureChangedEvent_) { Provider *p = new Provider(win, 0); int none[1] = {0}; UiaRaiseStructureChangedEvent_(p, StructureChangeType_ChildrenInvalidated, none, 0); p->Release(); } }
    for (auto &n : t.n) {
        const AxNode *o = old.find(n.id); if (!o) continue;
        if (o->name != n.name) raise(win, n.id, UIA_NamePropertyId, str(o->name), str(n.name));
        if (o->value != n.value) { if (n.role == UI_AXR_SLIDER || n.role == UI_AXR_PROGRESS) raise(win, n.id, UIA_RangeValueValuePropertyId, real(o->value), real(n.value)); else raise(win, n.id, UIA_ValueValuePropertyId, str(o->value), str(n.value)); }
        uint32_t d = o->flags ^ n.flags;
        if (d & (UI_AXF_ON | UI_AXF_MIXED) && (n.role == UI_AXR_CHECK || n.role == UI_AXR_SWITCH)) raise(win, n.id, UIA_ToggleToggleStatePropertyId, num(!!(o->flags & UI_AXF_ON)), num(!!(n.flags & UI_AXF_ON)));
        if (d & (UI_AXF_SELECTED | UI_AXF_ON) && (n.role == UI_AXR_ROW || n.role == UI_AXR_RADIO) && n.flags & (UI_AXF_SELECTED | UI_AXF_ON)) raise(win, n.id, UIA_SelectionItem_ElementSelectedEventId);
        if (d & UI_AXF_DISABLED) raise(win, n.id, UIA_IsEnabledPropertyId, yes(!(o->flags & UI_AXF_DISABLED)), yes(!(n.flags & UI_AXF_DISABLED)));
    }
    uint64_t was = old.focus < 0 ? 0 : old.n[(size_t)old.focus].id, now = t.focus < 0 ? 0 : t.n[(size_t)t.focus].id;
    if (now && was != now) raise(win, now, UIA_AutomationFocusChangedEventId);
}
void mw_uia_closed(uint32_t win, HWND h) {
    { std::lock_guard<std::mutex> l(g_mu); if (!g_shown.erase(win)) return; }
    CORE(UiaReturnRawElementProvider); if (UiaReturnRawElementProvider_) UiaReturnRawElementProvider_(h, 0, 0, nullptr);   /* its providers are let go */
}
void mw_uia_focus(uint32_t win) {   /* the window got the keyboard */
    uint64_t id = 0; { std::lock_guard<std::mutex> l(g_mu); auto i = g_shown.find(win); if (i != g_shown.end() && i->second.t.focus >= 0) id = i->second.t.n[(size_t)i->second.t.focus].id; }
    if (id) raise(win, id, UIA_AutomationFocusChangedEventId);
}
void mw_uia_say(const std::string &s) {   /* Windows 10 1709 */
    uint32_t win = 0; { std::lock_guard<std::mutex> l(g_mu); if (!g_shown.empty()) win = g_shown.begin()->first; }
    typedef HRESULT(WINAPI * notify_t)(IRawElementProviderSimple *, int, int, BSTR, BSTR); static const auto f = core<notify_t>("UiaRaiseNotificationEvent"); if (!win || !f) return;
    Provider *p = new Provider(win, 0); BSTR a = bstr(s), b = bstr("scion"); f(p, 4 /* other */, 2 /* all */, a, b); SysFreeString(a); SysFreeString(b); p->Release();
}
