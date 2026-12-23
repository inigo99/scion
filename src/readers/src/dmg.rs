//! Disk images (.dmg): the apps inside, without mounting anything. Three layers: the UDIF container (a trailer, a property
//! list with a table of blocks for each partition, the blocks compressed one by one), and the two file systems a Mac puts
//! in it, HFS+ (Apple's Technical Note TN1150) and APFS (Apple File System Reference). Read-only, and everything that
//! comes from the file is checked: a damaged image is an error, never a read outside it or a walk that does not end.

use crate::unpack::{self, be16, be32, be64, le16, le32, le64, Error};
use alloc::{collections::BTreeMap, rc::Rc, string::String, vec, vec::Vec};
use core::cell::RefCell;

type R<T> = Result<T, Error>;
const EDMG: Error = c"this disk image is damaged";
const EBIG: Error = c"this disk image is too large";

/// What is inside, reported in order: a directory before what it holds, a file's data in pieces after it.
pub trait Out {
    fn dir(&mut self, path: &str) -> bool;
    fn file(&mut self, path: &str, exec: bool, size: u64) -> bool;
    fn data(&mut self, d: &[u8]) -> bool;
    fn link(&mut self, path: &str, to: &str) -> bool;
}
const ESTOP: Error = c"stopped";
fn ok(b: bool) -> R<()> { if b { Ok(()) } else { Err(ESTOP) } }

/* ------------------------------------------------------------------------------------------------ the disk */
#[derive(Clone, Copy)]
struct Chunk { at: u64, len: u64, kind: u32, off: usize, packed: usize }
/// The disk an image describes. Blocks are unpacked when read; the last few are kept.
struct Disk<'a> { d: &'a [u8], chunks: Vec<Chunk>, parts: Vec<u64>, cache: RefCell<Vec<(usize, Rc<Vec<u8>>)>> }

fn base64(s: &[u8]) -> Vec<u8> {
    let (mut out, mut v, mut n) = (Vec::with_capacity(s.len() / 4 * 3), 0u32, 0);
    for &c in s {
        let x = match c { b'A'..=b'Z' => c - b'A', b'a'..=b'z' => c - b'a' + 26, b'0'..=b'9' => c - b'0' + 52, b'+' => 62, b'/' => 63, b'=' => break, _ => continue };
        v = v << 6 | u32::from(x); n += 6;
        if n >= 8 { n -= 8; out.push((v >> n) as u8); }
    }
    out
}
fn find(h: &[u8], n: &[u8], from: usize) -> Option<usize> { h.get(from..)?.windows(n.len()).position(|w| w == n).map(|i| i + from) }

impl<'a> Disk<'a> {
    fn open(d: &'a [u8]) -> R<Disk<'a>> {
        if d.starts_with(b"encrcdsa") || d.starts_with(b"cdsaencr") { return Err(c"this disk image is encrypted with a password"); }
        let mut k = Disk { d, chunks: Vec::new(), parts: Vec::new(), cache: RefCell::new(Vec::new()) };
        let t = d.len().checked_sub(512).ok_or(EDMG)?;
        if &d[t..t + 4] != b"koly" {   /* a plain disk ("read/write"), with its partition table or without */
            k.chunks.push(Chunk { at: 0, len: d.len() as u64, kind: 1, off: 0, packed: d.len() });
            k.parts.push(0);
            if d.get(512..520) == Some(b"EFI PART") {
                let (at, n, size) = (le64(d, 584).ok_or(EDMG)?, le32(d, 592).ok_or(EDMG)?, le32(d, 596).ok_or(EDMG)?);
                for i in 0..u64::from(n.min(128)) {
                    let e = at.checked_mul(512).and_then(|a| a.checked_add(i * u64::from(size))).and_then(|e| usize::try_from(e).ok()).ok_or(EDMG)?;
                    if let Some(s) = e.checked_add(32).and_then(|e| le64(d, e)).filter(|&s| s != 0) { k.parts.push(s.checked_mul(512).ok_or(EDMG)?); }
                }
            }
            return Ok(k);
        }
        let us = |v: Option<u64>| v.and_then(|v| usize::try_from(v).ok()).ok_or(EDMG);
        let (fork, xo, xl) = (us(be64(d, t + 24))?, us(be64(d, t + 216))?, us(be64(d, t + 224))?);
        if xl == 0 { return Err(c"this disk image is in an old format Scion does not read"); }
        let xml = xo.checked_add(xl).and_then(|e| d.get(xo..e)).ok_or(EDMG)?;
        let mut p = find(xml, b"<key>blkx</key>", 0).ok_or(EDMG)?;
        let end = find(xml, b"</array>", p).ok_or(EDMG)?;
        while let Some(a) = find(xml, b"<data>", p).filter(|&a| a < end) {
            let b = find(xml, b"</data>", a).ok_or(EDMG)?;
            k.table(&base64(&xml[a + 6..b]), fork)?;
            p = b;
        }
        k.chunks.sort_by_key(|c| c.at);
        Ok(k)
    }
    fn table(&mut self, m: &[u8], fork: usize) -> R<()> {
        if !m.starts_with(b"mish") { return Err(EDMG); }
        let (first, off, n) = (be64(m, 8).ok_or(EDMG)?, be64(m, 24).ok_or(EDMG)?, be32(m, 200).ok_or(EDMG)?);
        self.parts.push(first.checked_mul(512).ok_or(EDMG)?);
        for i in 0..n as usize {
            let c = 204 + 40 * i;
            let q = |o| be64(m, c + o).ok_or(EDMG);
            let kind = be32(m, c).ok_or(EDMG)?;
            if kind == 0xffff_ffff { break; }
            if kind == 0x7fff_fffe { continue; }   /* a comment */
            let at = first.checked_add(q(8)?).and_then(|s| s.checked_mul(512)).ok_or(EDMG)?;
            let len = q(16)?.checked_mul(512).ok_or(EDMG)?;
            if len == 0 { continue; }
            let off = (fork as u64).checked_add(off).and_then(|o| o.checked_add(q(24).ok()?)).and_then(|o| usize::try_from(o).ok()).ok_or(EDMG)?;
            self.chunks.push(Chunk { at, len, kind, off, packed: usize::try_from(q(32)?).map_err(|_| EDMG)? });
        }
        Ok(())
    }
    fn unpack(&self, i: usize) -> R<Rc<Vec<u8>>> {
        let mut cache = self.cache.borrow_mut();
        if let Some(j) = cache.iter().position(|c| c.0 == i) { let e = cache.remove(j); let v = e.1.clone(); cache.push(e); return Ok(v); }
        let c = self.chunks[i];
        if c.len > 64 << 20 { return Err(EDMG); }
        let (s, n) = (c.off.checked_add(c.packed).and_then(|e| self.d.get(c.off..e)).ok_or(EDMG)?, c.len as usize);
        let mut v = Vec::with_capacity(n);
        match c.kind {
            0x8000_0004 => adc(s, &mut v, n)?,
            0x8000_0005 => unpack::zlib(s, &mut v, n)?,
            0x8000_0006 => unpack::bzip2(s, &mut v, n)?,
            0x8000_0007 => unpack::lzfse(s, &mut v, n)?,
            0x8000_0008 => unpack::xz(s, &mut v, n)?,
            _ => return Err(c"this disk image uses a compression Scion does not know"),
        }
        if v.len() != n { return Err(EDMG); }
        if cache.len() >= 8 { cache.remove(0); }
        let v = Rc::new(v);
        cache.push((i, v.clone()));
        Ok(v)
    }
    /// the bytes from `at` on, in pieces
    fn each(&self, mut at: u64, mut n: u64, f: &mut dyn FnMut(&[u8]) -> R<()>) -> R<()> {
        const ZERO: [u8; 4096] = [0; 4096];
        while n > 0 {
            let i = self.chunks.partition_point(|c| c.at <= at).checked_sub(1).ok_or(EDMG)?;
            let c = self.chunks[i];
            let o = at - c.at;
            if o >= c.len { return Err(EDMG); }
            let k = n.min(c.len - o);
            match c.kind {
                0 | 2 => { let mut z = k; while z > 0 { let q = z.min(4096); f(&ZERO[..q as usize])?; z -= q; } }
                1 => { let s = c.off as u64 + o; f(usize::try_from(s).ok().and_then(|s| self.d.get(s..s.checked_add(k as usize)?)).ok_or(EDMG)?)?; }
                _ => { let v = self.unpack(i)?; f(&v[o as usize..(o + k) as usize])?; }
            }
            at += k; n -= k;
        }
        Ok(())
    }
    fn read(&self, at: u64, n: usize) -> R<Vec<u8>> {
        if n > 512 << 20 { return Err(EBIG); }
        let mut v = Vec::new();
        self.each(at, n as u64, &mut |s| { v.extend_from_slice(s); Ok(()) })?;
        Ok(v)
    }
}
/// Apple Data Compression, of images made before Mac OS X 10.4
fn adc(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    let mut p = 0;
    while p < d.len() && out.len() < limit {
        let c = usize::from(d[p]);
        let at = |i: usize| d.get(i).map(|&b| usize::from(b)).ok_or(EDMG);
        let (n, far) = if c & 0x80 != 0 { let n = (c & 0x7f) + 1; let s = d.get(p + 1..p + 1 + n).ok_or(EDMG)?; if n > limit - out.len() { return Err(EDMG); } out.extend_from_slice(s); p += 1 + n; continue; }
            else if c & 0x40 != 0 { let r = ((c & 0x3f) + 4, (at(p + 1)? << 8 | at(p + 2)?) + 1); p += 3; r }
            else { let r = ((c >> 2 & 15) + 3, ((c & 3) << 8 | at(p + 1)?) + 1); p += 2; r };
        if far > out.len() || n > limit - out.len() { return Err(EDMG); }
        for _ in 0..n { let b = out[out.len() - far]; out.push(b); }
    }
    Ok(())
}

/* ------------------------------------------------------------------------------------------------ a tree of files */
#[derive(Clone, Default)]
struct Fork { size: u64, extents: Vec<(u64, u64)> }   /* pieces of the disk (offset, length); offset MAX is a hole */
impl Fork {
    fn each(&self, k: &Disk, f: &mut dyn FnMut(&[u8]) -> R<()>) -> R<()> {
        let mut left = self.size;
        for &(at, n) in &self.extents {
            let n = n.min(left);
            if at == u64::MAX { let z = [0u8; 4096]; let mut m = n; while m > 0 { let q = m.min(4096); f(&z[..q as usize])?; m -= q; } } else { k.each(at, n, f)?; }
            left -= n;
        }
        if left > 0 { Err(EDMG) } else { Ok(()) }
    }
    fn all(&self, k: &Disk) -> R<Vec<u8>> {
        if self.size > 512 << 20 { return Err(EBIG); }
        let mut v = Vec::new();
        self.each(k, &mut |s| { v.extend_from_slice(s); Ok(()) })?;
        Ok(v)
    }
}
enum Kind { Dir, File { data: Fork, packed: Option<(Vec<u8>, Fork)> }, Link(String) }
struct Node { exec: bool, kind: Kind }
/// what both file systems become: names by folder, and what each file is
trait Files {
    fn children(&self, id: u64) -> Vec<(String, u64)>;
    fn node(&self, k: &Disk, id: u64) -> R<Option<Node>>;
    fn root(&self) -> u64;
}

/// a file the file system keeps compressed ("decmpfs"): the attribute, and the resource fork when it does not fit there
fn decmpfs(k: &Disk, attr: &[u8], rsrc: &Fork) -> R<Vec<u8>> {
    if attr.get(..4) != Some(b"fpmc") { return Err(EDMG); }
    let (kind, size) = (le32(attr, 4).ok_or(EDMG)?, usize::try_from(le64(attr, 8).ok_or(EDMG)?).map_err(|_| EDMG)?);
    if size > 512 << 20 { return Err(EBIG); }
    let mut out = Vec::new();
    /* one piece of up to 64 KB; a first byte that the compression cannot start with means that it is stored */
    let piece = |s: &[u8], out: &mut Vec<u8>| -> R<()> {
        let n = (size - out.len()).min(65536); let (start, lim) = (out.len(), out.len() + n);
        let first = *s.first().ok_or(EDMG)?;
        match kind {
            3 | 4 if first & 15 != 15 => unpack::zlib(s, out, lim)?,
            7 | 8 if first != 6 => unpack::lzvn(s, out, start, lim)?,
            11 | 12 if first == b'b' => unpack::lzfse(s, out, lim)?,
            9 | 10 if first != 0xcc => out.extend_from_slice(s.get(..n).ok_or(EDMG)?),
            _ => out.extend_from_slice(s.get(1..1 + n).ok_or(EDMG)?),
        }
        if out.len() != lim { Err(EDMG) } else { Ok(()) }
    };
    match kind {
        1 => out.extend_from_slice(attr.get(16..16 + size).ok_or(EDMG)?),
        3 | 7 | 9 | 11 => if size > 0 { piece(&attr[16..], &mut out)?; },
        4 => {   /* a resource: its header, then a count and (offset, length) of each piece, little-endian */
            let r = rsrc.all(k)?;
            let base = be32(&r, 0).ok_or(EDMG)? as usize + 4;
            let n = le32(&r, base).ok_or(EDMG)? as usize;
            for i in 0..n {
                let (o, l) = (le32(&r, base + 4 + 8 * i).ok_or(EDMG)? as usize, le32(&r, base + 8 + 8 * i).ok_or(EDMG)? as usize);
                if out.len() >= size { return Err(EDMG); }
                piece(r.get(base + o..base + o + l).ok_or(EDMG)?, &mut out)?;
            }
        }
        8 | 10 | 12 => {   /* offsets of the pieces, the first of which is also the table's size */
            let r = rsrc.all(k)?;
            let mut at = le32(&r, 0).ok_or(EDMG)? as usize;
            for i in 1..at / 4 {
                if out.len() >= size { break; }
                let next = le32(&r, 4 * i).ok_or(EDMG)? as usize;
                piece(r.get(at..next).ok_or(EDMG)?, &mut out)?;
                at = next;
            }
        }
        _ => return Err(c"a file in this disk image is compressed in a way Scion does not know"),
    }
    if out.len() == size { Ok(out) } else { Err(EDMG) }
}

fn ends(name: &str, ext: &str) -> bool { name.len() > ext.len() && name.as_bytes()[name.len() - ext.len()..].eq_ignore_ascii_case(ext.as_bytes()) }

/// the .app folders near the root, whole; and when there is none, the .pkg files there
fn walk(k: &Disk, fs: &dyn Files, out: &mut dyn Out) -> R<bool> {
    let (mut level, mut pkgs, mut found) = (vec![(String::new(), fs.root())], Vec::new(), false);
    let mut budget = 1_000_000u32;   /* a folder that holds itself ends here */
    for _ in 0..4 {
        let mut next = Vec::new();
        for (path, id) in level {
            for (name, c) in fs.children(id) {
                let p = join(&path, &name);
                if ends(&name, ".app") { found = true; emit(k, fs, &p, c, 0, &mut budget, out)?; }
                else if ends(&name, ".pkg") { pkgs.push((p, c)); }
                else if !name.starts_with('.') { next.push((p, c)); }
            }
        }
        level = next;
        if found || level.len() > 100_000 { break; }
    }
    if !found { for (p, c) in &pkgs { emit(k, fs, p, *c, 0, &mut budget, out)?; } }
    Ok(found || !pkgs.is_empty())
}
fn join(a: &str, b: &str) -> String { let mut s = String::from(a); if !a.is_empty() { s.push('/'); } s.push_str(b); s }
fn emit(k: &Disk, fs: &dyn Files, path: &str, id: u64, depth: u32, budget: &mut u32, out: &mut dyn Out) -> R<()> {
    if depth > 64 || *budget == 0 { return Err(EDMG); }
    *budget -= 1;
    let Some(n) = fs.node(k, id)? else { return Ok(()) };
    match n.kind {
        Kind::Dir => { ok(out.dir(path))?; for (name, c) in fs.children(id) { emit(k, fs, &join(path, &name), c, depth + 1, budget, out)?; } }
        Kind::Link(to) => ok(out.link(path, &to))?,
        Kind::File { packed: Some((attr, rsrc)), .. } => { let d = decmpfs(k, &attr, &rsrc)?; ok(out.file(path, n.exec, d.len() as u64))?; ok(out.data(&d))?; }
        Kind::File { data, .. } => { ok(out.file(path, n.exec, data.size))?; data.each(k, &mut |s| ok(out.data(s)))?; }
    }
    Ok(())
}

/* ------------------------------------------------------------------------------------------------ HFS+ */
struct HfsFile { mode: u16, flags: u8, data: Fork, rsrc: Fork, link: Option<u32> }
struct Hfs { kids: BTreeMap<u32, Vec<(String, u32)>>, files: BTreeMap<u32, HfsFile>, packed: BTreeMap<u32, Vec<u8>>, inodes: BTreeMap<u32, u32> }

/// a fork's size and its first eight extents, in bytes of the disk
fn hfs_fork(d: &[u8], o: usize, base: u64, bs: u64) -> R<(Fork, u64)> {
    let mut f = Fork { size: be64(d, o).ok_or(EDMG)?, extents: Vec::new() };
    let blocks = hfs_extents(d, o + 16, base, bs, &mut f)?;
    Ok((f, blocks))
}
fn hfs_extents(d: &[u8], o: usize, base: u64, bs: u64, f: &mut Fork) -> R<u64> {
    let mut blocks = 0;
    for i in 0..8 {
        let (s, n) = (u64::from(be32(d, o + 8 * i).ok_or(EDMG)?), u64::from(be32(d, o + 8 * i + 4).ok_or(EDMG)?));
        if n > 0 { f.extents.push((base + s * bs, n * bs)); blocks += n; }
    }
    Ok(blocks)
}
/// every record of a B-tree's leaves, in order: (key, data)
fn hfs_leaves(t: &[u8], f: &mut dyn FnMut(&[u8], &[u8]) -> R<()>) -> R<()> {
    let (mut node, size) = (be32(t, 14 + 10).ok_or(EDMG)? as usize, usize::from(be16(t, 14 + 18).ok_or(EDMG)?));
    if size < 512 { return Err(EDMG); }
    let mut left = t.len() / size;
    while node != 0 {
        left = left.checked_sub(1).ok_or(EDMG)?;
        let n = node.checked_mul(size).and_then(|a| t.get(a..a.checked_add(size)?)).ok_or(EDMG)?;
        if n[8] != 0xff { return Err(EDMG); }   /* a leaf (-1) */
        for i in 0..usize::from(be16(n, 10).ok_or(EDMG)?) {
            let at = |i: usize| size.checked_sub(2 * (i + 1)).and_then(|o| be16(n, o)).map(usize::from).ok_or(EDMG);
            let r = n.get(at(i)?..at(i + 1)?).ok_or(EDMG)?;
            let kl = usize::from(be16(r, 0).ok_or(EDMG)?);
            f(r.get(2..2 + kl).ok_or(EDMG)?, r.get(2 + kl..).ok_or(EDMG)?)?;
        }
        node = be32(n, 0).ok_or(EDMG)? as usize;
    }
    Ok(())
}
fn utf16(d: &[u8], o: usize, n: usize) -> R<String> {
    let s = d.get(o..o + 2 * n).ok_or(EDMG)?;
    /* what a Mac shows as ":" is "/" on disk: no name for a file elsewhere */
    Ok(char::decode_utf16(s.chunks(2).map(|c| u16::from(c[0]) << 8 | u16::from(c[1]))).map(|c| match c { Ok('/') => '_', Ok(c) => c, Err(_) => '\u{fffd}' }).collect())
}
impl Hfs {
    fn open(k: &Disk, base: u64) -> R<Hfs> {
        let h = k.read(base + 1024, 512)?;
        let bs = u64::from(be32(&h, 40).ok_or(EDMG)?);
        if !(512..=1 << 20).contains(&bs) { return Err(EDMG); }
        let mut more: BTreeMap<(u32, u8), Vec<(u32, Fork)>> = BTreeMap::new();   /* extents past the first eight */
        let (ext, _) = hfs_fork(&h, 192, base, bs)?;
        if ext.size > 0 {
            hfs_leaves(&ext.all(k)?, &mut |key, v| {
                let mut f = Fork::default(); hfs_extents(v, 0, base, bs, &mut f)?;
                more.entry((be32(key, 2).ok_or(EDMG)?, *key.first().ok_or(EDMG)?)).or_default().push((be32(key, 6).ok_or(EDMG)?, f));
                Ok(())
            })?;
        }
        let whole = |d: &[u8], o: usize, id: u32, kind: u8| -> R<Fork> {
            let (mut f, _) = hfs_fork(d, o, base, bs)?;
            if let Some(m) = more.get(&(id, kind)) { for (_, x) in m { f.extents.extend_from_slice(&x.extents); } }
            Ok(f)
        };
        let mut r = Hfs { kids: BTreeMap::new(), files: BTreeMap::new(), packed: BTreeMap::new(), inodes: BTreeMap::new() };
        let cat = whole(&h, 272, 4, 0)?.all(k)?;
        let mut private = None;
        hfs_leaves(&cat, &mut |key, v| {
            let (parent, n) = (be32(key, 0).ok_or(EDMG)?, usize::from(be16(key, 4).ok_or(EDMG)?));
            let kind = be16(v, 0).ok_or(EDMG)?;
            if kind != 1 && kind != 2 { return Ok(()); }   /* threads: the way back to the parent */
            let (name, id) = (utf16(key, 6, n)?, be32(v, 8).ok_or(EDMG)?);
            if name.starts_with("\0\0\0\0HFS+ Private Data") { private = Some(id); return Ok(()); }
            if kind == 2 {
                let link = (v.get(48..56) == Some(b"hlnkhfs+")).then(|| be32(v, 44)).flatten();   /* a hard link names an inode */
                r.files.insert(id, HfsFile { mode: be16(v, 42).ok_or(EDMG)?, flags: *v.get(41).ok_or(EDMG)?, data: whole(v, 88, id, 0)?, rsrc: whole(v, 168, id, 0xff)?, link });
            }
            r.kids.entry(parent).or_default().push((name, id));
            if kind == 1 { r.kids.entry(id).or_default(); }
            Ok(())
        })?;
        for (name, id) in private.and_then(|p| r.kids.remove(&p)).unwrap_or_default() { if let Some(n) = name.strip_prefix("iNode").and_then(|n| n.parse().ok()) { r.inodes.insert(n, id); } }
        let attrs = whole(&h, 352, 8, 0)?;
        if attrs.size > 0 {
            hfs_leaves(&attrs.all(k)?, &mut |key, v| {
                if be32(v, 0) == Some(0x10) && utf16(key, 12, usize::from(be16(key, 10).ok_or(EDMG)?))? == "com.apple.decmpfs" {
                    let n = be32(v, 12).ok_or(EDMG)? as usize;
                    r.packed.insert(be32(key, 2).ok_or(EDMG)?, v.get(16..16 + n).ok_or(EDMG)?.to_vec());
                }
                Ok(())
            })?;
        }
        Ok(r)
    }
}
impl Files for Hfs {
    fn root(&self) -> u64 { 2 }
    fn children(&self, id: u64) -> Vec<(String, u64)> { self.kids.get(&(id as u32)).map(|v| v.iter().map(|(n, i)| (n.clone(), u64::from(*i))).collect()).unwrap_or_default() }
    fn node(&self, k: &Disk, id: u64) -> R<Option<Node>> {
        let mut id = id as u32;
        if self.kids.contains_key(&id) { return Ok(Some(Node { exec: true, kind: Kind::Dir })); }
        let Some(mut f) = self.files.get(&id) else { return Ok(None) };
        if let Some(n) = f.link { id = *self.inodes.get(&n).ok_or(EDMG)?; f = self.files.get(&id).ok_or(EDMG)?; }
        let kind = if f.mode & 0xf000 == 0xa000 { Kind::Link(String::from_utf8(f.data.all(k)?).map_err(|_| EDMG)?) }
            else { Kind::File { data: f.data.clone(), packed: if f.flags & 0x20 != 0 { self.packed.get(&id).map(|a| (a.clone(), f.rsrc.clone())) } else { None } } };
        Ok(Some(Node { exec: f.mode & 0o111 != 0, kind }))
    }
}

/* ------------------------------------------------------------------------------------------------ APFS */
#[derive(Default)]
struct Inode { data_id: u64, mode: u16, flags: u32, size: u64 }
enum Xattr { Inline(Vec<u8>), Stream(u64, u64) }
#[derive(Default)]
struct Apfs { inodes: BTreeMap<u64, Inode>, kids: BTreeMap<u64, Vec<(String, u64)>>, extents: BTreeMap<u64, Vec<(u64, u64, u64)>>, xattrs: BTreeMap<u64, Vec<(String, Xattr)>>, bs: u64 }
struct Pool<'k, 'a> { k: &'k Disk<'a>, base: u64, bs: usize }
impl Pool<'_, '_> {
    fn block(&self, n: u64) -> R<Vec<u8>> { self.k.read(n.checked_mul(self.bs as u64).and_then(|o| o.checked_add(self.base)).ok_or(EDMG)?, self.bs) }
    /// every record of a B-tree's leaves; `at` turns a child's number into its block
    fn leaves(&self, root: u64, fixed: (usize, usize), at: &dyn Fn(u64) -> R<u64>, f: &mut dyn FnMut(&[u8], &[u8]) -> R<()>) -> R<()> {
        let (mut stack, mut left) = (vec![root], 4_000_000u32);
        while let Some(n) = stack.pop() {
            left = left.checked_sub(1).ok_or(EDMG)?;
            let b = self.block(at(n)?)?;
            let h = |o| le16(&b, o).map(usize::from).ok_or(EDMG);
            let (flags, count) = (h(32)?, le32(&b, 36).ok_or(EDMG)? as usize);
            let toc = 56 + h(40)?;
            let (keys, vals) = (toc + h(42)?, self.bs - if flags & 1 != 0 { 40 } else { 0 });   /* a root ends with the tree's description */
            let leaf = flags & 2 != 0;
            let first = stack.len();
            for i in 0..count {
                let (ko, kl, vo, vl) = if flags & 4 != 0 { let e = toc + 4 * i; (h(e)?, fixed.0, h(e + 2)?, if leaf { fixed.1 } else { 8 }) } else { let e = toc + 8 * i; (h(e)?, h(e + 2)?, h(e + 4)?, h(e + 6)?) };
                let key = b.get(keys + ko..keys + ko + kl).ok_or(EDMG)?;
                let v = if vo == 0xffff { &[][..] } else { vals.checked_sub(vo).and_then(|s| b.get(s..s + vl)).ok_or(EDMG)? };
                if leaf { f(key, v)?; } else { stack.push(le64(v, 0).ok_or(EDMG)?); }
            }
            stack[first..].reverse();   /* in order */
        }
        Ok(())
    }
    /// an object map: where each virtual object's newest version is
    fn omap(&self, block: u64) -> R<BTreeMap<u64, u64>> {
        let o = self.block(block)?;
        let mut m = BTreeMap::<u64, (u64, u64)>::new();
        self.leaves(le64(&o, 48).ok_or(EDMG)?, (16, 16), &Ok, &mut |key, v| {
            let (oid, xid) = (le64(key, 0).ok_or(EDMG)?, le64(key, 8).ok_or(EDMG)?);
            if le32(v, 0).ok_or(EDMG)? & 1 != 0 { m.remove(&oid); return Ok(()); }   /* deleted */
            let e = m.entry(oid).or_default();
            if xid >= e.0 { *e = (xid, le64(v, 8).ok_or(EDMG)?); }
            Ok(())
        })?;
        Ok(m.into_iter().map(|(o, (_, b))| (o, b)).collect())
    }
}
impl Apfs {
    fn open(k: &Disk, base: u64) -> R<Vec<Apfs>> {
        let sb = k.read(base, 4096)?;
        let bs = le32(&sb, 36).ok_or(EDMG)? as usize;
        if !(4096..=65536).contains(&bs) || !bs.is_power_of_two() { return Err(EDMG); }
        let p = Pool { k, base, bs };
        /* the newest superblock among the checkpoints; block 0 is only a copy */
        let mut best = p.block(0)?;
        let (n, at) = (le32(&best, 104).ok_or(EDMG)?, le64(&best, 112).ok_or(EDMG)?);
        if n & 0x8000_0000 == 0 {
            for i in 0..u64::from(n.min(4096)) {
                let Some(b) = at.checked_add(i) else { break };
                let Ok(b) = p.block(b) else { continue };
                if b.get(32..36) == Some(b"NXSB") && checksum(&b) && le64(&b, 16) > le64(&best, 16) { best = b; }
            }
        }
        let volumes = p.omap(le64(&best, 160).ok_or(EDMG)?)?;
        let mut out = Vec::new();
        for i in 0..(le32(&best, 180).ok_or(EDMG)? as usize).min(100) {
            let oid = le64(&best, 184 + 8 * i).ok_or(EDMG)?;
            if oid == 0 { continue; }
            let v = p.block(*volumes.get(&oid).ok_or(EDMG)?)?;
            if v.get(32..36) != Some(b"APSB") { return Err(EDMG); }
            if le64(&v, 264).ok_or(EDMG)? & 1 == 0 { return Err(c"this disk image is encrypted with a password"); }
            out.push(Apfs::volume(&p, &v)?);
        }
        Ok(out)
    }
    fn volume(p: &Pool, v: &[u8]) -> R<Apfs> {
        let objects = p.omap(le64(v, 128).ok_or(EDMG)?)?;
        let hashed = le64(v, 56).ok_or(EDMG)? & (1 | 8) != 0;   /* case- or normalization-insensitive: names carry a hash */
        let mut r = Apfs { bs: p.bs as u64, ..Apfs::default() };
        p.leaves(le64(v, 136).ok_or(EDMG)?, (0, 0), &|o| objects.get(&o).copied().ok_or(EDMG), &mut |key, v| {
            let id = le64(key, 0).ok_or(EDMG)?;
            let (kind, id) = (id >> 60, id & 0x0fff_ffff_ffff_ffff);
            let name = |o: usize, n: usize| -> R<String> { let s = key.get(o..o + n).ok_or(EDMG)?; Ok(String::from_utf8_lossy(&s[..s.iter().position(|&c| c == 0).unwrap_or(s.len())]).replace('/', "_")) };
            match kind {
                3 => {
                    let mut n = Inode { data_id: le64(v, 8).ok_or(EDMG)?, mode: le16(v, 80).ok_or(EDMG)?, flags: le32(v, 68).ok_or(EDMG)?, size: 0 };
                    if v.len() > 96 {   /* extended fields: a table, then their data, each padded to 8 */
                        let c = usize::from(le16(v, 92).ok_or(EDMG)?);
                        let mut o = 96 + 4 * c;
                        for i in 0..c {
                            if v.get(96 + 4 * i) == Some(&8) { n.size = le64(v, o).ok_or(EDMG)?; }
                            o += (usize::from(le16(v, 98 + 4 * i).ok_or(EDMG)?) + 7) & !7;
                        }
                    }
                    r.inodes.insert(id, n);
                }
                4 => {
                    let n = name(10, usize::from(le16(key, 8).ok_or(EDMG)?))?;
                    let (flags, len) = (le16(v, 0).ok_or(EDMG)?, usize::from(le16(v, 2).ok_or(EDMG)?));
                    let x = if flags & 1 != 0 { Xattr::Stream(le64(v, 4).ok_or(EDMG)?, le64(v, 12).ok_or(EDMG)?) } else { Xattr::Inline(v.get(4..4 + len).ok_or(EDMG)?.to_vec()) };
                    if n == "com.apple.decmpfs" || n == "com.apple.ResourceFork" || n == "com.apple.fs.symlink" { r.xattrs.entry(id).or_default().push((n, x)); }
                }
                8 => r.extents.entry(id).or_default().push((le64(key, 8).ok_or(EDMG)?, le64(v, 0).ok_or(EDMG)? & 0x00ff_ffff_ffff_ffff, le64(v, 8).ok_or(EDMG)?)),
                9 => {
                    let n = if hashed { name(12, (le32(key, 8).ok_or(EDMG)? & 0x3ff) as usize)? } else { name(10, usize::from(le16(key, 8).ok_or(EDMG)?))? };
                    r.kids.entry(id).or_default().push((n, le64(v, 0).ok_or(EDMG)?));
                }
                _ => {}
            }
            Ok(())
        })?;
        for e in r.extents.values_mut() { e.sort_unstable(); }
        Ok(r)
    }
    fn fork(&self, base: u64, id: u64, size: u64) -> R<Fork> {
        let mut f = Fork { size, extents: Vec::new() };
        let mut at = 0;
        for &(o, n, b) in self.extents.get(&id).map(Vec::as_slice).unwrap_or(&[]) {
            if o > at { f.extents.push((u64::MAX, o - at)); }
            f.extents.push((if b == 0 { u64::MAX } else { b.checked_mul(self.bs).and_then(|x| x.checked_add(base)).ok_or(EDMG)? }, n));
            at = o.checked_add(n).ok_or(EDMG)?;
        }
        if at < size { f.extents.push((u64::MAX, size - at)); }
        Ok(f)
    }
}
/// Fletcher's checksum, as every APFS object starts with
fn checksum(b: &[u8]) -> bool {
    let (mut s1, mut s2) = (0u64, 0u64);
    for w in b[8..].chunks_exact(4) { s1 = (s1 + u64::from(u32::from_le_bytes([w[0], w[1], w[2], w[3]]))) % 0xffff_ffff; s2 = (s2 + s1) % 0xffff_ffff; }
    let c1 = 0xffff_ffff - (s1 + s2) % 0xffff_ffff;
    let c2 = 0xffff_ffff - (s1 + c1) % 0xffff_ffff;
    le64(b, 0) == Some(c2 << 32 | c1)
}
struct ApfsAt(Apfs, u64);
impl Files for ApfsAt {
    fn root(&self) -> u64 { 2 }
    fn children(&self, id: u64) -> Vec<(String, u64)> { self.0.kids.get(&id).cloned().unwrap_or_default() }
    fn node(&self, k: &Disk, id: u64) -> R<Option<Node>> {
        let Some(n) = self.0.inodes.get(&id) else { return Ok(None) };
        let attr = |name: &str| -> R<Option<Vec<u8>>> {
            match self.0.xattrs.get(&id).and_then(|v| v.iter().find(|x| x.0 == name)) {
                Some((_, Xattr::Inline(d))) => Ok(Some(d.clone())),
                Some((_, Xattr::Stream(o, s))) => Ok(Some(self.0.fork(self.1, *o, *s)?.all(k)?)),
                None => Ok(None),
            }
        };
        let kind = match n.mode & 0xf000 {
            0x4000 => Kind::Dir,
            0xa000 => { let t = attr("com.apple.fs.symlink")?.ok_or(EDMG)?; Kind::Link(String::from_utf8(t[..t.iter().position(|&c| c == 0).unwrap_or(t.len())].to_vec()).map_err(|_| EDMG)?) }
            0x8000 => {
                let packed = if n.flags & 0x20 != 0 { attr("com.apple.decmpfs")? } else { None };
                let rsrc = match self.0.xattrs.get(&id).and_then(|v| v.iter().find(|x| x.0 == "com.apple.ResourceFork")) { Some((_, Xattr::Stream(o, s))) => self.0.fork(self.1, *o, *s)?, _ => Fork::default() };
                Kind::File { data: self.0.fork(self.1, n.data_id, n.size)?, packed: packed.map(|a| (a, rsrc)) }
            }
            _ => return Ok(None),   /* devices, sockets */
        };
        Ok(Some(Node { exec: n.mode & 0o111 != 0, kind }))
    }
}

/// The apps of the disk image `d` (or, without one, its installer packages) to `out`.
pub fn extract(d: &[u8], out: &mut dyn Out) -> R<()> {
    let k = Disk::open(d)?;
    let (mut known, mut bad) = (false, None);
    for &at in &k.parts {
        let h = match k.read(at, 2048) { Ok(h) => h, Err(e) => { bad = bad.or(Some(e)); continue } };
        if h.get(32..36) == Some(b"NXSB") {
            known = true;
            for v in Apfs::open(&k, at)? { if walk(&k, &ApfsAt(v, at), out)? { return Ok(()); } }
        } else if matches!(h.get(1024..1026), Some(b"H+" | b"HX")) {
            known = true;
            if walk(&k, &Hfs::open(&k, at)?, out)? { return Ok(()); }
        }
    }
    Err(if known { c"there is no App.app inside" } else { bad.unwrap_or(c"this disk image has no HFS+ or APFS volume") })
}
