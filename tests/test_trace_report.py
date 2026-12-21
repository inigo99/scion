#!/usr/bin/env python3
"""Checks scripts/trace-report.py on a made-up log and on a fake scion that prints one. Run: python3 tests/test_trace_report.py"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
TR = os.path.join(HERE, '..', 'scripts', 'trace-report.py')
LOG = """[scion] unimplemented import: _CGImageFoo
[msg] -[NSFoo bar] (not implemented)
[msg] -[NSFoo ok]
[tolerant] -bar to NSFoo
[tolerant] -bar to NSFoo
[tolerant] +baz to NSBar
App error: something broke
"""
def run(*args, **kw):
    return subprocess.run([sys.executable, '-I', TR, *args], capture_output=True, text=True, **kw)
r = run('--parse', '-', input=LOG)
assert r.returncode == 0, r.stderr
out = r.stdout
assert '| `-[NSFoo bar]` | 3 |' in out, out     # one [msg] line and two [tolerant] lines
assert '| `+[NSBar baz]` | 1 |' in out
assert '`_CGImageFoo`' in out and 'NSFoo' in out
assert '-[NSFoo ok]' not in out                  # implemented methods are not listed
with tempfile.TemporaryDirectory() as d:        # running an app: a fake scion that fails after printing the log
    fake = os.path.join(d, 'scion')
    open(fake, 'w').write('#!/bin/sh\ncat <<"X" >&2\n' + LOG + 'X\nexit 3\n')
    os.chmod(fake, 0o755)
    r = run('--scion', fake, '--seconds', '5', '--', 'Some.app')
    assert 'Exit status: `3`' in r.stdout and 'App error: something broke' in r.stdout, r.stdout
r = run('--parse', '-', '--shims', input=LOG)
assert 'shim -[NSFoo bar] = 0' in r.stdout and 'shim +[NSBar baz] = 0' in r.stdout, r.stdout
assert 'shim' not in run('--parse', '-', input=LOG).stdout.replace('shims.conf', '')   # only on request
print('ok')
