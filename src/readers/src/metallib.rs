//! .metallib containers (MTLB): each function's name and the span of its AIR bitcode, for air2spv
//! (src/metal/air2spv). Every offset from the file is checked; the C++ reader it replaces could be sent past the
//! buffer by a crafted header, tag list or bitcode offset.

use alloc::vec::Vec;
use core::ffi::CStr;

pub type Error = &'static CStr;

#[derive(Debug, PartialEq, Eq)]
pub struct Function<'a> {
    pub name: &'a [u8],
    /// offset and length of the bitcode in the file
    pub bitcode: (usize, usize),
}

/// The functions of a metallib that have bitcode inside the file, in order.
pub fn functions(d: &[u8]) -> Result<Vec<Function<'_>>, Error> {
    let rd = |off: u64, len: usize| -> Result<u64, Error> {
        let off = usize::try_from(off).map_err(|_| c"truncated metallib")?;
        let b = d.get(off..off.checked_add(len).ok_or(c"truncated metallib")?).ok_or(c"truncated metallib")?;
        Ok(b.iter().rev().fold(0u64, |v, &x| v << 8 | u64::from(x)))
    };
    if d.len() < 88 || !d.starts_with(b"MTLB") { return Err(c"not a metallib"); }
    let (fl_off, bc_off) = (rd(24, 8)?, rd(72, 8)?);
    let count = rd(fl_off, 4)?;
    let mut out = Vec::new();
    let mut p = fl_off + 4;
    for _ in 0..count {
        let size = rd(p, 4)?;   /* each function's tag group, its size (which counts itself) first */
        if size < 4 { return Err(c"bad metallib function list"); }   /* the list must move on: a count of 2^32 empty groups loops */
        let end = p + size;
        let mut q = p + 4;
        let (mut name, mut size, mut bc) = (&[][..], 0u64, None);
        while q + 4 <= end {
            let tag = usize::try_from(q).ok().and_then(|q| d.get(q..q + 4)).ok_or(c"truncated metallib")?;
            q += 4;
            if tag == b"ENDT" { break; }
            let sz = rd(q, 2)?;
            q += 2;
            match tag {
                b"NAME" => {
                    let s = usize::try_from(q).ok().and_then(|q| d.get(q..q.saturating_add(sz as usize).min(d.len()))).unwrap_or(&[]);
                    name = &s[..s.iter().position(|&c| c == 0).unwrap_or(s.len())];
                }
                b"MDSZ" => size = rd(q, 8)?,
                b"OFFT" => bc = Some(bc_off.checked_add(rd(q + 16, 8)?)),
                _ => {}
            }
            q += sz;
        }
        /* bitcode that lies inside the file, as the C++ reader kept */
        if let Some(Some(at)) = bc {
            if at.checked_add(size).is_some_and(|e| e <= d.len() as u64) {
                out.push(Function { name, bitcode: (at as usize, size as usize) });
            }
        }
        p = end;
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// a metallib with these functions: (name, bitcode)
    fn metallib(fns: &[(&str, &[u8])]) -> Vec<u8> {
        let mut fl = (fns.len() as u32).to_le_bytes().to_vec();
        let mut bc = Vec::new();
        for (name, code) in fns {
            let mut g = Vec::new();
            let mut tag = |t: &[u8], v: &[u8]| { g.extend_from_slice(t); g.extend_from_slice(&(v.len() as u16).to_le_bytes()); g.extend_from_slice(v); };
            tag(b"NAME", &[name.as_bytes(), b"\0"].concat());
            tag(b"MDSZ", &(code.len() as u64).to_le_bytes());
            tag(b"OFFT", &[[0u8; 16].as_slice(), &(bc.len() as u64).to_le_bytes()].concat());
            g.extend_from_slice(b"ENDT");
            fl.extend_from_slice(&(g.len() as u32 + 4).to_le_bytes());
            fl.extend_from_slice(&g);
            bc.extend_from_slice(code);
        }
        let mut f = b"MTLB".to_vec();
        f.resize(88, 0);
        f[24..32].copy_from_slice(&88u64.to_le_bytes());
        f[72..80].copy_from_slice(&(88 + fl.len() as u64).to_le_bytes());
        [f, fl, bc].concat()
    }

    #[test]
    fn functions_and_bitcode() {
        let f = metallib(&[("vertex_main", b"BC\xc0\xde one"), ("frag", b"BC\xc0\xde two!")]);
        let got = functions(&f).unwrap();
        assert_eq!(got.iter().map(|g| g.name).collect::<Vec<_>>(), vec![&b"vertex_main"[..], b"frag"]);
        let (o, n) = got[1].bitcode;
        assert_eq!(&f[o..o + n], b"BC\xc0\xde two!");
        /* bitcode past the end is left out; a function list past the end, or a huge offset, is an error */
        assert_eq!(functions(&f[..f.len() - 2]).unwrap().len(), 1);
        let mut bad = f.clone();
        bad[24..32].copy_from_slice(&u64::MAX.to_le_bytes());
        assert_eq!(functions(&bad), Err(c"truncated metallib"));
        assert_eq!(functions(b"MTLB"), Err(c"not a metallib"));
        let mut empty = f.clone();   /* a huge count of empty groups: refused at once, not looped over */
        empty[88..92].copy_from_slice(&u32::MAX.to_le_bytes());
        empty[92..96].copy_from_slice(&0u32.to_le_bytes());
        assert_eq!(functions(&empty), Err(c"bad metallib function list"));
    }
}
