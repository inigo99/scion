#!/usr/bin/env python3
"""Packs Hello.app in the ways an app is shipped that scion unpacks itself: Hello.zip, Hello.pkg (xar with a gzip cpio
Payload under Applications/), "Hello-xz.pkg" (the same with an xz one) and Hello.dmg (and Damaged.dmg, which must be refused). usage: mkarchives.py DIR   (DIR has Hello.app; the archives go there too)"""
import base64, bz2, gzip, lzma, os, re, struct, sys, zipfile, zlib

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

# the same payload as newer installers pack it: "pbzx", pieces that are xz streams (or, when that does not pay, plain bytes)
def pbzx(data, piece=65536):
    out = b"pbzx" + struct.pack(">Q", piece)
    for i in range(0, len(data), piece):
        c = data[i:i + piece]; x = lzma.compress(c, check=lzma.CHECK_CRC64)
        if i == 0: x = c   # one stored piece
        out += struct.pack(">QQ", 1 << 24, len(x)) + x
    return out
payload = pbzx(cpio)
toc = re.sub(rb"<length>\d+</length><size>\d+</size>", b"<length>%d</length><size>%d</size>" % (len(payload), len(payload)), toc)
ztoc = zlib.compress(toc)
with open(os.path.join(d, "Hello-xz.pkg"), "wb") as f:
    f.write(struct.pack(">IHHQQI", 0x78617221, 28, 1, len(ztoc), len(toc), 0) + ztoc + payload)

# Hello.dmg: a disk image with an HFS+ volume (Apple's TN1150), made here because only a Mac makes real ones. The volume has
# what such an image has: the app (a symbolic link in it), a link to /Applications and a hidden folder.
BS = 4096
def hfs(entries):   # entries: (path, kind, data, mode), parents first
    ids, recs, blocks, nxt = {"": 2}, [], [], 16
    def key(parent, name): u = name.encode("utf-16-be"); return struct.pack(">HIH", 6 + len(u), parent, len(u) // 2) + u
    def fork(data):
        if not data: return bytes(80)
        first = 1 + sum(len(b) // BS for b in blocks); n = -(-len(data) // BS)
        blocks.append(data + bytes(n * BS - len(data)))
        return struct.pack(">QIIII", len(data), 0, n, first, n) + bytes(56)
    count = {}
    recs.append(((1, "Test"), struct.pack(">HHII", 1, 0, 0, 2) + bytes(76)))
    recs.append(((2, ""), struct.pack(">HHI", 3, 0, 1) + struct.pack(">H", 4) + "Test".encode("utf-16-be")))
    for path, kind, data, mode in entries:
        parent, name = os.path.split(path); ids[path] = i = nxt; nxt += 1
        perm = bytes(20) + struct.pack(">IIBBHI", 501, 20, 0, 0, {"dir": 0o40000, "file": 0o100000, "link": 0o120000}[kind] | mode, 1)
        if kind == "dir": body = struct.pack(">HHII", 1, 0, 0, i) + perm + bytes(40)
        else: body = struct.pack(">HHII", 2, 2, 0, i) + perm + (b"slnkrhap" if kind == "link" else bytes(8)) + bytes(32) + fork(data) + bytes(80)
        recs.append(((ids[parent], name), body))
        u = name.encode("utf-16-be")
        recs.append(((i, ""), struct.pack(">HHI", 3 if kind == "dir" else 4, 0, ids[parent]) + struct.pack(">H", len(u) // 2) + u))
    recs.sort(key=lambda r: (r[0][0], r[0][1].lower()))
    leaves, cur, size = [], [], 14
    for (p, n), body in recs:
        r = key(p, n) + body; r += bytes(len(r) % 2)
        if size + len(r) + 2 * (len(cur) + 2) > BS: leaves.append(cur); cur, size = [], 14
        cur.append(r); size += len(r)
    leaves.append(cur)
    def node(kind, height, rs, f=0, b=0):
        out, offs = struct.pack(">IIbBHH", f, b, kind, height, len(rs), 0), []
        for r in rs: offs.append(len(out)); out += r
        offs.append(len(out))
        return out + bytes(BS - len(out) - 2 * len(offs)) + b"".join(struct.pack(">H", o) for o in reversed(offs))
    n = len(leaves); index = n > 1; total = 1 + n + index
    head = struct.pack(">HIIIIHHIIHIBBI", 1 + index, 1 + n if index else 1, len(recs), 1, n, BS, 516, total, 0, 0, BS, 0, 0xCF, 6) + bytes(64)
    cat = node(1, 0, [head, bytes(128), bytes([0xFF >> max(0, 8 - total) << max(0, 8 - total) & 0xFF]) + bytes(BS - 14 - 106 - 128 - 8 - 1)])
    for k, l in enumerate(leaves): cat += node(-1, 1, l, k + 2 if k + 1 < n else 0, k)
    if index: cat += node(0, 2, [l[0][:2 + struct.unpack(">H", l[0][:2])[0]] + struct.pack(">I", k + 1) for k, l in enumerate(leaves)])
    catf = fork(cat); used = 1 + sum(len(b) // BS for b in blocks)
    vh = b"H+" + struct.pack(">HI", 4, 0x100) + b"10.0" + struct.pack(">I", 0) + bytes(16) + struct.pack(">IIIII", sum(e[1] != "dir" for e in entries), sum(e[1] == "dir" for e in entries), BS, used + 1, 0)
    vh = (vh + bytes(112 - len(vh))) + bytes(80) + bytes(80) + catf + bytes(160)
    return bytes(1024) + vh + bytes(BS - 1024 - len(vh)) + b"".join(blocks) + bytes(BS - 1024) + vh + bytes(1024 - len(vh))

vol = [(rel.replace(os.sep, "/"), "dir" if isdir else "file", data, mode) for rel, isdir, data, mode in files]
vol += [("Hello.app/Contents/Resources/Link.icns", "link", b"Hello.icns", 0o755), ("Applications", "link", b"/Applications", 0o755),
        (".background", "dir", b"", 0o755), (".background/x.png", "file", b"no", 0o644)]
disk = hfs(vol); disk += bytes(-len(disk) % 512)
# UDIF: each piece packed in a different way, as different tools do it
def udif(disk, piece=32768):
    data, chunks = b"", b""
    ways = [(0x80000005, zlib.compress), (0x80000006, bz2.compress), (0x80000008, lambda b: lzma.compress(b, check=lzma.CHECK_NONE)), (1, lambda b: b)]
    n = 0
    for i in range(0, len(disk), piece):
        b = disk[i:i + piece]; kind, pack = ways[n % 4] if any(b) else (0, lambda b: b"")
        p = pack(b); chunks += struct.pack(">IIQQQQ", kind, 0, i // 512, len(b) // 512, len(data), len(p)); data += p; n += 1
    chunks += struct.pack(">IIQQQQ", 0xFFFFFFFF, 0, len(disk) // 512, 0, len(data), 0)
    mish = b"mish" + struct.pack(">IQQQII", 1, 0, len(disk) // 512, 0, 0, 0) + bytes(24) + bytes(136) + struct.pack(">I", n + 1) + chunks
    xml = (b'<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>resource-fork</key><dict><key>blkx</key><array><dict>'
           b'<key>Attributes</key><string>0x0050</string><key>Data</key><data>' + base64.encodebytes(mish) + b'</data><key>ID</key><string>0</string>'
           b'<key>Name</key><string>whole disk (Apple_HFS : 0)</string></dict></array></dict></dict></plist>')
    koly = b"koly" + struct.pack(">IIIQQQQQII", 4, 512, 1, 0, 0, len(data), 0, 0, 1, 1) + bytes(16 + 136) + struct.pack(">QQ", len(data), len(xml)) + bytes(120 + 136)
    koly += struct.pack(">IQ", 1, len(disk) // 512); koly += bytes(512 - len(koly))
    return data + xml + koly
dmg = udif(disk)
open(os.path.join(d, "Hello.img"), "wb").write(disk)   # the disk itself (tests/fuzz)
open(os.path.join(d, "Hello.dmg"), "wb").write(dmg)
open(os.path.join(d, "Damaged.dmg"), "wb").write(dmg[:300] + bytes(100) + dmg[400:])
