#!/usr/bin/env python3
"""api-surface.py [--check]: counts what Scion's libraries implement, from the sources, and writes docs/api-surface.md.

The numbers are counts of Objective-C classes and methods (`@implementation`, `- (` and `+ (` declarations) and of
public Swift types and functions in each source folder. They say how big each part is and let you watch it grow; they
are not a percentage of Apple's API (Apple does not publish a complete list, and Scion does not read one).
--check exits 1 if docs/api-surface.md is out of date (for CI); without it the file is rewritten."""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'docs', 'api-surface.md')
# (name shown, folder under src, what the folder is)
OBJC = [('Foundation', 'foundation'), ('AppKit, CoreGraphics, CoreText, CoreLocation, IOKit', 'appkit'),
        ('Metal, Metal 4, MetalFX', 'metal'), ('GameController', 'gamecontroller'), ('Objective-C runtime', 'objc')]
IMPL = re.compile(r'^@implementation\s+([A-Za-z_]\w*)\s*(\(\s*(\w*)\s*\))?', re.M)
METHOD = re.compile(r'^[-+]\s*\(', re.M)
SWIFT_TYPE = re.compile(r'^\s*(?:public|open)\s+(?:final\s+)?(?:struct|class|enum|protocol|actor|typealias)\s+(\w+)', re.M)
SWIFT_FUNC = re.compile(r'^\s*(?:public|open)\s+(?:(?:static|final|mutating|nonisolated|override)\s+)*(?:func|var|let|init|subscript)\b', re.M)


def files(folder, exts):
    for d, _, fs in os.walk(folder):
        for f in sorted(fs):
            if f.endswith(exts):
                yield os.path.join(d, f)


def objc(folder):
    classes, cats, methods, nfiles = set(), 0, 0, 0
    for p in files(folder, ('.m', '.mm')):
        s = open(p, errors='replace').read()
        nfiles += 1
        for m in IMPL.finditer(s):
            if m.group(2) and m.group(3):
                cats += 1                      # a category adds methods to a class that is defined elsewhere
            else:
                classes.add(m.group(1))
        methods += len(METHOD.findall(s))
    return len(classes), cats, methods, nfiles


def swift(folder):
    types, members, nfiles = set(), 0, 0
    for p in files(folder, ('.swift',)):
        s = open(p, errors='replace').read()
        nfiles += 1
        types.update(SWIFT_TYPE.findall(s))
        members += len(SWIFT_FUNC.findall(s))
    return len(types), members, nfiles


def build():
    src = os.path.join(ROOT, 'src')
    out = ['# API surface', '',
           'What Scion\'s libraries implement, counted from the sources by [`scripts/api-surface.py`](../scripts/api-surface.py)',
           '(`python3 scripts/api-surface.py` rewrites this page; CI can run it with `--check`). Counts show how big each part',
           'is and how it grows. They are **not a percentage of Apple\'s API**: Apple publishes no complete list to measure',
           'against, and Scion does not copy one. For what a given app lacks, see [compatibility.md](compatibility.md#when-an-app-does-not-start).', '',
           '## Objective-C and C libraries', '',
           '| Library (source folder) | Classes | Categories | Methods | Files |', '|---|---:|---:|---:|---:|']
    for name, sub in OBJC:
        c, k, m, n = objc(os.path.join(src, sub))
        out.append(f'| {name} (`src/{sub}`) | {c} | {k} | {m} | {n} |')
    out += ['', '## Swift libraries', '', '| Library (source folder) | Public types | Public members | Files |', '|---|---:|---:|---:|']
    sw = os.path.join(src, 'swift')
    for sub in sorted(os.listdir(sw)):
        p = os.path.join(sw, sub)
        if os.path.isdir(p):
            t, m, n = swift(p)
            out.append(f'| {sub} (`src/swift/{sub}`) | {t} | {m} | {n} |')
    t, m, n = swift(sw)   # every file below src/swift, folders included
    out.append(f'| **All Swift sources** | {t} | {m} | {n} |')
    out += ['', 'Methods are counted by declaration (`- (` and `+ (` at the start of a line). A category adds methods to a class',
            'defined elsewhere. A Swift "member" is a public `func`, `var`, `let`, `init` or `subscript`; "All Swift sources"',
            'also counts the loose files in `src/swift` that belong to no folder above.', '']
    return '\n'.join(out)


if __name__ == '__main__':
    text = build()
    if '--check' in sys.argv:
        old = open(OUT).read() if os.path.exists(OUT) else ''
        sys.exit(0 if old == text else (print('docs/api-surface.md is out of date: run scripts/api-surface.py') or 1))
    open(OUT, 'w').write(text)
    print(text)
