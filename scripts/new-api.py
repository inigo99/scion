#!/usr/bin/env python3
"""new-api.py "-[NSFoo bar:baz:]" [--returns TYPE] [--args "TYPE,TYPE"] [--dry-run]

Adds the stub of a missing Objective-C method to the file that implements its class, with a TODO and a default return
value, and prints the test to add next. Start from the output of `scion diagnose` or scripts/trace-report.py:

  scripts/new-api.py "-[NSFoo bar:baz:]" --returns BOOL --args "NSString *,NSInteger"
  scripts/new-api.py "+[NSFoo sharedFoo]" --returns id

--returns   the C type the method returns (default: void when it is not given: check Apple's documentation first)
--args      the types of the arguments, in order, comma separated (default: id)
--dry-run   print what would change and change nothing

It never writes the body: that comes from Apple's public documentation and the behavior you observe, never from the
disassembly of Apple's software (CONTRIBUTING.md). If the class has no implementation anywhere it says so: a whole new
class goes in a new file listed in src/build.sh.
"""
import argparse, os, re, subprocess, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ZERO = {'void': None, 'BOOL': 'NO', 'bool': 'false', 'id': 'nil', 'Class': 'Nil', 'SEL': '0', 'instancetype': 'nil'}


def default(rtype):
    t = rtype.strip()
    if t in ZERO:
        return ZERO[t]
    if t.endswith('*') or t.startswith('NSString') or t.endswith('Ref'):
        return 'nil' if t.endswith('*') else 'NULL'
    if t in ('NSInteger', 'NSUInteger', 'int', 'long', 'unsigned', 'unsigned int', 'unsigned long', 'size_t', 'CGFloat',
             'double', 'float', 'NSTimeInterval', 'int32_t', 'uint32_t', 'int64_t', 'uint64_t', 'NSComparisonResult'):
        return '0'
    return '(%s){0}' % t   # a struct


def parse(sig):
    m = re.fullmatch(r'\s*([-+])\s*\[\s*(\w+)\s+([\w:]+)\s*\]\s*', sig)
    if not m:
        sys.exit('new-api: expected "-[Class selector]" or "+[Class selector]", got: ' + sig)
    return m.group(1), m.group(2), m.group(3)


def method_text(kind, name, sel, rtype, atypes):
    parts = [p for p in sel.split(':')]
    if ':' not in sel:
        head = sel
        if atypes:
            sys.exit('new-api: a selector without colons takes no arguments')
    else:
        n = sel.count(':')
        atypes = (atypes + ['id'] * n)[:n] if atypes else ['id'] * n
        head = ' '.join('%s:(%s)a%d' % (parts[i], atypes[i], i + 1) for i in range(n))
    ret = default(rtype)
    body = '    /* TODO: implement from Apple\'s public documentation and observed behavior, not from disassembly */\n'
    if ret is not None:
        body += '    return %s;\n' % ret
    return '%s (%s)%s {\n%s}\n' % (kind, rtype, head, body)


def find_impl(cls):
    """-> (path, text, start of the @end that closes the main @implementation) or None"""
    files = subprocess.run(['grep', '-rlE', r'^@implementation\s+%s\b' % cls, '--include=*.m', '--include=*.mm', 'src'],
                           cwd=ROOT, capture_output=True, text=True).stdout.split()
    for f in sorted(files):
        text = open(os.path.join(ROOT, f)).read()
        for m in re.finditer(r'^@implementation\s+%s\s*(?:\(([^)]*)\))?' % cls, text, re.M):
            if m.group(1) is None:   # the class itself, not a category
                end = re.compile(r'^@end', re.M).search(text, m.end())
                if end:
                    return f, text, end.start()
    return None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('sig')
    ap.add_argument('--returns', default='void')
    ap.add_argument('--args', default='')
    ap.add_argument('--dry-run', action='store_true')
    a = ap.parse_args()
    kind, cls, sel = parse(a.sig)
    atypes = [t.strip() for t in a.args.split(',') if t.strip()]
    stub = method_text(kind, cls, sel, a.returns, atypes)
    found = find_impl(cls)
    if not found:
        sys.exit(f'new-api: no @implementation of {cls} under src/. A class that does not exist yet goes in a new file '
                 'listed in src/build.sh; the existing ones are in src/foundation, src/appkit and src/swift.')
    f, text, end = found
    if re.search(r'^[-+]\s*\([^)]*\)\s*%s\b' % re.escape(sel.split(':')[0]), text[:end], re.M) and \
       re.search(r'^%s\s*\([^)]*\)\s*%s\b' % (re.escape(kind), re.escape(sel.split(':')[0])), text[:end], re.M):
        print(f'new-api: {f} may already define {kind}{sel}: check before adding another', file=sys.stderr)
    new = text[:end] + ('\n' if not text[:end].endswith('\n\n') else '') + stub + '\n' + text[end:]
    print(f'{f}: add to @implementation {cls}:\n\n{stub}')
    if not a.dry_run:
        open(os.path.join(ROOT, f), 'w').write(new)
        print(f'written: {f}')
    print('Next:\n'
          '  1. write the body (Apple\'s documentation is the source; see CONTRIBUTING.md),\n'
          f'  2. test it: a few lines in tests/objc/ calling {a.sig.strip()} and a line in tests/cases.txt (docs/testing.md),\n'
          '  3. python3 scripts/api-surface.py       # refresh docs/api-surface.md\n'
          '  4. run the suite for the architectures you touched, then open the pull request')


if __name__ == '__main__':
    main()
