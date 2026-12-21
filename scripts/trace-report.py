#!/usr/bin/env python3
"""trace-report.py [options] -- APP [args...]   (or: trace-report.py --parse LOG)

Runs a macOS app under Scion with the diagnosing switches on and prints what it is missing, most wanted first: the
Objective-C methods no class implements (SCION_TOLERANT / SCION_TRACE_MSG), the imports no library exports
(SCION_TRACE), and the last lines of output if it crashed. The output is Markdown, ready to paste into an issue or
to pick the next thing to implement. It only reads Scion's logs: it changes nothing in the app.

  --scion PATH     the scion executable (default: bin/scion next to this repo, else `scion` on PATH)
  --arch ARCH      x86_64 or arm64 (sets SCION_ARCH)
  --seconds N      stop the app after N seconds (default 20; the app is closed with SIGTERM, then killed)
  --parse LOG      do not run anything: read a log saved earlier ('-' is standard input)
  --top N          show N rows per section (default 40)
  --shims          also print a shims.conf that answers every missing method with 0/nil (docs/shims.md), to try the app
                   without them: edit the lines whose value matters (YES, a number)
"""
import argparse, collections, os, re, shutil, signal, subprocess, sys, time

TOLERANT = re.compile(r'^\[tolerant\] ([-+])(\S+) to (\S+)')
MSG = re.compile(r'^\[msg\] ([-+])\[(\S+) (\S+)\] \(not implemented\)')
IMPORT = re.compile(r'^\[scion\] unimplemented import: (\S+)')


def parse(lines):
    """-> (selectors, imports): selectors maps ('-', 'Class', 'sel') to the times seen; imports is a set of symbols."""
    sels, imports = collections.Counter(), set()
    for line in lines:
        line = line.rstrip('\n')
        m = TOLERANT.match(line)
        if m:
            sels[(m.group(1), m.group(3), m.group(2))] += 1
            continue
        m = MSG.match(line)
        if m:
            sels[(m.group(1), m.group(2), m.group(3))] += 1
            continue
        m = IMPORT.match(line)
        if m:
            imports.add(m.group(1))
    return sels, imports


def report(sels, imports, tail, status, top):
    out = ['## What this app is missing', '']
    if status is not None:
        out += [f'Exit status: `{status}`', '']
    by_class = collections.Counter()
    for (_, cls, _), n in sels.items():
        by_class[cls] += n
    out.append(f'### Objective-C methods nothing implements ({len(sels)})')
    out.append('')
    if sels:
        out += ['| method | sent |', '|---|---:|']
        for (kind, cls, sel), n in sorted(sels.items(), key=lambda kv: (-kv[1], kv[0]))[:top]:
            out.append(f'| `{kind}[{cls} {sel}]` | {n} |')
        out += ['', 'Classes with the most missing methods: ' +
                ', '.join(f'`{c}` ({n})' for c, n in by_class.most_common(8)), '']
    else:
        out += ['None seen.', '']
    out.append(f'### Imports no library exports ({len(imports)})')
    out.append('')
    if imports:
        out += [f'- `{s}`' for s in sorted(imports)[:top]]
        if len(imports) > top:
            out.append(f'- ... and {len(imports) - top} more')
        out.append('')
    else:
        out += ['None seen (imports are logged only with SCION_TRACE=1, which this script sets when it runs the app).', '']
    if tail:
        out += ['### Last lines of output', '', '```', *tail, '```', '']
    return '\n'.join(out)


def find_scion():
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'bin', 'scion')
    if os.path.exists(here):
        return os.path.abspath(here)
    return shutil.which('scion')


def run(cmd, seconds, env):
    p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, errors='replace',
                         env=env, start_new_session=True)
    lines = []
    deadline = time.time() + seconds
    import threading
    t = threading.Thread(target=lambda: lines.extend(p.stderr), daemon=True)
    t.start()
    while p.poll() is None and time.time() < deadline:
        time.sleep(0.1)
    if p.poll() is None:   # still running: it got as far as it could in the time given
        os.killpg(p.pid, signal.SIGTERM)
        try:
            p.wait(3)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait()
    t.join(2)
    return lines, p.returncode


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--scion')
    ap.add_argument('--arch', choices=['x86_64', 'arm64'])
    ap.add_argument('--seconds', type=float, default=20)
    ap.add_argument('--parse')
    ap.add_argument('--top', type=int, default=40)
    ap.add_argument('--shims', action='store_true')
    ap.add_argument('app', nargs=argparse.REMAINDER)
    a = ap.parse_args()
    if a.parse:
        lines = sys.stdin.readlines() if a.parse == '-' else open(a.parse, errors='replace').readlines()
        status = None
    else:
        cmd = [a.scion or find_scion() or sys.exit('trace-report: no scion executable found (use --scion)')]
        app = a.app[1:] if a.app[:1] == ['--'] else a.app
        if not app:
            ap.error('give the app to run after --, or --parse LOG')
        env = dict(os.environ, SCION_TOLERANT='1', SCION_TRACE_MSG='1', SCION_TRACE='1')
        if a.arch:
            env['SCION_ARCH'] = a.arch
        lines, status = run(cmd + app, a.seconds, env)
    sels, imports = parse(lines)
    # the tail is useful when the app ended by itself with an error; trace lines are noise there
    quiet = [l.rstrip('\n') for l in lines if not l.startswith(('[msg]', '[scion]', '[tolerant]', '[trace]'))]
    tail = quiet[-15:] if status not in (None, 0, -signal.SIGTERM) else []
    print(report(sels, imports, tail, status, a.top))
    if a.shims and sels:
        print('### shims.conf to try\n\n```')
        for (kind, cls, sel), _ in sorted(sels.items(), key=lambda kv: (-kv[1], kv[0]))[:a.top]:
            print(f'shim {kind}[{cls} {sel}] = 0')
        print('```')


if __name__ == '__main__':
    main()
