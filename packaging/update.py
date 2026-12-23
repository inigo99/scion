#!/usr/bin/env python3
"""Points the Scoop, winget, AUR and Flatpak manifests at a release: packaging/update.py X.Y.Z
Their version, date and SHA-256 change, taken from the GitHub releases of the old and the new version (needs gh)."""
import json, pathlib, re, subprocess, sys
HERE = pathlib.Path(__file__).resolve().parent
new = sys.argv[1].lstrip('v')
old = json.loads((HERE / 'scoop/scion.json').read_text())['version']
def release(v): return json.loads(subprocess.run(['gh', 'api', 'repos/inigo99/scion/releases/tags/v' + v], check=True, capture_output=True, text=True).stdout)
a, b = release(old), release(new); date = b['published_at'][:10]
def digests(r, v): return {x['name'].replace(v, ''): x['digest'].split(':')[1] for x in r['assets']}
da, db = digests(a, old), digests(b, new)
for f in ['scoop/scion.json', 'winget/Inigo99.Scion.installer.yaml', 'winget/Inigo99.Scion.locale.en-US.yaml', 'winget/Inigo99.Scion.yaml', 'aur/PKGBUILD', 'aur/.SRCINFO', 'flatpak/io.github.inigo99.Scion.json']:
    t = s = (HERE / f).read_text()
    for name, d in da.items():
        if d in t.lower(): t = t.replace(d, db[name]).replace(d.upper(), db[name].upper())
    t = re.sub(r'(?<![\d.])' + re.escape(old) + r'(?![\d.]*\d)', new, t); t = re.sub(r'(?m)^ReleaseDate: .*', 'ReleaseDate: ' + date, t); t = re.sub(r'(?m)^(\s*pkgrel ?= ?)\d+', r'\g<1>1', t)
    (HERE / f).write_text(t); print(('changed ' if t != s else 'same    ') + f)
f = HERE / 'flatpak/io.github.inigo99.Scion.metainfo.xml'; t = f.read_text()
if f'version="{new}"' not in t:
    f.write_text(t.replace('  <releases>\n', f'  <releases>\n    <release version="{new}" date="{date}">\n      <url type="details">https://github.com/inigo99/scion/releases/tag/v{new}</url>\n    </release>\n', 1)); print('changed flatpak metainfo')
