//! Property lists, as `scion install` reads an app's Info.plist (src/bundle.h): XML and binary (bplist00). Only what
//! Info.plist needs is kept: strings, arrays and dictionaries; booleans, numbers, dates and data become strings (their
//! text in XML; "true"/"false" and the integer in a binary list, empty for the rest).

use alloc::{string::ToString, vec::Vec};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Value {
    /// UTF-8 bytes
    Str(Vec<u8>),
    Array(Vec<Value>),
    /// keys in file order
    Dict(Vec<(Vec<u8>, Value)>),
}

const MAX_DEPTH: u32 = 64;

/// The top value of a property list, or None when it is not one this reader understands.
pub fn parse(f: &[u8]) -> Option<Value> {
    if f.len() > 40 && f.starts_with(b"bplist00") { return binary(f); }
    let mut x = Xml { b: f, p: 0 };
    x.skip();
    if x.lit(b"<plist") { x.past(b'>'); }
    x.value(0)
}

/// a code point as UTF-8 (as the C++ reader did: values past U+10FFFF keep their low bits)
fn utf8(out: &mut Vec<u8>, c: u32) {
    match c {
        0..=0x7f => out.push(c as u8),
        0x80..=0x7ff => out.extend_from_slice(&[0xc0 | (c >> 6) as u8, 0x80 | (c & 0x3f) as u8]),
        0x800..=0xffff => out.extend_from_slice(&[0xe0 | (c >> 12) as u8, 0x80 | (c >> 6 & 0x3f) as u8, 0x80 | (c & 0x3f) as u8]),
        _ => out.extend_from_slice(&[0xf0 | (c >> 18) as u8, 0x80 | (c >> 12 & 0x3f) as u8, 0x80 | (c >> 6 & 0x3f) as u8, 0x80 | (c & 0x3f) as u8]),
    }
}

struct Xml<'a> { b: &'a [u8], p: usize }
impl Xml<'_> {
    fn rest(&self) -> &[u8] { &self.b[self.p..] }
    fn find(&self, pat: &[u8]) -> Option<usize> { self.rest().windows(pat.len()).position(|w| w == pat) }
    /// to just past the next `c` (or the end)
    fn past(&mut self, c: u8) { self.p = self.rest().iter().position(|&x| x == c).map_or(self.b.len(), |i| self.p + i + 1); }
    /// blanks, comments, `<?...>` and `<!...>`
    fn skip(&mut self) {
        loop {
            while self.p < self.b.len() && b" \t\r\n".contains(&self.b[self.p]) { self.p += 1; }
            if self.rest().starts_with(b"<!--") {
                self.p = self.find(b"-->").map_or(self.b.len(), |i| self.p + i + 3);
            } else if self.rest().starts_with(b"<?") || self.rest().starts_with(b"<!") {
                self.past(b'>');
            } else { return; }
        }
    }
    fn lit(&mut self, s: &[u8]) -> bool { let ok = self.rest().starts_with(s); if ok { self.p += s.len(); } ok }
    /// text up to the next `<`, with the five named entities and numeric ones
    fn text(&mut self) -> Vec<u8> {
        let mut out = Vec::new();
        while self.p < self.b.len() && self.b[self.p] != b'<' {
            let c = self.b[self.p];
            let semi = if c == b'&' { self.rest().iter().take(11).position(|&x| x == b';') } else { None };
            let Some(semi) = semi else { out.push(c); self.p += 1; continue };
            let ent = &self.b[self.p + 1..self.p + semi];
            match ent {
                b"amp" => out.push(b'&'),
                b"lt" => out.push(b'<'),
                b"gt" => out.push(b'>'),
                b"quot" => out.push(b'"'),
                b"apos" => out.push(b'\''),
                [b'#', b'x', hex @ ..] => utf8(&mut out, number(hex, 16)),
                [b'#', dec @ ..] => utf8(&mut out, number(dec, 10)),
                _ => {}
            }
            self.p += semi + 1;
        }
        out
    }
    fn value(&mut self, depth: u32) -> Option<Value> {
        if depth > MAX_DEPTH { return None; }
        self.skip();
        if self.lit(b"<dict/>") { return Some(Value::Dict(Vec::new())); }
        if self.lit(b"<array/>") { return Some(Value::Array(Vec::new())); }
        if self.lit(b"<true/>") { return Some(Value::Str(b"true".to_vec())); }
        if self.lit(b"<false/>") { return Some(Value::Str(b"false".to_vec())); }
        if self.lit(b"<dict>") {
            let mut d = Vec::new();
            loop {
                self.skip();
                if self.lit(b"</dict>") { return Some(Value::Dict(d)); }
                if !self.lit(b"<key>") { return None; }
                let k = self.text();
                if !self.lit(b"</key>") { return None; }
                d.push((k, self.value(depth + 1)?));
            }
        }
        if self.lit(b"<array>") {
            let mut a = Vec::new();
            loop {
                self.skip();
                if self.lit(b"</array>") { return Some(Value::Array(a)); }
                a.push(self.value(depth + 1)?);
            }
        }
        /* <string>, <integer>, <real>, <date>, <data> (or their empty forms) */
        if !self.rest().starts_with(b"<") { return None; }
        let close = self.p + self.rest().iter().position(|&x| x == b'>')?;
        let tag = &self.b[self.p + 1..close];
        self.p = close + 1;
        if tag.last() == Some(&b'/') { return Some(Value::Str(Vec::new())); }
        let s = self.text();
        let mut end = b"</".to_vec();
        end.extend_from_slice(tag);
        end.push(b'>');
        self.lit(&end).then_some(Value::Str(s))
    }
}

/// leading digits in `radix` (as strtoul: none is 0, too many saturate)
fn number(s: &[u8], radix: u32) -> u32 {
    let mut v = 0u64;
    for &c in s {
        let Some(d) = (c as char).to_digit(radix) else { break };
        v = v.saturating_mul(radix.into()).saturating_add(d.into());
    }
    v.min(u32::MAX.into()) as u32
}

fn be(b: &[u8], at: usize, n: usize) -> Option<u64> {
    Some(b.get(at..at.checked_add(n)?)?.iter().fold(0u64, |v, &x| v << 8 | u64::from(x)))
}

/// bplist00. Objects may be shared, so a small file can describe an exponentially large tree: each object read
/// costs one unit of a budget.
struct Bin<'a> { b: &'a [u8], offs: Vec<u64>, refsz: usize, budget: u32 }

fn binary(f: &[u8]) -> Option<Value> {
    let n = f.len();
    let t = &f[n - 32..];
    let (offsz, refsz) = (usize::from(t[6]), usize::from(t[7]));
    let (count, top, table) = (be(t, 8, 8)?, be(t, 16, 8)?, be(t, 24, 8)?);
    let n64 = n as u64;
    if !(1..=8).contains(&offsz) || !(1..=8).contains(&refsz) || count > n64 || top >= count || table > n64 - 32
        || count * offsz as u64 > n64 - 32 - table { return None; }
    let offs = (0..count as usize).map(|i| be(f, table as usize + i * offsz, offsz)).collect::<Option<Vec<_>>>()?;
    Bin { b: f, offs, refsz, budget: 1 << 20 }.value(top, 0)
}

impl Bin<'_> {
    fn value(&mut self, idx: u64, depth: u32) -> Option<Value> {
        if depth > MAX_DEPTH || self.budget == 0 { return None; }
        self.budget -= 1;
        let n = self.b.len();
        let mut pos = usize::try_from(*self.offs.get(usize::try_from(idx).ok()?)?).ok()?;
        let m = *self.b.get(pos)?;
        pos += 1;
        let (hi, lo) = (m >> 4, m & 15);
        let mut count = || -> Option<u64> {
            if lo != 15 { return Some(lo.into()); }
            let c = *self.b.get(pos)?;
            if c >> 4 != 1 { return None; }
            let sz = 1usize << (c & 15);
            if sz > 8 { return None; }
            let v = be(self.b, pos + 1, sz)?;
            pos += 1 + sz;
            Some(v)
        };
        match hi {
            0x0 => Some(Value::Str(if m == 9 { b"true".to_vec() } else { b"false".to_vec() })),
            0x1 => {
                let sz = 1usize << lo;
                if sz > 8 { return None; }
                let v = be(self.b, pos, sz)?;
                Some(Value::Str(if sz == 8 { (v as i64).to_string() } else { v.to_string() }.into_bytes()))
            }
            0x2 | 0x3 => Some(Value::Str(Vec::new())),
            0x4..=0x6 => {
                let cnt = count()?;
                let bytes = if hi == 6 { cnt.checked_mul(2)? } else { cnt };
                if cnt > n as u64 || pos as u64 + bytes > n as u64 { return None; }
                let s = &self.b[pos..pos + bytes as usize];
                let mut out = Vec::new();
                if hi == 5 {
                    for &c in s { utf8(&mut out, c.into()); }
                } else if hi == 6 {   /* UTF-16 BE */
                    let units: Vec<u32> = s.chunks_exact(2).map(|u| u32::from(u[0]) << 8 | u32::from(u[1])).collect();
                    let mut i = 0;
                    while i < units.len() {
                        let mut c = units[i];
                        if (0xd800..0xdc00).contains(&c) {
                            if let Some(&d) = units.get(i + 1).filter(|&&d| (0xdc00..0xe000).contains(&d)) {
                                c = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
                                i += 1;
                            }
                        }
                        utf8(&mut out, c);
                        i += 1;
                    }
                }
                Some(Value::Str(out))
            }
            0xa | 0xd => {
                let cnt = count()?;
                let refs = if hi == 0xd { cnt * 2 } else { cnt };
                if cnt > self.offs.len() as u64 || pos as u64 + refs * self.refsz as u64 > n as u64 { return None; }
                let r = |i: u64| be(self.b, pos + i as usize * self.refsz, self.refsz);
                let refs: Vec<u64> = (0..refs).map(r).collect::<Option<_>>()?;
                if hi == 0xa {
                    refs.iter().map(|&i| self.value(i, depth + 1)).collect::<Option<_>>().map(Value::Array)
                } else {
                    let (keys, vals) = refs.split_at(cnt as usize);
                    let mut d = Vec::with_capacity(keys.len());
                    for (&k, &v) in keys.iter().zip(vals) {
                        let Value::Str(k) = self.value(k, depth + 1)? else { return None };
                        d.push((k, self.value(v, depth + 1)?));
                    }
                    Some(Value::Dict(d))
                }
            }
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn s(x: &str) -> Value { Value::Str(x.as_bytes().to_vec()) }

    #[test]
    fn xml() {
        let f = br#"<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <!-- a comment -->
  <key>CFBundleName</key><string>A &amp; B &#233;&#x1F600;</string>
  <key>LSUIElement</key><true/>
  <key>Types</key><array><string>png</string><integer>3</integer><string/></array>
  <key>Empty</key><dict/>
</dict></plist>"#;
        let Some(Value::Dict(d)) = parse(f) else { panic!() };
        assert_eq!(d[0], (b"CFBundleName".to_vec(), s("A & B é😀")));
        assert_eq!(d[1].1, s("true"));
        assert_eq!(d[2].1, Value::Array(vec![s("png"), s("3"), s("")]));
        assert_eq!(d[3].1, Value::Dict(vec![]));
        assert_eq!(parse(b"<dict><key>a</key><string>x</strin></dict>"), None);
        assert_eq!(parse(b"<dict><key>a</key>"), None);
        let deep = "<array>".repeat(100);
        assert_eq!(parse(deep.as_bytes()), None);
    }

    /// a bplist00 with these objects (each already encoded) and the given top object
    fn bplist(objs: &[Vec<u8>], top: u8) -> Vec<u8> {
        let mut f = b"bplist00".to_vec();
        let mut offs = Vec::new();
        for o in objs { offs.push(f.len() as u8); f.extend_from_slice(o); }
        let table = f.len();
        f.extend_from_slice(&offs);
        f.extend_from_slice(&[0; 6]);
        f.extend_from_slice(&[1, 1]);
        for v in [objs.len() as u64, top as u64, table as u64] { f.extend_from_slice(&v.to_be_bytes()); }
        f
    }

    #[test]
    fn binary_lists() {
        /* 0: dict {1: 2, 3: 4}, 1: "Name", 2: UTF-16 "é😀", 3: "n", 4: integer -2 (8 bytes) */
        let objs = vec![vec![0xd2, 1, 3, 2, 4], b"\x54Name".to_vec(), vec![0x63, 0, 0xe9, 0xd8, 0x3d, 0xde, 0x00],
                        b"\x51n".to_vec(), [vec![0x13], (-2i64).to_be_bytes().to_vec()].concat()];
        let Some(Value::Dict(d)) = parse(&bplist(&objs, 0)) else { panic!() };
        assert_eq!(d, vec![(b"Name".to_vec(), s("é😀")), (b"n".to_vec(), s("-2"))]);
        /* an array that holds itself: stops at the depth limit */
        assert_eq!(parse(&bplist(&[vec![0xa2, 0, 0], vec![0x08]], 0)), None);
        /* a dictionary key that is an array, a reference past the table */
        assert_eq!(parse(&bplist(&[vec![0xd1, 1, 1], vec![0xa0]], 0)), None);
        assert_eq!(parse(&bplist(&[vec![0xa1, 9]], 0)), None);
    }

    #[test]
    fn shared_objects_have_a_budget() {
        /* each array holds the next one twice: 2^30 objects in a few bytes */
        let mut objs: Vec<Vec<u8>> = (0..30u8).map(|i| vec![0xa2, i + 1, i + 1]).collect();
        objs.push(vec![0x09]);
        assert_eq!(parse(&bplist(&objs, 0)), None);
    }
}
