# Points the Flatpak manifest at a local AppImage instead of a release's: CI makes the Flatpak of the AppImage it just
# built (ci.yml, release.yml).   python3 packaging/flatpak/use-appimage.py out/scion-ci-x86_64.AppImage
import json, os, sys
p = os.path.join(os.path.dirname(__file__), 'io.github.inigo99.Scion.json')
m = json.load(open(p))
s = m['modules'][0]['sources']
s[:] = [{'type': 'file', 'path': os.path.relpath(sys.argv[1], os.path.dirname(p)), 'dest-filename': 'scion.AppImage'}] + \
       [x for x in s if 'url' not in x]
json.dump(m, open(p, 'w'), indent=2)
