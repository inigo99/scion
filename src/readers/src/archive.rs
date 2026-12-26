//! App.app out of a .zip or a .pkg (src/unpack.h). A .zip: stored and deflate entries. A .pkg: a xar archive whose Payload files
//! are cpio (odc or newc), as they are or packed with gzip or xz ("pbzx"). And the names in them: `name` and `link_target`
//! say where an entry of any archive may go, always inside the destination.

use crate::unpack::{be16, be64, inflate, le16, le32, xz, zlib};
use alloc::{format, string::String, vec::Vec};

pub type Error = String;
type R<T> = Result<T, Error>;
/// what an archive holds, entry by entry; each answers false to stop
pub trait Out {
    /// the size of everything, when the archive says it
    fn total(&mut self, n: u64);
    fn dir(&mut self, name: &[u8]) -> bool;
    fn file(&mut self, name: &[u8], exec: bool, data: &[u8]) -> bool;
    fn link(&mut self, name: &[u8], to: &[u8]) -> bool;
}
fn bad<T>(e: &str) -> R<T> { Err(String::from(e)) }
fn go(ok: bool) -> R<()> { if ok { Ok(()) } else { bad("stopped") } }
fn show(n: &[u8]) -> String { String::from_utf8_lossy(n).into_owned() }
fn text(e: crate::unpack::Error) -> Error { show(e.to_bytes()) }

/* ------------------------------------------------------------------------------------------------ names */
/// "CON", "nul.", "COM1"...: a file by such a name is a device on Windows, not a file
fn windows_device(c: &[u8]) -> bool {
    let n = c.iter().rposition(|b| !b". ".contains(b)).map_or(0, |i| i + 1);
    let c = c[..n].to_ascii_uppercase();
    matches!(&c[..], b"CON" | b"PRN" | b"AUX" | b"NUL" | b"CONIN$" | b"CONOUT$" | [b'C', b'O', b'M', b'1'..=b'9'] | [b'L', b'P', b'T', b'1'..=b'9'])
}
fn slashes(s: &[u8]) -> Vec<u8> { s.iter().map(|&c| if c == b'\\' { b'/' } else { c }).collect() }
/// an entry's name made relative and checked: "a/b/c", or an error for one that would leave the destination
pub fn name(n: &[u8], windows: bool) -> R<Vec<u8>> {
    let v = slashes(n); let mut s = &v[..];
    while let Some(r) = s.strip_prefix(b"./") { s = r; }
    while let Some(r) = s.strip_suffix(b"/") { s = r; }
    let refuse = |why| Err(format!("refusing the name \"{}\"{why}", show(s)));
    if s.is_empty() || s[0] == b'/' || s.contains(&b':') || s.contains(&0) { return refuse(""); }
    for c in s.split(|c| *c == b'/') {
        if c == b".." { return refuse(""); }
        if windows && windows_device(c) { return refuse(" (a device on Windows)"); }
    }
    Ok(s.to_vec())
}
/// Where the symlink `name` -> `to` lands, relative to the destination. None when it leads out of it (an absolute target, a drive,
/// more ".." than folders) or onto the link itself or a folder that holds it (a copy of it would hold itself)
pub fn link_target(name: &[u8], to: &[u8]) -> Option<Vec<u8>> {
    let to = slashes(to);
    if to.is_empty() || to[0] == b'/' || to.contains(&b':') || to.contains(&0) { return None; }
    let folder = &name[..name.iter().rposition(|c| *c == b'/').unwrap_or(0)];
    let mut parts: Vec<&[u8]> = Vec::new();
    for c in folder.split(|c| *c == b'/').chain(to.split(|c| *c == b'/')) {
        match c { b"" | b"." => {} b".." => { parts.pop()?; } _ => parts.push(c) }
    }
    let r = parts.join(&b'/');
    if r.is_empty() || name == r || name.strip_prefix(&r[..]).is_some_and(|x| x[0] == b'/') { None } else { Some(r) }
}

/* ------------------------------------------------------------------------------------------------ .zip */
/// `most`: what one entry may unpack to
pub fn zip(d: &[u8], most: usize, out: &mut dyn Out) -> R<()> {
    let u16 = |o: usize| le16(d, o).map(usize::from); let u32 = |o: usize| le32(d, o);
    if d.len() < 22 { return bad("not a zip file (too short)"); }
    let last = d.len() - 22;
    let Some(e) = (last.saturating_sub(65535)..=last).rev().find(|&i| d[i..].starts_with(b"PK\x05\x06")) else { return bad("not a zip file (no end record)") };
    const DIR: &str = "bad zip directory";
    let (count, start) = (u16(e + 10).ok_or(DIR)?, u32(e + 16).ok_or(DIR)?);
    if count == 0xffff || start == u32::MAX { return bad("zip64 archives are not supported yet"); }
    let entry = |p: usize| d.get(p..p.checked_add(46)?).filter(|h| h.starts_with(b"PK\x01\x02"));
    let next = |p: usize| Some(p + 46 + u16(p + 28)? + u16(p + 30)? + u16(p + 32)?);
    /* the total the entries will make, for the progress report: the directory alone, before anything is unpacked */
    let (mut p, mut total) = (start as usize, 0u64);
    for _ in 0..count { if entry(p).is_none() { break; } total += u64::from(u32(p + 24).unwrap_or(0)); let Some(n) = next(p) else { break }; p = n; }
    out.total(total);
    p = start as usize;
    for _ in 0..count {
        let h = entry(p).ok_or(DIR)?;
        let (half, word) = (|o| le16(h, o).unwrap_or(0), |o| le32(h, o).unwrap_or(0));   /* (h is 46 bytes) */
        let (packed, size, at) = (word(20), word(24), word(42));
        if [packed, size, at].contains(&u32::MAX) { return bad("zip64 entries are not supported yet"); }
        let name = d.get(p + 46..p + 46 + usize::from(half(28))).ok_or(DIR)?;
        p = next(p).ok_or(DIR)?;
        if name.is_empty() || name.starts_with(b"__MACOSX/") { continue; }
        let mode = if half(4) >> 8 == 3 { word(38) >> 16 } else { 0 };
        if name.ends_with(b"/") { go(out.dir(name))?; continue; }
        if half(8) & 1 != 0 { return Err(format!("{} is encrypted (a zip with a password): unpack it with its password first", show(name))); }
        let at = at as usize;
        if !d.get(at..).is_some_and(|x| x.len() >= 30 && x.starts_with(b"PK\x03\x04")) { return Err(format!("bad zip entry {}", show(name))); }
        let from = at + 30 + u16(at + 26).unwrap_or(0) + u16(at + 28).unwrap_or(0);
        let Some(body) = d.get(from..from + packed as usize) else { return Err(format!("the zip is cut short at {}", show(name))) };
        let mut v = Vec::new();
        let data = match half(10) {
            0 => body,
            8 => { inflate(body, &mut v, (size as usize).min(most)).map_err(|e| format!("{}: {}", show(name), text(e)))?; &v[..] }
            _ => return Err(format!("unsupported compression in {}", show(name))),
        };
        if data.len() != size as usize { return Err(format!("bad size for {}", show(name))); }
        go(if mode & 0o170_000 == 0o120_000 { out.link(name, data) } else { out.file(name, mode & 0o111 != 0, data) })?;
    }
    Ok(())
}

/* ------------------------------------------------------------------------------------------------ .pkg */
fn cpio(d: &[u8], out: &mut dyn Out) -> R<()> {
    const BAD: &str = "bad cpio entry"; const SHORT: &str = "the cpio data ends too soon";
    /* the header's numbers are text: anything but digits is a bad entry */
    let num = |o: usize, n: usize, base: u32| d[o..o + n].iter().try_fold(0u64, |v, &c| Some(v * u64::from(base) + u64::from((c as char).to_digit(base)?))).ok_or(BAD);
    let mut i = 0;
    while let Some(magic) = d.get(i..i + 6) {
        let newc = magic == b"070701" || magic == b"070702";
        if !newc && magic != b"070707" { return bad("unknown cpio format"); }
        let head = if newc { 110 } else { 76 };
        if d.len() - i < head { return bad(SHORT); }
        let (mode, names, size) = if newc { (num(i + 14, 8, 16)?, num(i + 94, 8, 16)?, num(i + 54, 8, 16)?) } else { (num(i + 18, 6, 8)?, num(i + 59, 6, 8)?, num(i + 65, 11, 8)?) };
        let align = |p: usize| if newc { p.next_multiple_of(4) } else { p };
        let at = i + head;
        if names == 0 || names > (d.len() - at) as u64 { return bad(BAD); }
        let name = &d[at..at + names as usize - 1]; let from = align(at + names as usize);
        if from > d.len() || size > (d.len() - from) as u64 { return bad(SHORT); }
        if name == b"TRAILER!!!" { return Ok(()); }
        let body = &d[from..from + size as usize];
        i = align(from + body.len());
        if name == b"." { continue; }
        go(match mode & 0o170_000 {
            0o040_000 => out.dir(name),
            0o120_000 => out.link(name, body),
            0o100_000 => out.file(name, mode & 0o111 != 0, body),
            _ => true,
        })?;
    }
    Ok(())
}
fn gunzip(d: &[u8], most: usize) -> R<Vec<u8>> {
    const BAD: &str = "bad gzip";
    if d.len() < 18 || !d.starts_with(b"\x1f\x8b\x08") { return bad("not gzip data"); }
    let (flags, mut i) = (d[3], 10);
    if flags & 4 != 0 { i += 2 + usize::from(le16(d, i).ok_or(BAD)?); }
    for f in [8, 16] { if flags & f != 0 { i += d.get(i..).and_then(|r| r.iter().position(|c| *c == 0)).ok_or(BAD)? + 1; } }
    if flags & 2 != 0 { i += 2; }
    let mut v = Vec::new();
    inflate(d.get(i..).ok_or(BAD)?, &mut v, most).map_err(text)?; Ok(v)
}
/// "pbzx": the size of a piece, then pieces (its flags, its packed size, an xz stream or the bytes as they are)
fn pbzx(d: &[u8], most: usize) -> R<Vec<u8>> {
    let piece = be64(d, 4).filter(|p| *p <= 64 << 20).ok_or("bad .pkg payload")? as usize;
    let (mut out, mut i) = (Vec::new(), 12);
    while let Some(n) = be64(d, i + 8) {
        i += 16;
        let p = usize::try_from(n).ok().and_then(|n| d.get(i..i.checked_add(n)?)).ok_or("the .pkg is cut short")?;
        if p.starts_with(b"\xfd7zXZ\0") { let l = out.len() + piece; xz(p, &mut out, l).map_err(text)?; } else { out.extend_from_slice(p); }
        if out.len() > most { return bad("the archive is too large"); }
        i += p.len();
    }
    Ok(out)
}
#[derive(Default)]
struct Entry { name: Vec<u8>, kind: Vec<u8>, packing: Vec<u8>, at: u64, len: u64, size: u64 }
/// The table of contents is XML: <file><name>..</name><type>..</type><data><offset>..</offset><length>..</length>
/// <encoding style=".."/></data> ..nested files.. </file>
fn contents(toc: &[u8]) -> R<Vec<Entry>> {
    let (mut files, mut open, mut inside, mut p) = (Vec::<Entry>::new(), Vec::<usize>::new(), Vec::<&[u8]>::new(), 0);
    let find = |c: u8, from: usize| toc[from..].iter().position(|x| *x == c).map(|i| i + from);
    while let Some(a) = find(b'<', p) {
        let Some(b) = find(b'>', a) else { break };
        let tag = &toc[a + 1..b]; p = b + 1;
        if tag.is_empty() || b"?!".contains(&tag[0]) { continue; }
        if let Some(t) = tag.strip_prefix(b"/") { if t == b"file" { open.pop(); } inside.pop(); continue; }
        let alone = tag.ends_with(b"/");
        let name = &tag[..tag.iter().position(|c| b" /".contains(c)).unwrap_or(tag.len())];
        let text = &toc[p..find(b'<', p).unwrap_or(toc.len())];
        let number = || core::str::from_utf8(text).ok().and_then(|t| t.trim().parse::<u64>().ok()).ok_or("bad .pkg table of contents");
        let (parent, data) = (inside.last().copied(), inside.contains(&&b"data"[..]));
        if name == b"file" {
            files.push(Entry::default());
            if !alone { open.push(files.len() - 1); }
        } else if let Some(&k) = open.last() {
            let f = &mut files[k];
            match name {
                b"name" if parent == Some(b"file") => f.name = text.to_vec(),
                b"type" if parent == Some(b"file") => f.kind = text.to_vec(),
                b"offset" if data => f.at = number()?,
                b"length" if data => f.len = number()?,
                b"size" if data => f.size = number()?,
                b"encoding" if data => if let Some(s) = tag.windows(7).position(|w| w == b"style=\"") {
                    f.packing = tag[s + 7..].split(|c| *c == b'"').next().unwrap_or_default().to_vec();
                },
                _ => {}
            }
        }
        if !alone { inside.push(name); }
    }
    Ok(files)
}
/// what a stream that says its size may unpack to: a little more, as some say less; 0 is that it does not say
fn room(size: u64, most: usize) -> usize { if size == 0 { most } else { usize::try_from(size).unwrap_or(most).saturating_add(1 << 16).min(most) } }
pub fn xar(d: &[u8], most: usize, out: &mut dyn Out) -> R<()> {
    const HEAD: &str = "bad .pkg header";
    if d.len() < 28 || !d.starts_with(b"xar!") { return bad("not a .pkg (xar) file"); }
    let (hs, packed, size) = (usize::from(be16(d, 4).ok_or(HEAD)?), be64(d, 8).ok_or(HEAD)?, be64(d, 16).ok_or(HEAD)?);
    if hs < 28 || size > 64 << 20 { return bad(HEAD); }
    let heap = usize::try_from(packed).ok().and_then(|n| hs.checked_add(n)).filter(|h| *h <= d.len()).ok_or(HEAD)?;
    let mut toc = Vec::new();
    zlib(&d[hs..heap], &mut toc, room(size, most)).map_err(text)?;
    let mut any = false;
    for f in contents(&toc)? {
        if f.kind != b"file" || f.name != b"Payload" { continue; }
        let has = |w: &[u8]| f.packing.windows(w.len()).any(|x| x == w);
        let raw = usize::try_from(f.at).ok().zip(usize::try_from(f.len).ok()).and_then(|(a, n)| { let a = heap.checked_add(a)?; d.get(a..a.checked_add(n)?) }).ok_or("the .pkg is cut short")?;
        let mut v = Vec::new();
        let mut data = if has(b"gzip") { zlib(raw, &mut v, room(f.size, most)).map_err(text)?; &v[..] }
            else if has(b"bzip2") || has(b"lzma") || has(b"xz") { return Err(format!("this .pkg uses a compression Scion cannot read yet ({})", show(&f.packing))) }
            else { raw };
        let inner;
        if data.starts_with(b"pbzx") { inner = pbzx(data, most)?; data = &inner; } else if data.starts_with(b"\x1f\x8b") { inner = gunzip(data, most)?; data = &inner; }
        cpio(data, out)?; any = true;
    }
    if any { Ok(()) } else { bad("no Payload in this .pkg (is it a product archive that downloads its parts?)") }
}
/// a .zip or a .pkg, by its first bytes
pub fn extract(d: &[u8], most: usize, out: &mut dyn Out) -> R<()> { if d.starts_with(b"xar!") { xar(d, most, out) } else { zip(d, most, out) } }

#[cfg(test)]
mod tests {
    use super::*;
    use alloc::string::ToString;
    #[derive(Default)]
    struct All(Vec<String>);
    impl Out for All {
        fn total(&mut self, _: u64) {}
        fn dir(&mut self, n: &[u8]) -> bool { self.0.push(format!("d {}", show(n))); true }
        fn file(&mut self, n: &[u8], x: bool, d: &[u8]) -> bool { self.0.push(format!("{} {} {}", if x { "x" } else { "f" }, show(n), show(d))); true }
        fn link(&mut self, n: &[u8], to: &[u8]) -> bool { self.0.push(format!("l {} {}", show(n), show(to))); true }
    }
    #[test]
    fn names() {
        assert_eq!(name(b"./a\\b/", true).unwrap(), b"a/b");
        for x in ["../evil", "a/../../evil", "/abs", "C:/x", "C:x", "a\\..\\..\\evil", "", "./", "a\0b"] { assert!(name(x.as_bytes(), false).unwrap_err().starts_with("refusing the name"), "{x}"); }
        for x in ["A.app/CON", "A.app/nul.", "a/com1", "LPT9/x", "Aux "] { assert!(name(x.as_bytes(), true).is_err() && name(x.as_bytes(), false).is_ok(), "{x}"); }
        assert!(name(b"con.txt/COM0", true).is_ok());
    }
    #[test]
    fn links() {
        let l = |n: &str, t: &str| link_target(n.as_bytes(), t.as_bytes()).map(|v| show(&v));
        assert_eq!(l("a/b", "c"), Some("a/c".to_string())); assert_eq!(l("a/b", "../c/./d"), Some("c/d".to_string())); assert_eq!(l("x", "y"), Some("y".to_string()));
        for (n, t) in [("a", "/etc"), ("a", "C:/x"), ("a/b", "../../c"), ("a/b", ".."), ("a/b", "."), ("a/b", "b"), ("a/b/c", "../../a"), ("a", ""), ("a/b", "\\x")] { assert_eq!(l(n, t), None, "{n} {t}"); }
    }
    #[test]
    fn a_cpio() {
        let one = |mode: &str, name: &str, d: &str| format!("070707{:06}{:06}{mode}{:06}{:06}{:06}{:06}{:011}{:06o}{:011o}{name}\0{d}", 0, 0, 0, 0, 0, 0, 0, name.len() + 1, d.len());
        let all = [one("040755", "a", ""), one("100755", "a/x", "run"), one("100644", "a/f", "text"), one("120777", "a/l", "f"), one("100644", "TRAILER!!!", "")].concat();
        let mut o = All::default(); cpio(all.as_bytes(), &mut o).unwrap();
        assert_eq!(o.0, ["d a", "x a/x run", "f a/f text", "l a/l f"]);
        for n in 1..all.len() - 87 { let _ = cpio(&all.as_bytes()[..n], &mut All::default()); }
        /* a size that is not a number (found by fuzz_unpack: it made one that wrapped around) */
        let c = format!("070707{}-77777{}x", "0".repeat(53), "0".repeat(11)); assert_eq!(cpio(c.as_bytes(), &mut All::default()).unwrap_err(), "bad cpio entry");
    }
    #[test]
    fn a_table_of_contents() {
        let t = b"<?xml?><xar><toc><file id=\"1\"><name>a.pkg</name><type>directory</type><file id=\"2\"><data><offset>20</offset><encoding style=\"application/x-gzip\"/><size>9</size><length>7</length></data><type>file</type><name>Payload</name></file></file></toc></xar>";
        let f = &contents(t).unwrap()[1];
        assert_eq!((&f.name[..], &f.kind[..], &f.packing[..], f.at, f.len, f.size), (&b"Payload"[..], &b"file"[..], &b"application/x-gzip"[..], 20, 7, 9));
        assert!(contents(b"<file><data><size>x</size></data></file>").is_err());
    }
}
