#!/usr/bin/env python3
"""The web's list of apps (site/apps.json) says of each app what Scion's window says (src/known.h), and the apps to get (src/catalog.h) are among those that work."""
import json, os, re, sys
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); read = lambda p: open(os.path.join(R, p), encoding='utf-8').read()
apps = json.loads(read('site/apps.json')); by = {a['id']: a for a in apps if 'id' in a}
known = dict(re.findall(r'\{"([\w.-]+)", (WORKS|PROBLEMS|NO),', read('src/known.h'))); bad = []
for i, s in known.items():
    if i not in by: bad.append(f'{i} is in known.h and not in apps.json')
    elif by[i]['state'].upper() != s: bad.append(f'{i}: {s} in known.h, {by[i]["state"]} in apps.json')
bad += [f'{i} is in apps.json and not in known.h' for i in by if i not in known]
bad += [f'{i} is in catalog.h and does not work' for i in re.findall(r'^        \{"([\w.-]+)"', read('src/catalog.h'), re.M) if known.get(i) != 'WORKS']
print('\n'.join(bad) or f'SITE OK {len(apps)} apps'); sys.exit(bool(bad))
