//! The compressions of the files an app is shipped in (.dmg blocks, .pkg payloads, files compressed by the file system),
//! written from their formats: zlib/deflate (RFC 1950, 1951), bzip2, xz with LZMA2, and Apple's LZFSE and LZVN. Each
//! decoder appends to `out` and stops at `limit` bytes, so that a small file cannot ask for all the memory.

use alloc::{vec, vec::Vec};
use core::ffi::CStr;

pub type Error = &'static CStr;
type R<T> = Result<T, Error>;

pub fn le16(d: &[u8], o: usize) -> Option<u16> { Some(u16::from_le_bytes(d.get(o..o.checked_add(2)?)?.try_into().ok()?)) }
pub fn le32(d: &[u8], o: usize) -> Option<u32> { Some(u32::from_le_bytes(d.get(o..o.checked_add(4)?)?.try_into().ok()?)) }
pub fn le64(d: &[u8], o: usize) -> Option<u64> { Some(u64::from_le_bytes(d.get(o..o.checked_add(8)?)?.try_into().ok()?)) }
pub fn be16(d: &[u8], o: usize) -> Option<u16> { Some(u16::from_be_bytes(d.get(o..o.checked_add(2)?)?.try_into().ok()?)) }
pub fn be32(d: &[u8], o: usize) -> Option<u32> { Some(u32::from_be_bytes(d.get(o..o.checked_add(4)?)?.try_into().ok()?)) }
pub fn be64(d: &[u8], o: usize) -> Option<u64> { Some(u64::from_be_bytes(d.get(o..o.checked_add(8)?)?.try_into().ok()?)) }

/// copies `n` bytes from `dist` back in `out` (which may overlap what it writes); `start`: where this stream's output begins
fn copy_back(out: &mut Vec<u8>, start: usize, dist: usize, n: usize, limit: usize, e: Error) -> R<()> {
    if dist == 0 || dist > out.len() - start || n > limit.saturating_sub(out.len()) { return Err(e); }
    let from = out.len() - dist;
    if dist >= n { out.extend_from_within(from..from + n); } else { for i in 0..n { let b = out[from + i]; out.push(b); } }
    Ok(())
}

/* ------------------------------------------------------------------------------------------------ deflate */
const EDEFLATE: Error = c"damaged data (zlib)";
struct Bits<'a> { d: &'a [u8], p: usize, v: u64, n: u32 }
impl Bits<'_> {
    fn fill(&mut self) { while self.n <= 56 { let Some(&b) = self.d.get(self.p) else { break }; self.v |= u64::from(b) << self.n; self.p += 1; self.n += 8; } }
    fn get(&mut self, k: u32) -> R<u32> {
        if self.n < k { self.fill(); if self.n < k { return Err(EDEFLATE); } }
        let r = (self.v & ((1u64 << k) - 1)) as u32; self.v >>= k; self.n -= k; Ok(r)
    }
}
/// canonical Huffman codes read from the low bit: a table for the codes of up to FAST bits, counts for the longer ones
const FAST: u32 = 10;
struct Huff { fast: Vec<u16>, count: [u16; 16], sym: Vec<u16> }
impl Huff {
    fn new(len: &[u8]) -> R<Huff> {
        let mut count = [0u16; 16];
        for &l in len { count[usize::from(l)] += 1; }
        count[0] = 0;
        let mut left = 1i32;
        for c in &count[1..] { left = (left << 1) - i32::from(*c); if left < 0 { return Err(EDEFLATE); } }
        let (mut offs, mut next) = ([0u16; 17], [0u32; 17]);
        for l in 1..16 { offs[l + 1] = offs[l] + count[l]; next[l + 1] = (next[l] + u32::from(count[l])) << 1; }
        let (mut sym, mut fast) = (vec![0u16; len.len()], vec![0u16; 1 << FAST]);
        for (s, &l) in len.iter().enumerate() {
            if l == 0 { continue; }
            let i = usize::from(l);
            sym[usize::from(offs[i])] = s as u16; offs[i] += 1;
            let code = next[i]; next[i] += 1;
            if u32::from(l) <= FAST {
                let mut r = code.reverse_bits() >> (32 - u32::from(l));
                while r < 1 << FAST { fast[r as usize] = (s as u16) << 4 | u16::from(l); r += 1 << l; }
            }
        }
        Ok(Huff { fast, count, sym })
    }
    fn decode(&self, b: &mut Bits) -> R<usize> {
        if b.n < 15 { b.fill(); }
        let f = self.fast[(b.v & ((1 << FAST) - 1)) as usize];
        if f != 0 { let l = u32::from(f & 15); if l > b.n { return Err(EDEFLATE); } b.v >>= l; b.n -= l; return Ok(usize::from(f >> 4)); }
        let (mut code, mut first, mut index, mut v) = (0i32, 0i32, 0i32, b.v);
        for l in 1..16u32 {
            code |= (v & 1) as i32; v >>= 1;
            let c = i32::from(self.count[l as usize]);
            if code - c < first { if l > b.n { return Err(EDEFLATE); } b.v >>= l; b.n -= l; return Ok(usize::from(self.sym[(index + code - first) as usize])); }
            index += c; first = (first + c) << 1; code <<= 1;
        }
        Err(EDEFLATE)
    }
}
pub fn inflate(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    const LBASE: [u16; 29] = [3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258];
    const LEXT: [u8; 29] = [0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0];
    const DBASE: [u16; 30] = [1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577];
    const ORDER: [usize; 19] = [16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15];
    let start = out.len();
    let mut b = Bits { d, p: 0, v: 0, n: 0 };
    loop {
        let last = b.get(1)?;
        let (lit, dist) = match b.get(2)? {
            0 => {
                let k = b.n & 7; b.get(k)?;
                let n = b.get(16)? as usize;
                if b.get(16)? as usize != n ^ 0xffff { return Err(EDEFLATE); }
                b.p -= (b.n / 8) as usize; b.v = 0; b.n = 0;
                let s = b.d.get(b.p..b.p + n).ok_or(EDEFLATE)?;
                if n > limit.saturating_sub(out.len()) { return Err(EDEFLATE); }
                out.extend_from_slice(s); b.p += n;
                if last == 1 { return Ok(()); }
                continue;
            }
            1 => {
                let mut l = [8u8; 288];
                l[144..256].fill(9); l[256..280].fill(7);
                (Huff::new(&l)?, Huff::new(&[5u8; 30])?)
            }
            2 => {
                let (nl, nd, nc) = (b.get(5)? as usize + 257, b.get(5)? as usize + 1, b.get(4)? as usize + 4);
                if nl > 286 || nd > 30 { return Err(EDEFLATE); }
                let mut cl = [0u8; 19];
                for &o in &ORDER[..nc] { cl[o] = b.get(3)? as u8; }
                let h = Huff::new(&cl)?;
                let (mut l, mut i) = ([0u8; 316], 0);
                while i < nl + nd {
                    let s = h.decode(&mut b)?;
                    let (v, n) = match s { 0..=15 => (s as u8, 1), 16 if i > 0 => (l[i - 1], 3 + b.get(2)? as usize), 17 => (0, 3 + b.get(3)? as usize), 18 => (0, 11 + b.get(7)? as usize), _ => return Err(EDEFLATE) };
                    if i + n > nl + nd { return Err(EDEFLATE); }
                    l[i..i + n].fill(v); i += n;
                }
                (Huff::new(&l[..nl])?, Huff::new(&l[nl..nl + nd])?)
            }
            _ => return Err(EDEFLATE),
        };
        loop {
            let s = lit.decode(&mut b)?;
            if s < 256 { if out.len() >= limit { return Err(EDEFLATE); } out.push(s as u8); continue; }
            if s == 256 { break; }
            let k = s - 257; if k >= 29 { return Err(EDEFLATE); }
            let n = usize::from(LBASE[k]) + b.get(u32::from(LEXT[k]))? as usize;
            let k = dist.decode(&mut b)?; if k >= 30 { return Err(EDEFLATE); }
            let far = usize::from(DBASE[k]) + b.get(if k < 4 { 0 } else { (k as u32 - 2) / 2 })? as usize;
            copy_back(out, start, far, n, limit, EDEFLATE)?;
        }
        if last == 1 { return Ok(()); }
    }
}
pub fn zlib(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    if d.len() < 2 || d[0] & 15 != 8 { return Err(EDEFLATE); }
    inflate(&d[2..], out, limit)
}

/* ------------------------------------------------------------------------------------------------ bzip2 */
const EBZ: Error = c"damaged data (bzip2)";
struct BitsBe<'a> { d: &'a [u8], p: usize, v: u64, n: u32 }
impl BitsBe<'_> {
    fn peek(&mut self, k: u32) -> u32 {   /* past the end: zeros (get refuses them) */
        while self.n < k { self.v = self.v << 8 | u64::from(self.d.get(self.p).copied().unwrap_or(0)); self.p += 1; self.n += 8; }
        (self.v >> (self.n - k) & ((1u64 << k) - 1)) as u32
    }
    fn skip(&mut self, k: u32) -> R<()> { self.n -= k; if self.p > self.d.len() + 8 { Err(EBZ) } else { Ok(()) } }
    fn get(&mut self, k: u32) -> R<u32> { let r = self.peek(k); self.skip(k)?; Ok(r) }
}
struct BzTable { limit: [i32; 22], base: [i32; 22], perm: Vec<u16>, min: u32 }
impl BzTable {
    fn new(len: &[u8]) -> R<BzTable> {
        let (min, max) = (u32::from(*len.iter().min().ok_or(EBZ)?), u32::from(*len.iter().max().ok_or(EBZ)?));
        let mut perm = Vec::with_capacity(len.len());
        for l in min..=max { for (s, &x) in len.iter().enumerate() { if u32::from(x) == l { perm.push(s as u16); } } }
        let (mut limit, mut base, mut code, mut done) = ([-1i32; 22], [0i32; 22], 0i32, 0i32);
        for l in min..=max {
            let c = len.iter().filter(|&&x| u32::from(x) == l).count() as i32;
            base[l as usize] = done - code; code += c; done += c;
            limit[l as usize] = code - 1;
            code <<= 1;
        }
        Ok(BzTable { limit, base, perm, min })
    }
    fn decode(&self, b: &mut BitsBe) -> R<usize> {
        let v = b.peek(20) as i32;
        for l in self.min..=20 {
            let c = v >> (20 - l);
            if c <= self.limit[l as usize] { b.skip(l)?; return self.perm.get((c + self.base[l as usize]) as usize).map(|&s| usize::from(s)).ok_or(EBZ); }
        }
        Err(EBZ)
    }
}
pub fn bzip2(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    let mut at = 0;
    while d.len().saturating_sub(at) > 4 && d[at..].starts_with(b"BZh") {   /* one stream after another */
        let level = d[at + 3].wrapping_sub(b'0');
        if !(1..=9).contains(&level) { return Err(EBZ); }
        let mut b = BitsBe { d: &d[at + 4..], p: 0, v: 0, n: 0 };
        loop {
            let magic = u64::from(b.get(24)?) << 24 | u64::from(b.get(24)?);
            b.get(32)?;   /* the block's (or the stream's) CRC */
            if magic == 0x1772_4538_5090 { break; }
            if magic != 0x3141_5926_5359 { return Err(EBZ); }
            bz_block(&mut b, usize::from(level) * 100_000, out, limit)?;
        }
        at += 4 + b.p - (b.n / 8) as usize;
    }
    Ok(())
}
fn bz_block(b: &mut BitsBe, max: usize, out: &mut Vec<u8>, limit: usize) -> R<()> {
    if b.get(1)? != 0 { return Err(EBZ); }   /* "randomised" blocks: bzip2 0.9.0 only */
    let orig = b.get(24)? as usize;
    let groups = b.get(16)?;
    let mut used = Vec::with_capacity(256);
    for g in 0..16u32 { if groups >> (15 - g) & 1 == 1 { let m = b.get(16)?; for i in 0..16u32 { if m >> (15 - i) & 1 == 1 { used.push((g * 16 + i) as u8); } } } }
    let (nt, ns) = (b.get(3)? as usize, b.get(15)? as usize);
    if used.is_empty() || !(2..=6).contains(&nt) || ns == 0 { return Err(EBZ); }
    let mut mtf: [u8; 6] = [0, 1, 2, 3, 4, 5];
    let mut sel = Vec::with_capacity(ns);
    for _ in 0..ns { let mut j = 0; while b.get(1)? == 1 { j += 1; if j >= nt { return Err(EBZ); } } mtf[..=j].rotate_right(1); sel.push(mtf[0]); }
    let alpha = used.len() + 2;
    let mut tables = Vec::with_capacity(nt);
    for _ in 0..nt {
        let (mut len, mut l) = (vec![0u8; alpha], b.get(5)?);
        for x in &mut len { loop { if !(1..=20).contains(&l) { return Err(EBZ); } if b.get(1)? == 0 { break; } if b.get(1)? == 0 { l += 1 } else { l -= 1 } } *x = l as u8; }
        tables.push(BzTable::new(&len)?);
    }
    /* runs of zeros (in bijective base 2) and move-to-front positions, fifty codes to a table */
    let (mut tt, mut count) = (Vec::<u32>::with_capacity(max), [0u32; 256]);
    let (mut run, mut weight, mut k) = (0usize, 1usize, 0usize);
    loop {
        let t = tables.get(usize::from(*sel.get(k / 50).ok_or(EBZ)?)).ok_or(EBZ)?; k += 1;
        let s = t.decode(b)?;
        if s < 2 { if weight > max { return Err(EBZ); } run += weight << s; weight <<= 1; continue; }
        if run > 0 { if run > max - tt.len() { return Err(EBZ); } count[usize::from(used[0])] += run as u32; tt.resize(tt.len() + run, u32::from(used[0])); run = 0; weight = 1; }
        if s == alpha - 1 { break; }
        if tt.len() >= max { return Err(EBZ); }
        used[..s].rotate_right(1);
        count[usize::from(used[0])] += 1; tt.push(u32::from(used[0]));
    }
    if orig >= tt.len() { return Err(EBZ); }
    let mut sum = 0; for c in &mut count { let n = *c; *c = sum; sum += n; }
    for i in 0..tt.len() { let c = &mut count[(tt[i] & 255) as usize]; let j = *c as usize; *c += 1; tt[j] |= (i as u32) << 8; }
    /* the text, and its own runs: four equal bytes, then how many more */
    let (mut p, mut same, mut prev) = (tt[orig] >> 8, 0u32, 256u32);
    for _ in 0..tt.len() {
        let e = tt[p as usize]; p = e >> 8;
        let c = e & 255;
        if same == 4 { if c as usize > limit.saturating_sub(out.len()) { return Err(EBZ); } out.resize(out.len() + c as usize, prev as u8); same = 0; prev = 256; continue; }
        if c == prev { same += 1; } else { same = 1; prev = c; }
        if out.len() >= limit { return Err(EBZ); }
        out.push(c as u8);
    }
    Ok(())
}

/* ------------------------------------------------------------------------------------------------ xz (LZMA2) */
const EXZ: Error = c"damaged data (xz)";
fn vli(d: &[u8], p: &mut usize) -> R<u64> {
    let mut v = 0u64;
    for i in 0..9 { let b = *d.get(*p).ok_or(EXZ)?; *p += 1; v |= u64::from(b & 127) << (7 * i); if b < 128 { return Ok(v); } }
    Err(EXZ)
}
pub fn xz(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    if !d.starts_with(b"\xfd7zXZ\0") { return Err(EXZ); }
    let check = match d.get(7).ok_or(EXZ)? & 15 { 0 => 0usize, 1..=3 => 4, 4..=6 => 8, 7..=9 => 16, 10..=12 => 32, _ => 64 };
    let mut p = 12;
    loop {
        let hs = usize::from(*d.get(p).ok_or(EXZ)?);
        if hs == 0 { return Ok(()); }   /* the index: every block is read */
        let h = d.get(p..p + (hs + 1) * 4).ok_or(EXZ)?;
        let (flags, mut q) = (h[1], 2);
        if flags & 0x40 != 0 { vli(h, &mut q)?; }
        if flags & 0x80 != 0 { vli(h, &mut q)?; }
        if flags & 3 != 0 || vli(h, &mut q)? != 0x21 { return Err(c"an xz filter Scion does not have"); }
        p += h.len();
        let start = p;
        p += lzma2(d.get(p..).ok_or(EXZ)?, out, limit)?;
        p += (4 - (p - start) % 4) % 4 + check;
    }
}
struct Lzma { lc: u32, lp: u32, pb: u32, lit: Vec<u16>, rest: Vec<u16>, state: usize, rep: [usize; 4] }
/* offsets of the probabilities in `rest` */
const IS_MATCH: usize = 0; const IS_REP: usize = 192; const IS_G0: usize = 204; const IS_G1: usize = 216; const IS_G2: usize = 228; const IS_0LONG: usize = 240;
const SLOT: usize = 432; const SPEC: usize = 688; const ALIGN: usize = 804; const LEN: usize = 820; const REPLEN: usize = 1334; const PROBS: usize = 1848;
struct Range<'a> { d: &'a [u8], p: usize, range: u32, code: u32 }
impl Range<'_> {
    fn norm(&mut self) { if self.range < 1 << 24 { self.range <<= 8; self.code = self.code << 8 | u32::from(self.d.get(self.p).copied().unwrap_or(0)); self.p += 1; } }
    fn bit(&mut self, p: &mut u16) -> usize {
        self.norm();
        let bound = (self.range >> 11) * u32::from(*p);
        if self.code < bound { self.range = bound; *p += (2048 - *p) >> 5; 0 } else { self.range -= bound; self.code -= bound; *p -= *p >> 5; 1 }
    }
    fn tree(&mut self, t: &mut [u16], bits: u32) -> usize { let mut m = 1; for _ in 0..bits { m = m << 1 | self.bit(&mut t[m]); } m - (1 << bits) }
    fn rtree(&mut self, t: &mut [u16], bits: u32) -> usize { let (mut m, mut r) = (1, 0); for i in 0..bits { let b = self.bit(&mut t[m]); m = m << 1 | b; r |= b << i; } r }
    fn direct(&mut self, bits: u32) -> usize { let mut r = 0; for _ in 0..bits { self.norm(); self.range >>= 1; let b = usize::from(self.code >= self.range); if b == 1 { self.code -= self.range; } r = r << 1 | b; } r }
}
impl Lzma {
    fn reset(&mut self) { self.lit = vec![1024; 0x300 << (self.lc + self.lp)]; self.rest = vec![1024; PROBS]; self.state = 0; self.rep = [0; 4]; }
    fn len(r: &mut Range, t: &mut [u16], pos: usize) -> usize {
        if r.bit(&mut t[0]) == 0 { return r.tree(&mut t[2 + pos * 8..], 3); }
        if r.bit(&mut t[1]) == 0 { return 8 + r.tree(&mut t[130 + pos * 8..], 3); }
        16 + r.tree(&mut t[258..], 8)
    }
    fn run(&mut self, d: &[u8], out: &mut Vec<u8>, dict: usize, n: usize) -> R<()> {
        if d.len() < 5 { return Err(EXZ); }
        let mut r = Range { d, p: 5, range: u32::MAX, code: u32::from_be_bytes([d[1], d[2], d[3], d[4]]) };
        let end = out.len() + n;
        while out.len() < end {
            if r.p > d.len() { return Err(EXZ); }
            let pos = (out.len() - dict) & ((1 << self.pb) - 1);
            let s = self.state;
            if r.bit(&mut self.rest[IS_MATCH + s * 16 + pos]) == 0 {
                let prev = if out.len() > dict { usize::from(out[out.len() - 1]) } else { 0 };
                let ctx = (((out.len() - dict) & ((1 << self.lp) - 1)) << self.lc) + (prev >> (8 - self.lc));
                let t = &mut self.lit[0x300 * ctx..0x300 * ctx + 0x300];
                let mut m = 1;
                if s >= 7 {
                    if self.rep[0] >= out.len() - dict { return Err(EXZ); }
                    let mut mb = usize::from(out[out.len() - 1 - self.rep[0]]);
                    while m < 256 { let x = mb >> 7 & 1; mb <<= 1; let b = r.bit(&mut t[((1 + x) << 8) + m]); m = m << 1 | b; if x != b { break; } }
                }
                while m < 256 { m = m << 1 | r.bit(&mut t[m]); }
                out.push(m as u8);
                self.state = if s < 4 { 0 } else if s < 10 { s - 3 } else { s - 6 };
                continue;
            }
            let len;
            if r.bit(&mut self.rest[IS_REP + s]) == 1 {
                if r.bit(&mut self.rest[IS_G0 + s]) == 0 {
                    if r.bit(&mut self.rest[IS_0LONG + s * 16 + pos]) == 0 { self.state = if s < 7 { 9 } else { 11 }; copy_back(out, dict, self.rep[0] + 1, 1, end, EXZ)?; continue; }
                } else {
                    let k = if r.bit(&mut self.rest[IS_G1 + s]) == 0 { 1 } else if r.bit(&mut self.rest[IS_G2 + s]) == 0 { 2 } else { 3 };
                    self.rep[..=k].rotate_right(1);
                }
                len = Self::len(&mut r, &mut self.rest[REPLEN..], pos);
                self.state = if s < 7 { 8 } else { 11 };
            } else {
                self.rep.rotate_right(1);
                len = Self::len(&mut r, &mut self.rest[LEN..], pos);
                self.state = if s < 7 { 7 } else { 10 };
                let slot = r.tree(&mut self.rest[SLOT + len.min(3) * 64..], 6);
                self.rep[0] = if slot < 4 { slot } else {
                    let nb = (slot >> 1) as u32 - 1; let base = (2 | slot & 1) << nb;
                    if slot < 14 { base + r.rtree(&mut self.rest[SPEC + base - slot..], nb) } else { base + (r.direct(nb - 4) << 4) + r.rtree(&mut self.rest[ALIGN..], 4) }
                };
            }
            copy_back(out, dict, self.rep[0].checked_add(1).ok_or(EXZ)?, len + 2, end, EXZ)?;
        }
        Ok(())
    }
}
/// one LZMA2 stream; the bytes it took
fn lzma2(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<usize> {
    let mut l = Lzma { lc: 0, lp: 0, pb: 0, lit: Vec::new(), rest: Vec::new(), state: 0, rep: [0; 4] };
    let (mut p, mut dict) = (0, out.len());
    loop {
        let c = *d.get(p).ok_or(EXZ)?;
        if c == 0 { return Ok(p + 1); }
        if c < 0x80 {
            if c > 2 { return Err(EXZ); }
            let n = usize::from(be16(d, p + 1).ok_or(EXZ)?) + 1;
            if c == 1 { dict = out.len(); }
            if n > limit.saturating_sub(out.len()) { return Err(EXZ); }
            out.extend_from_slice(d.get(p + 3..p + 3 + n).ok_or(EXZ)?);
            p += 3 + n;
            continue;
        }
        let n = (usize::from(c & 31) << 16 | usize::from(be16(d, p + 1).ok_or(EXZ)?)) + 1;
        let packed = usize::from(be16(d, p + 3).ok_or(EXZ)?) + 1;
        p += 5;
        let reset = c >> 5 & 3;
        if reset == 3 { dict = out.len(); }
        if reset >= 2 {
            let b = u32::from(*d.get(p).ok_or(EXZ)?); p += 1;
            if b >= 225 { return Err(EXZ); }
            (l.lc, l.lp, l.pb) = (b % 9, b / 9 % 5, b / 45);
            if l.lc + l.lp > 4 { return Err(EXZ); }
        }
        if reset >= 1 { l.reset(); }
        if l.lit.is_empty() || n > limit.saturating_sub(out.len()) { return Err(EXZ); }
        l.run(d.get(p..p + packed).ok_or(EXZ)?, out, dict, n)?;
        p += packed;
    }
}

/* ------------------------------------------------------------------------------------------------ LZFSE and LZVN */
const EFSE: Error = c"damaged data (lzfse)";
const L_BITS: [u8; 20] = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2,3,5,8];
const L_BASE: [i32; 20] = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,20,28,60];
const M_BITS: [u8; 20] = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,3,5,8,11];
const M_BASE: [i32; 20] = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,24,56,312];
#[derive(Clone, Copy, Default)]
struct Entry { total: u8, vbits: u8, delta: i16, vbase: i32 }   /* for a literal, vbase is the byte */
fn fse_table(states: usize, freq: &[u16], val: impl Fn(usize) -> (u8, i32)) -> R<Vec<Entry>> {
    let mut t = Vec::with_capacity(states);
    for (i, &f) in freq.iter().enumerate() {
        if f == 0 { continue; }
        let f = usize::from(f);
        if t.len() + f > states { return Err(EFSE); }
        let k = f.leading_zeros() - states.leading_zeros();
        let (j0, (vbits, vbase)) = ((2 * states >> k) - f, val(i));
        for j in 0..f {
            let (nb, delta) = if j < j0 { (k, ((f + j) << k) as i32 - states as i32) } else { (k - 1, ((j - j0) << (k - 1)) as i32) };
            t.push(Entry { total: nb as u8 + vbits, vbits, delta: delta as i16, vbase });
        }
    }
    t.resize(states, Entry::default());
    Ok(t)
}
/// the coded streams are read backwards, from their end
struct BitsBack<'a> { d: &'a [u8], p: usize, v: u64, n: i32 }
impl<'a> BitsBack<'a> {
    fn new(d: &'a [u8], end: usize, bits: i32) -> R<Self> {
        let k = if bits != 0 { 8 } else { 7 };
        let p = end.checked_sub(k).ok_or(EFSE)?;
        let v = d.get(p..end).ok_or(EFSE)?.iter().rev().fold(0u64, |v, &b| v << 8 | u64::from(b));
        let n = if bits != 0 { bits + 64 } else { 56 };
        if !(56..64).contains(&n) || v >> n != 0 { return Err(EFSE); }
        Ok(BitsBack { d, p, v, n })
    }
    fn fill(&mut self) -> R<()> {
        let k = ((63 - self.n) & -8) as usize / 8;
        let p = self.p.checked_sub(k).ok_or(EFSE)?;
        self.v = self.d[p..self.p].iter().rev().fold(0u64, |v, &b| v << 8 | u64::from(b)) | if k == 0 { self.v } else { self.v << (8 * k) };
        self.p = p; self.n += 8 * k as i32; Ok(())
    }
    fn next(&mut self, t: &[Entry], state: &mut usize) -> R<i32> {
        let e = t[*state];
        self.n -= i32::from(e.total);
        if self.n < 0 { return Err(EFSE); }
        let r = self.v >> self.n;
        self.v &= (1u64 << self.n) - 1;
        let s = i32::from(e.delta) + (r >> e.vbits) as i32;
        *state = usize::try_from(s).ok().filter(|&s| s < t.len()).ok_or(EFSE)?;
        Ok(e.vbase + (r & ((1u64 << e.vbits) - 1)) as i32)
    }
}
pub fn lzfse(d: &[u8], out: &mut Vec<u8>, limit: usize) -> R<()> {
    let (start, mut p) = (out.len(), 0);
    loop {
        let raw = le32(d, p + 4).ok_or(EFSE).map(|n| n as usize);
        match d.get(p..p + 4).ok_or(EFSE)? {
            b"bvx$" => return Ok(()),
            b"bvx-" => {
                let n = raw?;
                if n > limit.saturating_sub(out.len()) { return Err(EFSE); }
                out.extend_from_slice(p.checked_add(8 + n).and_then(|e| d.get(p + 8..e)).ok_or(EFSE)?); p += 8 + n;
            }
            b"bvxn" => { let n = le32(d, p + 8).ok_or(EFSE)? as usize; let end = out.len() + raw?; lzvn(p.checked_add(12 + n).and_then(|e| d.get(p + 12..e)).ok_or(EFSE)?, out, start, limit.min(end))?; if out.len() != end { return Err(EFSE); } p += 12 + n; }
            b"bvx1" | b"bvx2" => p += fse_block(&d[p..], out, start, limit)?,
            _ => return Err(EFSE),
        }
    }
}
fn fse_block(d: &[u8], out: &mut Vec<u8>, start: usize, limit: usize) -> R<usize> {
    let (rd, f) = (|o| le64(d, o).ok_or(EFSE), |v: u64, o: u32, n: u32| (v >> o & ((1u64 << n) - 1)) as usize);
    let n_raw = le32(d, 4).ok_or(EFSE)? as usize;
    let mut freq = [0u16; 360];
    let (n_lit, lit_bytes, n_match, lit_bits, mut ls, lmd_bytes, lmd_bits, hsize, mut st);
    if d[3] == b'1' {   /* every field and table entry on its own */
        let w = |o| le32(d, o).ok_or(EFSE).map(|x| x as usize); let h = |o| le16(d, o).ok_or(EFSE).map(usize::from);
        n_lit = w(12)?; n_match = w(16)?; lit_bytes = w(20)?; lmd_bytes = w(24)?; lit_bits = w(28)? as i32;
        ls = [h(32)?, h(34)?, h(36)?, h(38)?]; lmd_bits = w(40)? as i32; st = [h(44)?, h(46)?, h(48)?]; hsize = 772;
        for (i, x) in freq.iter_mut().enumerate() { *x = le16(d, 50 + 2 * i).ok_or(EFSE)?; }
    } else {
        let (a, b, c) = (rd(8)?, rd(16)?, rd(24)?);
        n_lit = f(a, 0, 20); lit_bytes = f(a, 20, 20); n_match = f(a, 40, 20); lit_bits = f(a, 60, 3) as i32 - 7;
        ls = [f(b, 0, 10), f(b, 10, 10), f(b, 20, 10), f(b, 30, 10)]; lmd_bytes = f(b, 40, 20); lmd_bits = f(b, 60, 3) as i32 - 7;
        hsize = f(c, 0, 32); st = [f(c, 32, 10), f(c, 42, 10), f(c, 52, 10)];
        if hsize < 32 { return Err(EFSE); }
        const NB: [u8; 32] = [2,3,2,5,2,3,2,8,2,3,2,5,2,3,2,14,2,3,2,5,2,3,2,8,2,3,2,5,2,3,2,14];
        const VAL: [u8; 32] = [0,2,1,4,0,3,1,0,0,2,1,5,0,3,1,0,0,2,1,6,0,3,1,0,0,2,1,7,0,3,1,0];
        let mut b = Bits { d: d.get(32..hsize).ok_or(EFSE)?, p: 0, v: 0, n: 0 };
        for x in &mut freq {
            b.fill();
            let k = (b.v & 31) as usize;
            let v = b.get(u32::from(NB[k])).map_err(|_| EFSE)?;
            *x = match NB[k] { 8 => 8 + (v >> 4) as u16, 14 => 24 + (v >> 4) as u16, _ => u16::from(VAL[k]) };
        }
    }
    let body = d.get(..hsize.checked_add(lit_bytes).and_then(|x| x.checked_add(lmd_bytes)).ok_or(EFSE)?).ok_or(EFSE)?;
    if n_lit > 0x10_0000 || n_raw > limit.saturating_sub(out.len()) || ls.iter().any(|&s| s >= 1024) || st[0] >= 64 || st[1] >= 64 || st[2] >= 256 { return Err(EFSE); }
    let lt = fse_table(64, &freq[..20], |i| (L_BITS[i], L_BASE[i]))?;
    let mt = fse_table(64, &freq[20..40], |i| (M_BITS[i], M_BASE[i]))?;
    let dt = fse_table(256, &freq[40..104], |i| ((i / 4) as u8, (((4 + i % 4) << (i / 4)) as i32) - 4))?;
    let tt = fse_table(1024, &freq[104..], |i| (0, i as i32))?;
    let mut b = BitsBack::new(body, hsize + lit_bytes, lit_bits)?;
    let mut lits = Vec::with_capacity(n_lit + 4);
    while lits.len() < n_lit { b.fill()?; for s in &mut ls { lits.push(b.next(&tt, s)? as u8); } }
    let mut b = BitsBack::new(body, body.len(), lmd_bits)?;
    let (mut lp, mut dist, end) = (0usize, 0usize, out.len() + n_raw);
    for _ in 0..n_match {
        b.fill()?;
        let (l, m, x) = (b.next(&lt, &mut st[0])? as usize, b.next(&mt, &mut st[1])? as usize, b.next(&dt, &mut st[2])? as usize);
        if x != 0 { dist = x; }
        if l > end - out.len() { return Err(EFSE); }
        out.extend_from_slice(lits.get(lp..lp + l).ok_or(EFSE)?); lp += l;
        if m > 0 { copy_back(out, start, dist, m, end, EFSE)?; }
    }
    if out.len() != end { return Err(EFSE); }
    Ok(body.len())
}
/// LZVN: an opcode byte with the literal and match lengths, then the distance and the literals. Appends up to `end`.
pub fn lzvn(d: &[u8], out: &mut Vec<u8>, start: usize, end: usize) -> R<()> {
    let (mut p, mut dist) = (0, 0usize);
    let at = |i: usize| d.get(i).map(|&b| usize::from(b)).ok_or(EFSE);
    loop {
        let op = at(p)?;
        let (l, m);
        match op {
            0x06 => return Ok(()),
            0x0e | 0x16 => { p += 1; continue; }
            0x1e | 0x26 | 0x2e | 0x36 | 0x3e | 0x70..=0x7f | 0xd0..=0xdf => return Err(EFSE),
            0xe0 => { l = at(p + 1)? + 16; m = 0; p += 2; }
            0xe1..=0xef => { l = op & 15; m = 0; p += 1; }
            0xf0 => { l = 0; m = at(p + 1)? + 16; p += 2; }
            0xf1..=0xff => { l = 0; m = op & 15; p += 1; }
            0xa0..=0xbf => { let x = at(p + 1)? | at(p + 2)? << 8; l = op >> 3 & 3; m = ((op & 7) << 2 | x & 3) + 3; dist = x >> 2; p += 3; }
            _ => {
                l = op >> 6; m = (op >> 3 & 7) + 3;
                match op & 7 { 6 => p += 1, 7 => { dist = at(p + 1)? | at(p + 2)? << 8; p += 3; } h => { dist = h << 8 | at(p + 1)?; p += 2; } }
            }
        }
        if l > end.saturating_sub(out.len()) { return Err(EFSE); }
        out.extend_from_slice(d.get(p..p + l).ok_or(EFSE)?); p += l;
        if m > 0 { copy_back(out, start, dist, m, end, EFSE)?; }
    }
}
