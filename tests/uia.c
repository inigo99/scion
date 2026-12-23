/* What a screen reader of Windows gets from the window of tests/appkit/access.m: finds it over UI Automation, prints its tree and tries
 * the patterns. Prints "UIA OK". Built with MinGW, run beside the app (Wine or Windows):
 *   scion.exe out/tests/access_x86_64 20 &   uia.exe
 * x86_64-w64-mingw32-gcc tests/uia.c -o uia.exe -lole32 -loleaut32 -luuid */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <ole2.h>
#include <uiautomation.h>
#include <stdio.h>
static int fails;
static void ok(int c, const char *what) { printf("%s %s\n", c ? "OK  " : "FAIL", what); fails += !c; }
static IUIAutomation *uia;
/* the element of that type and name (name 0: prints them all) */
static IUIAutomationElement *find(IUIAutomationElement *root, CONTROLTYPEID want, const wchar_t *name) {
    IUIAutomationCondition *any = 0; IUIAutomationElementArray *a = 0; int i, n = 0; IUIAutomationElement *out = 0;
    IUIAutomation_CreateTrueCondition(uia, &any); IUIAutomationElement_FindAll(root, TreeScope_Descendants, any, &a); if (a) IUIAutomationElementArray_get_Length(a, &n);
    for (i = 0; i < n && !out; i++) {
        IUIAutomationElement *e = 0; BSTR s = 0; CONTROLTYPEID t = 0; IUIAutomationElementArray_GetElement(a, i, &e); if (!e) continue;
        IUIAutomationElement_get_CurrentName(e, &s); IUIAutomationElement_get_CurrentControlType(e, &t);
        if (!name) printf("  %ld \"%ls\"\n", (long)t, s ? s : L""); else if (t == want && s && !wcscmp(s, name)) out = e;
        SysFreeString(s);
    }
    return out;
}
int main(void) {
    HWND h = 0; IUIAutomationElement *root = 0, *e; IUnknown *p = 0; int i;
    for (i = 0; i < 100 && !h; i++) { h = FindWindowW(L"scion-window", L"Controls"); Sleep(200); }
    ok(h != 0, "the window"); if (!h) return 1;
    CoInitializeEx(0, COINIT_MULTITHREADED);
    if (FAILED(CoCreateInstance(&CLSID_CUIAutomation, 0, CLSCTX_INPROC_SERVER, &IID_IUIAutomation, (void **)&uia))) { printf("SKIP no UI Automation\n"); return 77; }
    for (i = 0; i < 20; i++) { root = 0; IUIAutomation_ElementFromHandle(uia, h, &root); if (root && find(root, UIA_ButtonControlTypeId, L"Press")) break; Sleep(200); }
    ok(root != 0, "its element"); if (!root) return 1;
    find(root, 0, 0);
    ok((e = find(root, UIA_TextControlTypeId, L"A label")) != 0, "a label"); ok(find(root, UIA_ListItemControlTypeId, L"row 1") != 0, "a row"); ok(find(root, UIA_SliderControlTypeId, L"Volume") != 0, "a slider");
    e = find(root, UIA_ButtonControlTypeId, L"Press"); ok(e != 0, "a button");
    if (e) { RECT r = {0}, w; IUIAutomationElement_get_CurrentBoundingRectangle(e, &r); GetWindowRect(h, &w); ok(r.right - r.left > 20 && r.left >= w.left && r.right <= w.right, "where it is");
             IUIAutomationElement_GetCurrentPattern(e, UIA_InvokePatternId, &p); if (!p && GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "wine_get_version")) { printf("SKIP the patterns: this Wine has none for clients\n"); goto end; } if (p) { IUIAutomationInvokePattern *v = 0; IUnknown_QueryInterface(p, &IID_IUIAutomationInvokePattern, (void **)&v); if (v) IUIAutomationInvokePattern_Invoke(v); Sleep(600); }
             ok(p && find(root, UIA_TextControlTypeId, L"pressed 1") != 0, "pressing it"); }
    e = find(root, UIA_EditControlTypeId, L"Your name"); p = 0; if (e) IUIAutomationElement_GetCurrentPattern(e, UIA_ValuePatternId, &p); ok(p != 0, "an edit's value");
    if (p) { IUIAutomationValuePattern *v = 0; BSTR s = SysAllocString(L"\u00cd\u00f1igo"), g = 0; IUnknown_QueryInterface(p, &IID_IUIAutomationValuePattern, (void **)&v); if (v) { IUIAutomationValuePattern_SetValue(v, s); Sleep(600); IUIAutomationValuePattern_get_CurrentValue(v, &g); } ok(g && !wcscmp(g, s), "setting it"); }
end:
    printf(fails ? "UIA FAIL %d\n" : "UIA OK\n", fails); return fails != 0;
}
