#!/usr/bin/env python3
"""Checks scripts/wanted.py on made-up reports. Run: python3 tests/test_wanted.py"""
import os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
W = os.path.join(HERE, '..', 'scripts', 'wanted.py')
with tempfile.TemporaryDirectory() as d:
    a, b = os.path.join(d, 'a.log'), os.path.join(d, 'b.md')
    open(a, 'w').write('[tolerant] -bar to NSFoo\n[tolerant] +make to NSFoo\n[msg] -[NSFoo bar] (not implemented)\n[scion] unimplemented import: _CGFoo\n')
    open(b, 'w').write('| `-[NSFoo bar]` | 3 |\n| `-[NSBaz qux:]` | 1 |\nshim -[NSBaz qux:] = 0\n- `_CGFoo`\n')
    gh = os.path.join(d, 'gh')   # a fake gh: no issue exists yet, and anything it is asked to post would be recorded
    open(gh, 'w').write('#!/bin/sh\necho "$@" >> ' + d + '/gh.calls\necho "[]"\n'); os.chmod(gh, 0o755)
    r = subprocess.run([sys.executable, '-I', W, '--logs', a, b, '--create', '2'], capture_output=True, text=True,
                       env=dict(os.environ, PATH=d + os.pathsep + os.environ['PATH']))
    assert r.returncode == 0, r.stderr
    out = r.stdout
    assert '| `-[NSFoo bar]` | 2 |' in out, out          # the same method in two reports counts twice, in one report once
    assert '| `-[NSBaz qux:]` | 1 |' in out and '| `+[NSFoo make]` | 1 |' in out
    assert '`_CGFoo`: 2 reports' in out
    assert '(dry run) would create: Implement -[NSFoo bar]' in out
    calls = open(os.path.join(d, 'gh.calls')).read()
    assert "title=" not in calls, calls                    # without --yes nothing is posted
print('ok')
