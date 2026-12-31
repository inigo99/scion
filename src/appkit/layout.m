/* layout.m — Auto Layout: the active constraints of a view subtree, solved with the simplex method as AppKit does
 * (Cassowary: Badros, Borning and Stuckey, 2001; the public paper is all this follows).
 * Variables: the edges (left, right, top, bottom) of every view in the subtree that does not translate its autoresizing
 * mask into constraints and of every layout guide, in the root view's coordinates with y
 * growing downwards whatever the views' flipping (as in Auto Layout: top + 20 is 20 points lower). Every other view a
 * constraint mentions is a constant (its current frame).
 * Required constraints hold (one that contradicts the ones before it is left out); the others are met as far as those let
 * them, a higher priority before all the lower ones together. Intrinsic sizes add hugging (<=) and compression (>=); a stack
 * or grid view adds what keeps its views in line; last of all, each edge would rather stay where it was.
 * Four passes at most: a wrapping label's height depends on the width the first pass gave it.
 * ponytail: solved from scratch each time; AppKit keeps the tableau and only applies what changed. */
#import "internal.h"
#include <stdlib.h>
#include <string.h>

/* ---- the solver: rows "basic = k + sum c[i] * sym[i]"; symbols below nx are the unrestricted variables */
enum { LEVELS = 24 };                   /* distinct priorities below required (more share the last) */
enum { EXTERNAL, SLACK, DUMMY };        /* a dummy marks a required equality and never becomes basic by choice */
typedef struct { int sym; double c; } Cell;
typedef struct { Cell *cell; int n, cap; double k; int basic; } Row;
typedef struct {
    int nx, nsym, capsym, nrow, caprow;
    unsigned char *kind; int *rowOf;    /* rowOf[sym]: the row it is basic in, or -1 */
    double (*cost)[LEVELS];             /* the objective: cost[sym][level], highest priority first */
    Row *row;
} LP;
#define NEAR0(v) (fabs(v) < 1e-9)

static int lp_sym(LP *l, int kind) {
    if (l->nsym == l->capsym) {
        l->capsym = l->capsym ? l->capsym * 2 : 256;
        l->kind = realloc(l->kind, (size_t)l->capsym); l->rowOf = realloc(l->rowOf, (size_t)l->capsym * sizeof(int));
        l->cost = realloc(l->cost, (size_t)l->capsym * sizeof *l->cost);
    }
    int s = l->nsym++;
    l->kind[s] = (unsigned char)kind; l->rowOf[s] = -1; memset(l->cost[s], 0, sizeof l->cost[s]);
    return s;
}
static int row_find(const Row *r, int sym) { /* its place, or where it would go (as ~place) */
    int lo = 0, hi = r->n;
    while (lo < hi) { int m = (lo + hi) / 2; if (r->cell[m].sym < sym) lo = m + 1; else hi = m; }
    return lo < r->n && r->cell[lo].sym == sym ? lo : ~lo;
}
static double row_coef(const Row *r, int sym) { int i = row_find(r, sym); return i < 0 ? 0 : r->cell[i].c; }
static void row_add(Row *r, int sym, double c) {
    int i = row_find(r, sym);
    if (i >= 0) { r->cell[i].c += c; if (NEAR0(r->cell[i].c)) { memmove(r->cell + i, r->cell + i + 1, (size_t)(--r->n - i) * sizeof(Cell)); } return; }
    if (NEAR0(c)) return;
    i = ~i;
    if (r->n == r->cap) { r->cap = r->cap ? r->cap * 2 : 8; r->cell = realloc(r->cell, (size_t)r->cap * sizeof(Cell)); }
    memmove(r->cell + i + 1, r->cell + i, (size_t)(r->n++ - i) * sizeof(Cell));
    r->cell[i] = (Cell){sym, c};
}
/* r += f * o: a merge of two sorted rows */
static void row_addrow(Row *r, const Row *o, double f) {
    r->k += f * o->k;
    int cap = r->n + o->n, n = 0, i = 0, j = 0;
    Cell *out = malloc((size_t)(cap ? cap : 1) * sizeof(Cell));
    while (i < r->n || j < o->n) {
        Cell c;
        if (j >= o->n || (i < r->n && r->cell[i].sym < o->cell[j].sym)) c = r->cell[i++];
        else if (i >= r->n || o->cell[j].sym < r->cell[i].sym) { c = o->cell[j++]; c.c *= f; }
        else { c = r->cell[i++]; c.c += f * o->cell[j++].c; }
        if (!NEAR0(c.c)) out[n++] = c;
    }
    free(r->cell); r->cell = out; r->n = n; r->cap = cap;
}
/* the row "0 = k + ..." solved for sym, which is not in it afterwards */
static void row_solve(Row *r, int sym) {
    double c = row_coef(r, sym);
    row_add(r, sym, -c);
    r->k /= -c;
    for (int i = 0; i < r->n; i++) r->cell[i].c /= -c;
    r->basic = sym;
}
/* sym is basic in row at now: put its row in its place everywhere else */
static void lp_substitute(LP *l, int at) {
    int sym = l->row[at].basic;
    for (int i = 0; i < l->nrow; i++) {
        double c = i == at ? 0 : row_coef(&l->row[i], sym);
        if (c == 0) continue;
        row_add(&l->row[i], sym, -c); row_addrow(&l->row[i], &l->row[at], c);
    }
    double was[LEVELS]; memcpy(was, l->cost[sym], sizeof was); memset(l->cost[sym], 0, sizeof was);
    for (int v = 0; v < LEVELS; v++) if (was[v] != 0) for (int i = 0; i < l->row[at].n; i++) {
        double *c = &l->cost[l->row[at].cell[i].sym][v]; *c += was[v] * l->row[at].cell[i].c; if (NEAR0(*c)) *c = 0;
    }
}
/* the row a rising sym meets its limit in first (Bland's rule between equals, so that it cannot go round for ever); -1: none */
static int lp_leaving(LP *l, int sym) {
    int best = -1; double least = 0;
    for (int i = 0; i < l->nrow; i++) {
        Row *r = &l->row[i];
        if (l->kind[r->basic] == EXTERNAL) continue;
        double c = row_coef(r, sym);
        if (c >= 0) continue;
        double at = -r->k / c;
        if (best < 0 || at < least - 1e-9 || (at <= least + 1e-9 && r->basic < l->row[best].basic)) { best = i; least = at; }
    }
    return best;
}
static void lp_pivot(LP *l, int at, int sym) {
    Row *r = &l->row[at];
    int out = r->basic;
    l->rowOf[out] = -1; row_add(r, out, -1); row_solve(r, sym); l->rowOf[sym] = at;
    if (r->k < 0 && NEAR0(r->k)) r->k = 0;
    lp_substitute(l, at);
}
/* the symbol to raise: the one that pays most at the highest priority there is something to gain in; after many steps that
 * gained nothing (still), the first that pays at all (Bland's rule) */
static int lp_entering(LP *l, BOOL still) {
    int best = -1, level = LEVELS; double most = 0;
    for (int s = l->nx; s < l->nsym; s++) {
        if (l->rowOf[s] >= 0 || l->kind[s] != SLACK) continue;
        for (int v = 0; v <= level && v < LEVELS; v++) {
            double c = l->cost[s][v];
            if (fabs(c) < 1e-7) continue;
            if (c < 0 && (v < level || c < most)) { best = s; level = v; most = c; }
            break;
        }
        if (still && best >= 0) break;
    }
    return best;
}
static void lp_optimize(LP *l) {
    for (int turn = 0, still = 0; turn < 20000; turn++) {
        int in = lp_entering(l, still > 50);
        if (in < 0) return;
        int at = lp_leaving(l, in);
        if (at < 0) return;
        if (l->row[at].k > 1e-9) still = 0; else still++;
        lp_pivot(l, at, in);
    }
}
static void lp_push(LP *l, Row r) {
    if (l->nrow == l->caprow) { l->caprow = l->caprow ? l->caprow * 2 : 128; l->row = realloc(l->row, (size_t)l->caprow * sizeof(Row)); }
    l->rowOf[r.basic] = l->nrow; l->row[l->nrow++] = r;
    lp_substitute(l, l->nrow - 1);
}
/* a required row none of whose own symbols can be basic: is there a solution with it at all? (phase one, for this row alone) */
static BOOL lp_artificial(LP *l, Row r) {
    LP one = *l;   /* the same rows, another objective: the distance to r (its own is still empty: required constraints go first) */
    int a = l->nsym;
    if (r.k < 0) { r.k = -r.k; for (int i = 0; i < r.n; i++) r.cell[i].c = -r.cell[i].c; }
    one.cost = calloc((size_t)l->nsym + 1, sizeof *one.cost); one.capsym = 0;
    one.kind = malloc((size_t)l->nsym + 1); memcpy(one.kind, l->kind, (size_t)l->nsym); one.kind[a] = SLACK;
    one.rowOf = malloc(((size_t)l->nsym + 1) * sizeof(int)); memcpy(one.rowOf, l->rowOf, (size_t)l->nsym * sizeof(int));
    for (int i = 0; i < r.n; i++) one.cost[r.cell[i].sym][0] = r.cell[i].c;
    one.nsym = a + 1; r.basic = a; one.rowOf[a] = -1;
    if (one.nrow == one.caprow) { one.caprow = one.caprow ? one.caprow * 2 : 128; one.row = realloc(one.row, (size_t)one.caprow * sizeof(Row)); }
    one.rowOf[a] = one.nrow; one.row[one.nrow++] = r;
    lp_optimize(&one);
    /* what is left of the artificial symbol: out of the basis, then out of every row */
    int at = one.rowOf[a]; BOOL ok = at < 0 || fabs(one.row[at].k) < 1e-6;
    if (at >= 0) {
        int in = -1;
        for (int i = 0; ok && i < one.row[at].n && in < 0; i++) if (one.kind[one.row[at].cell[i].sym] == SLACK) in = one.row[at].cell[i].sym;
        if (in >= 0) lp_pivot(&one, at, in);
        else {
            free(one.row[at].cell); one.row[at] = one.row[--one.nrow];
            if (at < one.nrow) one.rowOf[one.row[at].basic] = at;
        }
    }
    for (int i = 0; i < one.nrow; i++) row_add(&one.row[i], a, -row_coef(&one.row[i], a));
    l->row = one.row; l->nrow = one.nrow; l->caprow = one.caprow;
    memcpy(l->rowOf, one.rowOf, (size_t)l->nsym * sizeof(int));
    free(one.cost); free(one.kind); free(one.rowOf);
    return ok;
}

typedef struct { double c[8]; int v[8]; int n; double k; } Expr; /* sum c[i] * var[v[i]] + k */
typedef struct { Expr e; int rel; double priority, w; size_t order; } Term;    /* e (rel) 0 */

typedef struct {
    NSView *root; BOOL flipped;
    NSMutableArray *views;   /* what moves, views and guides; item i owns variables 4i..4i+3: left right top bottom (y down) */
    Term *t; size_t nt, cap;
} Sys;

/* w: how much it counts among those of its priority */
static void termw(Sys *s, Expr e, int rel, double priority, double w) {
    if (!e.n) return; /* only constants: nothing to solve */
    if (s->nt == s->cap) { s->cap = s->cap ? s->cap * 2 : 64; s->t = realloc(s->t, s->cap * sizeof(Term)); }
    s->t[s->nt] = (Term){e, rel, priority, w, s->nt}; s->nt++;
}
static void term(Sys *s, Expr e, int rel, double priority) { termw(s, e, rel, priority, 1); }
static int by_priority(const void *a, const void *b) {
    const Term *x = a, *y = b;
    return x->priority != y->priority ? (x->priority < y->priority ? 1 : -1) : x->order < y->order ? -1 : 1;
}
/* the terms, solved; x: the n variables. Required ones first, and only then what their priorities ask for */
static void lp_solve_part(Sys *s, double *x, int n) {
    LP l = {.nx = n};
    for (int i = 0; i < n; i++) lp_sym(&l, EXTERNAL);
    qsort(s->t, s->nt, sizeof(Term), by_priority);
    int level = -1; double last = NSLayoutPriorityRequired; BOOL staying = NO;
    for (size_t k = 0; k < s->nt; k++) {
        Term *t = &s->t[k];
        BOOL required = t->priority >= NSLayoutPriorityRequired;
        if (t->priority < 1 && !staying) { staying = YES; lp_optimize(&l); }   /* what nothing decided: seen once the rest is settled */
        if (t->priority != last) { last = t->priority; if (level < LEVELS - 1) level++; }
        Row r = {.k = t->e.k};
        for (int i = 0; i < t->e.n; i++) {
            int v = t->e.v[i];
            if (l.rowOf[v] >= 0) row_addrow(&r, &l.row[l.rowOf[v]], t->e.c[i]); else row_add(&r, v, t->e.c[i]);
        }
        if (staying) {   /* a symbol that costs anything stays at 0: with no other one left, there is nothing to choose */
            BOOL open = NO;
            for (int i = 0; i < r.n && !open; i++) { int y = r.cell[i].sym; open = l.kind[y] != DUMMY; for (int v = 0; v < LEVELS; v++) if (fabs(l.cost[y][v]) > 1e-7) { open = NO; break; } }
            if (!open) { free(r.cell); continue; }
        }
        int slack = -1, up = -1, down = -1;
        if (t->rel != NSLayoutRelationEqual) {   /* e + slack = 0 for <=, e - slack = 0 for >= */
            double c = t->rel == NSLayoutRelationLessThanOrEqual ? 1 : -1;
            row_add(&r, slack = lp_sym(&l, SLACK), c);
            if (!required) { row_add(&r, up = lp_sym(&l, SLACK), -c); l.cost[up][level] = t->w; }
        } else if (required) row_add(&r, lp_sym(&l, DUMMY), 1);
        else {
            row_add(&r, up = lp_sym(&l, SLACK), -1); row_add(&r, down = lp_sym(&l, SLACK), 1);
            l.cost[up][level] = l.cost[down][level] = t->w;
        }
        if (r.k < 0) { r.k = -r.k; for (int i = 0; i < r.n; i++) r.cell[i].c = -r.cell[i].c; }
        int in = -1; BOOL dummies = YES;
        for (int i = 0; i < r.n; i++) { int y = r.cell[i].sym; if (l.kind[y] == EXTERNAL) { in = y; break; } if (l.kind[y] != DUMMY) dummies = NO; }
        for (int i = 0; in < 0 && i < 3; i++) { int y = (int[]){slack, up, down}[i]; if (y >= 0 && row_coef(&r, y) < 0) in = y; }
        if (in < 0 && dummies) {
            if (fabs(r.k) > 1e-6) { free(r.cell); continue; }   /* it contradicts what already holds */
            r.k = 0; in = r.cell[r.n - 1].sym;
        }
        if (in >= 0) { row_solve(&r, in); lp_push(&l, r); }
        else if (!lp_artificial(&l, r)) continue;
    }
    lp_optimize(&l);
    for (int i = 0; i < n; i++) x[i] = l.rowOf[i] >= 0 ? l.row[l.rowOf[i]].k : 0;
    for (int i = 0; i < l.nrow; i++) free(l.row[i].cell);
    free(l.row); free(l.kind); free(l.rowOf); free(l.cost);
}
/* what no constraint ties together (widths and heights, mostly) is solved apart: a problem half as big takes a quarter of the time */
static int part_of(int *up, int v) { while (up[v] != v) v = up[v] = up[up[v]]; return v; }
static void lp_solve(Sys *s, double *x, int n) {
    int *up = malloc((size_t)n * sizeof(int)), *to = malloc((size_t)n * sizeof(int));
    double *y = malloc((size_t)n * sizeof(double));
    for (int i = 0; i < n; i++) up[i] = i;
    for (size_t k = 0; k < s->nt; k++) for (int i = 1; i < s->t[k].e.n; i++) up[part_of(up, s->t[k].e.v[i])] = part_of(up, s->t[k].e.v[0]);
    Sys p = *s; p.t = malloc((s->nt + 1) * sizeof(Term));
    for (int root = 0; root < n; root++) {
        if (part_of(up, root) != root) continue;
        int m = 0; p.nt = 0;
        for (int i = 0; i < n; i++) if (part_of(up, i) == root) to[i] = m++;
        for (size_t k = 0; k < s->nt; k++) {
            if (part_of(up, s->t[k].e.v[0]) != root) continue;
            Term *t = &p.t[p.nt++]; *t = s->t[k];
            for (int i = 0; i < t->e.n; i++) t->e.v[i] = to[t->e.v[i]];
        }
        lp_solve_part(&p, y, m);
        for (int i = 0; i < n; i++) if (part_of(up, i) == root) x[i] = y[to[i]];
    }
    free(p.t); free(up); free(to); free(y);
}
static void add(Expr *e, int var, double c) {
    for (int i = 0; i < e->n; i++) if (e->v[i] == var) { e->c[i] += c; if (NEAR0(e->c[i])) { e->n--; e->c[i] = e->c[e->n]; e->v[i] = e->v[e->n]; } return; }
    e->v[e->n] = var; e->c[e->n] = c; e->n++;
}
/* other: what a constraint relates it to. Of what is inside a clip view, the clip view is where it is when nothing is scrolled:
 * scrolling moves the document, and must not be undone by the next layout */
static NSRect rect_in_root(Sys *s, id item, id other) {
    if ([item isKindOfClass:[NSLayoutGuide class]]) { NSView *o = [item owningView]; return o ? [o convertRect:[(NSLayoutGuide *)item frame] toView:s->root] : NSZeroRect; }
    NSView *v = item;
    if ([v isKindOfClass:[NSClipView class]] && [other isKindOfClass:[NSView class]] && other != v && [other isDescendantOf:v]) return [v convertRect:NSMakeRect(0, 0, v.bounds.size.width, v.bounds.size.height) toView:s->root];
    return v == s->root ? v.bounds : [v convertRect:v.bounds toView:s->root];
}
/* the vertical span of r (root coordinates) with y growing downwards */
static void down(Sys *s, NSRect r, double *top, double *bottom) {
    if (s->flipped) { *top = NSMinY(r); *bottom = NSMaxY(r); } else { *top = -NSMaxY(r); *bottom = -NSMinY(r); }
}
static BOOL horizontal(NSLayoutAttribute a) {
    return a == NSLayoutAttributeLeft || a == NSLayoutAttributeLeading || a == NSLayoutAttributeRight || a == NSLayoutAttributeTrailing ||
           a == NSLayoutAttributeWidth || a == NSLayoutAttributeCenterX;
}
/* e += m * attribute(item) */
static void attr(Sys *s, Expr *e, id item, NSLayoutAttribute a, double m, id other) {
    if (!item || a == NSLayoutAttributeNotAnAttribute) return;
    /* a guide of a variable view moves with it: its edges are the owner's, inset (the safe area) */
    double off_lo = 0, off_hi = 0;
    BOOL ax = horizontal(a);
    if ([item isKindOfClass:[NSLayoutGuide class]] && !((NSLayoutGuide *)item)->_mwOwn && [s->views indexOfObjectIdenticalTo:[item owningView]] != NSNotFound) {
        NSLayoutGuide *g = item; NSView *o = g.owningView;
        NSEdgeInsets in = g->_mwSafeArea ? o.safeAreaInsets : NSEdgeInsetsZero;
        off_lo = ax ? in.left : in.top; off_hi = ax ? -in.right : -in.bottom;
        item = o;
    }
    if ([item isKindOfClass:[NSView class]]) {
        if (a == NSLayoutAttributeFirstBaseline) off_lo += [item firstBaselineOffsetFromTop];
        if (a == NSLayoutAttributeLastBaseline) off_hi -= [item lastBaselineOffsetFromBottom];
    }
    NSUInteger i = [s->views indexOfObjectIdenticalTo:item]; i = i == NSNotFound ? 0 : i + 1; /* 0: a constant */
    /* the low and high edge on this axis, as coefficients on (lo, hi) */
    double lo = 0, hi = 0;
    switch (a) {
    case NSLayoutAttributeLeft: case NSLayoutAttributeLeading: case NSLayoutAttributeTop: case NSLayoutAttributeFirstBaseline: lo = 1; break;
    case NSLayoutAttributeRight: case NSLayoutAttributeTrailing: case NSLayoutAttributeBottom: case NSLayoutAttributeLastBaseline: hi = 1; break;
    case NSLayoutAttributeWidth: case NSLayoutAttributeHeight: lo = -1; hi = 1; break;
    case NSLayoutAttributeCenterX: case NSLayoutAttributeCenterY: lo = hi = 0.5; break;
    default: break;
    }
    if (i) {
        int base = (int)(i - 1) * 4 + (ax ? 0 : 2);
        if (lo) add(e, base, lo * m);
        if (hi) add(e, base + 1, hi * m);
    } else {
        NSRect r = rect_in_root(s, item, other);
        double l = NSMinX(r), h = NSMaxX(r);
        if (!ax) down(s, r, &l, &h);
        e->k += m * (lo * l + hi * h);
    }
    e->k += m * (lo * off_lo + hi * off_hi);
}
/* what AppKit's own constraints of a stack view say. Just under required: the app's required ones win a contradiction */
enum { STACK = 999 };
static NSStackViewGravity gravity_of(NSStackView *k, NSView *v) { return k.distribution == NSStackViewDistributionGravityAreas ? [k _mwGravityOf:v] : NSStackViewGravityLeading; }
static void stack_terms(Sys *s, NSStackView *k) {
    BOOL h = k.orientation == NSUserInterfaceLayoutOrientationHorizontal;
    NSArray *shown = [k _shown]; NSUInteger n = [shown count];
    NSEdgeInsets in = k.edgeInsets; NSStackViewDistribution dist = k.distribution;
    const NSLayoutAttribute aLow = h ? NSLayoutAttributeLeft : NSLayoutAttributeTop, aHigh = h ? NSLayoutAttributeRight : NSLayoutAttributeBottom, aMid = h ? NSLayoutAttributeCenterX : NSLayoutAttributeCenterY,
        cLow = h ? NSLayoutAttributeTop : NSLayoutAttributeLeft, cHigh = h ? NSLayoutAttributeBottom : NSLayoutAttributeRight, cMid = h ? NSLayoutAttributeCenterY : NSLayoutAttributeCenterX,
        aSize = h ? NSLayoutAttributeWidth : NSLayoutAttributeHeight, cSize = h ? NSLayoutAttributeHeight : NSLayoutAttributeWidth;
    double lo = h ? in.left : in.top, hi = h ? in.right : in.bottom, clo = h ? in.top : in.left, chi = h ? in.bottom : in.right;
    /* a(x) - b(y) + c (rel) 0 */
    #define T(x, a, y, b, c, rel, p) do { Expr e = {{0}, {0}, 0, (c)}; attr(s, &e, x, a, 1, nil); attr(s, &e, y, b, -1, nil); term(s, e, rel, p); } while (0)
    enum { EQ = NSLayoutRelationEqual, GE = NSLayoutRelationGreaterThanOrEqual, LE = NSLayoutRelationLessThanOrEqual };
    /* as small as its views let it be. Half: between it and a view of the same priority, the stack gives */
    for (int o = 0; o < 2; o++) {
        Expr e = {{0}, {0}, 0, 0}; attr(s, &e, k, (o == 0) == h ? aSize : cSize, 1, nil);
        if ([k huggingPriorityForOrientation:o] > 0) termw(s, e, EQ, [k huggingPriorityForOrientation:o], .5);
    }
    if (!n) return;
    BOOL areas = dist == NSStackViewDistributionGravityAreas;
    NSView *first = shown[0], *last = shown[n - 1];
    double clip = fmin(STACK, [k clippingResistancePriorityForOrientation:h ? 0 : 1]);
    T(first, aLow, k, aLow, -lo, gravity_of(k, first) == NSStackViewGravityLeading ? EQ : GE, STACK);
    T(last, aHigh, k, aHigh, hi, !areas || gravity_of(k, last) == NSStackViewGravityTrailing ? EQ : LE, areas ? clip : STACK);
    if (areas && gravity_of(k, last) == NSStackViewGravityLeading && [k huggingPriorityForOrientation:h ? 0 : 1] > 0) T(last, aHigh, k, aHigh, hi, EQ, 1);   /* it hugs its views: one with no size of its own takes the room that is left */
    NSView *mid0 = nil, *mid1 = nil;
    for (NSUInteger i = 0; i < n; i++) {
        NSView *v = shown[i], *next = i + 1 < n ? shown[i + 1] : nil;
        if (gravity_of(k, v) == NSStackViewGravityCenter) { if (!mid0) mid0 = v; mid1 = v; }
        if (next) {
            BOOL loose = areas ? gravity_of(k, v) != gravity_of(k, next) : dist == NSStackViewDistributionEqualSpacing || dist == NSStackViewDistributionEqualCentering;
            T(next, aLow, v, aHigh, -[k customSpacingAfterView:v], loose ? GE : EQ, STACK);
        }
        if (i && dist == NSStackViewDistributionFillEqually) T(v, aSize, first, aSize, 0, EQ, STACK);
        if (i && dist == NSStackViewDistributionFillProportionally) {
            NSSize a = v.intrinsicContentSize, b = first.intrinsicContentSize; double av = h ? a.width : a.height, bv = h ? b.width : b.height;
            if (av > 0 && bv > 0) { Expr e = {{0}, {0}, 0, 0}; attr(s, &e, v, aSize, 1, nil); attr(s, &e, first, aSize, -av / bv, nil); term(s, e, EQ, STACK - 1); }
        }
        if (i && next && (dist == NSStackViewDistributionEqualSpacing || dist == NSStackViewDistributionEqualCentering)) { /* this gap is as wide as the one before */
            BOOL c = dist == NSStackViewDistributionEqualCentering; Expr e = {{0}, {0}, 0, 0};
            attr(s, &e, next, c ? aMid : aLow, 1, nil); attr(s, &e, v, c ? aMid : aHigh, -1, nil); attr(s, &e, v, c ? aMid : aLow, -1, nil); attr(s, &e, shown[i - 1], c ? aMid : aHigh, 1, nil);
            term(s, e, EQ, c ? 260 : STACK - 1);
        }
        /* across: inside the stack, and lined up */
        NSLayoutAttribute al = k.alignment;
        BOOL fill = al == NSLayoutAttributeWidth || al == NSLayoutAttributeHeight;
        BOOL low = al == NSLayoutAttributeTop || al == NSLayoutAttributeLeading || al == NSLayoutAttributeLeft, high = al == NSLayoutAttributeBottom || al == NSLayoutAttributeTrailing || al == NSLayoutAttributeRight;
        T(v, cLow, k, cLow, -clo, fill || low ? EQ : GE, STACK);
        T(v, cHigh, k, cHigh, chi, fill || high ? EQ : LE, STACK);
        if (!fill && [k huggingPriorityForOrientation:h ? 1 : 0] > 0) { T(v, cLow, k, cLow, -clo, EQ, 1); T(v, cHigh, k, cHigh, chi, EQ, 1); }   /* the same, across */
        if (al == NSLayoutAttributeCenterX || al == NSLayoutAttributeCenterY) T(v, cMid, k, cMid, (chi - clo) / 2, EQ, STACK);
        if (h && i && (al == NSLayoutAttributeFirstBaseline || al == NSLayoutAttributeLastBaseline)) T(v, al, first, al, 0, EQ, STACK);
    }
    if (mid0) { Expr e = {{0}, {0}, 0, (hi - lo) / 2}; attr(s, &e, mid0, aLow, .5, nil); attr(s, &e, mid1, aHigh, .5, nil); attr(s, &e, k, aMid, -1, nil); term(s, e, EQ, 490); }
    #undef T
}
/* a grid: its rows and columns, one after another, and each view in the lines of its cell */
static void grid_terms(Sys *s, NSGridView *g) {
    NSArray *cells = [g _mwCells]; NSInteger nr = g.numberOfRows, nc = g.numberOfColumns;
    #define T(x, a, y, b, c, rel, p) do { Expr e = {{0}, {0}, 0, (c)}; attr(s, &e, x, a, 1, nil); attr(s, &e, y, b, -1, nil); term(s, e, rel, p); } while (0)
    enum { EQ = NSLayoutRelationEqual, GE = NSLayoutRelationGreaterThanOrEqual, LE = NSLayoutRelationLessThanOrEqual };
    for (int axis = 0; axis < 2; axis++) {
        const NSLayoutAttribute lo = axis ? NSLayoutAttributeTop : NSLayoutAttributeLeft, hi = axis ? NSLayoutAttributeBottom : NSLayoutAttributeRight, size = axis ? NSLayoutAttributeHeight : NSLayoutAttributeWidth;
        NSInteger n = axis ? nr : nc; id before = nil; double pad = 0, gap = axis ? g.rowSpacing : g.columnSpacing;
        for (NSInteger i = 0; i < n; i++) {
            id line = axis ? (id)[g rowAtIndex:i] : (id)[g columnAtIndex:i]; if ([line isHidden]) continue;
            NSLayoutGuide *u = [g _mwGuide:line];
            double head = axis ? [line topPadding] : [line leadingPadding], want = axis ? [(NSGridRow *)line height] : [(NSGridColumn *)line width];
            if (before) T(u, lo, before, hi, -(gap + pad + head), EQ, STACK); else T(u, lo, g, lo, -head, EQ, STACK);
            Expr e = {{0}, {0}, 0, 0}; attr(s, &e, u, size, 1, nil);
            if (want > 0 && want != NSGridViewSizeForContent) { e.k = -want; term(s, e, EQ, STACK - 1); } else termw(s, e, EQ, axis ? NSLayoutPriorityDefaultLow : .5, .5 * (1 - 1e-3 * (double)i));   /* as small as its views; what is left over goes to the last. A stack makes it as wide as itself, not as high */
            before = u; pad = axis ? [line bottomPadding] : [line trailingPadding];
        }
        if (before) T(before, hi, g, hi, pad, EQ, STACK);
    }
    for (NSInteger r = 0; r < nr; r++) {
        NSView *base = nil;   /* the first view of the row that lines up by its text */
        for (NSInteger c = 0; c < nc; c++) {
            NSGridCell *k = cells[(NSUInteger)r][(NSUInteger)c]; NSView *v = k.contentView; NSGridRow *row = [g rowAtIndex:r]; NSGridColumn *col = [g columnAtIndex:c];
            if (!v || v.isHidden || [k _mwMergeHead] || row.isHidden || col.isHidden) continue;
            NSInteger r1 = r, c1 = c;   /* the last line of what is merged into it */
            while (c1 + 1 < nc && [cells[(NSUInteger)r][(NSUInteger)c1 + 1] _mwMergeHead] == k) c1++;
            while (r1 + 1 < nr && [cells[(NSUInteger)r1 + 1][(NSUInteger)c] _mwMergeHead] == k) r1++;
            NSGridRowAlignment al = k.rowAlignment ?: row.rowAlignment ?: g.rowAlignment;
            for (int axis = 0; axis < 2; axis++) {
                NSGridCellPlacement p = axis ? (k.yPlacement ?: row.yPlacement ?: g.yPlacement) : (k.xPlacement ?: col.xPlacement ?: g.xPlacement);
                const NSLayoutAttribute lo = axis ? NSLayoutAttributeTop : NSLayoutAttributeLeft, hi = axis ? NSLayoutAttributeBottom : NSLayoutAttributeRight, mid = axis ? NSLayoutAttributeCenterY : NSLayoutAttributeCenterX;
                id a = [g _mwGuide:axis ? (id)row : (id)col], b = [g _mwGuide:axis ? (id)[g rowAtIndex:r1] : (id)[g columnAtIndex:c1]];
                BOOL lined = axis && al >= NSGridRowAlignmentFirstBaseline, fill = p == NSGridCellPlacementFill && !lined;
                T(v, lo, a, lo, 0, fill || (p == NSGridCellPlacementLeading && !lined) ? EQ : GE, STACK); T(v, hi, b, hi, 0, fill || (p == NSGridCellPlacementTrailing && !lined) ? EQ : LE, STACK);
                if (p == NSGridCellPlacementCenter && !lined) { Expr e = {{0}, {0}, 0, 0}; attr(s, &e, v, mid, 1, nil); attr(s, &e, a, lo, -.5, nil); attr(s, &e, b, hi, -.5, nil); term(s, e, EQ, STACK); }
                if (lined) { NSLayoutAttribute t = al == NSGridRowAlignmentFirstBaseline ? NSLayoutAttributeFirstBaseline : NSLayoutAttributeLastBaseline; if (base) T(v, t, base, t, 0, EQ, STACK); else base = v; }
            }
        }
    }
    #undef T
}
static BOOL has_layout(NSView *v) {
    if (v.constraints.count || v.layoutGuides.count || [v isKindOfClass:[NSStackView class]] || [v isKindOfClass:[NSGridView class]]) return YES;
    for (NSView *k in v.subviews) if (has_layout(k)) return YES;
    return NO;
}
/* views that place their subviews themselves */
static BOOL places(NSView *v) { return [v isKindOfClass:[NSSplitView class]] || [v isKindOfClass:[NSTabView class]] || [v isKindOfClass:[NSScrollView class]] || [v isKindOfClass:[NSClipView class]] || [v isKindOfClass:[NSTableView class]]; }
/* a view with an autoresizing mask, in one whose size is being worked out, and with constraints inside: what the mask means, as
 * constraints. ponytail: with a flexible size, flexible margins stay as they are */
static void mask_terms(Sys *s, NSView *v) {
    NSView *u = v.superview; NSUInteger m = v.autoresizingMask;
    if ([u isKindOfClass:[NSBox class]] && [(NSBox *)u contentView] == v) {   /* a box keeps its content inside its border, under its title */
        NSEdgeInsets in = [(NSBox *)u _mwInsets]; double by[4] = {in.left, -in.right, in.top, -in.bottom};
        for (int k = 0; k < 4; k++) { NSLayoutAttribute a = (NSLayoutAttribute[]){NSLayoutAttributeLeft, NSLayoutAttributeRight, NSLayoutAttributeTop, NSLayoutAttributeBottom}[k]; Expr e = {{0}, {0}, 0, -by[k]}; attr(s, &e, v, a, 1, nil); attr(s, &e, u, a, -1, nil); term(s, e, NSLayoutRelationEqual, STACK); }
        return;
    }
    NSRect r = rect_in_root(s, v, nil), o = rect_in_root(s, u, nil);
    for (int axis = 0; axis < 2; axis++) {
        double a, b, c, d; if (axis) { down(s, r, &a, &b); down(s, o, &c, &d); } else { a = NSMinX(r); b = NSMaxX(r); c = NSMinX(o); d = NSMaxX(o); }
        BOOL up = axis && !u.isFlipped;   /* the lower margin of the mask is the lower one on the screen */
        BOOL lo = m & (axis ? (up ? NSViewMaxYMargin : NSViewMinYMargin) : NSViewMinXMargin), hi = m & (axis ? (up ? NSViewMinYMargin : NSViewMaxYMargin) : NSViewMaxXMargin), size = m & (axis ? NSViewHeightSizable : NSViewWidthSizable);
        const NSLayoutAttribute L = axis ? NSLayoutAttributeTop : NSLayoutAttributeLeft, H = axis ? NSLayoutAttributeBottom : NSLayoutAttributeRight, S = axis ? NSLayoutAttributeHeight : NSLayoutAttributeWidth, M = axis ? NSLayoutAttributeCenterY : NSLayoutAttributeCenterX;
        #define T(k, at, n, on, want) do { Expr e = {{0}, {0}, 0, -(want)}; attr(s, &e, k, at, 1, nil); if (n) attr(s, &e, n, on, -1, nil); term(s, e, NSLayoutRelationEqual, STACK); } while (0)
        if (!size) T(v, S, (id)nil, S, b - a);
        if (!size && lo && hi) { T(v, M, u, M, (a + b) / 2 - (c + d) / 2); continue; }
        if (!size && !lo && !hi && up) lo = YES;   /* an empty mask keeps it by the lower left corner */
        if (size || !lo) T(v, L, u, L, a - c);
        if (size || lo) T(v, H, u, H, b - d);
        #undef T
    }
}
/* does a constraint say anything about v? cons: the active ones of the views above it, which were collected first */
static BOOL named(NSView *v, NSArray *cons) {
    if ([v.constraints count] || [v.layoutGuides count] || [v isKindOfClass:[NSStackView class]] || [v isKindOfClass:[NSGridView class]]) return YES;
    for (NSLayoutConstraint *c in cons) if (c.firstItem == v || c.secondItem == v) return YES;
    return NO;
}
/* moves: the solution can change its frame */
static void collect(Sys *s, NSView *v, NSMutableArray *cons, NSMutableArray *stacks, NSMutableArray *masked, BOOL isRoot, BOOL moves) {
    if ([v isKindOfClass:[NSGridView class]]) {
        NSGridView *g = (NSGridView *)v; [stacks addObject:g];
        for (NSInteger i = 0; i < g.numberOfColumns; i++) [s->views addObject:[g _mwGuide:[g columnAtIndex:i]]];
        for (NSInteger i = 0; i < g.numberOfRows; i++) [s->views addObject:[g _mwGuide:[g rowAtIndex:i]]];
        for (NSArray *row in [g _mwCells]) for (NSGridCell *k in row) if (k.customPlacementConstraints) [cons addObjectsFromArray:k.customPlacementConstraints];
    }
    if (!isRoot && !v.translatesAutoresizingMaskIntoConstraints && [v.superview methodForSelector:@selector(layout)] != [NSView instanceMethodForSelector:@selector(layout)] && !named(v, cons)) moves = NO;   /* its superview's -layout gives it its frame: that stays */
    else if (!isRoot && !v.translatesAutoresizingMaskIntoConstraints) { [s->views addObject:v]; moves = YES; }
    else if (!isRoot && moves && !places(v.superview) && has_layout(v)) { [s->views addObject:v]; [masked addObject:v]; }
    else if (!isRoot) moves = NO;
    for (NSLayoutGuide *g in v.layoutGuides) [s->views addObject:g];
    for (NSLayoutConstraint *c in v.constraints) if (c.isActive) [cons addObject:c];
    NSStackView *k = [v isKindOfClass:[NSStackView class]] ? (NSStackView *)v : nil;
    if (k) [stacks addObject:k];
    NSArray *arranged = k ? k.arrangedSubviews : nil, *shown = k ? [k _shown] : nil;
    for (NSView *sub in v.subviews)   /* a stack's detached views take no part */
        if (!k || [shown indexOfObjectIdenticalTo:sub] != NSNotFound || [arranged indexOfObjectIdenticalTo:sub] == NSNotFound) collect(s, sub, cons, stacks, masked, NO, moves);
}
static NSView *common_ancestor(id a, id b) {
    NSView *x = [a isKindOfClass:[NSLayoutGuide class]] ? [a owningView] : a, *y = [b isKindOfClass:[NSLayoutGuide class]] ? [b owningView] : b;
    for (; x; x = x.superview) if (x == y || [y isDescendantOf:x]) return x;
    return nil;
}
/* rootSize: the root's size is a variable too (a window's content view): it stays put at priority 500, as a window does
   (NSLayoutPriorityWindowSizeStayPut), so required and compression-resistance constraints can change it; out: the size */
/* fit: only the size, as small as the constraints let it be (NSLayoutPriorityFittingSizeCompression); no view moves */
static BOOL solve_once(NSView *root, BOOL *any, NSSize *rootSize, BOOL fit) {
    Sys s = {root, root.isFlipped, [NSMutableArray array], NULL, 0, 0};
    NSMutableArray *cons = [NSMutableArray array], *stacks = [NSMutableArray array], *masked = [NSMutableArray array];
    if (rootSize) [s.views addObject:root];
    collect(&s, root, cons, stacks, masked, YES, rootSize != NULL);
    if ([s.views count] <= (rootSize ? 1u : 0u) || !([cons count] + [stacks count])) { *any = NO; return NO; }
    *any = YES;
    int n = (int)[s.views count] * 4;
    double *cur = calloc((size_t)n, sizeof(double)), *x = calloc((size_t)n, sizeof(double));
    for (NSUInteger i = 0; i < [s.views count]; i++) {
        NSRect r = rect_in_root(&s, s.views[i], nil);
        cur[i * 4] = NSMinX(r); cur[i * 4 + 1] = NSMaxX(r); down(&s, r, &cur[i * 4 + 2], &cur[i * 4 + 3]);
    }
    if (rootSize) for (int k = 0; k < 4; k += 2) term(&s, (Expr){{1}, {k}, 1, -cur[k]}, NSLayoutRelationEqual, NSLayoutPriorityRequired); /* its top-left corner is fixed */
    for (NSLayoutConstraint *c in cons) {
        Expr e = {{0}, {0}, 0, 0};
        attr(&s, &e, c.firstItem, c.firstAttribute, 1, c.secondItem);
        if (c.secondItem) attr(&s, &e, c.secondItem, c.secondAttribute, -c.multiplier, c.firstItem);
        /* a position times a multiplier counts from the corner of the nearest view that holds both */
        if (c.secondItem && c.multiplier != 1 && c.secondAttribute != NSLayoutAttributeWidth && c.secondAttribute != NSLayoutAttributeHeight)
            attr(&s, &e, common_ancestor(c.firstItem, c.secondItem), horizontal(c.secondAttribute) ? NSLayoutAttributeLeft : NSLayoutAttributeTop, c.multiplier - 1, nil);
        e.k -= c.constant;
        term(&s, e, (int)c.relation, c.priority);
    }
    for (NSView *k in masked) mask_terms(&s, k);
    for (id k in stacks) if ([k isKindOfClass:[NSStackView class]]) stack_terms(&s, k); else grid_terms(&s, k);
    for (NSUInteger i = 0; i < [s.views count]; i++) {
        NSView *v = s.views[i]; BOOL guide = ![v isKindOfClass:[NSView class]];
        NSSize in = guide ? NSMakeSize(-1, -1) : [v intrinsicContentSize];
        /* views of a stack that ask for the same: the last one stretches, or is cut */
        double w = !guide && [v.superview isKindOfClass:[NSStackView class]] ? 1 - 1e-4 * (double)[v.superview.subviews indexOfObjectIdenticalTo:v] : 1;
        /* the pages of a tab view and the panes of a split view are placed by it, and what is in them says how small it can be */
        NSSize least = !guide && [v respondsToSelector:@selector(_mwLeast)] && !(rootSize && i == 0) ? [(NSSplitView *)v _mwLeast] : NSZeroSize;
        for (int axis = 0; axis < 2; axis++) {
            double size = axis ? in.height : in.width, need = axis ? least.height : least.width;
            int lo = (int)i * 4 + axis * 2;
            Expr e = {{-1, 1}, {lo, lo + 1}, 2, 0};
            term(&s, e, NSLayoutRelationGreaterThanOrEqual, NSLayoutPriorityRequired); /* no negative sizes */
            if (need > 0) { e.k = -need; term(&s, e, NSLayoutRelationGreaterThanOrEqual, STACK); }
            if (size >= 0) {
                e.k = -size;
                double hug = [v contentHuggingPriorityForOrientation:axis], keep = [v contentCompressionResistancePriorityForOrientation:axis];
                termw(&s, e, hug == keep ? NSLayoutRelationEqual : NSLayoutRelationLessThanOrEqual, hug, w);
                if (hug != keep) termw(&s, e, NSLayoutRelationGreaterThanOrEqual, keep, w);
            }
            /* the root of a window keeps its size at 500 (NSLayoutPriorityWindowSizeStayPut); of a fitting, it is as small as can be */
            BOOL sized = rootSize && i == 0;
            e.k = sized && fit ? 0 : cur[lo] - cur[lo + 1];
            term(&s, e, NSLayoutRelationEqual, sized ? (fit ? 50 : 500) : .2);
            term(&s, (Expr){{1}, {lo}, 1, -cur[lo]}, NSLayoutRelationEqual, .1); /* what nothing decides stays */
        }
    }
    lp_solve(&s, x, n);
    /* frames, parents first (the views are in tree order), on whole device pixels */
    BOOL changed = NO;
    if (rootSize) {
        CGFloat sc = root.window ? root.window.backingScaleFactor : mw_scale0();
        *rootSize = NSMakeSize(round((x[1] - x[0]) * sc) / sc, round((x[3] - x[2]) * sc) / sc);
        /* the window changes first: its autoresized views follow it, and must not have moved already */
        if (!fit && (fabs(rootSize->width - root.frame.size.width) > 0.5 || fabs(rootSize->height - root.frame.size.height) > 0.5)) { free(cur); free(x); free(s.t); return YES; }
    }
    for (NSUInteger i = rootSize ? 1 : 0; i < [s.views count] && !fit; i++) {
        NSView *v = s.views[i]; NSLayoutGuide *g = [v isKindOfClass:[NSLayoutGuide class]] ? (id)v : nil;
        if (g) v = g.owningView;
        CGFloat sc = v.window ? v.window.backingScaleFactor : mw_scale0();
        #define PX(q) (round((q) * sc) / sc)
        double top = s.flipped ? x[i * 4 + 2] : -x[i * 4 + 3], bottom = s.flipped ? x[i * 4 + 3] : -x[i * 4 + 2]; /* back to the root's y */
        NSRect r = NSMakeRect(PX(x[i * 4]), PX(top), PX(x[i * 4 + 1]) - PX(x[i * 4]), PX(bottom) - PX(top));
        #undef PX
        r.size.width = fmax(0, r.size.width); r.size.height = fmax(0, r.size.height);
        if (g) { g->_mwRect = [v convertRect:r fromView:root]; continue; }
        NSRect f = v.superview == root ? r : [v.superview convertRect:r fromView:root];
        if (fabs(f.origin.x - v.frame.origin.x) > 1e-3 || fabs(f.origin.y - v.frame.origin.y) > 1e-3 ||
            fabs(f.size.width - v.frame.size.width) > 1e-3 || fabs(f.size.height - v.frame.size.height) > 1e-3) { v.frame = f; changed = YES; }
    }
    free(cur); free(x); free(s.t);
    return changed;
}
NSSize mw_least_size(NSView *root) {   /* zero when nothing in it is laid out by constraints */
    NSSize s = root.frame.size; BOOL any = NO; solve_once(root, &any, &s, YES);
    return any ? s : NSZeroSize;
}
NSSize mw_fitting_size(NSView *root) { NSSize s = mw_least_size(root); return s.width > 0 || s.height > 0 ? s : root.frame.size; }
void mw_solve_layout(NSView *root) {
    BOOL any = NO;
    NSWindow *w = root.window;
    BOOL sizesWindow = w && [w _mwContent] == root && !w.isZoomed && !(w.styleMask & NSWindowStyleMaskFullScreen);
    for (int pass = 0; pass < 4; pass++) {
        NSSize sz = root.frame.size;
        BOOL changed = solve_once(root, &any, sizesWindow ? &sz : NULL, NO);
        if (!any) break;
        if (sizesWindow && (fabs(sz.width - root.frame.size.width) > 0.5 || fabs(sz.height - root.frame.size.height) > 0.5)) {
            /* the content needs another size: the window follows (top-left corner kept), then lay out again */
            NSRect f = w.frame, c = [w contentRectForFrameRect:f];
            c.origin.y += c.size.height - sz.height; c.size = sz;
            [w setFrame:[w frameRectForContentRect:c] display:NO];
            continue;
        }
        if (!changed) break;
    }
}
