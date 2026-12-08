# V-native race detector (experimental)

Tracking issue: https://github.com/vlang/v/issues/33387

`vrace` is a race detector implemented in V. It makes `-race` available on
platforms without a ThreadSanitizer runtime, notably `windows/amd64`: there,
`-race` builds use this detector instead of ThreadSanitizer.

## Status

Phases 1, 2 and 4 of the plan in the tracking issue, for the C backend: the
runtime and its API exist behind `-d vrace` (which `-race` selects on Windows),
the C backend emits write barriers for assignments with an addressable
left-hand side and read barriers for identifier loads and string/`Array`
headers, and synchronization primitives publish happens-before edges. Other
backends are not instrumented yet. `-race` on Linux and macOS still uses
ThreadSanitizer.

## Why a V detector

V's current `-race` builds depend on the C compiler's `-fsanitize=thread`
instrumentation and a TSan runtime. Clang does not ship a TSan runtime for
Windows; Go works there only with its own runtime. A detector written in V can
be built wherever V itself can be built.

## API

The module `builtin` exposes these functions when compiled with `-d vrace`:

- `vrace_read(addr voidptr)` / `vrace_write(addr voidptr)`
- `vrace_readrange(addr voidptr, len int)` / `vrace_writerange(addr voidptr, len int)`
- `vrace_acquire(addr voidptr)` / `vrace_release(addr voidptr)`
- `vrace_disable()` / `vrace_enable()`
- `vrace_report_count()` for tests

The names deliberately differ from `builtin.raceacquire` and friends so both
runtimes can coexist until the switch-over phase.

## Algorithm

Each thread has a vector clock, indexed by a slot assigned on first use. The
detector keeps a bounded table of shadow entries keyed by aligned address. An
entry stores the clock of the last write and of the last read.

- A read is a race if the last write does not happen-before the reader's clock.
- A write is a race if either the last write or the last read does not
  happen-before the writer's clock.
- `vrace_release(addr)` merges the calling thread's clock into `addr`'s
  release clock; `vrace_acquire(addr)` merges it back into the caller. This is
  how V's channels, locks and semaphores describe happens-before.

Reports are printed to stderr and counted; detection does not abort the
program, so one run can find several races.

## Limits

- The shadow table is 2-way set-associative with 16384 entries, and the
  release table has 1024 direct-mapped entries: enough live addresses still
  evict each other, so history can be lost and a race missed.
- At most 64 thread slots are tracked (a larger clock array makes V emit a
  multi-megabyte stack temporary during global initialisation). Slots are
  reclaimed when a spawned thread exits, but a program with more than 64 live
  threads reuses slots unsafely.
- Reports and the disable flag are process-wide, not per-thread.
- Channels, WaitGroup, Mutex/RwMutex and Semaphore now publish/acquire
  V-native happens-before edges, so ordinary handoffs are not reported as
  races. The remaining sync primitives are not integrated yet, so they can
  still produce false positives. That work is required before phase 4.
- The native (assembly) backends do not emit barriers: `-b native` can build a
  `-d vrace` program, but it is not instrumented, so only explicit
  `vrace_*` calls are checked there.
- Only addresses that V explicitly reports are checked. The C backend emits
  write barriers for assignments, compound assignments and statement-position
  `++`/`--`, and read barriers for identifier loads and string/`Array` headers.
  Struct field and map value reads, and non-C backends, still need barriers, so
  some user races remain invisible.
- The read hook is a C statement expression, so MSVC builds get write barriers
  only.
- The detector is not a drop-in replacement for TSan yet.

## Platform support

Thread identity and the global lock use small C ABI declarations from V:

- Windows: `GetCurrentThreadId` and `InterlockedExchange`.
- Linux/macOS/BSD: `pthread_self` and an atomic compare-and-swap builtin.

No third-party C library is added.

## Phases

1. Runtime foundation (this change).
2. Compiler barriers for the C backend, replacing `-fsanitize=thread` there.
3. Barriers for the remaining backends.
4. Switch `-race` to the V runtime on all platforms, update the target
   checks and diagnostics, and run the race suite in Windows CI. On Windows
   this is done; Linux and macOS still use ThreadSanitizer.

## Testing

`v -d vrace test vlib/builtin/` runs the detector's own tests. The tests
create a deliberate race, assert that it is reported, then repeat with a
release/acquire handoff and assert that no report is produced.
