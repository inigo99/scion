#!/usr/bin/env python3
"""corpus.py FIXTURES EXPECTATIONS.tsv AIR2SPV OUT.tsv
Runs air2spv on each entry of metal2vulkan's public AIR fixtures (Metal shaders compiled by Apple's compiler: typed-
pointer AIR text, assembled with llvm-as-20 and packed one entry per metallib) and checks each SPIR-V module with
spirv-val (Vulkan 1.3). OUT.tsv: fixture, entry, metal2vulkan's own result on lavapipe, air2spv's (ok, refused,
crashed, invalid), and the first line of why. scripts/air-corpus.sh runs it."""
import collections, csv, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mkmetallib import pack

fixtures, tsv, air2spv, out = sys.argv[1:5]
by_fixture = collections.defaultdict(list)
for r in csv.DictReader(open(tsv), delimiter='\t'):
    by_fixture[r['fixture']].append(r)
work = tempfile.mkdtemp()
bc, ml, spv = (os.path.join(work, n) for n in ('m.bc', 'e.metallib', 'e.spv'))
rows = []
unstable = []   # entries whose SPIR-V differs between two runs (every 10th ok entry is run twice)
for fx, entries in sorted(by_fixture.items()):
    src = os.path.join(fixtures, fx)
    if os.path.exists(src[:-3] + '.air.ll'):  # the module as Apple's compiler wrote it
        src = src[:-3] + '.air.ll'
    p = subprocess.run(['llvm-as-20', src, '-o', bc], capture_output=True, text=True)
    for r in entries:
        m2v, why = r['lavapipe'], ''
        if p.returncode:
            res, why = 'unreadable', p.stderr.strip().splitlines()[0]
        else:
            open(ml, 'wb').write(pack([(r['entry'], 2, open(bc, 'rb').read())]))
            t = subprocess.run([air2spv, ml, spv], capture_output=True, text=True, timeout=120)
            if t.returncode not in (0, 1):
                res, why = 'crashed', (t.stderr.strip().splitlines() or [f'exit {t.returncode}'])[-1]
            elif not any(l.split(' ')[0] == r['entry'] for l in t.stdout.splitlines()):
                res, why = 'refused', next((l for l in t.stderr.splitlines() if l.startswith('air2spv:')), t.stderr.strip())
            else:
                v = subprocess.run(['spirv-val', '--target-env', 'vulkan1.3', '--scalar-block-layout', spv],
                                   capture_output=True, text=True)
                res = 'ok' if v.returncode == 0 else 'invalid'
                if res == 'ok' and len(rows) % 10 == 0:   # the translator must not depend on addresses (ASLR) or on timing
                    first = open(spv, 'rb').read()
                    subprocess.run([air2spv, ml, spv], capture_output=True, timeout=120)
                    if open(spv, 'rb').read() != first:
                        unstable.append(f'{fx} {r["entry"]}')
                why = '' if v.returncode == 0 else (v.stderr or v.stdout).strip().splitlines()[0]
        rows.append((fx, r['entry'], m2v, res, why.replace('\t', ' ')[:200]))
with open(out, 'w') as f:
    f.write('fixture\tentry\tmetal2vulkan\tair2spv\twhy\n')
    f.writelines('\t'.join(r) + '\n' for r in rows)
c = collections.Counter(r[3] for r in rows)
both = sum(1 for r in rows if r[2] == 'ok')
if unstable:
    print('NOT DETERMINISTIC (different SPIR-V on a second run):\n  ' + '\n  '.join(unstable))
print(f'{len(rows)} entries: ' + ', '.join(f'{n} {k}' for k, n in c.most_common()) +
      f'; air2spv translates {sum(1 for r in rows if r[2] == "ok" and r[3] == "ok")} of the {both} metal2vulkan does')
sys.exit(1 if unstable else 0)
