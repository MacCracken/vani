# `vani_observability_enable` calls two sakshi privates; sakshi 2.6.0 has the public replacement — resolved

**Status:** **RESOLVED** in vani 1.3.2 (2026-12-18), on cyrius 6.7.21 (sakshi 2.7.1). `vani_observability_enable`
calls the public `sakshi_clock_init()` and keeps its answers: -1 on x86 without an invariant TSC, 0 on agnos.
Two rare x86 cases that read 0 now read -1: no calibration window succeeded, or another thread is still inside
sakshi's first setup. CHANGELOG [1.3.2].
**Placement:** the first vani release on a cyrius pin whose `lib/sakshi.cyr` is ≥ 2.6.0.
**Discovered:** 2026-12-07, sakshi 2.6.2's roadmap pass (the private names sakshi's consumers call).
**Severity:** Low. Nothing is broken today. sakshi 3.0 makes these names file-private, and this build then fails.
**Affects:** vani 1.3.1, `src/error.cyr` (`vani_observability_enable` and the comment above it).

## Summary

`vani_observability_enable` (`src/error.cyr`) calls `_sk_cpuid_invariant_tsc()` and `_sk_clock_init()`. The comment
says why: through sakshi 2.5.10, a host with no invariant TSC exited the calling thread at sakshi's first event, and
no public, idempotent init existed. vani's CHANGELOG [1.3.1] filed that upstream as sakshi issue
`2026-12-06-first-event-exits-without-invariant-tsc`.

sakshi 2.6.0 resolved it (the issue is archived in sakshi's `docs/development/issues/archive/`):
- **No exit.** On a host with no invariant TSC, sakshi reads the platform's monotonic clock on every event.
- **`sakshi_clock_init()`.** Public and idempotent. It runs the setup once, at the caller's chosen time, and answers
  `SK_CLOCK_COUNTER` (0, the calibrated cycle counter) or `SK_CLOCK_REFERENCE` (1, a syscall per event). AGNOS
  answers `SK_CLOCK_REFERENCE` by design.

The two privates are on sakshi's list of names it keeps stable only until 3.0, once callers have public
replacements. vani's is `sakshi_clock_init()`.

## Proposed fix

Once vani builds against sakshi ≥ 2.6.0:
- Replace the `_sk_cpuid_invariant_tsc()` check and the `_sk_clock_init()` call with one `sakshi_clock_init()` call.
- Decide what `enable` does on a reference-clock host. It returns -1 today because sakshi used to exit there, and
  that reason is gone. What remains is cost: each event reads the clock with a syscall (sakshi's
  `timestamp_reference` bench: about 1.4 us per event, against tens of ns on the counter).
  - Keep the refusal: `if (sakshi_clock_init() == SK_CLOCK_REFERENCE) { return 0 - 1; }`.
  - Or enable everywhere and drop the -1 case from the doc.
- Update the comment above the fn: it describes the 2.5.10 exit.

## Blocked on

A cyrius release whose stdlib carries sakshi ≥ 2.6.0. vani takes sakshi from `[deps].stdlib`, and cyrius 6.7.18's
`lib/sakshi.cyr` is 2.5.10.
