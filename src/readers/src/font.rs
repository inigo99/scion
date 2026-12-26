//! The names in a TrueType or OpenType font file, or a collection of them (src/fontnames.h): an app brings its own fonts.

use crate::unpack::{be16, be32};
use alloc::{string::String, vec::Vec};

#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct Face { pub family: String, pub style: String, pub full: String, pub postscript: String }

/// the faces of a font file; none if it is not one
pub fn faces(d: &[u8]) -> Vec<Face> {
    if !d.starts_with(b"ttcf") { return face(d, 0).into_iter().collect(); }
    let n = be32(d, 8).unwrap_or(0) as usize;
    d.get(12..).unwrap_or_default().chunks_exact(4).take(n.min(1024)).filter_map(|o| face(d, be32(o, 0)? as usize)).collect()
}
fn face(d: &[u8], at: usize) -> Option<Face> {
    let head = d.get(at..)?;
    if !matches!(be32(head, 0)?, 0x0001_0000 | 0x4F54_544F /* OTTO */ | 0x7472_7565 /* true */) { return None; }
    let table = head.get(12..)?.chunks_exact(16).take(usize::from(be16(head, 4)?)).filter(|t| t.starts_with(b"name"))
        .filter_map(|t| { let (o, n) = (be32(t, 8)? as usize, be32(t, 12)? as usize); d.get(o..o.checked_add(n)?) }).last()?;
    let text = table.get(usize::from(be16(table, 4)?)..)?;
    let (mut names, mut rank): ([String; 17], _) = (Default::default(), [0; 17]);
    for r in table.get(6..)?.chunks_exact(12).take(usize::from(be16(table, 2)?)) {
        let h = |i: usize| u16::from_be_bytes([r[i], r[i + 1]]);
        let (platform, encoding, id) = (h(0), h(2), usize::from(h(6)));
        let Some(s) = text.get(usize::from(h(10))..usize::from(h(10)) + usize::from(h(8))) else { continue };
        let k = match (platform, encoding) { (3, _) if h(4) == 0x409 => 3, (3 | 0, _) => 2, (1, 0) => 1, _ => continue };   /* English first */
        if id > 16 || k <= rank[id] { continue; }
        rank[id] = k;
        names[id] = if platform == 1 { String::from_utf8_lossy(s).into_owned() }   /* Mac Roman: ASCII names */
            else { char::decode_utf16(s.chunks_exact(2).map(|c| u16::from_be_bytes([c[0], c[1]]))).map(|c| c.unwrap_or('\u{fffd}')).collect() };
    }
    let take = |i: usize| names[i].clone();
    if names[1].is_empty() { return None; }
    let mut f = Face { family: take(1), style: if names[2].is_empty() { String::from("Regular") } else { take(2) }, full: take(4), postscript: take(6) };
    if f.postscript.is_empty() { f.postscript = [&f.family, "-", &f.style].concat().replace(' ', ""); }
    Some(f)
}

#[cfg(test)]
mod tests {
    use super::*;
    fn font(at: u32, len: Option<u32>) -> Vec<u8> {
        let names: [(u16, u16, u16, &[u8]); 3] = [(1, 0, 1, b"Old"), (3, 0x409, 1, b"\0M\0y\0 \0F"), (3, 0x409, 2, b"\0B\0o\0l\0d")];
        let (mut t, mut s) = (Vec::<u8>::new(), Vec::<u8>::new());
        for x in [0u16, 3, 42] { t.extend(x.to_be_bytes()); }
        for (p, l, id, v) in names { for x in [p, if p == 1 { 0 } else { 1 }, l, id, v.len() as u16, s.len() as u16] { t.extend(x.to_be_bytes()); } s.extend(v); }
        t.extend(s);
        let mut f = b"\0\x01\0\0\0\x01\0\0\0\0\0\0name\0\0\0\0".to_vec();
        f.extend(at.to_be_bytes()); f.extend(len.unwrap_or(t.len() as u32).to_be_bytes()); f.extend(t); f
    }
    #[test]
    fn names() {
        let f = faces(&font(28, None));
        assert_eq!(f, [Face { family: "My F".into(), style: "Bold".into(), full: String::new(), postscript: "MyF-Bold".into() }]);
        for n in 0..font(28, None).len() { let _ = faces(&font(28, None)[..n]); }
    }
    #[test]
    fn a_table_past_the_end() {   /* an offset and a length whose sum wraps around in 32 bits: it was read outside the file */
        assert!(faces(&font(0xffff_fff0, Some(0x20))).is_empty() && faces(&font(28, Some(u32::MAX))).is_empty() && faces(b"ttcf\0\x01\0\0\xff\xff\xff\xff").is_empty());
    }
}
