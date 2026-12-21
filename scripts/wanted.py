#!/usr/bin/env python3
"""wanted.py [--issues] [--logs FILE...] [--top N] [--create N --yes] [--repo OWNER/REPO]

Ranks what the apps people tried are missing, across all of them: the Objective-C methods nothing implements and the
imports no library exports, each with the number of apps (reports) that need it. The sources are
  --logs FILE...   logs or reports saved from `scion diagnose`, scripts/trace-report.py or SCION_TOLERANT runs
  --issues         the compatibility reports on GitHub (issues labelled `app`), read with `gh api` (REST)
The output is Markdown. `--create N` turns the first N methods into "Implement -[Class selector]" issues labelled
`good first issue` and `wanted-api`, skipping the ones that already have an issue; it only lists them unless --yes is
given (it posts under your account). The point: a contributor sees one list of the next most useful things to implement.
"""
import argparse, collections, json, re, subprocess, sys

TOLERANT = re.compile(r'\[tolerant\] ([-+])(\S+) to (\w+)')
MSG = re.compile(r'\[msg\] ([-+])\[(\w+) (\S+)\] \(not implemented\)')
ROW = re.compile(r'`([-+])\[(\w+) ([^\]\s]+)\]`')            # a row of the report tables, and shim lines
SHIM = re.compile(r'^shim ([-+])\[(\w+) ([^\]\s]+)\]', re.M)
IMPORT = re.compile(r'unimplemented import: (\w+)')


def scan(text):
    """-> (methods, imports) found in one report"""
    meth, imps = set(), set()
    for m in TOLERANT.finditer(text):
        meth.add(f'{m.group(1)}[{m.group(3)} {m.group(2)}]')
    for rx in (MSG, ROW, SHIM):
        for m in rx.finditer(text):
            meth.add(f'{m.group(1)}[{m.group(2)} {m.group(3)}]')
    for m in IMPORT.finditer(text):
        imps.add(m.group(1))
    for m in re.finditer(r'^- `(_\w+)`$', text, re.M):   # the import list of a report
        imps.add(m.group(1))
    return meth, imps


def gh(args):
    r = subprocess.run(['gh', 'api', *args], capture_output=True, text=True)
    if r.returncode:
        sys.exit('wanted: gh api failed: ' + r.stderr.strip()[:300])
    return json.loads(r.stdout)


def issue_reports(repo):
    out = []
    page = 1
    while True:
        batch = gh([f'repos/{repo}/issues?labels=app&state=all&per_page=100&page={page}'])
        out += [(f'#{i["number"]}', i.get('body') or '') for i in batch if 'pull_request' not in i]
        if len(batch) < 100:
            return out
        page += 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--logs', nargs='*', default=[])
    ap.add_argument('--issues', action='store_true')
    ap.add_argument('--repo', default='inigo99/scion')
    ap.add_argument('--top', type=int, default=30)
    ap.add_argument('--create', type=int, default=0)
    ap.add_argument('--yes', action='store_true')
    a = ap.parse_args()
    reports = [(f, open(f, errors='replace').read()) for f in a.logs]
    if a.issues:
        reports += issue_reports(a.repo)
    if not reports:
        ap.error('give --logs FILE... or --issues')
    methods, imports = collections.defaultdict(set), collections.defaultdict(set)
    for name, text in reports:
        m, i = scan(text)
        for x in m: methods[x].add(name)
        for x in i: imports[x].add(name)
    rank = sorted(methods.items(), key=lambda kv: (-len(kv[1]), kv[0]))
    print(f'## Most wanted ({len(reports)} reports)\n\n### Objective-C methods\n')
    print('| method | reports | where |\n|---|---:|---|')
    for k, v in rank[:a.top]:
        print(f'| `{k}` | {len(v)} | {", ".join(sorted(v)[:6])} |')
    print('\n### Imports\n')
    for k, v in sorted(imports.items(), key=lambda kv: (-len(kv[1]), kv[0]))[:a.top]:
        print(f'- `{k}`: {len(v)} reports')
    if a.create:
        have = {i['title'] for i in gh([f'repos/{a.repo}/issues?labels=wanted-api&state=all&per_page=100'])}
        for k, v in rank[:a.create]:
            title = f'Implement {k}'
            if title in have:
                continue
            body = (f'Apps that run into `{k}`: {", ".join(sorted(v))}.\n\n'
                    'How: [docs/porting-an-app.md](../blob/main/docs/porting-an-app.md). `scripts/new-api.py "' + k + '"` adds the stub; '
                    'write the body from Apple\'s public documentation (see CONTRIBUTING.md), add a test, refresh docs/api-surface.md.\n')
            if not a.yes:
                print(f'\n(dry run) would create: {title}')
                continue
            gh([f'repos/{a.repo}/issues', '-f', f'title={title}', '-f', f'body={body}',
                '-f', 'labels[]=good first issue', '-f', 'labels[]=wanted-api'])
            print(f'\ncreated: {title}')


if __name__ == '__main__':
    main()
