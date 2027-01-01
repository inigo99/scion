# Performance

Where Scion spends its time, how to measure it, and what is left to speed up.

## Measuring

`tests/build.sh` builds a micro-benchmark, `out/tests/bench_{x86_64,arm64}` ([`tests/bench/bench.m`](../tests/bench/bench.m)),
that times the paths apps hit most: CPU work, `malloc`, system calls, locks, threads, the Objective-C runtime,
Foundation and GCD. Run it through Scion; an argument runs one group (`cpu`, `malloc`, `sys`, `lock`, `thread`, `tls`,
`objc`, `fnd`, `gcd`):

```sh
bin/scion out/tests/bench_x86_64
bin/scion out/tests/bench_arm64 objc
```

The C parts build natively too (`clang -O2 -DNATIVE -x c tests/bench/bench.m -lpthread`), for a baseline on the same
machine. To see where the time goes, `perf record bin/scion ...` works on the Linux host: host code has symbols, guest
code shows as offsets in the Mach-O files (subtract the slice's offset in a universal file, from
`llvm-objdump --macho --universal-headers`, then look the address up with `llvm-nm -n --arch=...`).

## Where it stands

Measured on the native Linux host, on a 2-CPU x86_64 cloud machine (lower is better; ns per operation unless noted).
"Before" is the main branch before this work; "now" adds everything below. The machine is noisy: differences under
about 20% mean little.

| | native Linux | x86_64 before | x86_64 now | arm64 before | arm64 now |
|---|---:|---:|---:|---:|---:|
| CPU: hash 50 MB (ms) | 39 | 40 | 38 | 199 | 106 |
| `malloc` + `free`, 64 B | 10 | 45 | 9–13 | 183 | 48–50 |
| `pthread_mutex` lock + unlock | 4 | 22 | 16 | 82 | 47 |
| `objc_msgSend` (cached) | | 3 | 2 | 18 | 15 |
| `retain` + `release` | | 48 | 25 | 305 | 160 |
| `alloc` + `init` + `release` | | 152 | 115 | 954 | 640 |
| `NSString` `isEqual:` + `hash` | | 399 | 83 | 2670 | 460 |
| `NSDictionary` lookup | | 134 | 112 | 698 | 581 |
| `NSJSONSerialization`, small object | | 6240 | 4170 | 28615 | 21595 |
| `dispatch_sync` (serial queue) | | 52 | 28 | 331 | 211 |
| `dispatch_group_async` | | 12477 | 1280 | 14610 | 2359 |

x86_64 code runs natively, so CPU work goes at native speed and the cost is in what Scion implements itself: its
libSystem, Objective-C runtime, Foundation and GCD. arm64 code goes through dynarmic, about 3 times slower than native
for plain CPU work, plus the cost of whatever leaves the JIT (host calls, instructions it cannot compile).

## What was done

- **Locks without host calls.** `pthread_mutex`, `pthread_cond` and `malloc`'s lock were host locks: two host calls per
  lock and unlock, and for arm64 code two exits from the JIT. They are now a 32-bit word in the guest taken with
  atomics, and the host's futex (Linux) or `WaitOnAddress` (Windows) is called only to sleep or wake a waiter. A
  condition variable signal with nobody waiting makes no host call.
- **LSE atomics in the JIT.** Code built for Apple Silicon uses the ARMv8.1 atomics (CAS, LDADD, SWP...) and LDAPR for
  every atomic operation, refcounts included; dynarmic did not know them, so each one left the JIT for Scion's
  interpreter. [`patches/dynarmic-lse.patch`](../patches/dynarmic-lse.patch) compiles them as an exclusive load and
  store that run again when the store loses a race. The exclusives themselves are now inline: a host compare-and-swap
  against the value loaded (as QEMU's user mode does) instead of dynarmic's global monitor, which took a spin lock and
  cleared 256 processors' reservations on every store. `SCION_EXCLUSIVE_MONITOR=1` brings the monitor back.
- **`NSString` hashing and equality** read the characters in chunks on the stack, instead of copying each string to the
  heap; constant strings copy their characters without a message per character.
- **The CPU count** is read once: glibc's `sysconf` reads `/sys` every time, and GCD asked for it on every
  `dispatch_async`.
- **Per-thread `malloc` caches.** Each thread keeps up to 32 freed blocks of each size class (as glibc's tcache), so
  most `malloc`/`free` pairs take no lock; they go back to the shared lists when the thread ends.
- **Reference counts in the object's header.** Arena chunks are now 4 MB-aligned and registered, each with a bitmap of
  the blocks that hold Objective-C objects; an object from `class_createInstance` keeps its count in its `malloc`
  header and `retain`/`release` are one atomic operation, without the side table's lock (which other objects still use).
- **The current thread without a host call.** libSystem reads its thread structure from `%gs` (x86_64) or `TPIDRRO_EL0`
  (arm64) instead of asking the host: `errno`, `pthread_getspecific` and the `malloc` caches use it.

- **Nothing that grows with the square of its size.** Weak tables (`NSMapTable`, `NSHashTable`), attributed strings, index sets, notifications and searches in a string went through all they
  had at each step. They have an index, or go on from where they were. Milliseconds for 8000 elements, x86_64:

  | | before | now |
  |---|---:|---:|
  | `NSMapTable`, weak keys: set and get | 33900 | 5 |
  | `NSNotificationCenter`: add, post and remove an observer of its own name | 3370 | 9 |
  | `NSAttributedString`: append a run | 2140 | 9 |
  | `componentsSeparatedByString:` | 148 | 2 |
  | numbers as keys, multiples of 1024 | 120 | 2 |

- **Drawing in bytes, not in floats.** The usual case (a source over an 8-bit picture) blends whole pixels with integers, by rows; gradients, pictures and shadows give a row at a time;
  and a shape looks only at the edges that a row crosses, not at all it has. Milliseconds, x86_64, on a noisy machine (`tests/appkit/quickdraw.m` checks the result against the slow way):

  | | before | now |
  |---|---:|---:|
  | half-transparent fill, 1400×900 | 8.2 | 1.5 |
  | gradient, 1400×900 | 18 | 5 |
  | picture scaled to 1000×800 | 23 | 11 |
  | line of 1400 points | 15.6 | 3.6 |
  | page of text, 1000×700 | 17 | 8 |

- **A text is laid out again only where it changed.** A key in a text view of 8000 lines took 420 ms, and takes 3; opening it took 430 and takes 75, because on Linux each letter is asked of
  FreeType once for each font and size.
- **Strings that go from Objective-C to Swift** are read where they are, when they are ASCII, not by a message for each character: hashing one is 14 times as fast, and `uppercased()` 30.
- **The event loop of an app at rest goes round four times a second**, not twenty.

`tests/objc/grows.m` and `tests/appkit/relayout.m` check that the quick way gives what the plain one does.

## Shaders

Two caches keep shader work off the second start of a Metal app, both under `~/.cache/scion` (Windows:
`%LOCALAPPDATA%\scion`; deleting them is always safe):

- `msl/`: Metal Shading Language source an app compiles at run time, kept as the compiled `.metallib`
  (`SCION_MSL_NOCACHE=1` turns it off).
- `air2spv/`: the SPIR-V and binding information of each `.metallib` the app loads, kept after the AIR → SPIR-V
  translation (`SCION_AIR_NOCACHE=1` turns it off; `SCION_METAL_INFO=1` prints each hit and miss).

What is not cached is the driver's own step, SPIR-V to GPU code. Mesa and the NVIDIA and AMD drivers keep their own
disk caches for that. On 300 shaders of the AIR corpus (one entry per metallib, small ones), translating them took 212 ms the first time and
14 ms from the cache, with byte-identical results; real apps load larger libraries, and nobody has timed one yet:
`SCION_METAL_INFO=1` on two runs of the same Metal app shows the miss and then the hit, and the time between the app's
start and its first frame tells the gain.


## What is left

In order of expected effect:

1. **Foundation's collections and strings** go through messages for every element and keep strings as UTF-16 copies. Direct access to the concrete classes' storage
   would help, as the `NSString` fix did.
2. **The arm64 JIT.** dynarmic's code is about 3 times slower than native. Its optimization passes and the size of
   blocks (calls, returns, `check_halt_on_memory_access`) are the levers; the code cache already saves compile time
   on later runs.
3. **`objc_msgSend` on arm64**: 15 ns against 2 on x86_64, mostly the JIT's cost per call and block; for arm64 apps
   it now dominates `retain`/`release` and allocation.
4. **System calls** cost a host call each, a few tens of nanoseconds more than native on Linux: file I/O is close to native already.
