/* a terminal as an emulator opens it: openpty, a copy of this process with the slave as its terminal, a shell in it */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <fcntl.h>
#include <signal.h>
int openpty(int *, int *, char *, struct termios *, struct winsize *);
static volatile int children; static void child(int s) { children++; }
int main(void) {
    int m, s, fails = 0, st = 0, up[2]; char name[128] = "", out[4096] = ""; struct winsize z = {30, 100, 0, 0}, got = {0}; struct termios t;
    if (openpty(&m, &s, name, 0, &z)) { perror("openpty"); return 77; }   /* (Windows has none) */
#define CHECK(c, what) do { if (!(c)) { printf("FAIL %s\n", what); fails++; } } while (0)
    CHECK(!ioctl(s, TIOCGWINSZ, &got) && got.ws_row == 30 && got.ws_col == 100, "the size it was opened with");
    CHECK(!tcgetattr(s, &t) && (t.c_lflag & (ECHO | ICANON)) == (ECHO | ICANON) && t.c_cc[VINTR] == 3 && (t.c_cflag & CSIZE) == CS8, "a new terminal echoes and edits lines");
    t.c_lflag &= ~(tcflag_t)ECHO; CHECK(!tcsetattr(s, TCSANOW, &t) && !tcgetattr(m, &t) && !(t.c_lflag & ECHO) && t.c_lflag & ICANON, "no echo, and the rest as it was");
    CHECK(isatty(s) && !strncmp(name, "/dev/", 5), "its name"); pipe(up); fcntl(up[1], F_SETFD, FD_CLOEXEC);
    signal(SIGCHLD, child); int pid = fork(); if (pid < 0) { perror("fork"); return 77; }
    if (!pid) {
        close(m); close(up[0]); setsid(); ioctl(s, TIOCSCTTY, 0); for (int i = 0; i < 3; i++) dup2(s, i);
        execl("/bin/sh", "-sh", "-c", "test -t 0 && stty size </dev/tty && read x && echo got:$x; exit 7", (char *)0); write(up[1], "x", 1); _exit(99);
    }
    close(s); close(up[1]); char c; CHECK(read(up[0], &c, 1) == 0, "exec closes what is closed on exec"); write(m, "hello\n", 6);
    for (long n, k = 0; k < 4000 && (n = read(m, out + k, (size_t)(4095 - k))) > 0; k += n) out[k + n] = 0;
    waitpid(pid, &st, 0); for (int i = 0; i < 200 && !children; i++) usleep(10000); CHECK(children, "SIGCHLD"); CHECK(WIFEXITED(st) && WEXITSTATUS(st) == 7, "its exit status"); CHECK(strstr(out, "30 100") && strstr(out, "got:hello"), "what the shell wrote"); if (fails) printf("[%s]\n", out);
    printf(fails ? "PTY FAIL (%d)\n" : "PTY OK\n", fails); return fails != 0;
}
