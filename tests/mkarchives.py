#!/usr/bin/env python3
"""Packs Hello.app as Hello.zip and as Hello.pkg (xar with a gzip cpio Payload under Applications/), the two ways an app
is shipped that scion unpacks itself. usage: mkarchives.py DIR   (DIR has Hello.app; the archives go there too)"""
import gzip, io, os, struct, sys, zipfile, zlib

d = sys.argv[1]
app = os.path.join(d, "Hello.app")
files = []   # (relative path inside Applications, is_dir, content, mode)
for root, dirs, names in os.walk(app):
    rel = os.path.relpath(root, d)
    files.append((rel, True, b"", 0o755))
    for n in sorted(names):
        p = os.path.join(root, n)
        files.append((os.path.join(rel, n), False, open(p, "rb").read(), 0o755 if os.access(p, os.X_OK) else 0o644))

with zipfile.ZipFile(os.path.join(d, "Hello.zip"), "w", zipfile.ZIP_DEFLATED) as z:
    for rel, isdir, data, mode in files:
        if isdir: continue
        zi = zipfile.ZipInfo(rel.replace(os.sep, "/")); zi.create_system = 3; zi.external_attr = (0o100000 | mode) << 16
        zi.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(zi, data)

def odc(name, mode, data):   # a cpio "odc" entry
    n = name.encode() + b"\0"
    return b"070707" + b"%06o" * 7 % (0, 0, mode, 0, 0, 1, 0) + b"%011o" % 0 + b"%06o" % len(n) + b"%011o" % len(data) + n + data
cpio = b"".join(odc("./Applications/" + rel.replace(os.sep, "/"), (0o40000 if isdir else 0o100000) | mode, data) for rel, isdir, data, mode in files)
cpio += odc("TRAILER!!!", 0, b"")
payload = gzip.compress(cpio)

# xar: header, zlib-compressed XML table of contents, heap (the Payload stored as it is)
toc = ('<?xml version="1.0" encoding="UTF-8"?><xar><toc><file id="1"><name>Hello.pkg</name><type>directory</type>'
       '<file id="2"><name>Payload</name><type>file</type><data><offset>0</offset><length>%d</length><size>%d</size>'
       '<encoding style="application/octet-stream"/></data></file></file></toc></xar>' % (len(payload), len(payload))).encode()
ztoc = zlib.compress(toc)
with open(os.path.join(d, "Hello.pkg"), "wb") as f:
    f.write(struct.pack(">IHHQQI", 0x78617221, 28, 1, len(ztoc), len(toc), 0) + ztoc + payload)
