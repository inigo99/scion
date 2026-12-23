/* ax.h — what the guest tells a screen reader of a window (UI_AX, uibridge.h), read into a tree. ui.cpp's uia.cpp and
 * ui_linux.cpp's atspi.inc publish it. */
#pragma once
#include <cstdint>
#include <cstdlib>
#include <map>
#include <string>
#include <vector>

struct AxNode {
    uint64_t id = 0; int role = 0; uint32_t flags = 0; int x = 0, y = 0, w = 0, h = 0; std::string name, value, help; double lo = 0, hi = 0; size_t caret = 0, sel = 0;
    int parent = -1, index = 0; std::vector<int> kids;
};
struct AxTree {
    std::string app, title; std::vector<AxNode> n; std::vector<int> top; std::map<uint64_t, int> at; int focus = -1;
    const AxNode *find(uint64_t id) const { auto i = at.find(id); return i == at.end() ? nullptr : &n[(size_t)i->second]; }
    const std::vector<int> &kids(int i) const { return i < 0 ? top : n[(size_t)i].kids; }
};
inline AxTree ax_parse(const std::string &s) {
    AxTree t; std::vector<int> open;   /* the last node of each level */
    size_t p = 0; bool first = true;
    while (p < s.size()) {
        size_t e = s.find('\n', p); if (e == std::string::npos) e = s.size();
        std::vector<std::string> f; for (size_t a = p; a <= e;) { size_t b = s.find('\x1f', a); if (b == std::string::npos || b > e) b = e; f.push_back(s.substr(a, b - a)); a = b + 1; }
        p = e + 1;
        for (auto &x : f) for (char &c : x) if (c == '\x1e') c = '\n';
        if (first) { first = false; if (f.size() > 1) { t.app = f[0]; t.title = f[1]; } continue; }
        if (f.size() < 15) continue;
        AxNode n; auto num = [&](size_t i) { return atoi(f[i].c_str()); };
        n.id = strtoull(f[0].c_str(), nullptr, 10); n.role = num(2); n.flags = (uint32_t)num(3); n.x = num(4); n.y = num(5); n.w = num(6); n.h = num(7);
        n.name = f[8]; n.value = f[9]; n.help = f[10]; n.lo = atof(f[11].c_str()); n.hi = atof(f[12].c_str()); n.caret = strtoul(f[13].c_str(), nullptr, 10); n.sel = strtoul(f[14].c_str(), nullptr, 10);
        size_t level = (size_t)(num(1) < 0 ? 0 : num(1)); if (level > open.size()) level = open.size();
        int me = (int)t.n.size(); n.parent = level ? open[level - 1] : -1; open.resize(level); open.push_back(me);
        std::vector<int> &sib = n.parent < 0 ? t.top : t.n[(size_t)n.parent].kids; n.index = (int)sib.size(); sib.push_back(me);
        if (n.flags & 2 /* UI_AXF_FOCUSED */) t.focus = me;   /* the deepest */
        t.at[n.id] = me; t.n.push_back(n);
    }
    return t;
}
