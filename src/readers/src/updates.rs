//! What Scion reads from the network to bring new versions (src/update.h, src/appupdate.h): GitHub's answer about a release, the
//! appcasts of the apps (Sparkle's list of versions, XML), version numbers, addresses, and the check of the file that arrives.
//! The cryptography is RustCrypto's sha2 and ed25519-dalek.

use alloc::vec::Vec;
use ed25519_dalek::{Signature, StreamVerifier, VerifyingKey};
use sha2::{Digest, Sha256};

/// what Scion says it is
const MACOS: &[u8] = b"14.6";

fn find(h: &[u8], n: &[u8], from: usize) -> Option<usize> { h.get(from..)?.windows(n.len()).position(|w| w == n).map(|i| i + from) }
fn space(c: u8) -> bool { c.is_ascii_whitespace() || c == 11 }

/* ------------------------------------------------------------------------------------------------ versions */
/// "v2.0.1-beta" -> "2.0.1"
pub fn digits(v: &[u8]) -> &[u8] {
    let Some(a) = v.iter().position(u8::is_ascii_digit) else { return b"" };
    let v = &v[a..];
    let mut n = v.iter().position(|c| !c.is_ascii_digit() && *c != b'.').unwrap_or(v.len());
    while v[..n].ends_with(b".") { n -= 1; }
    &v[..n]
}
/// "0.4.10" is newer than "0.4.9": numbers, not text. False when either has none
pub fn newer(a: &[u8], b: &[u8]) -> bool {
    let (a, b) = (digits(a), digits(b));
    if a.is_empty() || b.is_empty() { return false; }
    /* (a build number may be a date and time, or as long as someone wants) */
    let num = |s: &[u8]| s.iter().fold(0u64, |n, c| n.saturating_mul(10).saturating_add(u64::from(c - b'0')));
    let (mut x, mut y) = (a.split(|c| *c == b'.'), b.split(|c| *c == b'.'));
    loop {
        let (p, q) = (x.next(), y.next());
        if p.is_none() && q.is_none() { return false; }
        let (p, q) = (num(p.unwrap_or(b"")), num(q.unwrap_or(b"")));
        if p != q { return p > q; }
    }
}
/// can an app that asks for this macOS run here?
pub fn runs(minimum: &[u8]) -> bool { !newer(minimum, MACOS) }

/* ------------------------------------------------------------------------------------------------ addresses */
/// the https form of an http(s) address, or None for any other
pub fn https(url: &[u8]) -> Option<Vec<u8>> {
    let rest = url.strip_prefix(b"https://").or_else(|| url.strip_prefix(b"http://"))?;
    if rest.iter().any(|c| b" \"\\\r\n\t\0".contains(c)) { return None; }
    Some([b"https://", rest].concat())
}
fn path(url: &[u8]) -> &[u8] { &url[..url.iter().position(|c| b"?#".contains(c)).unwrap_or(url.len())] }
fn last(url: &[u8]) -> &[u8] { url.rsplit(|c| *c == b'/').next().unwrap_or(url) }
/// the name of the file at an address, fit for the disk
pub fn leaf(url: &[u8]) -> Vec<u8> {
    let f = last(path(url));
    f[f.len().saturating_sub(60)..].iter().map(|&c| if c.is_ascii_alphanumeric() || b".-_".contains(&c) { c } else { b'_' }).collect()
}
fn archive(url: &[u8]) -> bool {
    let f = path(url).to_ascii_lowercase();
    f.len() > 4 && [b".dmg", b".zip", b".pkg"].iter().any(|e| f.ends_with(*e))
}

/* ------------------------------------------------------------------------------------------------ GitHub's JSON */
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct Found { pub state: u32, pub version: Vec<u8>, pub url: Vec<u8>, pub sha256: Vec<u8>, pub signature: Vec<u8>, pub size: u64 }
pub const UNREACHABLE: u32 = 1;
pub const CURRENT: u32 = 2;
pub const NEWER: u32 = 3;

/// the value of "key" in s: a string's text (GitHub escapes nothing in these), or a number's digits; empty when there is none
fn value<'a>(s: &'a [u8], key: &[u8]) -> &'a [u8] {
    let Some(p) = find(s, &[b"\"", key, b"\""].concat(), 0) else { return b"" };
    let s = &s[p + key.len() + 2..];
    let s = &s[s.iter().position(|&c| !space(c) && c != b':').unwrap_or(s.len())..];
    match s.strip_prefix(b"\"") {
        Some(t) => t.iter().position(|c| *c == b'"').map_or(b"", |e| &t[..e]),
        None => &s[..s.iter().position(|c| !c.is_ascii_digit()).unwrap_or(s.len())],
    }
}
fn number(s: &[u8]) -> u64 { s.iter().take_while(|c| c.is_ascii_digit()).fold(0u64, |n, c| n.saturating_mul(10).saturating_add(u64::from(c - b'0'))) }
/// a release's files, each with the part of the answer that is about it
fn assets(json: &[u8]) -> Vec<Found> {
    let (mut out, name) = (Vec::new(), b"\"name\"");
    let mut p = find(json, b"\"assets\"", 0).and_then(|p| find(json, name, p));
    while let Some(a) = p {
        p = find(json, name, a + name.len());
        let one = &json[a..p.unwrap_or(json.len())];
        let (url, digest) = (value(one, b"browser_download_url"), value(one, b"digest"));
        if url.is_empty() { continue; }
        let sha = digest.strip_prefix(b"sha256:").filter(|h| h.len() == 64).unwrap_or(b"");
        out.push(Found { state: 0, version: value(one, b"name").to_vec(), url: url.to_vec(), sha256: sha.to_vec(), signature: Vec::new(), size: number(value(one, b"size")) });
    }
    out
}
/// Scion's own release: its version, and its file scion-<version><suffix>, which must be at <files>v<version>/. None: not an
/// answer of the API
pub fn release(json: &[u8], suffix: &[u8], files: &[u8]) -> Option<Found> {
    let v = value(json, b"tag_name"); let v = v.strip_prefix(b"v").unwrap_or(v);
    if v.is_empty() || v.iter().any(|c| !c.is_ascii_digit() && *c != b'.') { return None; }
    let mut r = Found { version: v.to_vec(), ..Found::default() };
    if suffix.is_empty() { return Some(r); }
    let name = [b"scion-", v, suffix].concat(); let url = [files, b"v", v, b"/", &name].concat();
    if let Some(a) = assets(json).into_iter().find(|a| a.version == name) {
        if a.url == url && !a.sha256.is_empty() { r.url = a.url; r.sha256 = a.sha256; r.size = a.size; }
    }
    Some(r)
}
/// how much a file's name says that it is for this machine; 0: it is not
fn liking(name: &[u8]) -> u32 {
    if !archive(name) { return 0; }
    let n = name.to_ascii_lowercase();
    let has = |l: &[&str]| l.iter().any(|x| find(&n, x.as_bytes(), 0).is_some());
    if has(&["dsym", "symbols", "source", "cli", "linux", "windows"]) { return 0; }
    let (mut arm, mut intel) = (has(&["arm64", "aarch64", "apple-silicon", "applesilicon"]), has(&["x86_64", "x64", "intel", "amd64"]));
    if cfg!(target_arch = "aarch64") { core::mem::swap(&mut arm, &mut intel); }
    if has(&["universal"]) || arm == intel { 3 } else if intel { 2 } else { 1 }
}
/// the newest release of an app's repository, against the version there is
pub fn github(json: &[u8], version: &[u8]) -> Found {
    let mut f = Found { state: UNREACHABLE, version: digits(value(json, b"tag_name")).to_vec(), ..Found::default() };
    if f.version.is_empty() { return f; }
    f.state = CURRENT;
    if !newer(&f.version, version) { return f; }
    let mut best = 0;
    for a in assets(json) {
        let k = liking(&a.version);
        if k > best { best = k; f = Found { state: NEWER, version: f.version, ..a }; }
    }
    f
}
/// the file of a release whose address ends in `name` (the repository may have moved)
pub fn asset(json: &[u8], name: &[u8]) -> Option<Found> { assets(json).into_iter().filter(|a| last(&a.url) == name).last() }

/* ------------------------------------------------------------------------------------------------ appcasts: XML, as far as they go */
fn replace(s: &[u8], from: &[u8], to: &[u8]) -> Vec<u8> {
    let (mut out, mut p) = (Vec::with_capacity(s.len()), 0);
    while let Some(q) = find(s, from, p) { out.extend_from_slice(&s[p..q]); out.extend_from_slice(to); p = q + from.len(); }
    out.extend_from_slice(&s[p..]); out
}
fn plain(s: &[u8]) -> Vec<u8> {
    let cdata = find(s, b"<![CDATA[", 0).and_then(|a| find(s, b"]]>", a + 9).map(|b| &s[a + 9..b])).unwrap_or(s);
    let mut v = cdata.to_vec();
    for (from, to) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#38;", "&"), ("&amp;", "&")] { v = replace(&v, from.as_bytes(), to.as_bytes()); }
    let a = v.iter().position(|&c| !space(c)).unwrap_or(v.len()); let b = v.iter().rposition(|&c| !space(c)).map_or(a, |i| i + 1);
    v[a..b].to_vec()
}
/// where "<name" starts, "<names" not
fn tag(s: &[u8], name: &str, mut p: usize) -> Option<usize> {
    let open = [b"<", name.as_bytes()].concat();
    loop {
        p = find(s, &open, p)?; let e = p + open.len();
        if s.get(e).is_some_and(|c| b" \t\r\n/>".contains(c)) { return Some(p); }
        p = e;
    }
}
fn element(s: &[u8], name: &str) -> Vec<u8> {
    let part = || {
        let a = find(s, b">", tag(s, name, 0)?)?; let b = find(s, &[b"</", name.as_bytes()].concat(), a)?;
        if s[a - 1] == b'/' { None } else { Some(plain(&s[a + 1..b])) }
    };
    part().unwrap_or_default()
}
fn attribute(t: &[u8], name: &str) -> Vec<u8> {
    let (n, mut p) = (name.as_bytes(), 0);
    while let Some(q) = find(t, n, p) {
        p = q + n.len();
        if q == 0 || !space(t[q - 1]) { continue; }
        let skip = |mut i: usize| { while t.get(i).is_some_and(|&c| space(c)) { i += 1; } i };
        let e = skip(p); if t.get(e) != Some(&b'=') { continue; }
        let e = skip(e + 1); let Some(&quote) = t.get(e).filter(|c| b"\"'".contains(c)) else { continue };
        return t[e + 1..].iter().position(|c| *c == quote).map(|k| plain(&t[e + 1..e + 1 + k])).unwrap_or_default();
    }
    Vec::new()
}
/// without any from...to, both included
fn cut(s: &[u8], from: &str, to: &str) -> Vec<u8> {
    let (mut out, mut p) = (Vec::with_capacity(s.len()), 0);
    while let Some(a) = find(s, from.as_bytes(), p) {
        out.extend_from_slice(&s[p..a]);
        match find(s, to.as_bytes(), a) { Some(b) => p = b + to.len(), None => return out }
    }
    out.extend_from_slice(&s[p..]); out
}
/// the newest version of an appcast that Scion could run, against the version and build there are
pub fn appcast(xml: &[u8], version: &[u8], build: &[u8]) -> Found {
    let mut best = Found { state: if find(xml, b"<rss", 0).is_some() { CURRENT } else { UNREACHABLE }, ..Found::default() };
    let xml = cut(&cut(&cut(xml, "<!--", "-->"), "<description", "</description>"), "<sparkle:deltas", "</sparkle:deltas>");
    let (mut newest, mut p) = (Vec::new(), 0);
    while let Some(a) = tag(&xml, "item", p) {
        let e = find(&xml, b"</item>", a).unwrap_or(xml.len()); p = e;
        let item = &xml[a..e];
        let Some(t) = tag(item, "enclosure", 0) else { continue }; let Some(u) = find(item, b">", t) else { continue };
        let file = &item[t..u]; let (os, url) = (attribute(file, "sparkle:os"), attribute(file, "url"));
        let get = |n: &str| { let v = element(item, n); if v.is_empty() { attribute(file, n) } else { v } };
        let (mut v, mut s) = (get("sparkle:version"), get("sparkle:shortVersionString"));
        if s.is_empty() { s = v.clone(); } if v.is_empty() { v = s.clone(); }
        if v.is_empty() || !(os.is_empty() || os == b"macos") || !element(item, "sparkle:channel").is_empty() || !runs(&element(item, "sparkle:minimumSystemVersion"))
            || !archive(&url) || https(&url).is_none() || !(newest.is_empty() || newer(&v, &newest)) { continue; }
        let new = if build.is_empty() { newer(&s, version) } else { newer(&v, build) };
        best = Found { state: if new { NEWER } else { CURRENT }, version: s, url, sha256: Vec::new(), signature: attribute(file, "sparkle:edSignature"), size: number(&attribute(file, "length")) };
        newest = v;
    }
    best
}

/* ------------------------------------------------------------------------------------------------ the file that arrives */
fn base64(s: &[u8]) -> Option<Vec<u8>> {
    let (mut out, mut v, mut n) = (Vec::new(), 0u32, 0);
    for &c in s {
        let d = match c { b'A'..=b'Z' => c - b'A', b'a'..=b'z' => c - b'a' + 26, b'0'..=b'9' => c - b'0' + 52, b'+' => 62, b'/' => 63, b'=' => continue, _ if space(c) => continue, _ => return None };
        v = v << 6 | u32::from(d); n += 6;
        if n >= 8 { n -= 8; out.push((v >> n) as u8); }
    }
    Some(out)
}
/// The SHA-256 of a file as it arrives and, with a key, its author's signature (Ed25519, both in base64 as Sparkle writes them)
pub struct Check { sha: Sha256, signed: Option<StreamVerifier> }
impl Check {
    pub fn new() -> Check { Check { sha: Sha256::new(), signed: None } }
    /// None: they are no key and signature
    pub fn signed(key: &[u8], signature: &[u8]) -> Option<Check> {
        let key = VerifyingKey::from_bytes(&base64(key)?.try_into().ok()?).ok()?;
        let signature = Signature::from_bytes(&base64(signature)?.try_into().ok()?);
        Some(Check { sha: Sha256::new(), signed: Some(key.verify_stream(&signature).ok()?) })
    }
    pub fn add(&mut self, d: &[u8]) { match &mut self.signed { Some(v) => v.update(d), None => self.sha.update(d) } }
    /// the SHA-256 in hexadecimal (without a key), or whether the signature is right
    pub fn end(self) -> Result<[u8; 64], bool> {
        if let Some(v) = self.signed { return Err(v.finalize_and_verify().is_ok()); }
        let (h, mut hex) = (self.sha.finalize(), [0; 64]);
        for (i, b) in h.iter().enumerate() { hex[2 * i] = b"0123456789abcdef"[usize::from(b >> 4)]; hex[2 * i + 1] = b"0123456789abcdef"[usize::from(b & 15)]; }
        Ok(hex)
    }
}
impl Default for Check { fn default() -> Self { Self::new() } }

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn versions() {
        for (a, b, r) in [("0.4.10", "0.4.9", true), ("0.4.9", "0.4.10", false), ("1", "1.0", false), ("1.0.1", "1", true), ("v2.0-beta", "1.9", true), ("", "1", false), ("2", "", false),
                          ("20261224100001", "20261224100000", true), ("99999999999999999999999", "1", true), ("2.", "2", false)] { assert_eq!(newer(a.as_bytes(), b.as_bytes()), r, "{a} {b}"); }
        assert!(runs(b"") && runs(b"14.6") && runs(b"11") && !runs(b"26.0"));
    }
    #[test]
    fn addresses() {
        assert_eq!(https(b"http://a/b").unwrap(), b"https://a/b"); assert_eq!(https(b"https://a").unwrap(), b"https://a");
        for bad in ["ftp://a", "file:///etc", "https://a b", "https://a\"b", "https://a\nb", ""] { assert!(https(bad.as_bytes()).is_none(), "{bad}"); }
        assert_eq!(leaf(b"https://a/b c%.zip?x=/y"), b"b_c_.zip"); assert_eq!(leaf(&[b'/'; 3]), b""); assert_eq!(leaf(&[b'a'; 99]).len(), 60);
    }
    #[test]
    fn a_release() {
        let j = br#"{"tag_name": "v1.2.0", "assets": [{"name": "scion-1.2.0.x", "size": 12, "digest": "sha256:0000000000000000000000000000000000000000000000000000000000000001", "browser_download_url": "https://f/v1.2.0/scion-1.2.0.x"}]}"#;
        let r = release(j, b".x", b"https://f/").unwrap(); assert_eq!((r.size, &r.url[..]), (12, &b"https://f/v1.2.0/scion-1.2.0.x"[..]));
        assert!(release(j, b".x", b"https://g/").unwrap().url.is_empty() && release(j, b".y", b"https://f/").unwrap().url.is_empty() && release(b"{}", b".x", b"").is_none());
        assert!(release(br#"{"tag_name": "nightly"}"#, b"", b"").is_none());
        assert_eq!(asset(j, b"scion-1.2.0.x").unwrap().size, 12);
    }
    #[test]
    fn signatures() {   /* RFC 8032, 7.1, test 3 */
        let hex = |s: &str| (0..s.len() / 2).map(|i| u8::from_str_radix(&s[2 * i..2 * i + 2], 16).unwrap()).collect::<Vec<u8>>();
        let b64 = |d: &[u8]| { let t = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; let mut o = Vec::new(); for c in d.chunks(3) { let v = c.iter().fold(0u32, |v, &b| v << 8 | u32::from(b)) << (8 * (3 - c.len())); for i in 0..=c.len() { o.push(t[(v >> (18 - 6 * i) & 63) as usize]); } } o };
        let key = b64(&hex("fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025"));
        let sig = b64(&hex("6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a"));
        let ok = |m: &[&[u8]]| { let mut c = Check::signed(&key, &sig).unwrap(); for p in m { c.add(p); } c.end() == Err(true) };
        assert!(ok(&[&[0xaf, 0x82]]) && ok(&[&[0xaf], &[], &[0x82]]) && !ok(&[&[0xaf, 0x83]]) && !ok(&[]));
        assert!(Check::signed(b"AAAA", &sig).is_none() && Check::signed(&key, b"?").is_none());
        let mut c = Check::new(); c.add(b"a"); c.add(b"bc"); assert_eq!(&c.end().unwrap()[..16], b"ba7816bf8f01cfea");
    }
}
