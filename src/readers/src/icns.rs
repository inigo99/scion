//! .icns: the PNG images a modern one carries (16 to 1024 px), one per width, for the icon `scion install` gives an
//! app (src/bundle.h).

use alloc::vec::Vec;

/// (width, offset, length) of each PNG in the file, the first one of each width, in file order.
pub fn pngs(f: &[u8]) -> Vec<(u32, usize, usize)> {
    let be32 = |at: usize| -> Option<u32> { Some(u32::from_be_bytes(f.get(at..at.checked_add(4)?)?.try_into().ok()?)) };
    let mut out: Vec<(u32, usize, usize)> = Vec::new();
    if f.len() < 8 || !f.starts_with(b"icns") { return out; }
    let end = f.len().min(be32(4).unwrap_or(0) as usize);
    let mut pos = 8;
    while pos + 8 <= end {
        let Some(len) = be32(pos + 4).map(|l| l as usize) else { break };
        if len < 8 || pos + len > end { break; }
        let data = &f[pos + 8..pos + len];
        if data.len() > 24 && data.starts_with(b"\x89PNG") {
            let w = be32(pos + 8 + 16).unwrap_or(0);
            if w >= 16 && !out.iter().any(|i| i.0 == w) { out.push((w, pos + 8, len - 8)); }
        }
        pos += len;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn png(w: u32) -> Vec<u8> { let mut p = b"\x89PNG\r\n\x1a\n\0\0\0\x0dIHDR".to_vec(); p.extend_from_slice(&w.to_be_bytes()); p.extend_from_slice(&[0; 9]); p }
    fn element(kind: &[u8], data: &[u8]) -> Vec<u8> { [kind, &(data.len() as u32 + 8).to_be_bytes(), data].concat() }

    #[test]
    fn images() {
        let body = [element(b"ic07", &png(128)), element(b"ic08", &png(256)), element(b"ic13", &png(256)), element(b"is32", b"rle data")].concat();
        let f = [&b"icns"[..], &(body.len() as u32 + 8).to_be_bytes(), &body].concat();
        let got = pngs(&f);
        assert_eq!(got.iter().map(|i| i.0).collect::<Vec<_>>(), vec![128, 256]);
        assert_eq!(&f[got[0].1..got[0].1 + got[0].2], &png(128)[..]);
        /* an element longer than the file stops the walk */
        let mut cut = f.clone();
        cut[12..16].copy_from_slice(&0xffffu32.to_be_bytes());
        assert!(pngs(&cut).is_empty());
        assert!(pngs(b"icns").is_empty());
    }
}
