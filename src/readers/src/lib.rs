//! scion-readers: Scion's readers of the files that come with an app, in safe Rust: a malformed file (or one made to
//! attack a reader) is refused, never followed out of its buffer. A `no_std` static library with a C interface
//! (`ffi`, declared in src/readers.h): raw pointers become slices there, once.

#![cfg_attr(not(test), no_std)]
extern crate alloc;

pub mod archive;
pub mod dmg;
pub mod font;
pub mod icns;
pub mod macho;
pub mod metallib;
pub mod plist;
pub mod unpack;
pub mod updates;
mod ffi;

/* without std: the C library's allocator, and a panic (a bug here, never a bad file) stops the program */
#[cfg(not(test))]
mod rt {
    use core::alloc::{GlobalAlloc, Layout};
    extern "C" {
        fn malloc(n: usize) -> *mut u8;
        fn free(p: *mut u8);
        fn abort() -> !;
    }
    struct Libc;
    unsafe impl GlobalAlloc for Libc {
        /* malloc's alignment is 16 on every 64-bit system Scion runs on: enough for integers and for the hashes (updates.rs) */
        unsafe fn alloc(&self, l: Layout) -> *mut u8 { if l.align() > 16 { core::ptr::null_mut() } else { unsafe { malloc(l.size()) } } }
        unsafe fn dealloc(&self, p: *mut u8, _: Layout) { unsafe { free(p) } }
    }
    #[global_allocator]
    static A: Libc = Libc;
    #[panic_handler]
    fn panic(_: &core::panic::PanicInfo) -> ! { unsafe { abort() } }
    /* the precompiled core and alloc carry unwind tables that name this; with panic = "abort" nothing unwinds.
       Android's static C library (NDK 30) already has one, from its own Rust code. */
    #[cfg(not(target_os = "android"))]
    #[no_mangle]
    extern "C" fn rust_eh_personality() {}
}

