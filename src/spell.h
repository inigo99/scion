/* spell.h — the system's spelling dictionaries (UI_SPELL; NSSpellChecker in src/appkit/spell.m): Windows' own checker, with the languages
 * installed there, and on Linux enchant, which has the dictionaries of hunspell and others. A word at a time; what is a word is AppKit's. */
#pragma once
#ifdef _WIN32
#include <spellcheck.h>
struct SpellCom { ISpellCheckerFactory *f = nullptr; std::map<std::string, ISpellChecker *> by;   /* one for each thread, as COM has it */
    SpellCom() {
        static const GUID cls = {0x7AB36653, 0x1796, 0x484B, {0xBD, 0xFA, 0xE7, 0x4F, 0x1D, 0xB7, 0xC1, 0xDC}}, iid = {0x8E018A9D, 0x2415, 0x4677, {0xBF, 0x08, 0x79, 0x4E, 0xA6, 0x1F, 0x94, 0xBB}};
        CoInitializeEx(nullptr, COINIT_MULTITHREADED); if (FAILED(CoCreateInstance(cls, nullptr, CLSCTX_INPROC_SERVER, iid, (void **)&f))) f = nullptr;
    }
};
static std::string narrow(const wchar_t *w) { int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, nullptr, 0, nullptr, nullptr); std::string s(n > 0 ? n - 1 : 0, 0); if (n > 1) WideCharToMultiByte(CP_UTF8, 0, w, -1, s.data(), n, nullptr, nullptr); return s; }
static std::string spell_lines(IEnumString *e) { std::string r; LPOLESTR s = nullptr; while (e && e->Next(1, &s, nullptr) == S_OK) { r += narrow(s) + "\n"; CoTaskMemFree(s); } if (e) e->Release(); return r; }
static A spell(int op, const char *lang, const char *word, char *out, A cap) {
    static thread_local SpellCom c; if (!c.f) return -1; std::string r; IEnumString *e = nullptr;
    if (op == UI_SPELL_LANGUAGES) r = SUCCEEDED(c.f->get_SupportedLanguages(&e)) ? spell_lines(e) : "";
    else {
        auto it = c.by.find(lang); if (it == c.by.end()) { ISpellChecker *k = nullptr; if (FAILED(c.f->CreateSpellChecker(wide(lang).c_str(), &k))) k = nullptr; it = c.by.emplace(lang, k).first; }
        ISpellChecker *k = it->second; if (!k) return -1; std::wstring w = wide(word);
        if (op == UI_SPELL_CHECK) { IEnumSpellingError *errs = nullptr; ISpellingError *x = nullptr; if (FAILED(k->Check(w.c_str(), &errs))) return -1; bool wrong = errs->Next(&x) == S_OK; if (x) x->Release(); errs->Release(); return !wrong; }
        r = SUCCEEDED(k->Suggest(w.c_str(), &e)) ? spell_lines(e) : "";
    }
#else
#include <dlfcn.h>
static A spell(int op, const char *lang, const char *word, char *out, A cap) {
    static std::mutex mu; std::lock_guard<std::mutex> l(mu); static void *broker = nullptr; static bool tried = false; static std::map<std::string, void *> by;
    static void *(*request)(void *, const char *); static int (*check)(void *, const char *, ssize_t); static char **(*suggest)(void *, const char *, ssize_t, size_t *); static void (*give_back)(void *, char **);
    static void (*list)(void *, void (*)(const char *, const char *, const char *, const char *, void *), void *);
    if (!tried) {
        tried = true; void *so = dlopen("libenchant-2.so.2", RTLD_NOW); if (!so) so = dlopen("libenchant.so.1", RTLD_NOW); if (!so) return -1;
        auto init = (void *(*)())dlsym(so, "enchant_broker_init"); request = (decltype(request))dlsym(so, "enchant_broker_request_dict"); check = (decltype(check))dlsym(so, "enchant_dict_check");
        suggest = (decltype(suggest))dlsym(so, "enchant_dict_suggest"); give_back = (decltype(give_back))dlsym(so, "enchant_dict_free_string_list"); list = (decltype(list))dlsym(so, "enchant_broker_list_dicts");
        if (init && request && check && suggest && give_back && list) broker = init();
    }
    if (!broker) return -1; std::string r;
    if (op == UI_SPELL_LANGUAGES) list(broker, [](const char *t, const char *, const char *, const char *, void *u) { *(std::string *)u += std::string(t) + "\n"; }, &r);
    else {
        auto it = by.find(lang); if (it == by.end()) it = by.emplace(lang, request(broker, lang)).first; if (!it->second) return -1;
        if (op == UI_SPELL_CHECK) return check(it->second, word, (ssize_t)strlen(word)) <= 0;
        size_t n = 0; char **g = suggest(it->second, word, (ssize_t)strlen(word), &n); for (size_t i = 0; g && i < n; i++) r += std::string(g[i]) + "\n"; if (g) give_back(it->second, g);
    }
#endif
    size_t n = r.size(); if (out && cap > 0) { size_t k = n < (size_t)cap - 1 ? n : (size_t)cap - 1; memcpy(out, r.data(), k); out[k] = 0; } return (A)n;
}
