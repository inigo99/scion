/* terminfo.c — the terminfo part of libncurses: setupterm, tigetflag, tigetnum, tigetstr, over the compiled entries of the system's
 * database (term(5)), or of the one that $TERMINFO names. With no database (Windows) every xterm-like terminal gets the entry below.
 * ponytail: no tparm, tputs, termcap calls or screens; extended capabilities are not read. */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* the capabilities' short names, in the order in which entries keep them */
char *const boolnames[] = {
    "bw", "am", "xsb", "xhp", "xenl", "eo", "gn", "hc", "km", "hs", "in", "da", "db", "mir", "msgr", "os", "eslok", "xt", "hz", "ul", "xon", "nxon",
    "mc5i", "chts", "nrrmc", "npc", "ndscr", "ccc", "bce", "hls", "xhpa", "crxm", "daisy", "xvpa", "sam", "cpix", "lpix", "OTbs", "OTns", "OTnc",
    "OTMT", "OTNL", "OTpt", "OTxr", 0};
char *const numnames[] = {
    "cols", "it", "lines", "lm", "xmc", "pb", "vt", "wsl", "nlab", "lh", "lw", "ma", "wnum", "colors", "pairs", "ncv", "bufsz", "spinv", "spinh",
    "maddr", "mjump", "mcs", "mls", "npins", "orc", "orl", "orhi", "orvi", "cps", "widcs", "btns", "bitwin", "bitype", "OTug", "OTdC", "OTdN", "OTdB",
    "OTdT", "OTkn", 0};
char *const strnames[] = {
    "cbt", "bel", "cr", "csr", "tbc", "clear", "el", "ed", "hpa", "cmdch", "cup", "cud1", "home", "civis", "cub1", "mrcup", "cnorm", "cuf1", "ll",
    "cuu1", "cvvis", "dch1", "dl1", "dsl", "hd", "smacs", "blink", "bold", "smcup", "smdc", "dim", "smir", "invis", "prot", "rev", "smso", "smul",
    "ech", "rmacs", "sgr0", "rmcup", "rmdc", "rmir", "rmso", "rmul", "flash", "ff", "fsl", "is1", "is2", "is3", "if", "ich1", "il1", "ip", "kbs",
    "ktbc", "kclr", "kctab", "kdch1", "kdl1", "kcud1", "krmir", "kel", "ked", "kf0", "kf1", "kf10", "kf2", "kf3", "kf4", "kf5", "kf6", "kf7", "kf8",
    "kf9", "khome", "kich1", "kil1", "kcub1", "kll", "knp", "kpp", "kcuf1", "kind", "kri", "khts", "kcuu1", "rmkx", "smkx", "lf0", "lf1", "lf10",
    "lf2", "lf3", "lf4", "lf5", "lf6", "lf7", "lf8", "lf9", "rmm", "smm", "nel", "pad", "dch", "dl", "cud", "ich", "indn", "il", "cub", "cuf", "rin",
    "cuu", "pfkey", "pfloc", "pfx", "mc0", "mc4", "mc5", "rep", "rs1", "rs2", "rs3", "rf", "rc", "vpa", "sc", "ind", "ri", "sgr", "hts", "wind", "ht",
    "tsl", "uc", "hu", "iprog", "ka1", "ka3", "kb2", "kc1", "kc3", "mc5p", "rmp", "acsc", "pln", "kcbt", "smxon", "rmxon", "smam", "rmam", "xonc",
    "xoffc", "enacs", "smln", "rmln", "kbeg", "kcan", "kclo", "kcmd", "kcpy", "kcrt", "kend", "kent", "kext", "kfnd", "khlp", "kmrk", "kmsg", "kmov",
    "knxt", "kopn", "kopt", "kprv", "kprt", "krdo", "kref", "krfr", "krpl", "krst", "kres", "ksav", "kspd", "kund", "kBEG", "kCAN", "kCMD", "kCPY",
    "kCRT", "kDC", "kDL", "kslt", "kEND", "kEOL", "kEXT", "kFND", "kHLP", "kHOM", "kIC", "kLFT", "kMSG", "kMOV", "kNXT", "kOPT", "kPRV", "kPRT",
    "kRDO", "kRPL", "kRIT", "kRES", "kSAV", "kSPD", "kUND", "rfi", "kf11", "kf12", "kf13", "kf14", "kf15", "kf16", "kf17", "kf18", "kf19", "kf20",
    "kf21", "kf22", "kf23", "kf24", "kf25", "kf26", "kf27", "kf28", "kf29", "kf30", "kf31", "kf32", "kf33", "kf34", "kf35", "kf36", "kf37", "kf38",
    "kf39", "kf40", "kf41", "kf42", "kf43", "kf44", "kf45", "kf46", "kf47", "kf48", "kf49", "kf50", "kf51", "kf52", "kf53", "kf54", "kf55", "kf56",
    "kf57", "kf58", "kf59", "kf60", "kf61", "kf62", "kf63", "el1", "mgc", "smgl", "smgr", "fln", "sclk", "dclk", "rmclk", "cwin", "wingo", "hup",
    "dial", "qdial", "tone", "pulse", "hook", "pause", "wait", "u0", "u1", "u2", "u3", "u4", "u5", "u6", "u7", "u8", "u9", "op", "oc", "initc",
    "initp", "scp", "setf", "setb", "cpi", "lpi", "chr", "cvr", "defc", "swidm", "sdrfq", "sitm", "slm", "smicm", "snlq", "snrmq", "sshm", "ssubm",
    "ssupm", "sum", "rwidm", "ritm", "rlm", "rmicm", "rshm", "rsubm", "rsupm", "rum", "mhpa", "mcud1", "mcub1", "mcuf1", "mvpa", "mcuu1", "porder",
    "mcud", "mcub", "mcuf", "mcuu", "scs", "smgb", "smgbp", "smglp", "smgrp", "smgt", "smgtp", "sbim", "scsd", "rbim", "rcsd", "subcs", "supcs",
    "docr", "zerom", "csnm", "kmous", "minfo", "reqmp", "getm", "setaf", "setab", "pfxl", "devt", "csin", "s0ds", "s1ds", "s2ds", "s3ds", "smglr",
    "smgtb", "birep", "binel", "bicr", "colornm", "defbi", "endbi", "setcolor", "slines", "dispc", "smpch", "rmpch", "smsc", "rmsc", "pctrm", "scesc",
    "scesa", "ehhlm", "elhlm", "elohlm", "erhlm", "ethlm", "evhlm", "sgr1", "slength", "OTi2", "OTrs", "OTnl", "OTbc", "OTko", "OTma", "OTG2", "OTG3",
    "OTG1", "OTG4", "OTGR", "OTGL", "OTGU", "OTGD", "OTGH", "OTGV", "OTGC", "meml", "memu", "box1", 0};
enum { NBOOL = sizeof boolnames / sizeof *boolnames - 1, NNUM = sizeof numnames / sizeof *numnames - 1, NSTR = sizeof strnames / sizeof *strnames - 1 };
/* xterm-256color, compiled, from ncurses' terminfo.src (MIT-X11: licenses/ncurses.txt) */
static const char xterm256[] =
    "\036\002%\000&\000\017\000\235\001Z\006xterm-256color|xterm with 256 colors\000\000\001\000\000\001\000\000\000\001\000\000\000\000\001\001"
    "\000\000\000\000\000\000\000\001\000\000\001\000\001\001\000\000\000\000\000\000\000\000\001\000P\000\000\000\010\000\000\000\030\000\000"
    "\000\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\000\001\000\000\000\000\001\000\000\000\004\000\006\000\010\000\031\000\036\000&\000*\000.\000\377\3779\000J\000L"
    "\000P\000W\000\377\377Y\000f\000\377\377j\000n\000x\000|\000\377\377\377\377\200\000\204\000\211\000\216\000\377\377\240\000\245\000\252\000"
    "\377\377\257\000\264\000\271\000\276\000\307\000\313\000\322\000\377\377\344\000\351\000\357\000\365\000\377\377\377\377\377\377\007\001\377"
    "\377\377\377\377\377\031\001\377\377\035\001\377\377\377\377\377\377\037\001\377\377$\001\377\377\377\377\377\377\377\377(\001,\0012\0016"
    "\001:\001>\001D\001J\001P\001V\001\134\001`\001\377\377e\001\377\377i\001n\001s\001w\001~\001\377\377\205\001\211\001\221\001\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\231\001\242\001\253\001\377\377\256\001\267\001\300\001\311\001"
    "\322\001\333\001\344\001\355\001\366\001\377\001\377\377\377\377\377\377\010\002\014\002\021\002\026\002*\0023\002\377\377\377\377E\002H\002"
    "S\002V\002X\002[\002\270\002\377\377\273\002\377\377\377\377\377\377\377\377\275\002\301\002\305\002\311\002\315\002\377\377\377\377\321\002"
    "\377\377\006\003\377\377\377\377\012\003\020\003\377\377\377\377\377\377\377\377\377\377\026\003\377\377\377\377\377\377\377\377\377\377\032"
    "\003\036\003\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\042\003\377\377\377\377)\003\377\377\377\377\377\377\377\3770\0037"
    "\003>\003\377\377\377\377E\003\377\377L\003\377\377\377\377\377\377S\003\377\377\377\377\377\377\377\377\377\377Z\003`\003f\003m\003t\003{"
    "\003\202\003\212\003\222\003\232\003\242\003\252\003\262\003\272\003\302\003\311\003\320\003\327\003\336\003\346\003\356\003\366\003\376\003"
    "\006\004\016\004\026\004\036\004%\004,\0043\004:\004B\004J\004R\004Z\004b\004j\004r\004z\004\201\004\210\004\217\004\226\004\236\004\246\004"
    "\256\004\266\004\276\004\306\004\316\004\326\004\335\004\344\004\353\004\360\004\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\367\004\002\005\007\005"
    "\032\005\036\005'\005.\005\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\214\005\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\221\005\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\227\005\250\005\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\272\005\377\377\377\377\377\377\276\005\375\005\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377=\006\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377"
    "\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377\377T\006W\006\033[Z\000\007\000\015\000\033[%i%p1%d;%p2%dr\000\033["
    "3g\000\033[H\033[2J\000\033[K\000\033[J\000\033[%i%p1%dG\000\033[%i%p1%d;%p2%dH\000\012\000\033[H\000\033[\07725l\000\010\000\033[\07712l"
    "\033[\07725h\000\033[C\000\033[A\000\033[\07712;25h\000\033[P\000\033[M\000\033(0\000\033[5m\000\033[1m\000\033[\0771049h\033[22;0;0t\000"
    "\033[2m\000\033[4h\000\033[8m\000\033[7m\000\033[7m\000\033[4m\000\033[%p1%dX\000\033(B\000\033(B\033[m\000\033[\0771049l\033[23;0;0t\000"
    "\033[4l\000\033[27m\000\033[24m\000\033[\0775h$<100/>\033[\0775l\000\033[!p\033[\0773;4l\033[4l\033>\000\033[L\000\177\000\033[3~\000\033OB"
    "\000\033OP\000\033[21~\000\033OQ\000\033OR\000\033OS\000\033[15~\000\033[17~\000\033[18~\000\033[19~\000\033[20~\000\033OH\000\033[2~\000"
    "\033OD\000\033[6~\000\033[5~\000\033OC\000\033[1;2B\000\033[1;2A\000\033OA\000\033[\0771l\033>\000\033[\0771h\033=\000\033[\0771034l\000\033"
    "[\0771034h\000\033E\000\033[%p1%dP\000\033[%p1%dM\000\033[%p1%dB\000\033[%p1%d@\000\033[%p1%dS\000\033[%p1%dL\000\033[%p1%dD\000\033[%p1%dC"
    "\000\033[%p1%dT\000\033[%p1%dA\000\033[i\000\033[4i\000\033[5i\000%p1%c\033[%p2%{1}%-%db\000\033c\033]104\007\000\033[!p\033[\0773;4l\033[4l"
    "\033>\000\0338\000\033[%i%p1%dd\000\0337\000\012\000\033M\000%\077%p9%t\033(0%e\033(B%;\033[0%\077%p6%t;1%;%\077%p5%t;2%;%\077%p2%t;4%;%\077"
    "%p1%p3%|%t;7%;%\077%p4%t;5%;%\077%p7%t;8%;m\000\033H\000\011\000\033Ow\000\033Oy\000\033Ou\000\033Oq\000\033Os\000``aaffggiijjkkllmmnnooppqq"
    "rrssttuuvvwwxxyyzz{{||}}~~\000\033[Z\000\033[\0777h\000\033[\0777l\000\033OE\000\033OF\000\033OM\000\033[3;2~\000\033[1;2F\000\033[1;2H\000"
    "\033[2;2~\000\033[1;2D\000\033[6;2~\000\033[5;2~\000\033[1;2C\000\033[23~\000\033[24~\000\033[1;2P\000\033[1;2Q\000\033[1;2R\000\033[1;2S"
    "\000\033[15;2~\000\033[17;2~\000\033[18;2~\000\033[19;2~\000\033[20;2~\000\033[21;2~\000\033[23;2~\000\033[24;2~\000\033[1;5P\000\033[1;5Q"
    "\000\033[1;5R\000\033[1;5S\000\033[15;5~\000\033[17;5~\000\033[18;5~\000\033[19;5~\000\033[20;5~\000\033[21;5~\000\033[23;5~\000\033[24;5~"
    "\000\033[1;6P\000\033[1;6Q\000\033[1;6R\000\033[1;6S\000\033[15;6~\000\033[17;6~\000\033[18;6~\000\033[19;6~\000\033[20;6~\000\033[21;6~\000"
    "\033[23;6~\000\033[24;6~\000\033[1;3P\000\033[1;3Q\000\033[1;3R\000\033[1;3S\000\033[15;3~\000\033[17;3~\000\033[18;3~\000\033[19;3~\000\033"
    "[20;3~\000\033[21;3~\000\033[23;3~\000\033[24;3~\000\033[1;4P\000\033[1;4Q\000\033[1;4R\000\033[1K\000\033[\07769l\000\033[%i%d;%dR\000\033["
    "6n\000\033[\077%[;0123456789]c\000\033[c\000\033[39;49m\000\033]104\007\000\033]4;%p1%d;rgb:%p2%{255}%*%{1000}%/%2.2X/%p3%{255}%*%{1000}%/%2"
    ".2X/%p4%{255}%*%{1000}%/%2.2X\033\134\000\033[3m\000\033[23m\000\033[\07769h\033[%i%p1%ds\000\033[\07769h\033[%i;%p1%ds\000\033[<\000\033[%"
    "\077%p1%{8}%<%t3%p1%d%e%p1%{16}%<%t9%p1%{8}%-%d%e38;5;%p1%d%;m\000\033[%\077%p1%{8}%<%t4%p1%d%e%p1%{16}%<%t10%p1%{8}%-%d%e48;5;%p1%d%;m\000"
    "\033[\07769h\033[%i%p1%d;%p2%ds\000\033l\000\033m\000";

/* the TERMTYPE of the public <term.h>, which some programs read directly */
struct term {
    char *term_names, *str_table; char *bools; short *nums; char **strs; char *ext_table; char **ext_names;
    unsigned short nb, nn, ns, ext_b, ext_n, ext_s;
};
struct term *cur_term;
static int16_t s16(const uint8_t *p) { return (int16_t)(p[0] | p[1] << 8); }
static struct term *parse(const char *d, size_t n) {
    const uint8_t *p = (const uint8_t *)d; if (n < 12) return 0;
    int magic = s16(p), names = s16(p + 2), nb = s16(p + 4), nn = s16(p + 6), ns = s16(p + 8), size = s16(p + 10), wide = magic == 0x21e ? 4 : 2;
    if ((magic != 0x11a && wide == 2) || names < 1 || nb < 0 || nn < 0 || ns < 0 || size < 0) return 0;
    size_t bools = 12 + (size_t)names, nums = bools + (size_t)nb, offs, tab; nums += nums & 1; offs = nums + (size_t)(nn * wide); tab = offs + (size_t)ns * 2;
    if (tab + (size_t)size > n || (size && d[tab + (size_t)size - 1])) return 0;   /* (every string ends inside the table) */
    struct term *t = calloc(1, sizeof *t);
    t->nb = (unsigned short)(nb > NBOOL ? NBOOL : nb); t->nn = (unsigned short)(nn > NNUM ? NNUM : nn); t->ns = (unsigned short)(ns > NSTR ? NSTR : ns);
    t->term_names = strndup(d + 12, (size_t)names); t->str_table = malloc((size_t)size + 1); memcpy(t->str_table, d + tab, (size_t)size);
    t->bools = calloc(NBOOL, 1); t->nums = malloc(NNUM * sizeof(short)); t->strs = calloc(NSTR, sizeof(char *));
    for (int i = 0; i < t->nb; i++) t->bools[i] = d[bools + (size_t)i] == 1;
    for (int i = 0; i < NNUM; i++) {
        const uint8_t *q = p + nums + i * wide; int v = i >= t->nn ? -1 : wide == 2 ? s16(q) : (int)(q[0] | q[1] << 8 | q[2] << 16 | (uint32_t)q[3] << 24);
        t->nums[i] = (short)(v > 32767 ? 32767 : v);
    }
    for (int i = 0; i < t->ns; i++) { int o = s16(p + offs + 2 * i); t->strs[i] = o >= 0 && o < size ? t->str_table + o : 0; }
    return t;
}
static char *load(const char *dir, const char *name, size_t *n) {
    char p[1100]; int fd = -1;
    for (int hex = 0; hex < 2 && fd < 0; hex++) { snprintf(p, sizeof p, hex ? "%s/%02x/%s" : "%s/%c/%s", dir, (unsigned char)*name, name); fd = open(p, O_RDONLY); }
    if (fd < 0) return 0;
    char *b = malloc(32768); ssize_t r = b ? read(fd, b, 32768) : -1; close(fd);
    if (r <= 0) { free(b); return 0; }
    *n = (size_t)r; return b;
}
int setupterm(const char *name, int fd, int *err) {
    struct term *t = 0; size_t n = 0; char home[1024]; const char *h = getenv("HOME"), *ti = getenv("TERMINFO");
    if (!name) name = getenv("TERM"); if (!name) name = "unknown";
    snprintf(home, sizeof home, "%s/.terminfo", h ? h : "");
    const char *dirs[] = {ti ? ti : home, home, "/etc/terminfo", "/lib/terminfo", "/usr/share/terminfo", "/usr/local/share/terminfo"};
    if (*name && !strchr(name, '/')) for (size_t i = 0; i < sizeof dirs / sizeof *dirs && !t; i++) { char *d = load(dirs[i], name, &n); if (d) t = parse(d, n); free(d); }
    if (!t && !strncmp(name, "xterm", 5)) t = parse(xterm256, sizeof xterm256 - 1);
    if (err) *err = t ? 1 : 0;
    if (!t) { if (!err) { fprintf(stderr, "'%s': unknown terminal type.\n", name); exit(1); } return -1; }
    cur_term = t; return 0;
}
struct term *set_curterm(struct term *t) { struct term *o = cur_term; cur_term = t; return o; }
int del_curterm(struct term *t) { if (!t) return -1; if (t == cur_term) cur_term = 0; free(t->term_names); free(t->str_table); free(t->bools); free(t->nums); free(t->strs); free(t); return 0; }
static int find(char *const *names, const char *s) { for (int i = 0; names[i]; i++) if (!strcmp(names[i], s)) return i; return -1; }
int tigetflag(const char *s) { int i = find(boolnames, s); return i < 0 ? -1 : cur_term && cur_term->bools[i]; }
int tigetnum(const char *s) { int i = find(numnames, s); return i < 0 ? -2 : cur_term ? cur_term->nums[i] : -1; }
char *tigetstr(const char *s) { int i = find(strnames, s); return i < 0 ? (char *)-1 : cur_term ? cur_term->strs[i] : 0; }
