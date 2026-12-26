//! The C interface (src/readers.h): raw pointers become slices here, once, and everything past this file is safe Rust.

use crate::macho::{self, Cmd, Export, Image};
use alloc::vec::Vec;
use core::ffi::{c_char, c_void};

/// # Safety
/// `p` points to `n` readable bytes (or `n` is 0).
unsafe fn bytes<'a>(p: *const u8, n: usize) -> &'a [u8] {
    if n == 0 || p.is_null() { &[] } else { unsafe { core::slice::from_raw_parts(p, n) } }
}

/// See `pick_slice`. # Safety: `f` points to `n` readable bytes; `off` and `len` are writable.
#[no_mangle]
pub unsafe extern "C" fn scion_macho_slice(f: *const u8, n: usize, want: u32, off: *mut usize, len: *mut usize) -> bool {
    match macho::pick_slice(unsafe { bytes(f, n) }, want) {
        Some((o, l)) => { unsafe { *off = o; *len = l; } true }
        None => false,
    }
}

#[repr(C)]
pub struct ScionMachoLayout { pub lo: u64, pub hi: u64, pub arm: bool }

/// The load commands, reported one by one to `cmd(ctx, kind, value)` with the kinds of src/readers.h. Returns an error,
/// or null with `out` filled in. # Safety: `m` points to `n` readable bytes; `out` is writable.
#[no_mangle]
pub unsafe extern "C" fn scion_macho_commands(m: *const u8, n: usize, ctx: *mut c_void, cmd: extern "C" fn(*mut c_void, u32, u64),
                                              out: *mut ScionMachoLayout) -> *const c_char {
    let r = macho::commands(unsafe { bytes(m, n) }, |c| {
        let (k, v) = match c {
            Cmd::Segment(o) => (1, o as u64),
            Cmd::DyldInfo(o) => (2, o as u64),
            Cmd::ChainedFixups(o) => (3, o as u64),
            Cmd::ExportsTrie(o) => (4, o as u64),
            Cmd::Main(e) => (5, e),
            Cmd::UnixThread(pc) => (6, pc),
            Cmd::Dylib { name, weak: false, reexport: false } => (7, name as u64),
            Cmd::Dylib { name, weak: true, .. } => (8, name as u64),
            Cmd::Dylib { name, .. } => (9, name as u64),
            Cmd::IdDylib(o) => (10, o as u64),
            Cmd::Rpath(o) => (11, o as u64),
        };
        cmd(ctx, k, v);
    });
    match r {
        Ok(l) => { unsafe { *out = ScionMachoLayout { lo: l.lo, hi: l.hi, arm: l.arm } }; core::ptr::null() }
        Err(e) => e.as_ptr(),
    }
}

/// The export trie: `sym(ctx, name, len, value, absolute)` and `reexport(ctx, name, len, ordinal, import, len)` per
/// entry; false when malformed. # Safety: `t` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_macho_exports(t: *const u8, n: usize, ctx: *mut c_void,
                                             sym: extern "C" fn(*mut c_void, *const u8, usize, u64, bool),
                                             reexport: extern "C" fn(*mut c_void, *const u8, usize, i32, *const u8, usize)) -> bool {
    macho::exports(unsafe { bytes(t, n) }, |e| match e {
        Export::Symbol { name, value, absolute } => sym(ctx, name.as_ptr(), name.len(), value, absolute),
        Export::Reexport { name, ordinal, import } => reexport(ctx, name.as_ptr(), name.len(), ordinal, import.as_ptr(), import.len()),
    })
}

/// What `scion_macho_link` needs: the mapped image, its segments and its fixups as they are in the file.
#[repr(C)]
pub struct ScionMachoLink {
    pub mem: *mut u8, pub size: usize, pub slide: i64, pub mh_rt: u64,
    pub segs: *const u64, pub nsegs: usize,
    /// LC_DYLD_CHAINED_FIXUPS' data, or null
    pub chained: *const u8, pub chained_n: usize,
    /// LC_DYLD_INFO's streams, when `dyld_info`
    pub dyld_info: bool,
    pub rebase: *const u8, pub rebase_n: usize,
    pub bind: *const u8, pub bind_n: usize,
    pub lazy: *const u8, pub lazy_n: usize,
    /// (ctx, library ordinal, NUL-terminated name, weak) -> address
    pub ctx: *mut c_void,
    pub resolve: extern "C" fn(*mut c_void, i32, *const c_char, bool) -> u64,
}

/// Rebases and binds a mapped image. Returns an error, or null.
/// # Safety: every pointer in `l` points to as many valid bytes as its count says; `mem` is writable and no one else
/// touches it during the call.
#[no_mangle]
pub unsafe extern "C" fn scion_macho_link(l: *const ScionMachoLink) -> *const c_char {
    let l = unsafe { &*l };
    let mut im = Image {
        mem: if l.size == 0 || l.mem.is_null() { &mut [] } else { unsafe { core::slice::from_raw_parts_mut(l.mem, l.size) } },
        base: l.mem as u64, slide: l.slide, mh_rt: l.mh_rt,
        segs: if l.nsegs == 0 { Vec::new() } else { unsafe { core::slice::from_raw_parts(l.segs, l.nsegs) }.to_vec() },
    };
    /* names come from the file followed by their NUL; the empty name (no symbol set yet) is a static "" */
    let mut resolve = |ord: i32, name: &[u8], weak: bool| {
        let p = if name.is_empty() { c"".as_ptr() } else { name.as_ptr().cast() };
        (l.resolve)(l.ctx, ord, p, weak)
    };
    let r = if !l.chained.is_null() {
        macho::chained(&mut im, unsafe { bytes(l.chained, l.chained_n) }, &mut resolve)
    } else if l.dyld_info {
        (if l.slide != 0 { macho::rebase(&mut im, unsafe { bytes(l.rebase, l.rebase_n) }) } else { Ok(()) })
            .and_then(|_| macho::bind(&mut im, unsafe { bytes(l.bind, l.bind_n) }, false, &mut resolve))
            .and_then(|_| macho::bind(&mut im, unsafe { bytes(l.lazy, l.lazy_n) }, true, &mut resolve))
    } else { Ok(()) };
    r.err().map_or(core::ptr::null(), |e| e.as_ptr())
}

/// A property list, reported once it has been read whole: `ev(ctx, kind, bytes, len)` with kind 1 a string, 2 the
/// start of an array, 3 of a dictionary, 4 the end of either, 5 a dictionary key (each value follows its key). False
/// (and nothing reported) when it is not a property list. # Safety: `f` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_plist_parse(f: *const u8, n: usize, ctx: *mut c_void, ev: extern "C" fn(*mut c_void, u32, *const u8, usize)) -> bool {
    use crate::plist::Value;
    fn walk(v: &Value, ctx: *mut c_void, ev: extern "C" fn(*mut c_void, u32, *const u8, usize)) {
        match v {
            Value::Str(s) => ev(ctx, 1, s.as_ptr(), s.len()),
            Value::Array(a) => { ev(ctx, 2, core::ptr::null(), 0); for x in a { walk(x, ctx, ev); } ev(ctx, 4, core::ptr::null(), 0); }
            Value::Dict(d) => {
                ev(ctx, 3, core::ptr::null(), 0);
                for (k, x) in d { ev(ctx, 5, k.as_ptr(), k.len()); walk(x, ctx, ev); }
                ev(ctx, 4, core::ptr::null(), 0);
            }
        }
    }
    let Some(v) = crate::plist::parse(unsafe { bytes(f, n) }) else { return false };
    walk(&v, ctx, ev);
    true
}

/// The PNG images of an .icns, one per width: `png(ctx, width, offset, length)`. # Safety: `f` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_icns_pngs(f: *const u8, n: usize, ctx: *mut c_void, png: extern "C" fn(*mut c_void, u32, usize, usize)) {
    for (w, off, len) in crate::icns::pngs(unsafe { bytes(f, n) }) { png(ctx, w, off, len); }
}

/// The functions of a metallib with their bitcode: `func(ctx, name, len, offset, length)`. Returns an error, or null.
/// # Safety: `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_metallib_functions(d: *const u8, n: usize, ctx: *mut c_void,
                                                  func: extern "C" fn(*mut c_void, *const u8, usize, usize, usize)) -> *const c_char {
    match crate::metallib::functions(unsafe { bytes(d, n) }) {
        Ok(fs) => { for f in fs { func(ctx, f.name.as_ptr(), f.name.len(), f.bitcode.0, f.bitcode.1); } core::ptr::null() }
        Err(e) => e.as_ptr(),
    }
}

/* ------------------------------------------------------------------ disk images, .zip, .pkg and xz (src/unpack.h) */
#[repr(C)]
pub struct ScionOut {
    pub ctx: *mut c_void,
    /// kind: 1 folder, 2 file, 3 executable file, 4 symbolic link (to `link`)
    pub entry: extern "C" fn(*mut c_void, u32, *const u8, usize, *const u8, usize) -> bool,
    pub data: extern "C" fn(*mut c_void, *const u8, usize) -> bool,
    /// the size of everything, from an archive that says it
    pub total: extern "C" fn(*mut c_void, u64),
}
impl ScionOut {
    fn put(&self, kind: u32, p: &[u8], to: &[u8]) -> bool { (self.entry)(self.ctx, kind, p.as_ptr(), p.len(), to.as_ptr(), to.len()) }
}
impl crate::dmg::Out for &ScionOut {
    fn dir(&mut self, p: &str) -> bool { self.put(1, p.as_bytes(), &[]) }
    fn file(&mut self, p: &str, exec: bool, _: u64) -> bool { self.put(if exec { 3 } else { 2 }, p.as_bytes(), &[]) }
    fn data(&mut self, d: &[u8]) -> bool { (self.data)(self.ctx, d.as_ptr(), d.len()) }
    fn link(&mut self, p: &str, to: &str) -> bool { self.put(4, p.as_bytes(), to.as_bytes()) }
}
impl crate::archive::Out for &ScionOut {
    fn total(&mut self, n: u64) { (self.total)(self.ctx, n); }
    fn dir(&mut self, p: &[u8]) -> bool { self.put(1, p, &[]) }
    fn file(&mut self, p: &[u8], exec: bool, d: &[u8]) -> bool { self.put(if exec { 3 } else { 2 }, p, &[]) && (self.data)(self.ctx, d.as_ptr(), d.len()) }
    fn link(&mut self, p: &[u8], to: &[u8]) -> bool { self.put(4, p, to) }
}
/// `text(ctx, bytes, len)`: an answer that is text
type Text = extern "C" fn(*mut c_void, *const u8, usize);
/// A .zip or a .pkg, by its first bytes; `most`: what one stream may unpack to. False, with the reason in `why`, when it cannot be read.
/// # Safety: `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_archive_extract(d: *const u8, n: usize, most: u64, out: *const ScionOut, ctx: *mut c_void, why: Text) -> bool {
    let mut o = unsafe { &*out };
    match crate::archive::extract(unsafe { bytes(d, n) }, usize::try_from(most).unwrap_or(usize::MAX), &mut o) { Ok(()) => true, Err(e) => { why(ctx, e.as_ptr(), e.len()); false } }
}
/// Where an entry goes: its name, relative and checked; false, with the reason, for one that would leave the destination.
/// # Safety: `p` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_entry_name(p: *const u8, n: usize, ctx: *mut c_void, text: Text) -> bool {
    match crate::archive::name(unsafe { bytes(p, n) }, cfg!(windows)) { Ok(v) => { text(ctx, v.as_ptr(), v.len()); true } Err(e) => { text(ctx, e.as_ptr(), e.len()); false } }
}
/// Where the symlink `name` (checked) to `to` lands, relative to the destination; false when that is no place for it.
/// # Safety: both point to as many readable bytes as they say.
#[no_mangle]
pub unsafe extern "C" fn scion_link_target(name: *const u8, n: usize, to: *const u8, tn: usize, ctx: *mut c_void, text: Text) -> bool {
    match crate::archive::link_target(unsafe { bytes(name, n) }, unsafe { bytes(to, tn) }) { Some(v) => { text(ctx, v.as_ptr(), v.len()); true } None => false }
}
/// See `dmg::extract`; an error, or null. # Safety: `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_dmg_extract(d: *const u8, n: usize, out: *const ScionOut) -> *const c_char {
    let mut o = unsafe { &*out };
    match crate::dmg::extract(unsafe { bytes(d, n) }, &mut o) { Ok(()) => core::ptr::null(), Err(e) => e.as_ptr() }
}
/// One xz stream, given whole to `out(ctx, data, len)`; an error, or null. # Safety: `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_xz(d: *const u8, n: usize, limit: usize, ctx: *mut c_void, out: extern "C" fn(*mut c_void, *const u8, usize)) -> *const c_char {
    let mut v = Vec::new();
    match crate::unpack::xz(unsafe { bytes(d, n) }, &mut v, limit) { Ok(()) => { out(ctx, v.as_ptr(), v.len()); core::ptr::null() } Err(e) => e.as_ptr() }
}

/* ------------------------------------------------------------------ fonts (src/fontnames.h) */
/// Each face of a font file: `face(ctx, family, style, full name, PostScript name)`, NUL-terminated. # Safety: `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_font_faces(d: *const u8, n: usize, ctx: *mut c_void, face: extern "C" fn(*mut c_void, *const c_char, *const c_char, *const c_char, *const c_char)) {
    for f in crate::font::faces(unsafe { bytes(d, n) }) {
        let [a, b, c, e] = [f.family, f.style, f.full, f.postscript].map(|s| { let mut v: Vec<u8> = s.into_bytes(); v.retain(|c| *c != 0); v.push(0); v });
        face(ctx, a.as_ptr().cast(), b.as_ptr().cast(), c.as_ptr().cast(), e.as_ptr().cast());
    }
}

/* ------------------------------------------------------------------ updates (src/update.h, src/appupdate.h) */
use crate::updates::{self, Check, Found};
/// # Safety
/// `s` is NUL-terminated, or null.
unsafe fn cstr<'a>(s: *const c_char) -> &'a [u8] { if s.is_null() { &[] } else { unsafe { core::ffi::CStr::from_ptr(s) }.to_bytes() } }
#[repr(C)]
pub struct ScionText { pub p: *const u8, pub n: usize }
#[repr(C)]
pub struct ScionUpdate { pub state: u32, pub version: ScionText, pub url: ScionText, pub sha256: ScionText, pub signature: ScionText, pub size: u64 }
type Told = extern "C" fn(*mut c_void, *const ScionUpdate);
fn tell(f: &Found, ctx: *mut c_void, out: Told) {
    let t = |v: &Vec<u8>| ScionText { p: v.as_ptr(), n: v.len() };
    out(ctx, &ScionUpdate { state: f.state, version: t(&f.version), url: t(&f.url), sha256: t(&f.sha256), signature: t(&f.signature), size: f.size });
}
/// # Safety: both are NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_newer(a: *const c_char, b: *const c_char) -> bool { updates::newer(unsafe { cstr(a) }, unsafe { cstr(b) }) }
/// # Safety: `minimum` is NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_runs(minimum: *const c_char) -> bool { updates::runs(unsafe { cstr(minimum) }) }
/// See `updates::https`; false when it is no such address. # Safety: `url` is NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_https(url: *const c_char, ctx: *mut c_void, text: Text) -> bool {
    match updates::https(unsafe { cstr(url) }) { Some(v) => { text(ctx, v.as_ptr(), v.len()); true } None => false }
}
/// See `updates::leaf`. # Safety: `url` is NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_leaf(url: *const c_char, ctx: *mut c_void, text: Text) { let v = updates::leaf(unsafe { cstr(url) }); text(ctx, v.as_ptr(), v.len()); }
/// See `updates::release`; nothing is told when it is not an answer of the API. # Safety: `d` points to `n` readable bytes; the others are NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_release(d: *const u8, n: usize, suffix: *const c_char, files: *const c_char, ctx: *mut c_void, out: Told) {
    if let Some(f) = updates::release(unsafe { bytes(d, n) }, unsafe { cstr(suffix) }, unsafe { cstr(files) }) { tell(&f, ctx, out); }
}
/// See `updates::github`. # Safety: `d` points to `n` readable bytes; `version` is NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_github(d: *const u8, n: usize, version: *const c_char, ctx: *mut c_void, out: Told) { tell(&updates::github(unsafe { bytes(d, n) }, unsafe { cstr(version) }), ctx, out); }
/// See `updates::asset`; nothing is told when there is none. # Safety: `d` points to `n` readable bytes; `name` is NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_asset(d: *const u8, n: usize, name: *const c_char, ctx: *mut c_void, out: Told) {
    if let Some(f) = updates::asset(unsafe { bytes(d, n) }, unsafe { cstr(name) }) { tell(&f, ctx, out); }
}
/// See `updates::appcast`. # Safety: `d` points to `n` readable bytes; the others are NUL-terminated.
#[no_mangle]
pub unsafe extern "C" fn scion_appcast(d: *const u8, n: usize, version: *const c_char, build: *const c_char, ctx: *mut c_void, out: Told) {
    tell(&updates::appcast(unsafe { bytes(d, n) }, unsafe { cstr(version) }, unsafe { cstr(build) }), ctx, out);
}
/// See `updates::Check`: with a key and a signature or, both null, the SHA-256 alone. Null when they are no key and signature.
/// # Safety: both are NUL-terminated, or null.
#[no_mangle]
pub unsafe extern "C" fn scion_check_new(key: *const c_char, signature: *const c_char) -> *mut Check {
    let c = if key.is_null() { Some(Check::new()) } else { Check::signed(unsafe { cstr(key) }, unsafe { cstr(signature) }) };
    c.map_or(core::ptr::null_mut(), |c| alloc::boxed::Box::into_raw(alloc::boxed::Box::new(c)))
}
/// # Safety: `c` is from `scion_check_new`; `d` points to `n` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn scion_check_add(c: *mut Check, d: *const u8, n: usize) { unsafe { &mut *c }.add(unsafe { bytes(d, n) }); }
/// Ends the check and frees it: is the signature right or, without one, is `sha256` (hexadecimal) the file's?
/// # Safety: `c` is from `scion_check_new`, and not used again; `sha256` is NUL-terminated, or null.
#[no_mangle]
pub unsafe extern "C" fn scion_check_end(c: *mut Check, sha256: *const c_char) -> bool {
    match unsafe { alloc::boxed::Box::from_raw(c) }.end() { Ok(h) => h == unsafe { cstr(sha256) }, Err(signed) => signed }
}
