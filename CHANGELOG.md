# Changelog

All notable changes to Vani will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.3.7] — 2027-01-01

Sound on a desktop where a sound server has the card: the module `vani-pipewire`. The pin moves to cyrius
6.8.8. **Patch** — twelve public fns are new, in a bundle of their own, and none is removed or changed (API
snapshot 118 → **130**). `dist/vani.cyr` and `dist/vani-core.cyr` are 1.3.6's but for their version line, so
a program that does not include the module does what it did. Their toolchain floors stay, full ≥ 6.7.19 and
core ≥ 6.7.3; the module's is 6.7.22.

### Added

- **`dist/vani-pipewire.cyr`: playing through the desktop's sound server** (requested by kiran). On most
  desktops PipeWire has the card while anything plays. A program that opens the card then gets nothing, and
  one that got it first silences everybody else. The module plays at the server, where the program is mixed
  with the others and has a line of its own in the mixer. It speaks PulseAudio's native protocol over its
  unix socket, which PipeWire's pulse server and PulseAudio both answer. No C library.
  - `vani_pipewire_open(rate, channels, alsa_fmt, name, buffer_frames, wait_ms)`, `_write`, `_avail`,
    `_wait`, `_delay`, `_drain`, `_state`, `_xrun_count`, `_buffer_frames`, `_error`, `_err_name` and
    `_close`. Frames everywhere and negative errno numbers, as in the raw layer. The README has the
    table and the lines a program needs: the server first, the card second.
  - **One thread, and nothing waits** but `open` and `wait`, each at most as long as it is told. `write`
    takes what there is room for and comes back.
  - **`vani_pipewire_delay`** says in how many frames the next one written is heard. What was written, less
    this, is the clock of a film.
  - **When the server goes,** or the user ends the stream in the mixer, every call says so. A server that
    stands still ends the stream after five seconds.
  - **Only the user's own server is taken from the user's folder:** the kernel has to say that the one who
    listens there is the same user. Otherwise another user of the machine could put a socket into a folder
    that is open to all, and hear what is played. `PULSE_SERVER` and the system's server may be anybody's.
  - 8,000 to 192,000 frames a second, one or two channels, `S16_LE` or `FLOAT_LE`. Linux on x86_64,
    aarch64 and riscv64. Everywhere else the open answers -38, so the same program runs on AGNOS and
    plays on the card.
  - The rule "direct ALSA ioctls only" stays for vani's other code, with the module as its one exception
    ([ADR 0006](docs/adr/0006-a-module-for-the-sound-server.md)). Neither side knows the other, and
    `scripts/bundle-split.sh` holds that.
  - Not in it: recording, pause and flush, choosing an output. They are in the roadmap.
- **`programs/pipewire_probe`** (silent) says what the desktop's sound server answers.
  **`programs/pipewire_tone`** (⚠ audible) plays a tone beside whatever else is playing.

### Changed

- **A program can have vani optimized** (x86_64; cyrius 6.8.8). The switch is the program's own: `cyrius build
  --release`. Over the 16 benches (geometric mean) 1.3.7 takes 7 % fewer instructions than 1.3.6 on
  its pin, and 49 % fewer as an optimized build. Instructions and nanoseconds of one call:

  | | 1.3.6, cyrius 6.8.7 | 1.3.7 | 1.3.7, optimized |
  |---|---:|---:|---:|
  | `ring_write_64b` | 254 · 8.5 | 224 · 8.4 | 116 · 6.2 |
  | `ring_peek_1920b` | 3,831 · 117 | 3,337 · 104 | 1,309 · 69 |
  | `hwp_init_any` | 1,964 · 68 | 1,539 · 47 | 693 · 44 |
  | `negotiate_format_pick_walk` | 389 · 17 | 389 · 17 | 286 · 18 |
  | `ring_200ms_playback` | 72,134 · 1,980 | 62,520 · 2,111 | 24,076 · 1,225 |

  The three builds ran in turns, pinned to one fast core of a machine that did other work too, so a small
  difference in time says nothing. The instructions came out the same in a second run.
- **Toolchain pin `6.8.7` → `6.8.8`.** No source change was needed for the move. `lib/` re-vendored and
  `cyrius.lock` regenerated from an empty `lib/`: 50 leaves as before, 7 hashes move, `cyrius deps --verify`
  50 / 0. sakshi 2.7.4, yukti 2.5.4 and patra 1.17.9 are the ones that 6.8.7 had.
- **`cyrius distlib --all`** writes the three bundles. The release has `vani-X.Y.Z-pipewire.cyr` beside the
  other two.

### Tests

- **The module against a pretend sound server** (`tests/pipewire/`), 399 rows, and 63 on where the server is
  found. One thread plays both sides over a socket pair, by a clock that the test moves, so the limits of
  five seconds are exact and cost nothing. The server shares no code with the module. 86 of 87 mutants
  are killed; the last one changes nothing that can be seen.
- **Two fuzzers**, vani's first: single packets that end at the end of a page, and whole conversations
  with changed bytes.
- **Judges that did not write the module** (`scripts/pipewire-judges.sh`): libpulse's `pacat` plays to the
  pretend server, and the module plays to PulseAudio and to PipeWire with an output that plays nothing. Each
  of 48,000 samples has to be in the recording of that output. This found two things that no test had:
  PulseAudio refused 38 of 400 openings, and 7 of 400 in a second run, until the socket said who we are
  (`SO_PASSCRED`); and PipeWire reports an underflow after a drain.
- **CI runs every suite and both fuzzers in the optimized build too**, and wants as many rows as in the plain
  run. A package is installed only where its program is missing.

### Verified

- **1,351** assertions in `vani.tcyr`, **262** in `vani_fake_kernel.tcyr`, **399** in `vani_pipewire.tcyr`
  and **63** in `vani_pipewire_find.tcyr`, each on x86_64 as a plain and as an optimized build, under
  qemu-aarch64 and under qemu-riscv64; **92** in the agnos model and **4** in `vani_raw_include.tcyr`, both
  builds; **1,342** under `qemu-x86_64 -cpu qemu64`. 48 other seeds of both fuzzers, both builds.
- Against PulseAudio 17.0 and PipeWire 1.6.12 (with WirePlumber 0.5.21), each in a sandbox without a sound
  device: playing, drains, a move to another output, the end of the stream from outside, no output at all,
  a server that was stopped and one that was killed.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean. All 12
  programs build without a warning on x86_64, aarch64 and riscv64; `smoke`, `vanitone` and `pipewire_tone` on
  agnos. A program over the module's bundle also builds for Windows, both macOS targets and cx, and
  answers -38 as a Windows program and on cx.
- The floors were measured on both sides: core 6.7.3 and not 6.7.2, full 6.7.19 and not 6.7.18, the module
  6.7.22 and not 6.7.21.
- DCE smoke: x86_64 **21,000 B**, agnos **20,976 B**, aarch64 **66,056 B**, riscv64 **25,096 B**, as at 1.3.6.

### Notes

- **No sound device was opened, and nobody has heard the module yet.** That takes a desktop: the two commands are
  in the roadmap under "Hardware runs". With PipeWire it needs the package `pipewire-pulse`.
- The module has [an audit of its own](docs/audit/2027-01-01-v1.3.7-pipewire-audit.md): one finding, the
  planted socket above, repaired before the release. There was no sweep of vani and no CVE sweep for the
  kernel, like 1.3.2 to 1.3.6: that window stays open from 2026-12-06 for the next minor's P(-1).

## [1.3.6] — 2026-12-30

Three-byte 24-bit samples, mixer controls that share a name, and the period and buffer that a device
really runs with. The pin moves to cyrius 6.8.7. **Patch** — nine public fns are new, none is removed or
changed (API snapshots 109 → **118** full, 25 core). A program that uses none of them does what it did,
but for one case: a device that has packed 24-bit samples and none of `S32_LE`, `S24_LE`, `S16_LE`, `S8`
and `U8`. There `vani_format_negotiate` answers `S24_3LE` now, where it answered an error unless the
preferred format was one the device has. Both bundles keep their toolchain floors, full ≥ 6.7.19 and
core ≥ 6.7.3.

### Added

- **`SND_PCM_FORMAT_S24_3LE` (32): 24-bit samples in 3 bytes.** The kernel offers the packed samples of
  a USB sound device in this format. vani did not know it, so `vani_format_negotiate` answered
  `VANI_ERR_FORMAT_UNSUPPORTED` for a microphone that has only that. It is negotiated, configured,
  played and recorded now, through `vani_play` / `vani_record` and through a ring. (Three old M-Audio
  devices send packed samples big-endian, `S24_3BE`. vani does not know that one.)
  - A frame takes 3 bytes a channel, and a buffer holds exactly what the device sends. vani converts
    nothing. Use `vani_bytes_per_frame(fmt)` and never `bit_depth / 8` or the bit depth alone:
    `S24_LE` is 24 bits too, in 4 bytes.
  - `vani_format_negotiate` takes it when it is asked for, or when the device offers none of `S32_LE`,
    `S24_LE`, `S16_LE`, `S8` and `U8`. `FLOAT_LE` and `S16_BE` are still answered only when they are
    asked for. A device with `S16_LE` and `S24_3LE` still answers `S16_LE` when the preferred format is
    neither, so no device gets another format than it got.
  - `vani_alsa_for(24, 1)`, `audio_set_params` and the other calls that take a bit depth still mean
    `S24_LE`. For the packed format use `vani_format_new(rate, channels, 24, SND_PCM_FORMAT_S24_3LE)`
    or `audio_set_params_fmt`. agnos refuses it: its kernel cannot name it.
- **Mixer controls by their entry in the listing.** `vani_mixer_get_volume_at(m, list, i)`,
  `vani_mixer_set_volume_at(m, list, i, percent)`, `vani_mixer_get_mute_at(m, list, i)` and
  `vani_mixer_set_mute_at(m, list, i, muted)`. The calls that take a name reach only the first control
  of that name, so a card's second recorder and the switches of the HDMI outputs after the first could
  not be read or set. The new ones take the listing of `vani_mixer_list_elements` and a position in it,
  and reach exactly that control, by the kernel's own number for it. The answers are those of the calls
  by name; a position outside the listing is `VANI_ERR_MIXER_ELEM`. The calls by name are as they were.
- **`vani_mixer_list_iface(list, i)`, `vani_mixer_list_device(list, i)`, `vani_mixer_list_index(list, i)`**
  tell two entries of one name apart. Each answers -1 for a position outside the listing.
- **`vani_period_frames(d)` and `vani_buffer_frames(d)`**: the period and the buffer the kernel settled,
  in frames, from its answer to the last configure. They are the numbers of
  `/proc/asound/card*/pcm*/sub*/hw_params`. 0 while the device is not configured, and on agnos.
  `vani_configure` asks for no sizes, and the kernel then takes the smallest period: 32 frames
  (0.67 ms, about 1,500 wake-ups a second) on an analog HDA card in 48 kHz stereo. Read what you got, and
  use `vani_configure_buffered` or a preset if it is not what you want. What `vani_configure` asks for has
  not changed.

### Changed

- **The size of a sample follows the format, not the number of bits.** The raw handle keeps the
  configured format, and `vani_bytes_per_sample` and the raw layer answer from one table; they had one
  each. The raw handle takes 56 bytes, it was 32: get one from `audio_open_*`, never build one by hand.
- **Toolchain pin `6.8.6` → `6.8.7`.** No source change was needed for the move. `lib/` re-vendored and
  `cyrius.lock` regenerated from an empty `lib/`: 50 leaves as before, 12 hashes move, `cyrius deps --verify`
  50 / 0. Folded leaves: sakshi 2.7.3 → **2.7.4**, yukti 2.5.3 → **2.5.4**, patra 1.17.8 → **1.17.9**.
- **`programs/mixer_test`** reads every volume and every switch through its own entry, so controls that
  share a name each show their own value, and takes the card as an argument.
- **`programs/probe`** takes a card, a device and `c` for capture, configures what negotiation picks, and
  compares the two new getters with `/proc/asound`: it fails when they differ. **`programs/caps`** knows
  the new format's name.

### Tests

- `vani_fake_kernel.tcyr`, 141 new rows: a card that offers `S24_3LE` and nothing else, for capture
  and for playback, with rings that wrap in the middle of a frame; a card with seven controls, five of them
  under two names; and the sizes, which the pretend kernel settles by the real one's rule. It works out the
  bytes of a frame from the kernel's own table, not from vani's.
- `vani.tcyr`, 39 new rows, and the agnos model, 7. The tests build a raw handle with the library's own
  constructor now, where 17 of them wrote its fields by hand.
- The rows that show a change are red on the source before it: 15 in `vani.tcyr` and 33 on the pretend
  kernel for the samples; for the mixer calls with the call by name standing in for the call by entry; 17
  for the sizes with getters that answer 0. The others hold what must not change, among them the bytes
  that a call by name sends to the kernel. 19 mutants, each killed.

### Verified

- **1,351** assertions in `vani.tcyr` (was 1,312) and **262** in `vani_fake_kernel.tcyr` (was 121), each on
  x86_64, under qemu-aarch64 and under qemu-riscv64; **1,342** under `qemu-x86_64 -cpu qemu64` (no
  invariant TSC); **92** in the agnos model (was 85); **4** in `vani_raw_include.tcyr`.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean. All 10
  programs build without a warning on x86_64, aarch64 and riscv64, `smoke` and `vanitone` on agnos. A
  program over each bundle also builds without one for Windows, both macOS targets and cx.
- The floors were measured on both sides: the core bundle builds with 6.7.3 and not with 6.7.2, the full
  one with 6.7.19 and not with 6.7.18.
- DCE smoke: x86_64 29,192 → **21,000 B** and agnos 29,168 → **20,976 B**, which is the toolchain: 1.3.5's
  source gives the same sizes on 6.8.7. aarch64 **66,056 B** and riscv64 **25,096 B**, as at 1.3.5.
- The 16 benches against 1.3.5 on the same pin, the least of three alternated rounds each: within 2 ns
  of each other but for `ring_peek_1920b`, 153 and 143 ns.

### Notes

- **Not run on hardware, and no sound device was opened.** What only a real card can show: that a USB
  device with packed samples plays and records, that the second HDMI output's switch is read, and that
  the getters agree with `/proc/asound`. The commands are in the roadmap under "Hardware runs".
- New calls in a patch: ADR 0002 said "minor for additions". Additions ship in a patch now, and the ADR
  has a note that says so. Removing or changing a call still takes a major.
- No audit doc and no CVE sweep, like 1.3.2 to 1.3.5: the window stays open from 2026-12-06 for the next
  minor's P(-1).

## [1.3.5] — 2026-12-29

CI tests vani on riscv64, and the pin moves to cyrius 6.8.6. **Patch** — both bundles are 1.3.4's but for
their version line, so no program changes with this release. Both keep their toolchain floors, full
≥ 6.7.19 and core ≥ 6.7.3.

### Changed

- **Toolchain pin `6.8.1` → `6.8.6`.** No source change was needed for the move. `lib/` re-vendored and
  `cyrius.lock` regenerated from an empty `lib/`: 48 → **50** leaves (`overflow` and `utf16` are new),
  36 of the 48 hashes move, `cyrius deps --verify` 50 / 0. Folded leaves: sakshi 2.7.2 → **2.7.3**,
  patra 1.17.6 → **1.17.8**, yukti still 2.5.3.
- **The full bundle builds for riscv64 on the pin** (`cyrius build --riscv64`). It needs sakshi 2.7.3,
  which cyrius has since 6.8.2, as it has the riscv64 compiler. On 1.3.4's pin only the core bundle built
  there.

### Tests

- **riscv64 in CI**, beside aarch64: `vani.tcyr` and `vani_fake_kernel.tcyr` run under qemu-riscv64, and
  every program is built for riscv64, where any warning fails the step. Through 1.3.4 that was done by
  hand.

### Verified

- **1,312** assertions in `vani.tcyr` and **121** in `vani_fake_kernel.tcyr`, each on x86_64, under
  qemu-aarch64 and under qemu-riscv64; **1,303** under `qemu-x86_64 -cpu qemu64` (no invariant TSC);
  **85** in the agnos model; **4** in `vani_raw_include.tcyr`, on x86_64 and riscv64. The counts are
  1.3.4's.
- All 10 programs build without a warning on x86_64, aarch64 and riscv64. A program over each bundle
  also builds without one for agnos, Windows and both macOS targets.
- DCE smoke: x86_64 **29,192 B** and agnos **29,168 B**, as at 1.3.4; aarch64 **66,056 B** (was
  721,416 B) and riscv64 **25,096 B**. The aarch64 drop is the toolchain's: since cyrius 6.8.4 dead code
  leaves the file there too.
- From 6.8.6 `cyrius build` leaves dead code out by default, so a program over vani needs no
  `CYRIUS_DCE=1` for these sizes.

### Notes

- No audit doc and no CVE sweep, like 1.3.2 to 1.3.4: the window stays open from 2026-12-06 for the next
  minor's P(-1). No sound device was opened, and nothing was run on hardware for this release.

## [1.3.4] — 2026-12-23

`vani_observability_enable` gives riscv64 the answer x86 gets, and the pin moves to cyrius 6.8.1.
**Patch** — no public fn added, removed or re-aritied (API snapshots 109 / 25 unchanged). Both bundles
keep their toolchain floors, full ≥ 6.7.19 and core ≥ 6.7.3. A program for x86_64, aarch64, Windows,
macOS, agnos or cx does not change by a byte.

### Fixed

- **`vani_observability_enable` refuses on riscv64 where it refuses on x86** (cyrius issue
  `2026-12-23-five-folds-leave-a-third-architecture-out-of-38-ladders`). It returns -1 when sakshi has
  only its reference clock, because every event would then read the clock with a syscall, on the audio
  thread. That check stood under x86's `#ifdef` with nothing beside it, so on riscv64 the call answered
  0 and switched observability on. riscv64's counter has to be measured, as x86's has, and the
  measurement can fail there too. The last arm of the ladder now says why the other architectures have
  nothing to refuse.

  This takes effect on riscv64 with sakshi 2.7.3 or later. cyrius 6.8.1 has sakshi 2.7.2, which does
  not build for riscv64, so the full bundle does not build there on this pin. The core bundle does not
  use sakshi and does build there.

### Changed

- **Toolchain pin `6.8.0` → `6.8.1`.** No source change was needed for the move. `lib/` re-vendored and
  `cyrius.lock` regenerated from an empty `lib/`: 47 → **48** leaves (`syscalls_riscv64_linux` is new),
  26 of the 47 hashes move, `cyrius deps --verify` 48 / 0. Folded leaves: sakshi 2.7.1 → **2.7.2**,
  yukti 2.5.1 → **2.5.3**, patra 1.17.3 → **1.17.6**.
- **`dist/` regenerated by the 6.8.1 distlib.** `dist/vani.cyr` 194,661 → **195,053 B** (the arm and its
  comments); `dist/vani-core.cyr` differs from 1.3.3's in its version line only (72,393 B). Both `.deps`
  sidecars are unchanged, 7 and 3 leaves.
- **The CI actions are at their latest major versions**: `checkout` v4 → v7, `upload-artifact` v4 → v7,
  `download-artifact` v4 → v8, `action-gh-release` v2 → v3. All run on Node 24, so the runner's
  Node 20 warning goes. A release now fails when the downloaded artifact's digest does not match, where
  v4 only warned.

### Tests

- `vani_fake_kernel.tcyr`: the two rows on the reference clock take riscv64 with x86. On the 1.3.3
  source both are red on riscv64.
- `vani.tcyr`: the row on the real clock does too. It is red on the 1.3.3 source when the measurement
  never succeeds.
- **The suite's watchdog works on riscv64.** The tests that open a FIFO, and `busy_open`, guard the open
  with a SIGALRM, so an open that sleeps ends the run instead of hanging it. Both used x86_64's `alarm`
  everywhere but on aarch64. riscv64 has no such call, so nothing was armed there. It uses `setitimer`
  now, as aarch64 does, and two new rows check that the watchdog arms and cancels. With an open made to
  sleep, the suite on riscv64 hung; now it ends after 10 s, as on x86_64 and aarch64.

### Verified

- The suite was run on 6.8.1 before any source change (the 1.3.3 counts, all passing), then again:
  **1,312** assertions in `vani.tcyr` on x86_64 and under qemu-aarch64 (was 1,310), **1,303** under
  `qemu-x86_64 -cpu qemu64` (no invariant TSC), **121** in `vani_fake_kernel.tcyr` on both, **85** in
  the agnos model, **4** in `vani_raw_include.tcyr`, in the repo and outside it.
- **riscv64, by hand**: the same 1,312, 121 and 4 pass under qemu-riscv64 and on an Orange Pi RV2, and
  all 10 programs build without a warning. This used cyrius 6.8.1's `cycc_riscv64`, built from source,
  and sakshi 2.7.3. No cyrius release has that compiler yet, so CI has no riscv64 step. The core bundle
  also builds with cyrius 6.8.1's own `lib/`, and a program over it runs under qemu and on the board.
- The three suites also pass on a Raspberry Pi 4 (aarch64).
- A program over each bundle is byte-identical with 1.3.3's and this one on x86_64, aarch64, Windows,
  both macOS targets, agnos and cx, with cyrius 6.8.1 and with 6.7.19. The floors were measured on both
  sides: 6.7.18 refuses the full bundle, 6.7.2 the core one.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean, API
  surface 109; all 10 programs build with 0 warnings on x86_64 and aarch64, `smoke` and `vanitone` on
  agnos and PE.
- DCE smoke: x86_64 **29,192 B** and agnos **29,168 B**, the same as 1.3.3's; aarch64 **721,416 B**, one
  64 KiB page more, from the toolchain.

### Notes

- No audit doc, like 1.3.2 and 1.3.3, and no CVE sweep: the window stays open from 2026-12-06 for the
  next minor's P(-1). No sound device was opened.
- No benchmark was taken: no x86_64 or aarch64 code changed.

## [1.3.3] — 2026-12-22

`vani_format_new` stops writing through address 0 when the heap is exhausted, and the pin moves to
cyrius 6.8.0. **Patch** — no public fn added, removed or re-aritied (API snapshots 109 / 25
unchanged). Both bundles keep their toolchain floors, full ≥ 6.7.19 and core ≥ 6.7.3.

### Fixed

- **A refused allocation in `vani_format_new` is an answer, not a crash.** It was the one constructor
  the allocation sweeps of 1.2.0 and 1.3.1 missed: once `alloc(32)` refused (an exhausted heap,
  `RLIMIT_AS`, strict overcommit), its four stores went to address 0 and the process died with
  SIGSEGV. `vani_format_default`, `vani_format_cd` and `vani_format_negotiate` reach it and died the
  same way.
  - `vani_format_new`, `vani_format_default` and `vani_format_cd` now return **0**. The configure
    calls and `vani_format_negotiate` already refused a 0 format with `VANI_ERR_FORMAT_UNSUPPORTED`,
    and `vani_format_is_supported` already answered false for one.
  - `vani_format_negotiate` returns `Err(VANI_ERR_HW_PARAMS)` with the detail
    `format record alloc failed`, never `Ok(0)`.
  - The readers take that 0: `vani_format_rate`, `vani_format_channels` and `vani_format_bit_depth`
    answer 0 and `vani_format_alsa` answers -1 (0 is `SND_PCM_FORMAT_S8`), so
    `vani_bytes_per_frame`, `vani_frames_to_bytes`, `vani_bytes_to_frames` and `vani_ms_to_frames`
    answer 0. Each read address 0 to 24 before.

  Nothing changes for a program whose allocations succeed.

### Changed

- **Toolchain pin `6.7.21` → `6.8.0`.** No source change was needed for the move. `lib/` re-vendored
  and `cyrius.lock` regenerated from an empty `lib/`: 46 → **47** leaves (`fatal` is new, the
  stdlib's one fatal exit), 37 of the 46 hashes move, `cyrius deps --verify` 47 / 0. Folded leaves:
  sakshi 2.7.1 (unchanged), yukti 2.5.0 → **2.5.1**, patra 1.17.2 → **1.17.3**.
- **`dist/` regenerated by the 6.8.0 distlib.** `dist/vani.cyr` 193,688 → **194,661 B** (the fix and
  its comments); `dist/vani-core.cyr` differs from 1.3.2's in its version line only (72,393 B). Both
  `.deps` sidecars are unchanged, 7 and 3 leaves.

### Tests

- `vani.tcyr`, 14 rows: the three constructors, and the pick inside negotiate, with every allocation
  refused; the readers and the frame math on a 0 format.
- `vani_fake_kernel.tcyr`, 4 rows: `vani_format_negotiate` against a device that answers while the
  allocation is refused, and again once memory is back.
- On the 1.3.2 source both suites die with SIGSEGV at the new rows. Seven mutants (each guard
  removed, `Ok(0)` from the pick, `vani_format_alsa(0)` answering 0), each killed.

### Verified

- The suite was run on 6.8.0 before any source change (the 1.3.2 counts, all passing), then again:
  **1,310** assertions in `vani.tcyr` on x86_64 and under qemu-aarch64 (was 1,296), **1,301** under
  `qemu-x86_64 -cpu qemu64` (no invariant TSC), **121** in `vani_fake_kernel.tcyr` on both (was
  117), **85** in the agnos model, **4** in `vani_raw_include.tcyr`, in the repo and outside it.
  Both suites also pass in the poisoning-allocator and bounds-checked builds.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean,
  API surface 109; all 10 programs build with 0 warnings on x86_64 and aarch64, `smoke` and
  `vanitone` on agnos and PE.
- DCE smoke is the same size as 1.3.2's on every target: x86_64 **29,192 B**, aarch64 **655,880 B**,
  agnos **29,168 B**.
- The full bundle compiles on 6.7.24 and still refuses 6.7.15; the core bundle compiles on both. The
  floors themselves were measured at 1.3.0 and 1.3.2 and not re-measured at their edges: the fix
  uses nothing the 1.3.2 source did not.

### Notes

- The release pass read all of `src/` again on 6.8.0; the item above is its one finding. No audit
  doc, like 1.3.2, and no CVE sweep: the window stays open from 2026-12-06 for the next minor's
  P(-1). Nothing was run on sound hardware.
- No benchmark was taken (the build box was shared). The four readers gain one compare each, and the
  format and negotiate benches go through them.

## [1.3.2] — 2026-12-18

`vani_observability_enable` stops calling two sakshi privates, and the pin moves to cyrius 6.7.21,
whose sakshi has the public call that replaces them. **Patch** — no public fn added, removed or
re-aritied (API snapshots 109 / 25 unchanged). The full bundle now needs cyrius ≥ 6.7.19 (see
**Breaking**).

### Fixed

- **`vani_observability_enable` uses sakshi's public `sakshi_clock_init()`** (issue
  [2026-12-07](docs/development/issues/archive/2026-12-07-observability-enable-uses-sakshi-privates.md)).
  1.3.1 called `_sk_cpuid_invariant_tsc` and `_sk_clock_init`, because through sakshi 2.5.10 a host
  with no invariant TSC exited the calling thread at its first event and no public, idempotent init
  existed. sakshi 2.6.0 fixed the first and added the second; 3.0 makes the privates file-private,
  which would have failed this build. Enable still sets the clock up before any error, still returns
  -1 and stays off on x86 without an invariant TSC, and still returns 0 on agnos, where
  `sakshi_clock_init()` answers `SK_CLOCK_REFERENCE` by design. What changed is the reason for the
  -1, now in the comment: not an exit, but a clock syscall on every event (about 1.4 µs, sakshi's
  `timestamp_reference` bench).

### Changed

- **Two rare x86 cases now answer -1 where 1.3.1 answered 0**, because `sakshi_clock_init()` reports
  the clock in force, not the CPUID bit: an invariant-TSC host where none of sakshi's 8 calibration
  windows succeeded (each event costs the same syscall there), and a call made while another thread
  is still inside sakshi's first setup. Call enable before starting threads that log.
- **Toolchain pin `6.7.18` → `6.7.21`.** No other source change was needed for the move. `lib/`
  re-vendored and `cyrius.lock` regenerated from an empty `lib/`: 45 → **46** leaves
  (`alloc_scope` is new, included by the stdlib's `alloc`), 35 of the 45 hashes move,
  `cyrius deps --verify` 46 / 0. Folded leaves: sakshi 2.5.10 → **2.7.1**, yukti 2.3.18 →
  **2.5.0**, patra 1.16.6 → **1.17.2**.
- **`dist/` regenerated by the 6.7.21 distlib.** `dist/vani.cyr` 193,517 → **193,688 B** (the
  rewritten comment); `dist/vani-core.cyr` differs from 1.3.1's in its version line only (72,393 B).
  `dist/vani.deps` keeps its 7 leaves, with `sakshi` now ahead of `yukti`.

### Breaking

- **`dist/vani.cyr` needs cyrius ≥ 6.7.19** (was 6.7.16), the first whose sakshi has
  `sakshi_clock_init`; under 6.7.18 it fails with `undefined variable 'SK_CLOCK_REFERENCE'`.
  `dist/vani-core.cyr` is unchanged at ≥ 6.7.3. Both measured by compiling each bundle under the
  pins either side. *Migration:* move the pin to 6.7.19 or later before re-vendoring the full bundle.

### Tests

- `vani_fake_kernel.tcyr` redefines `sakshi_clock_init` with a scripted answer, so both answers
  reach enable on any host: it is asked once per enable, before any error; the counter enables; the
  reference clock refuses on x86 and not on aarch64 (6 rows). The 1.3.1 code reads RED there: the
  privates never reach the override.
- The agnos host model now also runs `src/error.cyr`'s agnos arm (`scripts/agnos-model-test.sh`)
  and pins that the reference clock does not refuse there (2 rows).
- `vani.tcyr` no longer reads or writes a sakshi private: the row that did checks enable's answer
  against the real `sakshi_clock_init()`.
- Four mutants, each killed: the 1.3.1 code, the answer ignored, the agnos exemption dropped, the
  x86 guard dropped.

### Verified

- **1,296** assertions in `vani.tcyr` on x86_64 and under qemu-aarch64, **1,287** under
  `qemu-x86_64 -cpu qemu64` (no invariant TSC), **117** in `vani_fake_kernel.tcyr` on both (was
  111), **85** in the agnos model (was 83), **4** in `vani_raw_include.tcyr` outside the repo.
- Against a copy of the 6.7.21 stdlib with the privates renamed away, as sakshi 3.0 will have it,
  1.3.1's smoke build reports both as undefined functions; 1.3.2 builds clean and passes its suite.
- Enable's answer on Windows (a PE build under wine and on Windows itself) is the same as 1.3.1's.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean,
  API surface 109; all 10 programs build with 0 warnings on x86_64 and aarch64, `smoke` and
  `vanitone` on agnos, `smoke` on PE.
- DCE smoke: x86_64 73,984 → **29,192 B**, aarch64 688,168 → **655,880 B**, agnos 73,544 →
  **29,168 B** — the toolchain: 1.3.1's source builds to the same sizes on 6.7.21.

### Notes

- No audit doc: one call replaced and a pin move, like 1.2.11. No benchmark was taken; enable is not
  on a benched path.

## [1.3.1] — 2026-12-06

The deep review / audit / hardening / optimization sweep. A multi-agent review of all of `src/`
(10 lens finders, 5 region deep-reads, a completeness critic, every finding adversarially
verified by a refute-first reproduction and an impact judge) produced **101 findings — 100
confirmed, 1 contested, 0 refuted**; 99 are repaired here, 1 is declined and 1 deferred. A
second review workflow then attacked the repairs: it found no wrong fix, two new bugs (both
fixed below), comments the repairs made or left false, and that most repairs could be reverted
with the suite still green — so this release also adds a fake-kernel suite and an agnos host
model, and **61 mutants, each re-introducing one repaired defect, now all fail CI**. The full
table, with each finding's disposition, is in
[`docs/audit/2026-12-06-v1.3.1-audit.md`](docs/audit/2026-12-06-v1.3.1-audit.md).

No public fn added, removed or re-aritied (API snapshots 109 / 25 unchanged); the pin stays
cyrius 6.7.18 and the bundles' toolchain floor is unchanged (core ≥ 6.7.3, full ≥ 6.7.16,
re-measured). Several fixes change what a frozen fn answers in a case that was wrong — each is
listed under **Changed**, with what a consumer that depended on the old answer must do.

### Fixed — transfers and recovery

- **`vani_play` / `vani_record` refuse a handle of the other direction** with
  `VANI_ERR_DEVICE_INVALID` before any ioctl (R1-01). The kernel moves frames in the
  *substream's* direction whatever the ioctl says, so `vani_play` on a capture handle filled the
  caller's buffer with microphone input and returned `Ok(n)`, and `vani_record` on a playback
  handle played it. The ring wrappers inherit the refusal; a 0-frame call is still `Ok(0)`.
- **An unplugged card now reports `VANI_ERR_DISCONNECTED`** (R1-02). After `snd_card_disconnect`
  every ioctl on the fd answers `-ENODEV` (and one on a DISCONNECTED substream `-EBADFD`), so the
  STATUS read after a failed transfer failed too and state 8 was never seen — an unplug came back
  as `VANI_ERR_WRITE` / `READ`, and `vani_state_typed` as UNKNOWN, despite 1.2.1's entry. A private
  `_vani_state_probe` maps those two errnos to DISCONNECTED (used by both transfers, `vani_resume`,
  `vani_state` and `vani_state_typed`), and the classifier treats a `-ENODEV` transfer as GONE.
  `audio_get_state` keeps its `-1` contract.
- **`-EINTR` reissues once** (R1-10): a handler without `SA_RESTART` interrupting the kernel's wait
  before a frame moved was classified as a fatal `VANI_ERR_WRITE` / `READ`. New
  `VANI_RECOVERY_REISSUE` (RUNNING / PREPARED only, after the state rows); one reissue, then the
  reissue's own result is classified, so an XRUN during the handler still re-prepares.
- **An over-cap transfer is a short transfer** (R4-01): `vani_play` / `vani_record` ask for at most
  `AUDIO_FRAMES_MAX`; the raw layer's argument refusal used to reach the device-state classifier
  and end as `VANI_ERR_WRITE` / `READ` (after a needless re-prepare in XRUN).
- **The ring transfers check the kernel's frame size** (R3-01): a HW_PARAMS re-run through
  `vani_audio_handle(d)` changed the raw handle's cache but not the device's VaniFormat, so READI
  wrote past the scratch buffer and WRITEI read past it. A mismatch is now
  `Err(VANI_ERR_FORMAT_UNSUPPORTED, "device frame size differs from its VaniFormat")`.
- **`vani_record_to_ring(d, rb, 0)` on a ring with room is `Ok(0)`** (R1-22); `BUFFER_FULL` still
  answers first whenever the ring cannot take a frame.
- **`vani_resume` prepares only a stream that needs it** (R1-27): RESUME fails `-EBADFD` on a stream
  that was never suspended, and the unconditional fallback dropped a PREPARED stream's queued
  frames, failed a RUNNING one and unpaused a PAUSED one. A pure `_vani_resume_needs_prepare`
  decides; an unplugged device answers `VANI_ERR_DISCONNECTED`.
- **`vani_configure_casual` starts capture on the first read** (R1-03): a 2-period
  `start_threshold` meant a period-sized `vani_record` never started the stream (`-EIO` →
  `Err(READ)`), and an overrun's re-prepare stalled the same way.
- **The latency presets size the period on the driver's 128-byte grain** (R2-01): snd-hda-intel
  steps `PERIOD_BYTES` / `BUFFER_BYTES` by 128 on AMD, ATI/NVIDIA HDMI, Creative, Intel HSW/BDW
  HDMI and NVL controllers, so `vani_configure_casual(vani_format_cd())` (720 frames = 2880 B) and
  mono low-latency failed `HW_PARAMS` with `-EINVAL`. The grain is 128 / gcd(128, bytes per
  frame), never below the old 16 frames; 48 kHz stereo keeps 480 / 768.

### Fixed — errors and observability

- **An Err no longer allocates** (R1-15): every `vani_err_result` took 16 never-freed bytes from the
  bump heap, so a loop that kept getting an Err (ring backpressure, a dead device) grew the heap
  without bound. It now returns a shared, read-only record per code; `vani_err_result_msg` still
  builds a fresh one.
- **An Err survives a refused allocation** (R5-03): `vani_err_new` stored through an unchecked
  `alloc`, so every guard that fails closed on an exhausted heap crashed in the Err it built. A
  static per-code fallback record now serves; `_vani_device_wrap` closes the PCM it was handed
  when its own allocation fails.
- **`vani_result_unwrap(Err)` ends the process** (R2-03): it called `exit(2)`, which ends only the
  calling thread once a thread exists — a worker's unwrap left the process running (exit 0), a
  main-thread unwrap with a live worker hung it. Now `exit_group(2)`.
- **`vani_observability_enable` pays sakshi's clock init up front** (R2-04): sakshi initialises its
  clock at the first event, which was vani's first failing call — a 10–80 ms calibration stall on
  the audio thread, and on x86 without an invariant TSC (QEMU TCG, KVM without `+invtsc`) an
  `exit(1)` of that thread. Enable now runs the init itself and **returns -1 and stays off** when
  the TSC is not invariant. Uses two sakshi privates; filed upstream as sakshi
  `docs/development/issues/2026-12-06-first-event-exits-without-invariant-tsc.md`.
- **Detail-carrying Errs log their detail** (R2-11): one event, `"name: detail"` (bounded), through
  the same per-level sakshi calls so a consumer's compile-time ceiling still holds. Through 1.3.0
  every one of the mixer's 23 detailed Errs logged only "mixer element error".

### Fixed — configure, negotiate and the raw layer

- **Values that do not fit the kernel's u32 fields, and negative sizes, are refused** before any
  ioctl (R1-05, R2-07), on every target. They used to reach HW_PARAMS as "any": the kernel chose its
  own rate / channel count / period, the call returned 0, and the handle cached the caller's value.
  Every struct-builder result is now checked.
- **A failed re-configure the kernel undid reads as unconfigured** (R1-08): HW_PARAMS failures past
  its state check put the substream back in OPEN and free its buffer; the raw handle's cache (and
  then the VaniFormat) is cleared when the state after the failure says so (OPEN, DISCONNECTED or
  unreadable). Argument refusals and the early `-EBADFD` / `-EBUSY` refusals keep the old
  configuration.
- **`vani_format_negotiate` verifies its pick** (R1-04, R2-02): a refined interval is a hull, not a
  set — rate lists (`snd_interval_list`) and step rules (HDA multi-out and HDMI channels step 2,
  USB-audio altsettings) leave interior values HW_PARAMS refuses, so negotiate answered `Ok(88200)`
  or `Ok(3 channels)` for formats `vani_configure` then failed. It now HW_REFINEs the exact
  (format, channels, rate) box and, refused, moves channels then rate to the nearest accepted value
  (two ioctls in the common case, at most nine). Only `-EINVAL` means "not accepted": any other
  refine failure, at any step, ends the walk through `_vani_refine_err` (an unplug mid-walk is
  `VANI_ERR_DISCONNECTED`, not a channel-count error), and a device that offers no interleaved
  read/write access is refused by name (`VANI_ERR_HW_PARAMS`). It also honours the preferred format
  only when vani can program it (R1-07), and names the dimension: **`VANI_ERR_CHANNELS_UNSUPPORTED`
  / `VANI_ERR_RATE_UNSUPPORTED`**, public since v0.2.0 and produced by no path until now (R2-10).
  A refine the kernel refused names why (R2-06).
- **`vani_format_is_supported` asks about the VaniFormat's own format** (R1-16): it passed the bit
  depth, so it asked about S8 for U8, S16_LE for S16_BE and S32_LE for FLOAT_LE.
- **`audio_can_set_params` reports a refine it could not ask** as the ioctl's negative errno, as it
  always documented (R1-06); only `-EINVAL` (no configuration fits) answers 0.
- **`audio_set_sw_params` refuses `stop_threshold` 0** (R1-09): the kernel XRUNs whenever
  avail ≥ stop_threshold, so 0 stopped the stream after every transfer while `vani_xrun_count`
  climbed.
- **`-1` marks a closed handle** (R1-17): fd 0 is a real descriptor (open() returns it when stdin
  is closed) and slot 0 the first agnos slot, so with 0 as the marker a PCM or control node opened
  as fd 0 was never closed, and on agnos a repeat `audio_close` freed the reopened stream.
- **A busy PCM reports `VANI_ERR_DEVICE_BUSY`** (R1-26), not `DEVICE_OPEN`: the opens keep the
  errno (`_audio_open_dir`); `audio_open_*` still fold every failure to the null handle.
- **The open paths are allocation-safe and leak-free** (R1-19, R2-05): the device path is built on
  the caller's stack (every attempt, a failed or busy one included, leaked 32 / 24 bytes), and a
  refused handle allocation releases the fd / slot instead of storing through 0 and holding the
  PCM busy.
- **`vani_alsa_for(16 / 24 / 32, 0)` answers -1** (R1-28): no unsigned AlsaFormat is wider than 8
  bits, and it returned the signed one.

### Fixed — agnos

- **`audio_set_params_fmt` refuses what the snd_config word cannot carry** (R1-30): the word is
  `(bits << 8) | channels`, so S16_BE configured as S16_LE and played byte-swapped (the 1.2.0 H-4
  class, fixed on Linux then), and 4098 / 65538 channels configured as stereo. A refused
  re-configure — by the word or by the kernel — leaves the handle unconfigured, as a refused
  HW_PARAMS does on Linux, so the writes answer `-EBADFD` instead of playing the refused shape.
- **`audio_can_set_params` asks the kernel** (snd_config, which validates and stores nothing)
  instead of answering 1 for every shape (R1-31). A closed handle answers -1, as on Linux; so do
  prepare / start / resume / sw_params, the arms that make no syscall.
- **Writes clamp to snd_write's 2^20-frame cap** — a short write, not `-1` (R1-32); **a write on a
  handle no configure succeeded on answers `-EBADFD`** instead of playing frames × 4 bytes (R1-33).
- **`audio_drop` discards** (R2-09): it was a no-op that returned 0, so up to ~341 ms of the old
  audio kept playing. It now closes, re-opens and re-configures the stream.

### Fixed — mixer

- **Volume round-trips** (R1-11): set and get both truncated, so read-then-write-back lowered the
  level one raw step per cycle. Both round to nearest; raw → percent → raw is stable after one step
  on every range. On an element with fewer than 100 values a ±1% step can map back to the current
  value — step by at least ceil(100 / (N − 1)) percent.
- **Writes are values the kernel accepts** (R1-12): user elements and kernels with
  `CONFIG_SND_CTL_INPUT_VALIDATION` refused values that are not a multiple of `integer.step`
  (`-EINVAL`). The kernel tests `(u64)v % step`, which for a negative value is not "a multiple of
  step" unless step is a power of two (on −100..0 step 5 it takes −96, −91, …, −1, 0). Percent now
  maps onto the index of exactly the values that pass that test, so every write is accepted and
  `set_volume(get_volume())` is stable — 1.3.1's first draft rounded and then snapped to the
  nearest multiple, which the repair review caught creeping up a step per cycle.
- **Unusable ranges are refused** (R1-58): an inverted or wrapping range made `get_volume` divide
  `LONG_MIN` by -1 — SIGFPE.
- **`vani_mixer_set_mute` refuses `muted` outside 0..1** (R1-18); every other value meant unmute.
- **An unplugged card reports `VANI_ERR_DISCONNECTED`** (R2-12), not the "mixer element error" a
  misspelled name gets.

### Added

- `VANI_RECOVERY_REISSUE` (= 5, after the existing `VaniRecovery` rows): the classifier's answer for
  `-EINTR` on a RUNNING / PREPARED stream.
- Enum constants for the new internals: `AUDIO_AGNOS_WRITE_MAX` (`AudioBounds`, snd_write's
  2^20-frame cap), `VANI_MIXER_MAX_SPAN` (`VaniMixerRange`, 2^56) and the `VaniMixerLattice`
  offsets (`VANI_LAT_*`). No fn — the API snapshots stay 109 / 25.
- `tests/tcyr/vani_fake_kernel.tcyr`, `tests/agnos/` and `scripts/agnos-model-test.sh` (see
  **Tests**).

### Changed — behaviour a consumer may notice

Each of these replaces a wrong answer; nothing that worked correctly changes.

- Wrong-direction `vani_play` / `vani_record`: `VANI_ERR_DEVICE_INVALID` (was a transfer in the
  substream's own direction and `Ok`).
- Unplug: `VANI_ERR_DISCONNECTED` from the transfers, `vani_resume` and the mixer; `vani_state`'s
  Ok payload is 8 (was -1). A busy PCM: `VANI_ERR_DEVICE_BUSY` (was `DEVICE_OPEN`).
  Negotiate: `CHANNELS_UNSUPPORTED` / `RATE_UNSUPPORTED` where it said `FORMAT_UNSUPPORTED`;
  `HW_PARAMS` (with a detail) for a device with no interleaved read/write access, and for a refine
  that could not be asked mid-walk.
- **Err payloads from `vani_err_result` are shared**: two Errs of one code are the same pointer.
  Read a VaniErr, never write one.
- `vani_observability_enable` can return -1 (no invariant TSC on x86); check it.
- `audio_can_set_params` can return a negative errno where it returned 0; treat `== 1` as yes.
- `audio_fd(h)` / `vani_mixer_fd(m)` read -1 after close (was 0).
- `audio_set_sw_params(…, stop_threshold 0, …)` and out-of-range / negative HW_PARAMS values: -1.
- `vani_alsa_for(>8, 0)`: -1. `vani_mixer_set_mute(…, 2)`: `MIXER_ELEM`. Mixer percentages round
  to nearest, onto the values the element accepts.
- agnos: a refused (re-)configure leaves the handle unconfigured; a closed handle answers -1 from
  can_set and from prepare / start / resume / sw_params (they answered 1 / 0).
- The casual preset's capture start threshold is 1; the presets' period rounds to a 128-byte grain
  (44.1 kHz casual: 720 → 736 frames).
- `vani_result_unwrap(Err)` ends every thread.
- **`dist/vani.deps` gains `freelist`** (6 → 7 leaves): the device transfer scratch is now
  `fl_alloc`'d and released by `vani_close` (R5-01) and on growth (R2-14); through 1.3.0 every open /
  ring transfer / close cycle stranded a buffer the size of the ring fill.

### Performance

Same-session A/B against 1.3.0, min of three alternating rounds (`tests/bcyr/vani.bcyr`; the 1.3.1
rows in `bench-history.csv`):

| bench | 1.3.0 | 1.3.1 | |
|---|---:|---:|---|
| `ring_write_64b` | 148 ns | 27 ns | 5.5× — word copy over two runs (R1-20) |
| `ring_write_read_64b` (was `ring_read_64b`) | 277 ns | 52 ns | 5.3× |
| `ring_200ms_playback` (38,400 B fill) | 73.1 µs | 7.3 µs | 10× |
| `hwp_init_any` | 898 ns | 216 ns | 4.2× — word zeroing (R1-38) |
| `negotiate_format_pick` | 10 ns | 13 ns | +3 ns — the R1-07 programmability gate (configure-time) |
| `alsa_for` | 3 ns | 4 ns | +1 ns — the R1-28 signed check |
| `ring_read_only_64b` / `ring_peek_1920b` / `negotiate_format_pick_walk` | new | 27 / 366 / 53 ns | R1-56 |
| all other rows | | | unchanged |

One-off measurements in an earlier same-session A/B: a 1,920-byte gather (`_vani_ring_peek`, one
10 ms period at 48 kHz stereo) 3,560 → 339 ns; `audio_get_state` on a descriptor that fails STATUS
fast 510 → 330 ns (the 152-byte pre-zero is gone, R2-20). And a contiguous ring run now goes to
the kernel in place (R1-37), so the common case skips the gather entirely.

### Tests

- **`tests/tcyr/vani.tcyr`: 945 → 1,296 assertions** on x86_64 and under qemu-aarch64 (1,287
  under qemu64, where enable refuses and the observability rows take their shorter branch): a
  regression test for every code repair, in six new groups ("1.3.1 …").
- **`tests/tcyr/vani_fake_kernel.tcyr` (new, 111 assertions)** includes vani and then redefines
  `_audio_ioctl`, `_audio_open_pcm` and `_vani_ctl_open` — cyrius resolves a duplicated fn to its
  last definition — so the real transfer, recovery, configure, preset, negotiate, resume and mixer
  code runs against a scripted kernel: the EINTR reissue, the DISCONNECTED probe, the over-cap
  clamp, the ring wrappers (H-2 / H-5, in place vs scratch), the presets' observed period / buffer
  / thresholds, the configure cache rules, the negotiate walk over rate lists and step-2 channels,
  the exact-format refine, the mixer under the kernel's u64 step test, -ENODEV at every control
  ioctl site, the busy-open errno. Nothing in `src/` or the bundles changes
  ([ADR 0004](docs/adr/0004-recovery-policy-seam.md) addendum; the roadmap P2 "the
  prepare→retry sequence is untested" closes with it).
- **`tests/agnos/` + `scripts/agnos-model-test.sh` (new, 83 assertions)** run the agnos arms on
  the host: a copy of `src/alsa.cyr` with `CYRIUS_TARGET_AGNOS` renamed, over a model of the snd
  band checked against the real agnos kernel under QEMU.
- **Negative controls**: 61 mutants, each re-introducing one repaired defect (or breaking one new
  helper) in a scratch copy, are all killed by the suites above.
- Repaired tests the review found unable to fail: the frame-bounds test passed `dev = 0` and never
  reached its guards (R1-39); `_hwp_init_any` and `_ctl_elem_id_init` were checked on
  already-zero memory (R1-42, R1-54); the preset test re-derived the arithmetic instead of
  observing it (R1-49, `_vani_round_period` removed); the observability test's enabled path never
  ran (R1-47 — now observed through sakshi's ring output); plus missing rows for the null-handle
  playback entry points, close idempotence, DRAIN / DROP in the exhaustive tables, the ring
  predicates one byte off each end, and every state name (R1-40 … R1-53, R4-04).
- The 1 GiB ring row is pinned by allocator accounting, so the suite passes on memory-limited hosts
  (R1-50).
- Benches: `ring_read_64b` timed a write too — renamed `ring_write_read_64b` (the history rows
  under the old name are that workload); new `ring_read_only_64b`, `ring_peek_1920b` and
  `negotiate_format_pick_walk` (the old row returned at its first check), each timing only what
  its name says (R1-56). 13 → 16 benches.

### CI / tooling

- **Every program is built on x86_64 and aarch64 (DCE)**, failing on a build error or any compiler
  warning (R1-66) — through 1.3.0 only `smoke` was compiled.
- **An agnos leg** builds `smoke` and `vanitone` with `--agnos`, failing on any warning (an
  undefined function is only a warning there) (R1-35); ADR 0003 claimed one existed.
- **The suite runs under qemu-aarch64 in CI** (R1-35), and under `qemu-x86_64 -cpu qemu64` — a
  CPU without an invariant TSC, where `vani_observability_enable` must refuse (R2-04).
- **New suites in CI**: `tests/tcyr/vani_fake_kernel.tcyr` (x86_64 and aarch64) and
  `./scripts/agnos-model-test.sh` (see **Tests**).
- **Program and tooling checks without hardware**: `busy_open` must exit 2 (SKIP) on a runner with
  no `/dev/snd`; no program may print a failure across two streams; `version-bump.sh` must refuse
  a CHANGELOG without `[Unreleased]` and a half-applied bump.
- The version gate matches the release's own `## [X.Y.Z]` heading (R3-02); `version-bump.sh`
  validates CHANGELOG.md before it writes VERSION, and refuses a half-applied re-run.

### Programs

- `latency_test`, `throughput` and `play_tone` fail on a short write, a recovered XRUN or a failed
  drain — a short write is how the kernel reports an underrun or signal inside one blocking WRITEI,
  and they printed PASS on one (R1-61, R1-64). `throughput` reports the sustained rate over play +
  drain (its "fps" was ring prefill, R1-62). `busy_open` exits 2 with SKIP when no check ran
  (R1-63). `vanitone` opens card 1 device 0 like every other program and checks PREPARE (R1-65).
  `mixer_test` describes every listed element by its id and reads only those a name call reaches
  (R1-57). Failure lines go to one stream (R1-67). `vanitone` fails on a failed drain.

### Documentation

- The name-only mixer calls reach index 0 of a MIXER element only — listed entries with index > 0
  or on another interface are not reachable by name (R1-57; undocumented since 0.3.0; id-based
  calls are a roadmap item). The element list is never freed (R1-59). `vani_drain` / `vani_drop`
  leave the stream in SETUP — `vani_prepare` before the next transfer (R5-02).
  `vani_err_is_recoverable`'s `false` means "no device-side recovery", not "the handle is dead"
  (R1-25). HW_REFINE is answered only in OPEN / SETUP / PREPARED on Linux ≥ 7.4 (R2-06).
  `audio_write_bytes` returns frames (R2-08). A short write is a positive count (R4-05).
- Corrected: the `src/alsa.cyr` usage example (it passed a byte count to `audio_write` and skipped
  PREPARE, R1-21), kernel-semantics comments (SW_PARAMS state rule and fields, RESUME, R1-14),
  stale UAPI layouts and v0.x-era headers across `src/`, the programs and the suite (R1-23, R1-24,
  R1-55, R1-60, R2-16 – R2-19, R4-03), README / overview / CONTRIBUTING / ci.yml (R1-29, R3-03,
  R3-04), and CLAUDE.md's compiler notes (`var` is block-scoped on the 6.7.x pins, R1-69).
  Architecture note 002 is marked resolved upstream; ADR 0003 carries a dated correction.

### Security

- `AUDIO_FRAMES_MAX` was recorded since 2026-04-30 as mitigating the "CVE-2025-40269 class". That
  CVE is the USB-audio endpoint packet size at HW_PARAMS; the frame cap does not touch it, and vani
  reaches it through HW_PARAMS on a USB-audio card, which only the kernel fix closes (R4-02). The
  comment and the test name are corrected; the audit records the reclassification.

### Verified

- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet`
  clean, API surface 109 / 25, no mixed-return warnings; every program builds with DCE on x86_64
  and aarch64 (and `vanitone` on agnos) with 0 warnings.
- DCE smoke: x86_64 72,680 → **73,984 B**, aarch64 686,880 → **688,168 B**, agnos 72,240 →
  **73,544 B**; PE 700,416 B, 0 warnings.
- **Toolchain floor unchanged**, re-measured with the final bundles: core ≥ 6.7.3 (6.7.2 still
  refuses `bool` returns), full ≥ 6.7.16 (6.7.15 still fails inside yukti).
- **agnos runtime** (QEMU/KVM, agnos 1.57.19, intel-hda with WAV capture): every agnos repair
  behaves as specified (`-EBADFD` unconfigured, S16_BE and 4098 channels refused, can_set only
  48000 / 2 / 16, a 2^20+1 write short, drop discards the queued audio — the capture cuts a 1 s
  tone 334 ms short — and re-arms, -1 after close); `vanitone` plays identically to 1.3.0 (1.502 →
  1.503 s, RMS 4420.1, ~440.7 Hz, L == R).
- **Downstream** on scratch copies with the final bundles: cyrius-doom (427 + 33 + 6),
  cyrius-polyomino (340 + 2) and cyrius-bb (382 + 1) pass as with 1.3.0 (binaries
  +0 / +16 / +8 B); dhvani, built with `CYRIUS_LOCAL=1`, passes its vani bridge
  (`tests/playback.tcyr`, 147) and all 83 test files (6,854 assertions), per-file counts identical
  to 1.2.10's. **Correction to 1.3.0's entry:** its dhvani run "through a `[deps.vani]` local
  override" built the 1.2.10 tag — `cyrius build` / `test` build a dep's tag, not its local
  `path`, unless `CYRIUS_LOCAL=1` is set — so it never compiled 1.3.0. Re-run with
  `CYRIUS_LOCAL=1`, 1.3.0 passes the same 147 and 83 files (audit §6).

### Notes

- Declined: R1-34 (agnos opens ignore card / device by design — one output). Deferred: R1-68,
  `: Result` return annotations for `cyrius header` (they weaken the two-value-bind check).
  Roadmap follow-ups to two documented findings: id-based mixer calls (R1-57) and a non-minimal
  default period for `vani_configure` (R1-13 — a policy change, so a minor).

## [1.3.0] — 2026-12-06

The `: bool` minor: the predicates the roadmap held for a minor return `bool`, the pin moves to
cyrius 6.7.18 with `lib/` and `cyrius.lock` re-vendored from it, and the P(-1) sweep's audit
covers 1.2.7 – 1.3.0 ([`docs/audit/2026-12-06-v1.3.0-audit.md`](docs/audit/2026-12-06-v1.3.0-audit.md)).
No public fn added, removed or re-aritied (API snapshots 109 / 25 unchanged).

### Changed

- **Nine predicates return `: bool`** (were `: i64` answering 1 / 0): `vani_ring_is_empty`,
  `vani_ring_is_full`, `vani_observability_is_enabled`, `vani_err_is_recoverable`,
  `vani_format_is_supported`, `audio_is_running`, and the private `_hwp_mask_has_bit`,
  `_hwp_interval_is_empty`, `_hwp_interval_contains`. `_vani_obs_enabled` is a `bool` global.
  `bool` is the same 8-byte word holding 0 or 1 and reads as that integer everywhere, so callers
  that compare with `== 1` or pass the answer on as an integer are unaffected, and a caller can
  now bind one into a `: bool`. The compiler holds each body to a boolean value, so
  `vani_format_is_supported` cannot drift back to returning -1 (the 1.2.10 defect) without a
  compile error. `audio_can_set_params` keeps its 1 / 0 / negative contract. The six
  `_hwp_mask_has_bit(…) == 1` tests in `_negotiate_format_pick` and the two
  `_hwp_interval_is_empty(…) == 1` tests read the bool directly.
- **if-expressions in `src/mixer.cyr`** (cyrius 6.7.4), where a two-arm assignment read more
  clearly as one expression: the mute value written in `vani_mixer_set_mute` and the one read in
  `vani_mixer_get_mute`. Same mapping. The roadmap's other candidate shape (the clamp pair in
  `vani_play_from_ring`) is left as it is.
- **Toolchain pin `6.7.9` → `6.7.18`.** No source change was needed for the move: every gate
  passed on 6.7.18 before any 1.3.0 edit. `lib/` re-vendored and `cyrius.lock` regenerated from an
  empty `lib/` — same 45 leaves, 32 hashes move, `cyrius deps --verify` 45 / 0. Folded leaves:
  yukti 2.3.16 → **2.3.18**, patra 1.16.0 → **1.16.6**, sakshi 2.5.8 → **2.5.10**. The PE smoke
  build's last warning (yukti's raw ppoll #271) is gone: PE builds are warning-free.
- **`dist/` regenerated by the 6.7.18 distlib.** `dist/vani.deps` 9 → **6** leaves — `patra`,
  `io` and `freelist` drop out because yukti 2.3.18 brings them in itself; the bundle's
  `# Requires` block shrinks with it. `dist/vani-core.deps` unchanged (3). `dist/vani.cyr`
  117,337 → **117,800 B**, `dist/vani-core.cyr` 51,521 → **51,734 B** (the predicate comments, net
  of the three dropped includes).

### Breaking

- **The bundles need a newer cyrius.** `dist/vani-core.cyr` compiles from **6.7.3** (`bool`
  returns; through 1.2.11 it compiled on 6.6.2); `dist/vani.cyr` included alone compiles from
  **6.7.16** (its 6-leaf requires block relies on yukti 2.3.18; under 6.7.5 – 6.7.15 it fails
  with `undefined variable 'PATRA_OK'`). Both measured by compiling each bundle under each pin.
  *Migration:* a consumer that vendors a bundle moves its own pin to at least that version before
  re-vendoring 1.3.0. Of the known consumers only mishran (6.6.2, vani 1.2.2) is below it;
  cyrius-doom, cyrius-polyomino, cyrius-bb and dhvani are on 6.7.18. Kept by decision over
  leaving `src/alsa.cyr`'s predicates on `: i64` (2026-12-06).

### Tests

- `test_predicates_are_bool` (17 rows): binds every predicate's answer into a `: bool` variable
  and pins both answers of each, so the file stops compiling if one goes back to `: i64` —
  checked by reverting six of them one at a time ("cannot initialize bool … with a value that is
  not a bool"). Includes `_hwp_interval_contains` inside and outside a range.
- **945 assertions** on x86_64 and under qemu-aarch64 (was 928), plus the 4 in
  `vani_raw_include.tcyr` against the regenerated bundle outside the repo.

### Verified

- **P(-1) sweep** — [`docs/audit/2026-12-06-v1.3.0-audit.md`](docs/audit/2026-12-06-v1.3.0-audit.md):
  no CRITICAL / HIGH / MEDIUM finding in vani. UAPI re-pinned mechanically — 18 ioctl numbers
  and 114 constants / sizes / offsets, 0 mismatches against the 7.3 release headers, identical
  against mainline 7.4-rc5 (`SNDRV_CTL_IOCTL_CARD_BYTES`, the drift watch item since 1.1.4, is
  now in the release headers; unused). CVE window 2026-09-27 → 2026-12-06: 133 NVD records; three
  reachable through vani's ioctls (CVE-2026-139478, -98266, -142909), none with a vani-side
  mitigation; cyrius `CYRIUS-2026-0036` – `0050` touch nothing vani calls.
- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet`
  clean, API surface 109, no mixed-return warnings, all 10 programs build with 0 warnings.
- DCE smoke: x86_64 132,320 → **72,680 B**, aarch64 680,976 → **686,880 B**, agnos 131,824 →
  **72,240 B**; PE 698,368 → 678,400 B — the toolchain.
- **Bench**: same-session A/B against 1.2.11 (6.7.9) is flat on all 13. A first draft cost
  `negotiate_format_pick` 1 ns (11 → 12 ns, both rounds) from the now-redundant `== 1` on
  `_hwp_mask_has_bit`; with it dropped, 11 / 11 / 11 ns against 1.2.11's 11 / 12 / 11. Row
  appended to `bench-history.csv`.
- **Downstream** on scratch copies with the 1.3.0 bundles swapped in: cyrius-doom (427 + 33 + 6),
  cyrius-polyomino (340 + 2) and cyrius-bb (382 + 1) pass exactly as with their vendored 1.2.10,
  at the same binary sizes; dhvani builds against the full bundle through a `[deps.vani]` local
  override at the same 10,032,160 B and passes all 83 of its test files, output identical to the
  run against 1.2.10. mishran does not compile it (see Breaking).
- **Dead code**: no `src/` fn without a reference; `_hwp_interval_contains` is the floor (private,
  reached only from tests, kept since 1.2.2).

### Notes

- Nothing in 1.2.7 – 1.3.0 has run on real hardware: the control nodes' ACL grants only `sddm`,
  so the mixer if-expressions are compile-verified only.

## [1.2.11] — 2026-12-06

Toolchain catch-up: the pin moves to 6.7.9 and `lib/` / `cyrius.lock` are re-vendored from it.
**Patch** — one source change, to the PE build only; API snapshot 109 / 25 unchanged.

### Fixed

- **The PE build no longer warns at vani's own ioctl.** `_audio_ioctl` (`src/alsa.cyr`) gains a
  `CYRIUS_TARGET_WIN` arm returning -ENOSYS (-38), beside the agnos arm it already had. PE does
  not route ioctl #16, so the raw `syscall(SYS_IOCTL, …)` already returned -38 there, but every PE
  build of either bundle printed "syscall 16 with 3 argument(s) is not routed" at it (since 1.2.7,
  when the 20 ioctl sites were funnelled into `_audio_ioctl`). The stdlib's Windows `sys_ioctl`
  is the same -38 stub. Behaviour is unchanged on every target: Linux still issues the raw
  syscall, and on Windows no fd reaches the function, as `_audio_open_pcm` and `_vani_ctl_open`
  both refuse there. The x86_64 / aarch64 / agnos smoke binaries are the same size with and
  without the fix.

### Changed

- **Toolchain pin `6.7.5` → `6.7.9`.** No source change was needed for the move.
- **`lib/` re-vendored and `cyrius.lock` regenerated from an empty `lib/`**
  (`rm -rf lib && mkdir lib && cyrius deps`). Same 45 leaves as at 6.7.5; 28 of the 45 hashes
  move. `cyrius deps --verify`: 45 verified, 0 failed. The folded stdlib leaves the pin carries:
  **yukti 2.3.15 → 2.3.16** (SMB mount-option injection refused; `network_mount`'s symlink
  guard; `storage_unmount`'s gate — none of them on vani's open path), **patra 1.15.2 → 1.16.0**
  (WAL recovery before every statement; yukti's `device_db` backend, not called by vani),
  **sakshi 2.5.7 → 2.5.8** (syscall numbers `const`). The 6.7.9 stdlib's own `lib/vani.cyr` is
  byte-identical to 1.2.10's `dist/vani.cyr`.
- **`dist/` regenerated by the 6.7.9 distlib.** Before the `_audio_ioctl` fix its output was
  byte-identical to 6.7.5's apart from the version stamp. With the fix: `dist/vani.cyr`
  116,960 → **117,337 B**, `dist/vani-core.cyr` 51,144 → **51,521 B** (+377 B each, the Windows
  arm and its comment). Sidecars unchanged (`dist/vani.deps` 9 leaves, `dist/vani-core.deps` 3).

### Verified

- `cyrius lint` 0 warnings / 0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet`
  clean, `cyrius_api_surface --scope=project` matches the snapshot (109). No mixed-return
  warnings over the full include chain; all 10 programs build.
- **928 assertions** on x86_64 and under qemu-aarch64 (unchanged), plus the 4 in
  `vani_raw_include.tcyr` against `dist/vani.cyr` outside the repo. Bench suite runs (13 benches).
- DCE smoke: x86_64 132,704 → **132,320 B**, aarch64 681,368 → **680,976 B**, agnos
  132,168 → **131,824 B** — the toolchain, not vani.
- PE smoke build warnings: **4** on 6.7.5 → **2** on 6.7.9 (the stdlib's `lib/syscalls_windows.cyr`
  `sys_brk` and `lib/mmap.cyr` stubs stop warning) → **1** with the `_audio_ioctl` fix. The one
  left is yukti's raw ppoll #271 (`lib/yukti.cyr`), not vani's: yukti adopts the stdlib
  `sys_ppoll` in the cyrius 6.7.10 refold, so it goes at the next pin move.

### Notes

- No audit doc: a pin-catch-up patch whose one source change is a PE-only fail-closed arm, like
  1.2.5 and 1.2.9. The 1.3.0 P(-1) sweep's audit covers the 1.2.7–1.2.11 window.

## [1.2.10] — 2026-10-08

The cyrius W2 stdlib-wave release: the pin moves to 6.7.5 and the items the wave's survey
found carry with it. **Patch** — no public fn added, removed or re-aritied (API snapshot 109 /
25); one documented return value made true (`vani_format_is_supported`) and one open-flag
change (`O_CLOEXEC`).

### Fixed

- **`vani_format_is_supported` answers 1 or 0, as its doc says.** It passed
  `audio_can_set_params`' answer straight through, and that returns -1 for a format with rate or
  channels <= 0 and for a device with no PCM handle — truthy, so
  `if (vani_format_is_supported(d, f))` took such a format as supported. Now `1` only when
  `audio_can_set_params` says 1, else `0`. `audio_can_set_params` (the core profile's lower-level
  call) keeps its documented 1 / 0 / negative contract.
- **The PCM and control descriptors are opened `O_CLOEXEC`** (1.2.6 audit L-2, true since
  v0.1.0). A consumer that forks and execs no longer hands the child the PCM — which kept the
  device held after the consumer closed it — or the mixer fd. `_audio_open_pcm` opens
  `O_NONBLOCK | O_CLOEXEC` (the `F_SETFL` that clears `O_NONBLOCK` leaves `FD_CLOEXEC` alone);
  the control-node open moves into a private `_vani_ctl_open(path)`, which agnos and Windows
  refuse with -1 as `_audio_open_pcm` does (neither syscall peer names `O_CLOEXEC`, and neither
  has the node). The audit held this for its own decision because it changes what a child
  inherits; the W2 plan placed it here.
- **`cyrius.lock` was stale and the docs said it did not exist.** It has been committed all
  along while `ci.yml`, `release.yml` and CLAUDE.md said there was none, and it had grown to 112
  rows written from a `lib/` that was never cleared — 67 for leaves the pin does not vendor
  (`cyrius deps --verify` against a fresh `lib/`: 24 verified, 88 failed). Regenerated with
  `rm -rf lib && cyrius deps`: **45 rows**, 45 verified. CI and release now run
  `cyrius deps --verify` after `cyrius deps`, which fails on the old lock (checked).
- **`programs/throughput.cyr` / `programs/latency_test.cyr` time with the stdlib
  `clock_now_ns()`** instead of a hand-written raw `syscall(228, ...)` timespec read, which reads
  an unspecified buffer wherever cyrius reroutes 228 (both Macs, PE). Same `CLOCK_MONOTONIC` on
  Linux. Closes the roadmap's "portable `_clock_monotonic()`" item.

### Changed

- **Toolchain pin `6.6.18` → `6.7.5`.** No source change was needed for the move itself.
- **`dist/` regenerated by the 6.7.5 distlib.** `dist/vani.deps` 14 → **9** leaves: `str`,
  `chrono`, `fs`, `hashmap` and `process` drop out because the refolded yukti and patra carry
  their own requires blocks (cyrius 6.6.19); the bundle's `# Requires` block shrinks with it.
  `dist/vani-core.deps` unchanged (`syscalls alloc string`). `dist/vani.cyr` 115,909 → 116,960 B
  (the fixes above, net of the five dropped includes); `dist/vani-core.cyr` 50,927 → 51,144 B.
- **Roadmap**: the stale "Moving the cyrius pin to 6.6.6" section (it still named a 6.6.2 pin)
  is gone; a **1.3.0** section records the `: bool` predicates and optional if-expressions that
  6.7.x allows, held for a minor because they change public declarations.

### Tests

- **The busy-PCM FIFO tests run on aarch64.** The FIFO is made with the stdlib
  `sys_mknodat(AT_FDCWD, path, S_IFIFO | 0600, 0)` (cyrius >= 6.6.8) on both arches; through
  1.2.9 x86_64 wrote mknod #133 by hand and aarch64 skipped both tests (no stdlib mknodat before
  6.6.8, and a literal `syscall(33)` is rewritten to dup3 there). Under qemu-aarch64: 907 passed
  + 2 skipped → every row runs (`-strace`: `mknodat(AT_FDCWD, …, S_IFIFO|0600) = 0`, the
  `O_NONBLOCK` opens, `setitimer` for the watchdog). The skip machinery goes with it.
- `test_format_is_supported_answers_one_or_zero` (3): rate 0, channels 0 and a null PCM handle
  each answer 0. All three fail against 1.2.9's `device.cyr` (got -1).
- `FD_CLOEXEC` rows (3): both FIFO PCM fds and a FIFO-backed `_vani_ctl_open` fd carry it; all
  three fail with the old open flags. `O_CLOEXEC` pinned at 02000000.
- **928 assertions** on x86_64 and under qemu-aarch64 (was 918 / 907 + 2 skipped), plus the 4 in
  `vani_raw_include.tcyr`.

### Notes

- `docs/api-surface.snapshot` unchanged (109 / 25). PE, agnos and Mach-O smoke builds compile.
  DCE smoke: x86_64 132,704 B, aarch64 681,368 B, agnos 132,168 B (cyrius 6.7.5). No hardware
  run in this release — the PCM / control changes are covered by the FIFO rows; the real-HW
  programs build clean.
- cyrius re-folds `lib/vani.cyr` from this release's `dist/vani.cyr` (6.7.6).
- No audit doc: a W2 wave release scoped to the items above, like 1.2.7–1.2.9. The 1.3.0 P(-1)
  sweep's audit covers the 1.2.7–1.2.10 window.

## [1.2.9] — 2026-10-06

### Changed

- **Toolchain pin `6.6.6` → `6.6.18`.** No vani source change.
- **`dist/` regenerated by the cyrius 6.6.18 distlib.** A sidecar now names exactly the stdlib
  leaves the compile-verify fixpoint proves the bundle needs; vani's `[deps] stdlib` no longer
  reaches it (it still feeds `cyrius deps` and auto-prepend for vani's own builds).
  - `dist/vani.deps`: 21 → **14** leaves. Before: `syscalls string alloc str fmt vec io fs args
    hashmap tagged fnptr chrono yukti sakshi freelist process patra atomic sync thread_local`.
    After: `syscalls yukti alloc string sakshi result patra str io freelist chrono fs hashmap
    process`. Dropped: `fmt`, `vec`, `args`, `tagged`, `fnptr`, `atomic`, `sync`,
    `thread_local` (patra's transitive leaves among them — the fold of patra carries what it
    needs). Added: `result` (`Ok` / `Err` / `is_ok`, which vani calls and never declared).
  - `dist/vani-core.deps`: unchanged set (`syscalls alloc string`), reordered.
- **Both bundles carry a compile-verified `# Requires` include block** (one `include
  "lib/<leaf>.cyr"` per sidecar leaf), so `include "dist/vani.cyr"` — or `dist/vani-core.cyr`
  — alone compiles. A `cyrius deps` consumer is unaffected: include-once is keyed on the same
  literal paths it auto-prepends. `dist/vani.cyr` 115,505 → 115,909 B; `dist/vani-core.cyr`
  50,784 → 50,927 B.

### Tests

- `tests/tcyr/vani_raw_include.tcyr` includes only `dist/vani.cyr` (plus `lib/assert.cyr`) and
  checks `vani_format_cd()`'s fields, 4 assertions. Against the 1.2.8 bundle it fails to compile
  (`Ok` / `Err` / `is_ok`, `yukti_audio_*`, `sakshi_warn` / `sakshi_error` undefined); against
  this one it passes.
- CI: a **Raw-include the bundle** step runs it outside the repo under a manifest with no
  `[deps]`. In-tree, `cyrius test` auto-prepends vani's `[deps] stdlib`, and the 1.2.8 bundle
  passes there — verified — so only the isolated run tests the requires block.

### Notes

- `docs/api-surface.snapshot` unchanged (109 / 25). cyrius re-folds `lib/vani.cyr` from this
  release's `dist/vani.cyr`.

## [1.2.8] — 2026-09-30

### Fixed

- **`vani_drain`, `vani_drop` and `vani_state` return a Result on every path.** Each returned
  `Err(VANI_ERR_DEVICE_INVALID)` on its `d == 0` guard but the raw `audio_drain` /
  `audio_drop` / `audio_get_state` integer on the live path. Under the value form a Result is a
  (tag, payload) register pair, so on the live path the caller read that integer as the TAG and
  the payload as garbage: a device in state SETUP (1) read as `Err`, and so did any non-zero
  drain or drop status. The compiler reported all three ("returns a `: stack` pair on another
  path but a SINGLE value here"). The 1.2.4 note below called this the intended contract; it
  was not, because nothing a caller could bind distinguished "state 1" from `Err`. Now:
  - `vani_drain` / `vani_drop` return `Ok(d)`, or `Err(VANI_ERR_DRAIN)` / `Err(VANI_ERR_DROP)`
    when the ioctl fails. The two codes are new (23 and 24), with names and non-recoverable
    classification.
  - `vani_state` returns `Ok(raw)`, where `raw` is the `SND_PCM_STATE_*` value, or -1 when the
    STATUS query itself failed (`vani_state_typed` still maps that to `VANI_STATE_UNKNOWN`).
  Callers that used the call as a statement (`vani_drain(d);`, every vani program) are
  unaffected. A caller that sign-tested the old raw return must bind `var t, v =` and branch on
  `is_ok(t)`. No other repo in `~/Repos` calls these three functions.
- **`_sk_emit_err` renamed `_vani_sk_emit_err`.** mabda defines a helper of the same name, and
  cyrius has one global namespace, so with both folds in scope the last definition won
  program-wide: mabda's GPU errors were named through `vani_err_name` and gated on vani's
  observability flag, or the reverse, depending on include order (`duplicate fn '_sk_emit_err'
  (last definition wins)`). mabda 4.1.6 renames its side to `_mabda_sk_emit_err`. The helper
  is private by convention; the rename changes no public API.

### Tests

- `test_drain_drop_state_are_results_on_the_live_path`: 12 assertions that bind `var t, v =`
  on a non-null bad-fd handle (the live path) and on the null guard. Against 1.2.7's
  `src/device.cyr` four of them fail (`live drain failure is an Err tag`, `live drop …`,
  `live state query is an Ok tag`, and the Ok payload reads a stack address instead of -1).
  The two `assert_lt(..., 0, "... propagates the raw negative")` rows and the raw `-1`
  state row, which pinned the defect, are replaced. x86_64 918 passed (was 909); aarch64
  under qemu-user 907 passed with the same 2 counted skips (was 898).
- CI: a **No mixed-return fns** step builds `programs/smoke.cyr` over the full include chain and
  fails on any "but a SINGLE value here" warning. It reports 3 against 1.2.7.

### Notes

- Toolchain pin unchanged (`6.6.6`). `docs/api-surface.snapshot` unchanged: no public fn was
  added, removed or re-aritied. cyrius re-folds `lib/vani.cyr` from this release's
  `dist/vani.cyr`; tag 1.2.8 before the cyrius release that carries the fold.

## [1.2.7] — 2026-09-27

### Fixed

- **Both bundles compile for Windows (PE) again.** 1.2.6's `_audio_open_pcm` guarded its
  `F_GETFL` / `F_SETFL` sequence with an `#else` that excluded only agnos, so a PE build hit
  `SYS_FCNTL`, and `O_NONBLOCK` in the core profile, neither of which the Windows syscall peer
  defines. `dist/vani.cyr` (with patra + yukti) failed with 2 errors and `dist/vani-core.cyr`
  with 4; 1.2.5 built for PE. `_audio_open_pcm` now has a `CYRIUS_TARGET_WIN` arm beside the
  agnos one that returns -1, so on Windows both opens return the null handle, as they did in
  practice before (Windows has no ALSA and no `/dev/snd`). This is the same fix sigil 3.12.14
  made for the same missing `SYS_FCNTL`. With the 6.6.6 toolchain both bundles now build for PE
  with 0 raw `syscall` instructions (objdump), and a PE smoke run under wine returns the null
  handle. Folding 1.2.6 into cyrius would have turned its `pe_no_raw_syscall_bytes` gate red
  (axis 4, patra + yukti + vani).

- **The agnos build no longer depends on yukti's placeholder `SYS_IOCTL`.** The agnos syscall
  peer defines no ioctl number, and the mixer's control ioctls (`src/mixer.cyr`) are compiled
  for agnos. They compiled only because yukti up to 2.3.11 set `SYS_IOCTL = 9001` in its agnos
  arm. yukti 2.3.12 deletes that, and with it `dist/vani.cyr` stopped building for agnos
  (`undefined variable 'SYS_IOCTL'`). Every ALSA ioctl in vani, all 13 PCM sites and all 7
  control sites, now goes through a private `_audio_ioctl` in `src/alsa.cyr`. It returns
  `-ENOSYS` (-38) on agnos and is the same `syscall(SYS_IOCTL, …)` everywhere else, so the Linux
  path is unchanged (909/909). The agnos control sites stay unreachable: `vani_mixer_open` fails
  closed there. It is the pattern of yukti's own `_yk_ioctl`, kept inside vani so it builds on
  the released cyrius 6.6.6, which has no agnos `sys_ioctl`. Both bundles build for agnos with
  either yukti (2.3.11, as bundled in 6.6.6, and 2.3.12).

- **Test suite: the two named-FIFO tests are an explicit, counted skip on aarch64.** On cyrius
  6.6.6 the aarch64 suite gave 898 passed and 2 failed (`FAIL: mkfifo (got -9, expected 0)`), where 6.6.2
  gave 909/909. `_test_mkfifo` issued aarch64 `mknodat` as the literal `syscall(33, …)`, and
  since cyrius 6.6.5 the aarch64 backend rewrites 33 to `dup3`, the peer of x86 `dup2` #33 (under
  qemu-aarch64: `dup3(-100, <path>, 0) = -EBADF`). The compiler gives no diagnostic, and 6.6.6 has
  no stdlib name for the call (no `SYS_MKNODAT`, no `sys_mknodat`); the test skips rather than
  hand-assembling it in an `asm` block (`svc #0`, x8 = 33). cyrius 6.6.8 adds
  `sys_mknodat`; until vani pins it, `test_open_pcm_fails_at_once_when_busy` and
  `test_open_pcm_returns_blocking_fd` print a `SKIP:` line naming the test and the reason, and
  `main()` reports the count after the summary. A skip never counts as a pass. The aarch64
  suite is now 898/898, 0 failed, exit 0, with `2 test(s) skipped`. The 11 assertions those
  tests hold still run on x86_64 (909/909). The aarch64 arm of `_test_mkfifo` no longer issues
  any syscall. vani's CI would not have caught this, because it cross-builds aarch64 but does
  not run the aarch64 suite.

### Changed

- **Toolchain pin `6.6.2` → `6.6.6`.**

### Verified

- On cyrius 6.6.6: `cyrius test` 909/909 (x86_64); the aarch64 suite under qemu-aarch64 898/898
  with 2 counted skips; lint 0 warnings (1 note, unchanged); `fmt --check` and `vet` clean; API
  surface 109 / 25, unchanged; both `.deps` sidecars unchanged (21 / 3 leaves; the new comments
  were checked against the distlib comment-word issue); `cyrius distlib` and `distlib core` are
  reproducible, and a second run is byte-identical. All 10 programs build.
- Bundle compile matrix on the 6.6.6 toolchain: `dist/vani.cyr` (behind vani's own stdlib
  preamble, and behind cyrius's PE-gate preamble of syscalls + patra + yukti) and
  `dist/vani-core.cyr` (syscalls + string + alloc) build for x86_64 Linux, aarch64 Linux
  (`cycc_aarch64`), agnos, PE (the in-tree emitter, and `cycc_win` under wine with
  byte-identical output), Mach-O x86 and Mach-O arm64. The x86_64, aarch64 (qemu) and PE (wine)
  probes run and get the null handle from `audio_open_playback`. The Mach-O "not routed"
  warnings come from the stdlib and appear the same without vani.

### Notes

- **Corrections to 1.2.6.** "909/909 … on aarch64 under qemu-user" held on 6.6.2 only, and
  "passes 909/909 under cyrius 6.6.6" held on x86_64 only. See Fixed above.
- Both bundles grow by ~0.9 KB (core 49,899 → 50,784 B, full 113,560 → 114,403 B). Most of the
  growth is the new comments; call sites shrink.

## [1.2.6] — 2026-09-27

### Fixed

- **A busy PCM no longer hangs `audio_open_playback` / `audio_open_capture`.** Both opened
  `/dev/snd/pcmC*D*{p,c}` blocking, and the kernel's `snd_pcm_open` answers a busy PCM — every
  subdevice held; the ALC897 analog PCM has one, and PipeWire / wireplumber hold it whenever they
  have a stream — by sleeping until the holder closes it. So every core-profile consumer
  (cyrius-doom, polyomino, bb, mishran) could hang at startup instead of running silent. Both now
  go through a new private `_audio_open_pcm`, which opens with `O_NONBLOCK` — a busy PCM gives
  `-EBUSY` at once and the open returns 0, per the null-handle contract — then clears
  `O_NONBLOCK` with `F_GETFL` / `F_SETFL` before returning. If the clear fails, the fd is closed
  and the open fails: a handle that silently delivers short writes is worse than none. The agnos
  arms (`sys_snd_open`) are unchanged.

  **Writes, reads and DRAIN still block**, and that depends on where the flag is cleared. The
  kernel reads `O_NONBLOCK` for WRITEI / READI from a copy of the file flags it takes at open and
  **refreshes at every PREPARE**; DRAIN reads the live flags. Cleared inside the open — ahead of
  the first PREPARE — the descriptor is indistinguishable from a blocking open. Cleared after a
  PREPARE it is not: on hardware a 16384-frame write then returns 4096 at once and the next
  returns `-EAGAIN`. Kernel paths, the measured cases and the invariant:
  [`docs/architecture/001-pcm-open-nonblock.md`](docs/architecture/001-pcm-open-nonblock.md). Why
  not polyomino's probe-then-open (it leaves a race) or a `poll()` emulation:
  [ADR 0005](docs/adr/0005-nonblocking-pcm-open.md). No public API change (109 / 25 symbols);
  both bundles grow by 3,440 B (core 46,459 → 49,899), nearly all of it the explanation.

- **The test suite's exit status now reflects failures, so CI's Test step can go red.** `main()`
  in `tests/tcyr/vani.tcyr` called `assert_summary()` and then `return 0;`, discarding the failure
  count it returns. The suite binary, `cyrius test` and the CI step therefore exited 0 however many
  assertions failed; only a crash or a signal turned the step red, so through 1.2.5 every
  regression assertion in the suite was advisory in CI. It now returns 1 on any failure.

  Not the count itself, which is the ecosystem habit (`return assert_summary();`): an exit status
  is 8 bits, and `cyrius test` reads anything above 128 as a signal death. Measured on scratch
  suites, returning the count reports 139 failures as "killed by signal 11 SIGSEGV — the test never
  reached a verdict" and 256 failures as a pass with no FAIL line; the clamp reports both as exit 1.
  (The `cyrius init` test template clamps the same way.) Verified: the unmodified suite passes
  909/909 and exits 0; on a scratch copy with the `F_SETFL` clear removed from `_audio_open_pcm`,
  it reports 2 FAILs and `cyrius test` exits 1, naming the file. `tests/bcyr/vani.bcyr` makes no
  assertions, so its `return 0` stands.

### Added

- **`programs/busy_open.cyr` → `build/vani_busy_open`** — silent real-HW check. It holds every
  subdevice itself (no second process needed), checks both opens return 0 at once, then releases
  them and checks the handle still blocks: a WRITEI of 4× the ring returns all of it after ~256 ms,
  DRAIN waits for the tail, both again after an XRUN → PREPARE recovery, and a 100 ms READI
  returns all 4800 frames. A 5 s SIGALRM watchdog turns a regression to a sleeping open into a
  failure rather than a hang (the program holds the PCM itself, so a sleeping open never wakes).
- **CPU tests, group `busy PCM open`** (+16 assertions, 893 → 909). The fcntl / open-flag
  literals pinned against `asm-generic/fcntl.h`; `_audio_open_pcm` against a **named FIFO**, whose
  open has a busy PCM's shape (with no reader a blocking open sleeps, `O_NONBLOCK` fails at once
  with `-ENXIO`) under a 10 s SIGALRM watchdog; the returned fd blocking, with its access mode
  intact, in both directions. A `pipe()` stand-in was tried first and proves nothing: the kernel
  skips that `-ENXIO` for an anonymous pipe reopened through `/proc/self/fd`. The FIFO's `/tmp`
  name is predictable, so a test opens it only after its own `mknod` succeeded — never a file
  someone else put there (release audit L-1).

### Verified

- **On hardware** — 2026-09-26, card 1 ALC897 analog (one subdevice), kernel 7.2.6:
  - With a second process holding `pcmC1D0p`, the 1.2.5 `audio_open_playback(1, 0)` was still
    asleep when `timeout 5` killed it (exit 124); the fixed one returned 0 in **71 µs**.
  - `vani_busy_open`: all 16 playback checks pass (busy open 0 in 4-9 µs; 16384 frames in 256 ms;
    DRAIN 85 ms; the same after XRUN → `-EPIPE` → PREPARE). The capture half was **skipped**:
    this shell has no ACL on `pcmC1D0c`.
  - `vani_probe`, `vani_caps`, `vani_throughput`, `vani_latency_test` pass through the new open.
  - Negative controls. Open without `O_NONBLOCK`: the suite and `vani_busy_open` are killed by
    their watchdogs (exit 142). `F_SETFL` clear removed: 2 suite FAILs and 10 `busy_open` FAILs
    (the 4×-ring write returns 4096 at once, DRAIN returns `-EAGAIN`).
- 909/909 on x86_64 and on aarch64 under qemu-user (which runs the `mknodat` / `setitimer`
  paths); lint 0 warnings, and the two `raw sys_open w/ literal flags` notes on `src/alsa.cyr` are
  gone; fmt, vet clean; API surface 109, unchanged; both `.deps` sidecars unchanged (3 / 21
  leaves); smoke builds on x86_64, aarch64 and agnos. At the time, the suite's 2 FAILs above
  still exited 0, because `main()` discarded the failure count — fixed in this release (see
  Fixed).
- **Release security pass** —
  [`docs/audit/2026-09-27-v1.2.6-audit.md`](docs/audit/2026-09-27-v1.2.6-audit.md). The new
  open sequence reviewed (no descriptor leaks on any error path, no external data in the flags).
  UAPI re-pinned: 18 ioctl numbers and 14 constants compiled from the 7.2 release headers, 0
  mismatches, and identical against mainline 7.3-rc4. CVE window 2026-08-20 → 2026-09-27: 81
  NVD records for ALSA / ASoC, none that vani could mitigate. One is reachable through a close
  vani must make (CVE-2026-90198, a UAF on card unbind); one needs `mmap`, which vani never
  does, and is a local privilege escalation on the host (CVE-2026-98116). Both need a kernel
  update. Downstream: cyrius-polyomino, cyrius-doom, cyrius-bb and mishran build with the 1.2.6
  core swapped in, and polyomino / doom / bb pass their suites (277 / 376 / 253). The tree also
  builds and passes 909/909 under cyrius 6.6.6.

### Notes

- **`cyrius distlib` counts words in comments when it writes `.deps`.** A first draft of this
  change took `dist/vani-core.deps` from 3 stdlib leaves to 8: the names `O_WRONLY` / `O_RDONLY`
  resolve to `lib/io.cyr`, and one comment's ordinary English word resolves to a
  `lib/process.cyr` function (which brings `vec` / `str` / `fmt`). Both are gone; the access modes
  in `src/alsa.cyr` are now literals. The drift gate cannot catch this, since a comment edit
  committed with its regenerated sidecar passes it.
  [`docs/architecture/002-distlib-deps-counts-comment-words.md`](docs/architecture/002-distlib-deps-counts-comment-words.md);
  filed upstream as cyrius issue `2026-09-26-vani-distlib-profile-deps-counts-comments-and-strings-as-references.md`.
- cyrius-polyomino's `audio_probe_playback` workaround becomes unnecessary once it re-vendors a
  vani with this fix, and the race its CHANGELOG accepts goes with it.

## [1.2.5] — 2026-09-12

### Changed

- **Toolchain `6.6.0` → `6.6.2`.** No source change: this repo was already on the
  value form, so the flip cost it nothing. Re-verified on every surface it ships —
  build, tests, and any bench/fuzz/distlib target, including every
  `[lib.<profile>]` bundle.

## [1.2.4] — 2026-09-07

### Changed

- **Toolchain pin 6.5.32 → 6.6.0**, and `src/` migrated to the Result/Option/Either **value
  form**: `Ok(v)` / `Err(e)` return a `(tag, payload)` register pair and allocate zero bytes.
  Helper arities changed accordingly (`vani_result_unwrap` 1 → 2 arguments); `docs/
  api-surface.snapshot` re-baselined for that one signature.

### Notes

- ⚠ **`vani_drain` / `vani_drop` / `vani_state` are UNCHANGED, and deliberately so.** They return
  `Err(VANI_ERR_DEVICE_INVALID)` for a null device and the **raw ALSA status** otherwise — which
  cyrius 6.6.0's new mixed-return diagnostic reports as "returns a pair on one path and a single
  value on another". Here that is the intended contract, not a defect, and it is pinned from both
  sides: `assert_eq(is_ok(vani_drain(0)), 0)` and `assert_lt(vani_drain(bad_fd), 0, "drain
  propagates the raw negative")`. Both hold because argument 1 receives rax — the Err tag on one
  path, a signed status on the other.

  An earlier cut of this release "fixed" the warning by wrapping the raw path in `vani_ok(...)`.
  That broke three tests (`got 0, expected -1`) and was reverted: the diagnostic is advisory, and
  silencing it here would have changed a documented, tested API to quiet a compiler note.

## [1.2.3] — 2026-09-07

### Changed — cyrius 6.6.0 Result value form (BREAKING for `vani_result_unwrap`)

Toolchain pin **6.5.32 → 6.6.0**. cyrius 6.6.0 declares `Result`, `Option` and
`Either` as `: stack`, so a payload-carrying variant is now a REGISTER PAIR
(tag in rax, payload in rdx) that allocates **zero bytes** — there is no heap
box, and therefore no `tag at +0 / payload at +8` layout. Every vani function
that returns a Result now returns a pair, and every caller must bind both
halves.

- **API BREAK — `vani_result_unwrap(res)` → `vani_result_unwrap(t, v)`.** The
  only signature change in vani's public surface. `payload()` was deleted
  upstream and has no one-argument replacement, so the tag and the value must
  arrive as two arguments. Consumers calling it must update:

  ```
  var t, v = vani_open_playback(1, 0);
  var d = vani_result_unwrap(t, v);
  ```

  `vani_ok`, `vani_err_result` and `vani_err_result_msg` keep their signatures
  — they now return the pair. `is_ok(t)` takes the TAG and is unchanged, and
  `is_ok(f())` stays correct because argument 1 receives rax, which is the tag.
  The `VaniErr` struct itself is untouched: the Err payload is still a pointer
  to the 16-byte `{code, detail}` record, so `vani_err_code` / `vani_err_detail`
  are unchanged.

- **Err propagation re-wraps.** `src/capture.cyr`, `src/playback.cyr` and
  `src/device.cyr` forwarded a failed inner Result with `return res;`. Under the
  value form `res` is only the PAYLOAD, so that returned the error pointer as
  the TAG with an undefined payload — a silent corruption the compiler cannot
  diagnose. These are now `return Err(res);`, which preserves the error pointer
  exactly. Verified: re-returning a bound payload measured `tag=77 val=77` for
  an `Err(77)`, against `tag=1 val=77` for the re-wrapped form.

- **`programs/latency_test.cyr` no longer routes a Result through a fnptr.** It
  selected its preset with `&vani_configure_low_latency` passed through
  `fncall2`, whose hand-written asm stores only `rax`. The payload survived that
  wrapper solely because nothing in its epilogue happened to touch `rdx` — luck,
  not contract. Replaced with a `LatencyPreset` selector and direct calls.

- **`programs/probe.cyr` / `programs/devices.cyr` read the raw state directly.**
  `vani_state()` is a MIXED-return function — an Err pair on its `d == 0` guard,
  a raw `i64` state otherwise — so `var st = vani_state(d);` is now refused.
  On these paths `d` is non-null, so they call
  `audio_get_state(vani_audio_handle(d))`, which is exactly what `vani_state()`
  returned there, without the "is state 1 an Err?" ambiguity.

- **Test suite migrated with every assertion preserved: 893/893, unchanged from
  1.2.2.** No check was deleted, weakened, or rewritten to a looser expectation.
  The suite asserted the boxed layout only through `payload()`, never through
  hand-rolled `load64(r)` / `load64(r + 8)`, so the rewrite is mechanical: nested
  `vani_err_code(payload(f(...)))` became a two-variable bind followed by the
  same assertion on the payload, and `vani_result_unwrap(vani_ok(7))` became a
  bind plus the two-argument call. `tests/bcyr/vani.bcyr` needed no change.

- **No hand-rolled box reads existed to fix.** Every `load64(x)` / `load64(x+8)`
  pair in `src/` projects one of vani's own structs — ring buffer, mixer handle,
  device handle, format, `VaniErr` — not a Result box. Verified by grep.

#### Upstream compiler gap found during this migration

cyrius 6.6.0 refuses `var r = f();` for a pair-returning `f` — except for the
**first such site in a compilation unit**, which is silently accepted and drops
the payload. Minimal repro: three identical `var a = mixed(1);` binds flag lines
2 and 3 but not line 1; with distinct callees the pattern holds, so it is
first-per-unit, not first-per-callee. This bit vani twice — the `st0` binds in
`probe.cyr` and `devices.cyr` compiled clean while the `st1` / `st2` binds right
below them errored. **The compiler is not a sufficient authority for this
migration; grep as well.** vani is swept clean of the shape either way (a
sweep over all 29 Result-returning vani functions finds zero remaining
single-variable binds, assignments or `store64` of a Result). Not fixed here —
it is a cyrius defect and needs reporting against that repo.


### Changed — documentation sweep

Docs only; no source, no API, no behaviour change.

- **`cyrius.cyml` is a manifest again, not a ledger.** Its comment blocks had
  accumulated provenance and history — where `alsa.cyr` was lifted from, which
  proposal drove the core profile, what would happen "once cyrius bundles it"
  (it has, since 6.4.3). Trimmed to what each block *is* plus a pointer to
  `docs/architecture/overview.md`, and the sections it now points at were
  written to actually cover it: distribution profiles, and why the pin — not
  `./lib/` — is the supply chain.

- **`README.md` — the consumer table was wrong in both directions.** It listed
  shravan, naad, shruti and agnoshi as consumers; **none of them calls vani**.
  It omitted mishran, cyrius-polyomino and cyrius-bb, which do. jalwa is live
  too, reaching the `audio_*` shim through dhvani's bundle rather than a direct
  dependency. Now split into live consumers (with profile and what each
  exercises) and the intended-but-not-yet-integrated pipeline.

  Also corrected there: the layered model referenced `stdlib audio.cyr`, which
  no longer exists, and `audio_set_params` where the format-preserving
  `audio_set_params_fmt` is now the configure path; the pipeline diagram had
  encode feeding vani, which contradicts PCM-only; and the hardware table read
  as a support matrix when only onboard analog has ever been *run*.

- **`docs/architecture/overview.md` — three stale sections.** The XRUN table
  claimed SUSPENDED is surfaced because "resume needs explicit consent", long
  after the code started resuming, and had no DISCONNECTED row at all. The
  mixer section described per-element struct packing as future work "landing in
  v0.3.0". `vani_open_yukti` was shown with its pre-0.3.0 two-argument
  signature. All corrected, and the recovery table now names the
  `VANI_RECOVERY_*` constants it maps to.

- **`docs/development/roadmap.md` restructured.** Its own header says
  "forward-looking only — don't duplicate CHANGELOG", and it had grown five
  completed-work sections doing exactly that. Those collapse to a pointer;
  ~290 lines → 179. Open items are now P1 / P2 / Hardware coverage /
  Unscheduled / Declined, with the real-hardware gap stated as the largest open
  item rather than buried in a v0.5.x heading.

- **`docs/development/state.md`** — every consumer version was behind (dhvani
  2.1.2→2.2.1, doom 0.30.5→0.35.4, polyomino 0.5.1→0.5.2, bb 0.8.0→0.8.1,
  mishran 0.4.1→0.5.4), jalwa was still filed as "not yet integrated", and the
  four non-consumers were not identified as such. Added an explicit note that
  **every vendoring consumer is behind** — doom on 1.1.2, mishran on 1.1.0,
  polyomino and bb on 0.9.9 — so none of them has the 1.2.x fixes, and picking
  them up is a deliberate re-vendor on their side.

- **P(-1) checklist item 3** now says both bundles *and* both `.deps` sidecars
  must regenerate diff-clean, matching the gate 1.2.2 actually extended.

## [1.2.2] — 2026-08-20

Closes the structural items the 1.2.0 P(-1) sweep left open — the ones that needed a
design decision rather than an edit. No API change (109 / 25), pin unchanged at 6.5.32.

### Added

- **A testability seam for the recovery paths, and an ADR explaining the shape of it.**
  The sweep's largest open finding was that XRUN recovery, suspend/resume and the
  disconnect path had no coverage and no way to get any — reaching them needs a kernel
  that returns `-EPIPE` / `-ESTRPIPE` on demand. Two of 1.2.0's defects lived exactly
  there.

  The decision "a transfer failed — what now?" is now a pure function,
  `_vani_recovery_for(xfer_result, state)` in `src/error.cyr`, and both `vani_play` and
  `vani_record` classify through it before acting. The classification is tested
  exhaustively: every kernel state including ones vani has never seen, `-1` for a failed
  `STATUS` ioctl, and every action.

  **A mockable ioctl indirection was considered and declined** — it would put an indirect
  call on the transfer path and a DCE-defeating global in code that four consumers vendor
  into games, to test a path none of them can trigger differently. Reasoning, and the
  residue it leaves untested, are in
  [ADR 0004](docs/adr/0004-recovery-policy-seam.md).

### Fixed

- **`snd_interval` open/empty flags were declared and never read** (`src/alsa.cyr`).
  `AlsaIntervalFlag` has existed since v0.2.0; nothing consulted it, so every interval was
  treated as the closed range `[min, max]`. ALSA uses `openmin` / `openmax` to mean the
  endpoint is *excluded*, so `vani_format_negotiate` could clamp a request onto a rate or
  channel count the device had just told us it does not accept — returning `Ok` for a
  format `HW_PARAMS` then rejects.

  New `_hwp_interval_flags` / `_hwp_interval_lo` / `_hwp_interval_hi` /
  `_hwp_interval_is_empty` / `_hwp_interval_clamp` honour all three flags, and
  `_hwp_interval_contains` (previously kept alive only by its own test) now does too. An
  empty or inverted interval yields −1 — "this device cannot do it" — rather than a
  bogus pick, and `vani_format_negotiate` surfaces that as a named error.

- **Six mask call sites relied implicitly on `FIRST_MASK == 0`**, asymmetric with the
  twelve interval sites that subtract `FIRST_INTERVAL` explicitly. Now symmetric. Costs
  nothing: same unreachable-fn count, same NOPed bytes, same `R+E` segment size — the
  emitted code is the same size, laid out differently. It buys real robustness a test
  cannot: were `FIRST_MASK` ever renumbered, the subtraction adapts while an assertion on
  the slot values would still pass.

- **`_clamp` removed** — dead in production once negotiation moved to
  `_hwp_interval_clamp`, and referenced only by its own test.

- **CI's distlib drift gate now covers the `.deps` sidecars**, not just the two `.cyr`
  bundles. The sidecars are what a consumer's `cyrius deps` reads, so a stale one breaks
  downstream builds while both bundles look fine. Self-healing in practice; "in practice"
  is not a gate. Verified to fire on a tampered sidecar.

### Added — tests

**852 → 893 assertions**, and reference coverage reaches **109/109 (100%)**, 8/8 files.
All 140 `src` functions are now genuinely *called* from tests — `cyrius coverage` counts a
bare mention, so the last one (`vani_err_print_name`) was actually invoked rather than
left to inflate the number.

New coverage: the recovery policy (6 tests), the interval flags (7), and the residue that
was reachable without hardware — open/configure failure paths, the observability
emitters, `_vani_mixer_elem_info` against a closed fd, `_hwp_interval_flags` directly.

Every new group was **mutation-tested**. That caught a defect in my own work: a
"DISCONNECTED outranks SUSPENDED" precedence test passed even with the checks reordered,
because kernel states are distinct scalars and the branches are mutually exclusive —
there is no precedence to assert. The source comment claiming the ordering was
"deliberate and asserted" was wrong and is corrected; the test was replaced with one that
pins what actually matters (each action is produced by exactly one state), which does
catch a collapse mutant.

### Verified

- `cyrius test` **893/893**; lint 0 warnings / 0 untracked deferrals; fmt clean; vet
  clean; distlib regenerates clean; `CYRIUS_DCE=1` builds clean with zero warnings on
  x86_64 / aarch64 / agnos; all 9 programs build; security scan clean.
- **Benchmarks: no regression, measured the right way this time.** A same-session A/B
  against tag `1.2.1` — the method the 1.2.1 audit concluded should be the default —
  gives `ring_200ms_playback` 84,735 / 83,838 (1.2.1) vs 83,065 / 83,444 (1.2.2),
  `hwp_init_any` 918 / 937 vs 945 / 905, and `hwp_interval_set_exact` **9 vs 9**. That
  last one also retires the "+1 ns" 1.2.1 reported for its new range guard: it was noise.
- Binary: x86_64 515,320 → **515,432 B**; aarch64 → 744,656; agnos → 494,144.

## [1.2.1] — 2026-08-20

The tail of the 1.2.0 P(-1) sweep. 1.2.0 shipped with seven code-level P2 items filed
but not fixed; a follow-up pass over the tree found they were all cheap, so they are
closed here rather than carried. Same sweep, same evidence — see
[`docs/audit/2026-08-20-v1.2.0-audit.md`](docs/audit/2026-08-20-v1.2.0-audit.md) for how
each was found, and the 1.2.1 addendum for what closing them changed.

No API change (109 / 25, unchanged). Toolchain pin unchanged at 6.5.32.

### Fixed

- **Close was not idempotent** (LOW). `vani_close`, `audio_close` and
  `vani_mixer_close` each closed the descriptor but left the slot populated, so a second
  call closed a descriptor the kernel may already have recycled to a different owner. All
  three now zero the slot and return early on a repeat call. No in-tree path
  double-closes — this is hardening for out-of-tree consumers.

- **`VANI_ERR_DISCONNECTED` was produced by nothing** (LOW). A public error code since
  v0.2.0, but `SND_PCM_STATE_DISCONNECTED` (kernel state **8**) was absent from
  `AlsaPcmState`, `vani_state_from_raw` clamped its range at 7, and no path constructed
  the error. So an unplugged device was indistinguishable from a transient write failure
  — and worse, **the retry logic treated it as recoverable** and would re-prepare a
  device that is physically gone. `playback.cyr`'s own header comment claimed the
  negative returns map to "XRUN, suspended, disconnected"; two of the three were true.

  Now wired end to end: the state constant exists and is pinned against the kernel value,
  `vani_state_from_raw` accepts [0,8], `vani_state_name` reports it, and both transfer
  paths return `VANI_ERR_DISCONNECTED` without retrying.

  **Behaviour change, deliberate**: raw state 8 previously mapped to
  `VANI_STATE_UNKNOWN` and now maps to `VANI_STATE_DISCONNECTED`. A caller treating
  UNKNOWN as "device is gone" now gets the specific state instead — which is what the
  typed enum was for. Strictly speaking this is a semantic refinement on a symbol frozen
  by ADR 0002; it is shipped in a patch because the previous behaviour was simply wrong
  and no consumer can have depended on "unknown" for a state the kernel names.

- **`_hwp_interval_set_exact` truncated silently** (LOW). It `store32`s its i64 argument
  into the u32 `snd_interval.min/max` with no range check while the handle cached the
  untruncated value — so an out-of-u32 rate or period left the device running at one rate
  and reporting another. Now rejected rather than truncated.

- **`_hwp_mask_set_value` did not enforce its documented `[0,255]` bound** (INFO), which
  its read-side twin `_hwp_mask_has_bit` has always had. Unreachable from any in-tree
  caller — all pass enum constants — but `vani_format_new` stores `alsa_fmt` unvalidated,
  and a violating value was confirmed by probe to write outside the mask and, past
  ~4576, outside the 608-byte struct entirely. Now enforced.

- **`audio_set_sw_params` accepted `avail_min == 0`** (LOW), which the kernel rejects with
  `-EINVAL`, surfacing as an opaque `VANI_ERR_SW_PARAMS`. Rejected up front so the
  failure names its own cause. Both in-tree callers pass a period floored at 16, so
  nothing changes for them.

- **`boundary` was documented as an input to `audio_set_sw_params`.** It is a
  kernel-owned **output** — `snd_pcm_sw_params()` computes it from `buffer_size` and
  writes it back, ignoring whatever vani stored. Described as "`boundary =
  AUDIO_FRAMES_MAX` (2^28 — plenty of wraparound headroom)" from v0.4.0 through 1.2.0.

- **Four comments still referenced the deleted stdlib `audio.cyr`** (`src/lib.cyr`,
  `src/format.cyr`, `src/device.cyr` ×2). Same rot as the eleven fold-in claims 1.2.0
  corrected, and missed there because that pass grepped for "5.8.0" rather than for the
  filename.

### Verified

- `cyrius test` **778/778** (was 775 at 1.2.0 — three new assertions covering the
  widened state range and the `DISCONNECTED` constant). `cyrius lint` 0 warnings /
  0 untracked deferrals, `cyrius fmt --check` clean, `cyrius vet` clean, distlib
  regenerates clean, `CYRIUS_DCE=1` builds clean with zero warnings on x86_64 / aarch64 /
  agnos, all 9 programs build, security pattern scan clean. Clean-room build is
  byte-identical to the working tree.
- **API surface unchanged at 109 / 25** — this release adds constants and guards, not
  functions.
- **Benchmarks: no measurable cost, established by a same-session A/B.** Two of the
  guarded functions are directly benchmarked, so this needed checking. Comparing the
  1.2.1 numbers against the *recorded* 1.2.0 row suggested a regression
  (`hwp_interval_set_exact` 8 → 10 ns, `hwp_mask_set_value` 19 → 21, `hwp_init_any`
  920 → ~1,020). **That comparison was invalid** — the two rows come from different
  measurement sessions, and this machine is running ~8% slower than when the 1.2.0 row
  was taken.

  Rebuilding the tagged 1.2.0 tree and benching it in the *same* session gives the real
  answer:

  | Benchmark | 1.2.0 (same session) | 1.2.1 |
  |---|---|---|
  | `hwp_mask_set_value` | 21 ns | 21 ns — **no change** |
  | `hwp_init_any` | 1,030 / 1,031 ns | 1,008-1,042 — **no change** |
  | `hwp_interval_set_exact` | 9 ns | 10 ns — **+1 ns, at the resolution limit** |
  | `ring_200ms_playback` | 90,262 / 91,384 ns | 91,557-91,639 — unchanged code |

  So the guards cost nothing measurable beyond possibly 1 ns on one function, and that
  one is configuration-time anyway: all three `_hwp_init_any` call sites
  (`audio_set_params_fmt`, `audio_query_caps`, `audio_can_set_params`) run at device
  setup, and `audio_write` issues no hw_params ioctl at all.

  The `bench-history.csv` row for 1.2.1 is the raw measurement and is therefore ~8% above
  the 1.2.0 row on unchanged code. Cross-row comparisons in that file are only valid
  within a session.
- Binary: x86_64 511,192 → **515,320 B**; aarch64 744,512 → **744,536**; agnos
  494,000 → **494,032**.
- `cyrius-doom`, `cyrius-polyomino`, `cyrius-bb` and `mishran` all rebuild clean against
  the 1.2.1 `dist/vani-core.cyr`. `dhvani` is unchanged from 1.2.0 — still failing on its
  own pre-existing `http_body`, and still vendoring vani 1.0.0.

## [1.2.0] — 2026-08-20

Full **P(-1) scaffold-hardening sweep** — audit, refactor, hardening, repair. Cut as a
**minor** rather than a patch because it adds one public function (`audio_set_params_fmt`)
to fix a real correctness defect; SemVer says additive surface is a minor, and P(-1) is
explicitly the pre-minor gate.

Method: five parallel review lenses (CVE research, correctness, memory safety,
refactor/dead-code, test coverage), then **every non-INFO finding adversarially
re-verified by an independent agent**. That second pass mattered — it re-rated or
corrected **50 of 55** findings. Severities below are the post-verification ones, not
the finders' first estimates, and the audit doc carries the corrections ledger.

### Changed — cyrius pin 6.5.31 → 6.5.32

**Provably inert on both axes**: the 40 resolved stdlib modules are byte-identical
between the two snapshots, and cycc 6.5.31 and 6.5.32 emit a byte-identical
`vani_smoke`. Every number in this release is therefore attributable to vani's own
changes, with no toolchain term to subtract.

### Added

- **`audio_set_params_fmt(dev, rate, channels, alsa_fmt, period, buffer)`** — configure
  by explicit `AlsaFormat` instead of by bit depth. This is now the real body;
  `audio_set_params_full` and `audio_set_params` are thin wrappers that pick the default
  format for a width. Public surface **108 → 109** (core **24 → 25**); both snapshots
  refreshed. Purely additive — no existing signature changed.

### Fixed

- **The negotiated sample format never reached the kernel** (MEDIUM, `src/device.cyr`).
  `vani_configure` / `vani_configure_buffered` passed only `vani_format_bit_depth(fmt)`,
  and the raw layer rebuilt a format from the width via `_alsa_format_for_bits`. That
  mapping is one-format-per-width, so a caller's explicit `alsa_fmt` was silently
  replaced: **U8 → S8** (signedness flip), **S16_BE → S16_LE** (byte-order flip),
  **FLOAT_LE → S32_LE** (float bits read as int). `vani_format_new` takes `alsa_fmt` and
  `format.cyr`'s own comment says it "encodes signed-ness + endian" — it was then
  discarded. 3 of 7 supported formats were programmed wrong; anything using the S16_LE
  default was unaffected, which is why no consumer noticed. Now routed through
  `audio_set_params_fmt`, with the lossiness of the width mapping pinned by tests so it
  cannot be "simplified" back.

- **`audio_write_bytes` mis-sized S24_LE frames** (MEDIUM, `src/alsa.cyr`). It computed
  `channels * (bit_depth / 8)`, giving 3 bytes for S24_LE whose physical width is
  **4** (24 bits in a 32-bit slot — confirmed against libasound:
  `snd_pcm_format_physical_width(S24_LE) = 32`). On a stereo stream that made
  bytes-per-frame 6 instead of 8, so `num_bytes / bpf` requested **33% more frames than
  the caller's buffer holds** and the kernel read past its end into the DAC. vani's own
  `vani_bytes_per_sample` had this right since v0.2.0 and the two layers simply
  disagreed. New `_alsa_phys_bytes_for_bits` fixes the raw layer, and a test now asserts
  the two layers agree.

- **Ring transfers leaked a scratch buffer on every call** (MEDIUM,
  `src/playback.cyr` / `src/capture.cyr`). Both `alloc()`d a fresh buffer per call out of
  a bump allocator that never frees. Reproduced independently by two agents: **~110 MB
  RSS per 60,000 iterations**, with RSS tracking `alloc_used` ~1:1, so committed memory
  rather than virtual. The leak rate equals the stream's PCM byte rate exactly — 48 kHz
  stereo S16_LE is ~691 MB/hour — for any period size, because the zero-work early-out
  fires before the allocation. Sharpest detail: **dhvani's own `rt-safety.md` annotates
  that very call site "no alloc"** while it leaked. The buffer now lives on the
  `VaniDevice` (grown on demand, allocated once in steady state); the handle grew 48 → 64
  bytes to hold it.

- **`vani_play_from_ring` destroyed audio on any short write** (MEDIUM,
  `src/playback.cyr`). It called `vani_ring_read` — which *consumes* — **before** issuing
  the write, so a short write or an XRUN dropped the un-written remainder with no way to
  recover it. vani's own `programs/vanitone.cyr` documents the short-write contract this
  violated. Rewritten to peek → write → consume-only-what-was-accepted, via two new
  private ring helpers (`_vani_ring_peek`, `_vani_ring_advance`). On error nothing is
  consumed, so the caller keeps its audio and can retry after recovering the device.

- **Kernel-supplied counts drove unbounded loops and allocations** (MEDIUM,
  `src/mixer.cyr`). `vani_mixer_set_volume` and `vani_mixer_set_mute` looped an
  unvalidated `ELEM_INFO` count of `store64`s into a 1224-byte **stack** buffer; writes
  start at +72 in 8-byte steps, so any count above 144 ran off the end. Now bounded
  against the UAPI extent (`integer.value[]` is 128 longs), which needs no assumption
  about kernel internals — a count above 128 is already outside the struct vani is
  filling. `set_mute` additionally had no `count == 0` guard. `vani_mixer_list_elements`
  gained the same treatment: `count` bounded by a new `VANI_MIXER_MAX_ELEMS` (4096), and
  `used` **clamped to what was actually allocated** — the array is sized from the count
  pass but `used` comes from the fill pass, and the card's element set can change between
  the two ioctls.

- **`vani_record_to_ring` trusted the kernel's frame count** (LOW, `src/capture.cyr`).
  `snd_xferi.result` was used unclamped as a copy length, so a value above the requested
  frame count made `vani_ring_write` read past the scratch allocation and push adjacent
  heap into the caller's audio ring. Requires an ALSA ABI violation by the kernel, hence
  LOW. Clamped.

- **Null device handles faulted instead of erroring** (LOW, defense-in-depth).
  `audio_open_*` returns **0** on failure, and 14 `audio_*` plus 7 `vani_*` entry points
  dereferenced it without a guard while their siblings all had one. The open-then-use
  sequence documented in `src/alsa.cyr`'s own header comment **SIGSEGV'd — reproduced as
  exit 139**, and it now exits 0. LOW because no shipped consumer is known to hit it.

- **`vani_ring_new` ignored `alloc()`'s 0 sentinel** (LOW, `src/buffer.cyr`) — total
  arena exhaustion wrote to address 0. Both allocations now checked. (The wider "16 of 16
  `alloc()` sites are unchecked" finding was re-scoped on verification: only 7 return raw
  pointers whose contract vani can honour; the rest cannot be fixed from vani. The
  reachable ones on the transfer and mixer paths are done.)

- **Stale comments and stale docs.** `snd_pcm_status` was described and buffered as
  192 bytes (it is **152** — the ioctl already encoded that and the suite already
  asserted it); `snd_ctl_elem_list` was described as 280 bytes (it is **80**);
  `audio_get_state` read the 4-byte `state` field with `load64`, pulling `pad1` into the
  high word — the UAPI documents only `reserved` as zero-filled, so that was unsound
  rather than untidy. New `AlsaPcmStatusLayout` enum pins the size and offsets, and an
  assertion ties the ioctl's size bits to the constant so they cannot drift apart again.
- **The cyrius stdlib fold-in was described as future work in eleven live locations** —
  README, CLAUDE.md ×4, `src/lib.cyr`, `src/alsa.cyr`, `cyrius.cyml`,
  `docs/architecture/overview.md`, the roadmap, and the plan doc itself. It **already
  completed**: `cyrius/lib/audio.cyr` no longer exists in the toolchain snapshot and
  cyrius bundles vani as `lib/vani.cyr`. All corrected; the plan doc is marked COMPLETED
  and kept as the historical record.
- **CLAUDE.md's own closeout step 3 was unrunnable.** "Review the linker's `dead:` lines
  after smoke build" cannot produce signal — `programs/smoke.cyr` calls nothing but
  `sys_write`, so all 108 public symbols show up dead. Replaced with the cross-scan that
  actually works, including the `&fn` fnptr references a bare `name(` grep misses.
  CLAUDE.md also had the dist sizes inlined (wrong since 1.1.0, and against its own rule
  that volatile state lives in `state.md`) and named `hwp[608]` as the largest stack
  allocation when `val[1224]` has been bigger since 0.3.0. The ADR index was missing
  ADR 0002.

### Changed — refactor

- **`_puti` was byte-identical in six programs** (verified by md5) and carried the
  `i64::MIN` defect stdlib fixed at **6.4.69**: `n = 0 - n` is a no-op at `i64::MIN`, so
  the loop never runs and only the sign byte prints. All six deleted; **68 call sites**
  now use stdlib `fmt_int`. No reachable failure existed — every call site passes small
  positive values — so this is duplication cleanup, not a bug fix.
- **`programs/vanitone.cyr` had the tree's only `break` inside a `while` declaring
  `var`**, a CLAUDE.md hard rule cyrlint cannot see. Rewritten to flag + `continue`.
  Convention hygiene — no miscompilation was ever observed at any pin vani has shipped.
  The first rewrite kept `while (w < frames)` and continued on the flag, which spins
  forever; the shipped version puts the flag in the loop condition, and termination is
  proved for full-progress, short-write and immediate-stall cases.

**Deliberately not done**, on the reviewers' own recommendation: the 17 agnos `#ifdef`
seams, the four `val[1224]` mixer preambles and the EPIPE retry blocks are **not**
factored (each was assessed and argued against); the five zero-call-site stdlib includes
are **not** removed (verified they do not shrink `dist/*.deps`); the seven now-redundant
ioctl sub-assertions are **kept** (they name the drifting field in the failure message,
which the full-equality assertions cannot).

### Added — tests

**259 → 775 assertions.** Reference coverage **33% → 97%** (36/108 → 106/109 functions,
5/8 → 8/8 files). Every fix above ships with a regression assertion, and the load-bearing
ones were **validated with negative controls** rather than assumed to work:

| Negative control | Result |
|---|---|
| Reintroduce the +2 `AlsaHwParam` offset | 14 assertions fail |
| Transpose the `HW_PARAMS`/`HW_REFINE` nr byte | 2 fail (old suite: 0) |
| Flip `WRITEI` from `_IOW` to `_IOR` | 2 fail (old suite: 0) |
| Revert S24_LE stride to `bit_depth / 8` | 2 fail |
| Revert the scratch buffer to per-call alloc | 4 fail |

Also corrected here: the **`AlsaHwParam` enum has 19 members, not the 17** the 1.1.4
audit and the roadmap both claimed.

### Verified

- Gates under pinned genuine **6.5.32**: `cyrius test` **775/775**, `cyrius lint`
  0 warnings / 0 untracked deferrals across all 20 gated files, `cyrius fmt --check`
  clean, `cyrius vet` `1 deps, 0 untrusted, 0 missing`, distlib regenerates clean,
  `CYRIUS_DCE=1` builds clean with **zero warnings** on x86_64 / aarch64 (valid stripped
  ARM ELF) / agnos, **all 9 programs build**, CI security pattern scan clean.
- Binary cost of the hardening: x86_64 506,816 → **511,192 B** (+4,376); aarch64
  744,232 → **744,512**; agnos 489,624 → **494,000**.
- **Benchmarks flat — and provably so.** `ring_200ms_playback` read 82.9 / 83.2 / 84.3 /
  84.8 / 85.1 / 85.4 / 88.8 / 90.1 µs across eight runs against the 83.8 µs 1.1.4 row.
  That spread is machine noise, not variance in vani: the only functions inside the timed
  batch are `vani_ring_reset` and `vani_ring_write`, and both are **byte-identical to
  1.1.4** (`vani_ring_new` did change, but is called once outside the timed region). The
  median run is recorded in `bench-history.csv`.
- **Downstream**: `cyrius-doom`, `cyrius-polyomino`, `cyrius-bb` and `mishran` all
  rebuild clean against the 1.2.0 `dist/vani-core.cyr`. `dhvani` fails to build, but
  **identically with and without the swap** (`undefined function 'http_body'`, which
  appears nowhere in vani) — pre-existing dhvani-side breakage, not a regression. dhvani
  still vendors vani 1.0.0.
- **CVE sweep**: the incremental window since the 1.1.4 sweep (2026-08-20) is **empty and
  confirmed empty**, not padded. Going deeper found no new exposure: `compat_ioctl` /
  32-bit is structurally unreachable, ALSA UAPI shows zero drift across every pin vani
  holds, PulseAudio/PipeWire remain N/A by construction, and cyrius 6.5.31 → 6.5.32 has
  zero security-tagged changes. **Correction to the 1.1.4 audit**: its "19 new in-window
  Linux kernel audio CVEs" undercounted — the window holds ~60 after excluding the
  already-dispositioned 07-19 batch. The disposition (none reachable through vani's ioctl
  surface) is unchanged.

Full sweep at [`docs/audit/2026-08-20-v1.2.0-audit.md`](docs/audit/2026-08-20-v1.2.0-audit.md).

## [1.1.4] — 2026-08-20

### Changed — cyrius pin 6.5.5 → 6.5.31

Twenty-six toolchain releases of catch-up. **Zero semantic source change** —
every `src/*.cyr` diff in this release is whitespace or comment text, and
`git diff -w` on both dist bundles reduces to the version stamp plus one
8-line comment cross-reference, which is the proof.

Resolved stdlib moved with the pin: **40 modules**, 24 of them changed, every
one byte-identical to `~/.cyrius/versions/6.5.31/lib` after `rm -rf lib &&
cyrius deps`. Bundled sub-libraries: **yukti 2.3.2 → 2.3.8**, **patra 1.12.12 →
1.13.9**, **sakshi 2.4.7 → 2.4.11**.

#### Binary-size attribution — a clean 2×2

`(cycc version) × (pinned stdlib snapshot)`, each axis varied independently via
hybrid `CYRIUS_HOME` prefixes, `CYRIUS_DCE=1`, x86_64:

| | stdlib 6.5.5 | stdlib 6.5.31 | Δ stdlib |
|---|---|---|---|
| **cycc 6.5.5** | 472,712 B | 502,720 B | **+30,008** |
| **cycc 6.5.31** | 476,808 B | 506,816 B | **+30,008** |
| **Δ cycc** | **+4,096** | **+4,096** | |

Perfectly orthogonal and exactly additive: the stdlib snapshot contributes
**+30,008 B** regardless of which compiler emits it, and the compiler
contributes **+4,096 B** regardless of which stdlib it is fed. Nominal 1.1.3
(both 6.5.5) → nominal 1.1.4 (both 6.5.31) is **+34,104 B**.

Unlike the 1.1.2 bump — where cycc version had *zero* effect on vani's emitted
bytes — this window does move them, but barely: the R+E LOAD segment grows
`0x64d00 → 0x65ce0` (**+4,064 B** of real text/rodata, rounded up to one 4 KiB
page in the file), and the RW segment is byte-identical (`0x15a60`/`0x16a60`).
Reachable-function count is unchanged at 1307; this is codegen density, not new
code.

**Where the +30,008 B actually went**, attributed by rebuilding one scratch tree
against four `CYRIUS_HOME`s that differ only in which sub-library is rolled back:

| Rolled back | `vani_smoke` | attributable |
|---|---|---|
| (none — all new) | 506,816 B | — |
| patra 1.13.9 → 1.12.12 | 494,464 B | **+12,352** |
| yukti 2.3.8 → 2.3.2 | 501,896 B | **+4,920** |
| sakshi 2.4.11 → 2.4.7 | 506,736 B | **+80** |
| all three | 489,440 B | +17,376 |

So **patra alone is 41 % of the growth — and it is 100 % dead code for vani**,
reachable only through yukti's `device_db`, which vani never enters. DCE NOPs
the bodies but its rodata survives (`strings` finds `PTRAH`, `patra: invalid
magic` in the binary). The residual ~+12,632 B is core stdlib: `alloc`
29,100 → 42,247 B, `freelist` 5,967 → 26,448 B, `io` 24,707 → 32,082 B, `fs`
13,370 → 25,553 B on disk. **No vani function moved dead → live.**

Other targets: aarch64 677,336 → 744,232 B; agnos 451,584 → 489,624 B. Both
build clean, agnos with **zero warnings — at both ends of the bump**. That last
point corrects an expectation carried from the 1.1.2 audit: the 15 stdlib
`lib/yukti.cyr` warnings it documented were already resolved upstream *before*
6.5.5, so 1.1.4 neither introduced nor fixed them.

#### `cyrius build` reads the pinned snapshot, not vendored `lib/`

First established by the 1.1.2 audit (canary function in `lib/alloc.cyr`) and
re-confirmed here by a harsher test — appending a deliberate **syntax error** to
`./lib/tagged.cyr` and rebuilding **succeeded**, byte-identical. `include
"lib/…"` resolves from `$CYRIUS_HOME/versions/<pin>/lib`; the vendored `./lib/`
is consulted only to emit the `./lib/ shadows version-pinned …` warning. So
`lib/` is editor/IDE support, and **the `cyrius = "X.Y.Z"` pin is the real
supply chain** — which is also why the 2×2 above had to vary the pin rather
than swap `lib/` contents. Promoted out of the audit doc into
[`docs/development/state.md`](docs/development/state.md), since it lived only in
an audit appendix and is load-bearing for anyone reasoning about vani's
dependencies.

#### `dist/*.deps` sidecars got more complete

`dist/vani.deps` 15 → **21** leaves (`+freelist`, `+process`, `+patra`,
`+atomic`, `+sync`, `+thread_local` — the yukti/patra transitive chain that was
previously under-reported); `dist/vani-core.deps` 3 → **4** (`+syscalls`, which
`src/alsa.cyr` plainly needs for `syscall(SYS_IOCTL, …)` and `sys_open`, and
which 1.1.1's 15→3 tightening had over-trimmed). Consumers' `cyrius deps` reads
these, so this is a real fix for downstreams that vendor the bundles.

This also **closes 1.1.2 audit finding #4** (the cosmetic `undefined function`
warnings dist-bundle consumers saw out of `lib/yukti.cyr`): with the expanded
sidecar the default resolve path emits none, where `cyrius build --no-deps`
still reproduces the old `fl_alloc` / `fl_free` / `exec_vec` / `exec_capture`
set. The trade-off is that `patra` now appears in `dist/vani.deps`, so
consumers resolving through it inherit patra's dead weight — noted in the audit
as an upstream item (yukti's `device_db` would ideally be a separate optional
fold).

### Fixed

- **CI format gate was silently inverted by the toolchain bump.** The step ran
  `diff <(cyrius fmt "$f") "$f"`, which was correct through 1.1.3. Somewhere in
  the 6.5.6–6.5.31 window `cyrius fmt <file>` changed to format **in place** and
  print nothing, so the gate compared an empty stream against every file — a
  guaranteed red, and on a writable checkout it silently rewrote sources (it
  rewrote six of vani's during this release's investigation). Restored to
  `cyrius fmt <file> --check`, which exits 0/1 and writes nothing. The bare
  `cyrfmt --check` binary is **not** an equivalent substitute: it reported CLEAN
  on the same six files `cyrius fmt --check` correctly flagged, so it is the
  weaker check and CI must not use it.
- **Formatter reflow applied** — the drift the repaired gate then found:
  continuation lines of multi-line call arguments re-indent 4 → 6 spaces.
  59 insertions / 59 deletions across `src/alsa.cyr`, `src/device.cyr`,
  `src/mixer.cyr`, `programs/latency_test.cyr`, `tests/tcyr/vani.tcyr`,
  `tests/bcyr/vani.bcyr`. Whitespace only, idempotent on a second pass, and the
  emitted binary is byte-identical across it.
- **Last untracked lint deferral closed** (`src/alsa.cyr`). cyrlint flags a
  TODO/follow-up comment carrying no cross-reference; vani's one hit was a stale
  sentence claiming the `xferi[16]` → `xferi[24]` correction was "filed as audit
  follow-up for the next P(-1) sweep". That sweep ran and closed it at **0.3.0**.
  The comment now cross-references `docs/audit/2026-04-30-audit.md` and the
  0.3.0 entry. This is cleanup, not toolchain-forced — cyrlint's output on
  vani's sources is **byte-identical between 6.5.5 and 6.5.31** (2 `sys_open`
  notes, 1 deferral, 0 warnings under both), so the bump adds no new lint
  surface. CI's lint gate now fails on untracked deferrals as well as warnings,
  since cyrlint itself exits 0 on them.

### Verified

Full sweep at [`docs/audit/2026-08-20-v1.1.4-audit.md`](docs/audit/2026-08-20-v1.1.4-audit.md)
— this also **closes the audit gap 1.1.3 left** (it shipped without one), so the
sweep covers the combined `6.4.67 → 6.5.31` distance.

- **ALSA UAPI re-pinned from scratch** against kernel `7.1.8-arch1-3` with a
  generated C probe, plus a cross-arch leg re-running the same pins as
  `_Static_assert`s under `clang --target=aarch64-linux-gnu` and
  `riscv64-linux-gnu` (negative control verified). **18/18 ioctl numbers, 11/11
  struct sizes, 40/40 field offsets clean.** One divergence found —
  `enum AlsaHwParam` numbers the 14 interval-group params **+2 above the UAPI**
  (`CHANNELS` 12 vs 10, `RATE` 13 vs 11). It has **no wire impact**: all 12 use
  sites compute `PARAM - FIRST_INTERVAL`, so the offset cancels, and `rmask` is
  written all-ones rather than `1 << PARAM`. Deliberately **not fixed here** —
  a UAPI constant edit would forfeit this patch's "bytes moved only because the
  stdlib moved" proof, and CLAUDE.md says one change at a time. Filed **P1** in
  the roadmap with the four regression assertions that would have caught it.
- **CVE sweep, 2026-07-19 → 2026-08-20, host kernel 7.1.8.** 19 new in-window
  Linux kernel audio CVEs; **zero triggerable through vani's ioctl surface.**
  Closest approach is **CVE-2026-74498** (`sound/usb/endpoint.c`, USB-audio
  `fill_max` DMA overrun) which runs directly beneath vani's `HW_PARAMS` call —
  vani is the victim with no mitigation available, since `fill_max` lives below
  the ALSA UAPI boundary. Fixed in 7.1.8; **the host is exactly at 7.1.8, so
  verified-patched with zero margin.** Downstreams below 7.1.8 on the 7.1 line
  are exposed when opening USB audio. Also noted: **CVE-2026-64490** makes
  virtio-snd a new attack-surface class for the mixer path, which prior sweeps
  (physical cards only) did not consider. cyrius itself has zero public
  advisories.
- Gates re-run from a clean tree (`rm -rf build lib && cyrius deps`) under a
  hybrid `CYRIUS_HOME` pinned to genuine **6.5.31** binaries — necessary because
  a 6.5.32 toolchain landed on the dev box mid-release and repointed
  `~/.cyrius/{bin,lib,current}`. `cyrius test` **259/259**, `cyrius lint`
  **0 warnings / 0 untracked deferrals** across all 20 gated files, `cyrius fmt
  --check` 0 drift, `cyrius vet` `1 deps, 0 untrusted, 0 missing`, distlib drift
  limited to the version stamps + the whitespace reflow, `CYRIUS_DCE=1` builds
  clean on x86_64 / aarch64 (valid stripped ARM ELF) / agnos, security pattern
  scan clean, and all 8 real-HW programs build. The clean-room `vani_smoke` is
  **byte-identical** to the working-tree build. API surface holds at **108**
  public fns, matching `docs/api-surface.snapshot` exactly — no drift, as a
  patch requires; core holds at 24.
- Incidentally A/B'd along the way: cycc **6.5.31 and 6.5.32 emit a
  byte-identical `vani_smoke`**, so the accidental 6.5.32 exposure changed
  nothing — but every number reported here was re-measured under 6.5.31.
- **Real HW, dev box (HDA Generic + HDMI + ACP):** `vani_devices` under yukti
  2.3.8 enumerates all **8 PCM endpoints** across cards 0/1/2 and matches the
  documented baseline **exactly** — same cards, devices, directions, drivers,
  names and `hw_id`s. The yukti 2.3.2 → 2.3.8 bump does not disturb discovery.
  PCM open returned the documented non-session EACCES (the `/dev/snd/*` nodes
  are `root:audio` and the logind ACL grants `sddm`, not this shell) and all 8
  programs degraded closed with no crash. All 9 programs build with 0 warnings.
  No audible tone was pushed at 1.1.4 for that same access reason; the last
  audible confirmation remains cyrius-doom 0.30.5 (2026-06-29).
- Benches within run-to-run noise of the `31d5f08` (1.1.2) row across three runs
  on the pinned toolchain: `ring_200ms_playback` 83.9 / 85.9 / 85.6 µs (prior
  row 84.1 µs), `ring_write_64b` 160-168 ns (167), `ring_read_64b` 316-327 ns
  (328), `hwp_init_any` 934-956 ns (991). Measured on a machine under heavy
  concurrent load, and nothing in this bump touches a benched code path. New
  `bench-history.csv` row appended.

## [1.1.3] - 2026-08-02

### Changed — cyrius pin 6.4.67 -> 6.5.5

Toolchain catch-up across the whole desktop stack, cut together so the next burn runs binaries built
by ONE compiler rather than 6 different ones.

⚠ **The pin was documentation, not enforcement.** `cyrius build` compiles with the INSTALLED `cycc`,
prints a `toolchain drift` warning, and carries on — so this project was already being built by 6.5.5
before this bump. Verify provenance with `~/.cyrius/versions/<pin>/bin/cyrius` when it matters.

⭐ What the gap actually contained, for a reader deciding whether to care:
- **6.5.1** made overload-suffix arity a hard **error** where it used to warn. Latent arity
  mismatches are now build failures instead of silently-wrong code — good, and the reason this
  sweep surfaced real defects elsewhere in the stack.
- **6.4.75** fixed `fn_table` growth past 8192 silently corrupting six fn-indexed side tables.
- **6.5.0** added file-scoped `private` / per-item `public` — the first real answer to this
  ecosystem's duplicate-`fn`-silently-shadows hazard.
- **6.4.82** completed the agnos GPU syscall wrapper band to `#82`-`#95`, so `sys_gpu_shader_op`
  (#92) and `sys_gpu_modeset_op` (#93) no longer need a raw `syscall()` behind an `#ifdef`.

### Verification

Host + `--agnos` builds green; 1 suite passes; `distlib` regenerated.


## [1.1.2] — 2026-07-19

### Changed

- **cyrius pin `6.4.49` → `6.4.67`.** Toolchain + stdlib refresh only — **zero
  source lines changed**. Proven inert by a 2×2 A/B over `(cycc version) ×
  (stdlib snapshot)` with each axis varied independently via hybrid
  `CYRIUS_HOME` prefixes: the emitted `vani_smoke` is **byte-identical across
  cycc versions** and depends *only* on the stdlib snapshot
  (`cycc 6.4.49 + lib 6.4.67` == `cycc 6.4.67 + lib 6.4.67` == 468,456 B;
  `cycc 6.4.49 + lib 6.4.49` == `cycc 6.4.67 + lib 6.4.49` == 456,072 B; `cmp`
  clean both ways). Every codegen entry in 6.4.50–6.4.67 — the Win64 ECALLPOPS
  ≥10-arg fix, the SIMD tail-call and cx forward-call repairs, the f64/f32
  scalar work, the panic-mode rework — therefore misses vani's emitted bytes
  entirely. Every syscall wrapper vani calls is byte-identical across the two
  trees, including *both* `sys_open` shapes (Linux `(path, flags, mode)` and
  agnos `(name, namelen, flags)` — the 1.1.1 fix stays correctly gated at
  `src/alsa.cyr:481`, `:501`, `src/mixer.cyr:97`) and the agnos sovereign
  `sys_snd_*` #64-69 band; `SYS_IOCTL` is unchanged (x86 16 / aarch64 29), so
  all 20 raw `syscall(SYS_IOCTL, …)` sites (13 in `src/alsa.cyr`, 7 in
  `src/mixer.cyr`) are untouched — they span 15 distinct ioctl numbers of the
  18 pinned (`RESET`, `PAUSE` and `CARD_INFO` are pinned but never issued). The
  new agnos GPU
  band (#82/#83, which alias `rename`/`mkdir` on Linux) is file-level gated in
  `lib/syscalls.cyr` and unreachable from vani.
- **`build/vani_smoke` grew 456,072 → 468,456 B (+12,384, +2.7%) on x86_64**;
  1186 → 1237 unreachable fns, 319,474 → 329,475 B NOPed. Pure stdlib growth,
  not vani growth — no vani function moved dead→live. aarch64 is 677,184 B
  (528,072 B NOPed); agnos grew 430,768 → 447,248 B (+16,480), the same
  stdlib-growth story. `state.md`'s `~308,857 B NOPed` row was a v1.0.0-era
  figure already stale at 1.1.1 (true 6.4.49 value: 319,474 B) and is replaced
  with measured values; the binary size CLAUDE.md names as a release metric is
  now recorded there for the first time.
- **`yukti 2.2.9` → `2.2.10`: version stamp only** — the resolved bundle diffs
  by exactly one line (`# Version:`), so `vani_open_yukti`'s entire call surface
  is bit-stable. **`patra 1.12.9` → `1.12.12` is genuinely additive** (CAS-gated
  migration off hardcoded thread-local slots onto cyrius 6.4.65's
  `thread_local_alloc()`, based at 16), but reaches vani only through yukti's
  `device_db`, which vani never enters — every `patra_*` symbol and
  `thread_local_alloc` DCE-strips as dead while the three yukti audio accessors
  stay live. vani hardcodes no thread-local slot, so the collision class the
  6.4.65 allocator closes never applied here. **18 of the 40 resolved modules
  differ** between the two trees; besides yukti and patra the notable ones are
  `thread_local` (the module carrying that allocator work), `alloc` (+ its
  `_agnos`/`_macos`/`_windows` variants), `chrono`, `io`, `sakshi`, `syscalls*`,
  and `args_macos`. Still 40 modules total — no new stdlib dependency, and
  `[deps] stdlib` in `cyrius.cyml` is unchanged.
- **One user-visible behavior delta, in a range nothing reaches.** cyrius
  **6.4.50** raised `ALLOC_MAX` 256 MiB → 2 GiB (`lib/alloc.cyr:169`, `0x10000000` →
  `0x80000000`), so `vani_ring_new` for capacities in (256 MiB, 1 GiB] — under
  vani's own `VANI_RING_MAX_BYTES` ceiling of 1 GiB (`src/buffer.cyr:31`) — now
  allocates for real where it previously returned a ring with a NULL payload.
  256 MiB is ~23 minutes of 48 kHz stereo S16; no shipped call site and no
  realistic consumer enters the window, and the change fails in the safe
  direction. (The stdlib's own inline comment credits v6.4.51; the installed
  6.4.50 snapshot already carries the new value, so 6.4.50 is the real landing.)
- **`dist/vani.cyr` and `dist/vani-core.cyr` are byte-identical to 1.1.1 apart
  from the version stamp** (82,799 B / 2251 lines and 34,653 B / 939 lines,
  both unchanged); the `.deps` sidecars are unchanged at 15 / 3 leaves — no
  repeat of 1.1.1's `core.deps` churn. API surface holds at **108** public fns,
  matching `docs/api-surface.snapshot` exactly — no drift, as a patch requires.

### Verified

- Gates re-run under 6.4.67 from a clean tree (`rm -rf build lib && cyrius
  deps`): `cyrius test` **259/259**, `cyrius lint` **0 warnings** across all 20
  gated files, `cyrius fmt` 0 drift, `cyrius vet` `1 deps, 0 untrusted, 0
  missing`, distlib drift limited to the two version stamps, `CYRIUS_DCE=1`
  builds clean on x86_64 / aarch64 (valid stripped ARM ELF) / agnos, and all 8
  real-HW programs build. cyrlint's output is **byte-identical** between 6.4.49
  and 6.4.67 (3 notes, 1 untracked deferral, 0 warnings under both), so the
  bump adds no new lint surface and CI's `^\s*warn ` gate is unaffected. CI and
  release read the pin from `cyrius.cyml` — no hardcoded version in either
  workflow.
- Benches within run-to-run noise of the `59dd681` baseline across three runs:
  `ring_200ms_playback` 82.7 / 83.6 / 84.1 µs (baseline 82.96 µs),
  `ring_write_64b` 167 ns, `ring_read_64b` 328 ns, `hwp_init_any` 991 ns,
  `negotiate_format_pick` 10 ns. Since the compiled bytes are provably
  identical to 1.1.1's, the spread is machine state and is explicitly **not**
  triaged as growth-tax. New `bench-history.csv` row appended.
- **ALSA UAPI re-pinned from scratch** against `linux-api-headers 7.1-1`
  (running kernel 7.1.3): a generated C probe confirms all **18** pinned ioctl
  numbers and all **8** pinned struct *sizes* match byte-for-byte — **0
  mismatches**, including the v1.0.0 PAUSE correction. Of those 8, six map to
  exact in-tree buffers (`hwp[608]`, `swp[136]`, `xferi[24]`, `info[272]`,
  `list[80]`, `val[1224]`); `snd_ctl_card_info` has no buffer (never issued),
  and `snd_pcm_status` is over-allocated as `var status[192]` against a real
  152 — safe, but the comment at `src/alsa.cyr:910` contradicts the correct
  table entry at `:79` and is filed for 1.2.0. Eight in-window Linux kernel audio
  CVEs (plus three Windows `usbaudio.sys` ones, N/A — vani has no Windows
  target) published 2026-06-25 → 2026-07-19; none is triggerable through
  vani's ioctl surface.
  Closest approach is CVE-2026-64134 (`sound/core/pcm_lib.c`, bogus `iov_iter`
  for silencing), doubly unreachable — the kernel gates on
  `runtime->silence_size > 0` and vani hard-zeroes both `SWP_SILENCE_THRESHOLD`
  and `SWP_SILENCE_SIZE` in every SW_PARAMS (`src/alsa.cyr:658-659`), and the
  NULL deref is RISC-V-specific. cyrius itself has zero NVD entries. Full
  triage in [`docs/audit/2026-07-19-v1.1.2-audit.md`](docs/audit/2026-07-19-v1.1.2-audit.md).
- Real-HW: `vani_devices` enumerates all **8 PCM endpoints** on the dev box
  under yukti 2.2.10, matching the documented baseline exactly. PCM open
  returns the documented non-session EACCES (nodes are `root:audio`; the shell
  has no `audio`-group / logind-ACL grant), and every program degrades closed —
  unchanged behavior, not a regression.
- **Correction to 1.1.1's release note.** 1.1.1 claimed agnos "builds clean".
  It does build (`OK`), but emits **15 warnings, all originating in stdlib
  `lib/yukti.cyr`** — 8 duplicate-symbol (`SYS_SOCKET`/`CONNECT`/`BIND`/
  `RECVFROM`/`SETSOCKOPT`/`PPOLL`/`STATFS`/`NEWFSTATAT`), 6 syscall-arity
  (`sys_mount` ×3, `sys_rmdir`, `sys_unlink`, `sys_stat`), 1 undefined
  (`sys_umount2`). All sit in storage/network enumerators vani never calls, all
  dead-strip, and the set is **identical under yukti 2.2.9 and 2.2.10**
  (A/B'd via hybrid `CYRIUS_HOME` prefixes) — this bump neither introduced nor
  fixed any of them. Tracked as an upstream yukti item, not a vani defect.

## [1.1.1] — 2026-07-11

### Changed

- **cyrius pin `6.4.10` → `6.4.49`.** Staging bump ahead of the cyrius
  6.4.50 vani fold-in. The `6.4.10 → 6.4.49` delta is additive from vani's
  vantage — no source change was required to build clean. Builds + tests
  green on x86_64, aarch64 (cross), and agnos (`--agnos`).
- **`dist/vani-core.deps` tightened `15 → 3` stdlib leaves** (`string`,
  `alloc`, `tagged`). Not a behavior change: 6.4.49's `distlib` records the
  minimal transitive *roots* for the single-module core profile instead of
  6.4.10's flattened closure — `alloc`/`string` already pull `syscalls` (and
  the rest) transitively, so a consumer's `cyrius deps` resolves the identical
  set. `dist/vani.deps` (full profile) is unchanged at 15. Both `.cyr`
  bundles are byte-identical to 1.1.0 apart from the version stamp + the
  mixer fix below.

### Fixed

- **`vani_mixer_open` used the Linux 3-arg `sys_open` shape on agnos (P1,
  correctness — fails safe today).** `src/mixer.cyr` called
  `sys_open(path, 2, 0)` unconditionally. On Linux that is
  `(path, O_RDWR=2, mode=0)` — correct. On agnos `sys_open` is the
  length-carrying `(name, namelen, flags)` shape, so the same call passed
  `namelen = 2` / `flags = 0`, mis-opening a 2-byte garbage path `AO_RDONLY`
  instead of the control node. There is **no `/dev/snd/controlC{N}` on
  agnos** (the sovereign `snd_*` #64-69 band is output-only, no control
  surface), so the site could never succeed there and failed for the wrong
  reason. Fixed by an `#ifdef CYRIUS_TARGET_AGNOS` branch that **fails closed**
  (`VANI_ERR_MIXER_OPEN`) until a control syscall band lands, mirroring
  `audio_open_capture`'s agnos branch in `src/alsa.cyr`; the Linux `#else`
  path is unchanged. Same conversion family as the cyrius `file_open` /
  sakshi `_sk_open` agnos-RDWR bug. Compile-verified on all three targets;
  no public API or Linux-behavior change.

### Verified

- Gates under the new pin: `cyrius build` (x86_64 + `--aarch64` ELF +
  `--agnos`) clean, `cyrius test` **259/259**, `cyrius lint` / `cyrius fmt
  --check` / `cyrius vet` clean, distlib drift limited to the intended mixer
  `#ifdef` + version stamp + `core.deps` root-set. `cyrius bench`
  `ring_200ms_playback` 81.8 µs — within noise of the ~80.9 µs baseline
  (mixer open touches no bench path). No new ALSA / sound CVEs actioned this
  patch; the change removes a malformed agnos syscall (net defense-in-depth).

## [1.1.0] — 2026-07-10

### Added

- **Non-blocking sink API for multi-proc audio — `audio_write_nb` + `audio_avail`.**
  A blocking `audio_write` holds the CPU with preemption disabled for a whole block
  on agnos (the kernel cannot preempt a blocking syscall — the shared per-CPU syscall
  kstack, the *serial-kstack invariant*), which starves a concurrent producer process.
  `audio_write_nb(dev, buf, frames)` hands the kernel `snd_write`'s NONBLOCK bit
  (a4 bit0, `sys_snd_write_nb` #66) so it accepts only what fits in the DAC ring right
  now and returns immediately; `audio_avail(dev)` reports the ring's free frames
  (`sys_snd_avail` #69, non-blocking). A cooperative caller pairs the two — write when
  there's room, `sched_yield` #44 to donate the slice when there isn't — so two procs
  can share the one hardware writer without one blocking the other. agnos-only; on
  Linux (real preemption) `audio_write_nb` delegates to `audio_write` and `audio_avail`
  reports "always room" (the blocking write paces). First consumer: the mishran mixer's
  cooperative `msh_router_pump`, ~~proven two-proc on agnos (client → loopback → mixer →
  vani → HDA, non-silent wav)~~. No public breaking change — `audio_write` is unchanged.

  ⛔ **RETRACTED 2026-08-03 — FALSE GREEN, produced by the `MISHRAN_DUPLEX_SELFTEST` kernel
  hook's `net_ip = 0x7F000001` assignment.** agnos puts `net_ip` in an outbound SYN's SOURCE, so
  a client dialling 127.0.0.1 on an ordinary boot gets its SYN-ACK addressed to `net_ip`,
  `tcp_find_conn` never matches, and the connect dies; the hook forced src == dst so the
  handshake closed only under it. Hook, its `build.sh` define and
  `mishran-duplex-audio-smoke.sh` are deleted — do not look for the script. **The API shipped in
  this version is unaffected**: `audio_write_nb` (#66 NONBLOCK) and `audio_avail` (#69) are real,
  frozen and unchanged, and the single-proc `vanitone` agnos validation elsewhere in this file is
  honest. What is void is the specific claim that two procs were demonstrated sharing the
  hardware writer on agnos — that must be re-established over the agnos socket (`anu`), the
  local transport that replaces TCP-on-loopback. See agnos
  `docs/development/planning/ipc.md` §9-§10 and mishran's `[0.4.1]` CHANGELOG retraction.

## [1.0.0] — 2026-07-06

**Stable.** The full `vani_*` public surface (106 symbols) is frozen under
SemVer. This is a **drop-in upgrade** for every existing consumer — no
consumer-facing breaking changes (see **Breaking** below).

### Added

- **Full-surface consumer validation — `dhvani` 2.1.2.** dhvani's
  `src/playback.cyr` bridges its f64 `AudioBuffer` ↔ vani's interleaved
  S16/S24/S32 PCM, exercising the full device path live:
  `vani_open_playback` / `vani_open_capture`, `vani_ring_new` / `_write` /
  `_read`, `vani_play` / `vani_play_from_ring`, `vani_record` /
  `_record_to_ring`, `vani_configure`, `vani_format_new`, `vani_alsa_for`,
  `vani_start`, `vani_close`. This clears the last v1.0 blocker — before
  dhvani the full `vani_*` surface had **zero** live-consumer validation
  (only the 22-symbol `audio_*` core was consumer-proven, via doom /
  polyomino / bb). The two remaining consumer-unvalidated corners
  (`vani_open_yukti`, `src/mixer.cyr`) stay internally test-covered.
- **Core-sink consumer — `mishran` 0.2.0** (the AGNOS software audio mixer /
  routing daemon) wires vani as its single hardware writer:
  `msh_router_open` / `_pump` (with `-EPIPE` XRUN recovery) / `_close` over a
  vendored `vani-core.cyr`. **Verified on real hardware** (2026-07-06); degrades
  clean without `audio`-group access.
- **`test_pause_ioctl_encoding`** regression assertion (test count 258 → 259).

### Changed

- **cyrius pin `6.4.3` → `6.4.10`.** The `6.4.x` delta is the SIMD-compute
  arc (f32/int SIMD, AVX2) — purely additive, unused by vani — plus the
  6.4.10 top-level-bare-array sizing fix (a **no-op** for vani: all `var X[N]`
  are function-local) and the bench-CSV µs 10× bug fix (CSV rows trustworthy
  again). Builds clean on x86_64 / aarch64.
- **API-surface baseline reflowed + refrozen at 106.** `audio_set_params_full`
  has been arity **6** since v0.3.0, but its 2-line signature made
  `cyrius api-surface` mis-record it (`/5`, then drop it entirely). Reflowed
  to one line so the tool captures `audio_set_params_full/6`; the frozen v1.0
  baseline (`docs/api-surface.snapshot`) now matches the real surface exactly.
  **No behavior or arity change** — a tooling/baseline correction only.

### Fixed

- **`SNDRV_PCM_IOCTL_PAUSE` mis-encoded (LOW, dormant).** Was `0x00404145`;
  kernel `_IOW('A', 0x45, int)` = `0x40044145` (the `64` sat in the size
  field where the WRITE-dir bit belongs — the WRITEI/READI `_IOC` size-class
  the 2026-04-30 audit fixed). Harmless today (PAUSE has no wrapper and is
  never invoked), corrected + regression-pinned so a future `audio_pause()`
  inherits a correct number. Surfaced by the v1.0 CVE/ABI research sweep.

### Verified

- P(-1) / closeout audit: [`docs/audit/2026-07-06-v1.0.0-audit.md`](docs/audit/2026-07-06-v1.0.0-audit.md).
- `cyrius test`: **259 passed, 0 failed**. `lint` 0 warnings, `fmt --check`
  clean, `vet` clean, `distlib` drift byte-clean, `api-surface` 106 exact.
- ALSA / `sound/*` CVE sweep 2026-05-01 → 2026-07-06: no CVE triggerable
  through vani's ioctl surface (CVE-2026-53242 `snd_pcm_drain` is
  reached-but-not-triggerable — vani never links streams; USB / control-ADD
  CVEs N/A by construction).

### Breaking

- **None for any consumer.** The single pre-1.0 breaking change on record
  (`vani_open_yukti` `(desc, direction)` → `(desc)`, at v0.3.0) affected a
  non-functional stub with no consumers. `audio_set_params_full` has been
  arity 6 since v0.3.0 (the baseline `/5` was a signature-parse artifact, not
  a real signature). Upgrading from any 0.9.x to 1.0.0 is drop-in.

### Security

- Dormant `SNDRV_PCM_IOCTL_PAUSE` mis-encoding corrected (see **Fixed**).
- External-data paths re-reviewed: `vani_open_yukti` validates the descriptor
  and rejects out-of-range direction; XRUN recovery is bounded; ring/format
  math is bounded by `AUDIO_FRAMES_MAX` / `VANI_RING_MAX_BYTES`.

## [0.9.9] — 2026-07-04

**Post-fold cleanup — vani is now ALL-STDLIB.** vani 0.9.8 + yukti 2.2.8 + patra
1.12.8 landed in the **cyrius 6.4.3** stdlib, so the transitional git overrides
are retired and vani consumes the sovereign stdlib directly.

### Changed

- **cyrius pin `6.4.2` → `6.4.3`** (the release that bundles vani/yukti/patra).
- **Dropped the `[deps.yukti]` and `[deps.patra]` git overrides** — both are now
  stdlib modules. Added `yukti` + `patra` (and patra's transitive `atomic` /
  `sync` / `thread_local`) to `[deps].stdlib`. Builds clean on x86_64 / aarch64 /
  `--agnos` (on agnos, patra is excluded via yukti's `#ifndef`-gated `device_db`,
  so the full `vani_*` API still resolves to the sovereign HDA path).

### Removed

- **The committed `cyrius.lock`** and the CI lock-integrity steps (the
  `Lock file present` guard + `cyrius deps --verify`). Those anchored the
  now-gone git overrides; with zero git deps the supply chain is pinned by the
  cyrius toolchain version. Matches the all-stdlib pattern of `sakshi` / `bayan`.

**Full `vani_*` device API now builds + runs on AGNOS** (0.9.7 shipped only the
lean vani-core `audio_*` shim). Proven end-to-end: `vani_open_playback` → yukti
enumeration → `audio_open_playback` → `sys_snd_*` → the sovereign HDA DAC
(QEMU play_tone, non-silent wav).

### Changed

- **`[deps.yukti]` `2.2.7` → `2.2.8`** — yukti 2.2.8 adds an agnos branch to
  `yukti_audio_devices()` (reports the one fixed HDA endpoint instead of walking
  `/dev/snd` + `/proc/asound`, which don't exist on agnos), plus agnos stubs for
  the Linux-only syscall constants its enumerator modules reference.
- **`[deps.patra]` marked `target = "linux"`** (tag stays `1.12.7`) — patra
  (yukti's `device_db` backend) is Linux-only; `target = "linux"` drops it from
  the agnos build (agnos has no device-history store; yukti 2.2.8 gates `device_db`
  off there to match). It materializes normally for vani's Linux build.
- **Added `atomic` / `sync` / `thread_local` to `[deps].stdlib`** — patra 1.12.7's
  transitive stdlib requirements, which the cyrius 6.4.x strict transitive-dep
  check now requires named explicitly (they were tolerated implicitly under the
  old pin). All three have agnos branches, so they are target-safe.

### Notes

- Both audio paths now work on agnos: the lean **`dist/vani-core.cyr`** shim
  (what `cyrius-doom` consumes) and the **full `vani_*` API** via yukti. On agnos
  yukti reports a single fixed HDA endpoint — multi-device enumeration is a
  Linux-only concern (agnos has one audio output).
- **Release ordering:** yukti **2.2.8** must be tagged before/with this vani cut
  (the `[deps.yukti]` git tag resolves against it); local verification used a
  `path = "../yukti"` override, dropped from the committed manifest.

## [0.9.7] — 2026-07-04

### Added

- **AGNOS backend for the `audio_*` PCM shim** (`src/alsa.cyr`, the
  `[lib.core]` / `dist/vani-core.cyr` profile). Every seam function gains a
  `#ifdef CYRIUS_TARGET_AGNOS … #else … #endif` split (the sanctioned
  `cyrius/lib/net.cyr` per-function-branch shape): the Linux ALSA ioctl
  machinery becomes `#else`-only, and the agnos branch calls the sovereign
  `snd_*` syscall band (`#64-69`) directly — `audio_open_playback` →
  `sys_snd_open`, `audio_set_params(_full)` → `sys_snd_config` (format
  encoded `(bit_depth<<8)|channels`, e.g. `0x1002` = S16 stereo),
  `audio_write` → `sys_snd_write`, `audio_drain` → `sys_snd_drain`,
  `audio_close` → `sys_snd_close`. `prepare`/`start`/`drop`/`resume`/
  `set_sw_params` are agnos no-ops (the BDL ring self-paces); `open_capture`/
  `read` fail closed (no input band yet); `get_state` reports RUNNING. The
  handle struct is unchanged (fd/rate/channels/bit_depth); on agnos the "fd"
  slot is the `snd_id` (0..3). The full wrapper `vani_*` API flows through
  these, so **any vani-core consumer plays audio on agnos** — the same path
  `cyrius-doom` should consume instead of its hand-rolled `sys_snd_*` calls.
  `SYS_IOCTL` is undefined on agnos, so the Linux bodies **must** be fully
  `#else`-wrapped (not early-return) — hence every ioctl fn is branched.
- **`programs/vanitone.cyr`** — a Gate-4 bring-up proof: opens playback,
  configures 48k/16/2, blocking-streams a 1.5 s 440 Hz square (integer-only
  synthesis — no `f64`/SSE, so it runs on agnos ring-3 today), drains, closes.
  Built as a doom-style `dist/vani-core.cyr` consumer, it is **QEMU-validated
  on agnos** (`agnos/scripts/vani-tone-smoke.sh`: intel-hda wav capture,
  `RMS=2771 PEAK=4448`, `hda: output path enabled / stream running`).

### Changed

- **cyrius pin `6.3.5` → `6.4.2`** — for the `sys_snd_*` #64-69 peer (frozen
  audio ABI, cyrius 6.4.2) the agnos backend binds to, plus the
  `CYRIUS_TARGET_AGNOS` predefine that gates it.

### Notes

- The **full `vani_*` API does not yet build `--agnos`**: `src/device.cyr`
  pulls the **yukti** audio enumerator, which isn't agnos-ported (it uses
  `SYS_IOCTL` + wrong-arity `sys_stat`/`sys_mount`/`sys_rmdir` on agnos). The
  agnos-consumable path is therefore **`dist/vani-core.cyr`** (the `audio_*`
  shim, no yukti), exactly as `cyrius-doom` consumes it. A yukti agnos-port is
  the follow-on that unblocks the full multi-device API on agnos.

## [0.9.6] — 2026-06-29

### Changed

- **cyrius pin `6.2.1` → `6.3.5`** (ecosystem-wide stdlib pin sweep onto the
  current toolchain — matches patra `1.12.7`, which moved to the same pin).
  Clears the build-time pin-drift warning against the installed `cycc` 6.3.5.
- **`[deps.yukti]` `2.2.4` → `2.2.7`.** 2.2.7 namespaces yukti's error enum
  (`ERR_*` → `YUKTI_ERR_*`), which **clears the `ERR_TIMEOUT` duplicate-symbol
  collision** vani's build previously emitted (old yukti `ERR_TIMEOUT = 9` vs.
  stdlib sakshi `ERR_TIMEOUT = 5`, conflicting values). vani calls only
  `yukti_audio_*`, so the breaking rename is non-breaking here — verified zero
  bare yukti `ERR_*` references in `src/`, `programs/`, `tests/` (the two
  `ERR_YUKTI_DESCRIPTOR` hits are assert message strings; the real symbol is
  vani's own `VANI_ERR_YUKTI_DESCRIPTOR`).
- **`[deps.patra]` `1.9.5` → `1.12.7`.** Source-compatible for vani: the 9
  `patra_*` symbols yukti's device_db references have byte-identical signatures
  across 1.9.5 → 1.12.7, and vani never exercises the device_db path (only the
  `yukti_audio_*` enumerator). patra's internal `TK_*` → `SQLT_*` rename and
  `.patra` on-disk format change (1.10–1.12) are confined to patra internals.
- **Added `chrono` to `[deps].stdlib` and the `src/lib.cyr` include chain
  (before `yukti`).** Load-bearing for this bump: yukti ≥ 2.2.6 routes its
  device_db timestamps through `chrono.clock_epoch_secs()`, and cyrius **6.3.2
  promoted a reachable call to an undefined function from a warning to a hard
  compile error**. Without `chrono`, the yukti bump would fail the build
  outright. vani's own `src/*.cyr` call no chrono symbols — the dependency is
  purely transitive via yukti.
- **Restored unconditional `cyrius deps --verify` in CI and release.** The
  Cyrius 6.0.1 lockfile-truncation workaround — skip hash verification when
  `cyrius.lock` is empty (`ci.yml`, `release.yml`) and drop the empty lock from
  release assets (`release.yml` "Drop empty cyrius.lock" step) — is removed now
  that the 6.3.5 toolchain writes a full lock. Reproduced the original failure
  condition under 6.3.5: `cyrius deps` locks 40 deps (3,656 B, not 0) and
  `cyrius deps --verify` reports 40 verified / 0 failed. Supply-chain hash
  integrity is enforced again on every CI and release run.

### Verified

- `cyrius deps`: 40 deps locked (lockfile 3,656 B, healthy); `cyrius deps
  --verify`: **40 verified, 0 failed** (workaround removed — see Changed).
- `cyrius build programs/smoke.cyr` (DCE): **0 warnings**, 489,520 B x86_64 ELF.
  The pin-drift, `ERR_TIMEOUT`-collision, and `clock_epoch_secs`-undefined
  warnings are all gone. Binary grew vs. 0.9.4 (457,296 B) from yukti 2.2.7's
  device_db surface + the new `chrono` module.
- Aarch64 cross-build (`cycc_aarch64`, DCE): clean, valid ARM aarch64 ELF.
- `cyrius lint`: 0 warnings across `src/`, `programs/`, `tests/`.
- `cyrius fmt`: diff-clean.
- `cyrius vet programs/smoke.cyr`: 1 dep, 0 untrusted, 0 missing.
- `cyrius test tests/tcyr/vani.tcyr`: **258 / 258** pass.
- `cyrius bench tests/bcyr/vani.bcyr`: no regression — `ring_200ms_playback`
  86.4 µs avg (min 82.4 µs) vs. 82.96 µs baseline at `59dd681`, within the
  noise floor. **bench-history.csv not appended** (quiet pin bump, matches the
  0.9.5 precedent). Note: cyrius 6.3.5's bench CSV emitter inflates
  µs-formatted values 10× (`CSV:ring_200ms_playback,823525` vs. the correct
  86.4 µs human reading) — the raw CSV row must not be committed as-is.
- `cyrius distlib` + `cyrius distlib core`: `dist/vani.cyr` (2100 lines) +
  `dist/vani-core.cyr` (799 lines) regenerated with v0.9.6 headers; bundle
  bodies byte-identical (vani's distlib'd modules carry no includes). cyrius
  6.3.5 also emits `dist/vani.deps` / `dist/vani-core.deps` stdlib-leaf
  sidecars (now committed, matching patra's convention).

### Security

- CVE awareness sweep since the 2026-05-01 audit (no new audit doc — quiet pin
  bump). Reviewed ALSA kernel CVEs: snd-aloop UAF `CVE-2026-46090`, OSS-compat
  `CVE-2026-46157`, USB UAC3 parser `CVE-2026-46146`, control-enum
  `CVE-2026-46088`, caiaq USB `CVE-2026-46004`/`CVE-2026-46048`, HDA Conexant
  `CVE-2026-53291`. **All are kernel-side; none are reachable** from vani's
  pure-userspace native-PCM ioctl surface (vani issues `SNDRV_PCM_IOCTL_*` /
  control ioctls, parses no USB descriptors, registers no controls). Closest
  touch is `src/mixer.cyr` (control reads, gated by element type) vs.
  `CVE-2026-46088` — awareness-only, no guard warranted. No vani change.

## [0.9.5] — 2026-06-12

### Changed

- **cyrius pin `6.0.1` → `6.2.1`** (ecosystem-wide stdlib pin sweep onto the
  current toolchain). No source changes — vani's `[deps]` carries no carved-out
  modules and its external deps (yukti, patra) are unaffected. Verified green on
  6.2.1: `cyrius deps` resolves cleanly, full `.tcyr` suite 258/258, bench 1/1,
  `dist/vani.cyr` + `dist/vani-core.cyr` regenerated via `cyrius distlib`.

## [0.9.4] — 2026-05-21

### Changed

- `cyrius` pin bumped 5.11.4 → 6.0.1.
- `[deps.yukti]` pin bumped 2.2.2 → 2.2.4.
- `[deps.patra]` pin bumped 1.9.3 → 1.9.5.
- CI / release workflows: `cc5_aarch64` → `cycc_aarch64` (named
  compiler renamed in Cyrius 6.0). Same pattern agnosys carries.
  Cyrius 6.0.1 tarball ships only `cycc_aarch64`; the old name
  would have hard-failed the aarch64 cross-build step.
- CI / release `cyrius deps --verify` made conditional on a
  non-empty `cyrius.lock` (Cyrius 6.0.1 deps bug: `cyrius deps`
  reports "N deps resolved" but truncates the lockfile to 0 bytes,
  then `--verify` bails with "no cyrius.lock found"). Pattern
  matches agnosys / patra workaround. Restore unconditional verify
  once cu fix lands.

### Verified

- `cyrius lint`: 0 warnings.
- `cyrius fmt`: diff-clean across `src/`, `programs/`, `tests/`.
- `cyrius vet programs/smoke.cyr`: 1 dep, 0 untrusted, 0 missing.
- `cyrius build programs/smoke.cyr` (DCE): 457,296 B x86_64 ELF.
- Aarch64 cross-build (`cycc_aarch64`): clean.
- `cyrius test tests/tcyr/vani.tcyr`: 258 / 258 pass.
- `cyrius bench tests/bcyr/vani.bcyr`: appended row to
  `bench-history.csv` (commit `59dd681`). No regression vs. prior
  baselines (e.g. `ring_200ms_playback` 82,958 ns vs. 80,616 ns at
  `f884617` — within noise floor).
- `cyrius distlib` + `cyrius distlib core`: `dist/vani.cyr` 2072
  lines, `dist/vani-core.cyr` 791 lines (v0.9.4 headers).

## [0.9.3] — 2026-05-11

### Changed

- **Stdlib annotation pass**: every public fn in `src/*.cyr`
  carries a `: i64` return-type annotation. Same shape as
  cyrius's own v5.11.x annotation arc (Phases 1-6 in
  cyrius/CHANGELOG.md). Annotations are parse-only — zero
  runtime / codegen change.
- `cyrius` pin bumped 5.8.64 → 5.11.4 — required because
  the annotation syntax (`: i64` return types) needs the
  v5.10.x REAL TYPE SYSTEM arc.
- `dist/vani.cyr` regenerated via `cyrius distlib` (2072 lines
  at v0.9.3). Ready for the next cyrius-side fold-in slot.

### Verified

- `cyrius build programs/smoke.cyr build/vani_smoke`: green.
- Dead-code report unchanged (annotations don't alter call graph).

## [0.9.2] — 2026-05-05

### Changed

- `cyrius` pin bumped 5.7.48 → 5.8.64 ahead of the cyrius v5.8.65
  stdlib foldin. Vani is on the foldin manifest; this patch is
  the prerequisite for cyrius's `[deps].vani.tag` to point at
  0.9.2 in the foldin slot.
- `[deps.yukti].tag` bumped 2.2.1 → 2.2.2 (latest);
  `[deps.patra].tag` bumped 1.9.2 → 1.9.3 (latest). Aligns vani
  with the cyrius-side pin set heading into the foldin.
- No source changes — pure pin + version bump.

### Verified

- `cyrius test`: **258 / 258** asserts pass against cyrius 5.8.64
  with yukti 2.2.2 + patra 1.9.3 resolved.
- `cyrius fmt --check`: clean across all source.

## [0.9.1] — 2026-05-01

Audio-core distribution profile. Driven by cyrius-doom's
"6-of-106-symbols" usage report — proposal at
[cyrius-doom/docs/proposals/vani-audio-core-profile.md](https://github.com/MacCracken/cyrius-doom/blob/main/docs/proposals/vani-audio-core-profile.md).
Bumping cyrius-doom from vani 0.3.0 → 0.9.0 grew its binary by
+340 KB (259,920 → 600,608 B) for a 117-line audio module that
calls 6 vani symbols. The `core` profile gives playback-only
consumers a much smaller bundle without changing the full bundle
or the API surface.

### Added

- **`[lib.core]` distribution profile** in `cyrius.cyml`. Single
  module: `src/alsa.cyr`. Same `cyrius distlib` invocation pattern
  yukti uses for its `dist/yukti-core.cyr`. Generated via
  `cyrius distlib core` → `dist/vani-core.cyr`.
- **`dist/vani-core.cyr`** — 29,015 bytes (vs 76,124 for the full
  bundle, **62% smaller**). 22 public `audio_*` symbols covering
  the entire PCM playback / capture path (open / set_params /
  prepare / start / write / read / drain / drop / state / resume /
  query_caps / can_set_params / close + 4 getters). Strict subset
  of the full surface — no SemVer risk, additive only.
  `src/alsa.cyr` is intentionally self-contained (zero
  cross-module references in its source) so the bundle is a
  single-file standalone consumable.
- **`docs/api-surface.core.snapshot`** — 22 public symbols, sorted,
  same `module::name/arity` format as the full snapshot. Captured
  as the v1.0.0 freeze baseline for the core profile.
- **CI dual-bundle gate**: `.github/workflows/ci.yml`'s "Verify
  dist bundles" step now regenerates both `dist/vani.cyr` and
  `dist/vani-core.cyr` and fails on either's drift.
- **Release dual-artifact**: `.github/workflows/release.yml` ships
  both `vani-X.Y.Z.cyr` and `vani-X.Y.Z-core.cyr` alongside the
  smoke ELFs and SHA256SUMS.

### Changed

- Consumer `[deps.vani]` blocks can now opt into the core profile
  by changing one line in their manifest:
  ```toml
  [deps.vani]
  git = "https://github.com/MacCracken/vani.git"
  tag = "0.9.1"
  modules = ["dist/vani-core.cyr"]   # ← was "dist/vani.cyr"
  ```
  Drop-in for any consumer that only calls the `audio_*` shim.
  Source code in the consumer doesn't change because the
  `audio_*` ABI is byte-identical between profiles.

### Verified

- `cyrius distlib` + `cyrius distlib core` both regenerate
  diff-clean against the v0.9.1 header.
- 258/258 tests pass; 13/13 benches within noise of the 0.9.0
  baseline (no source changes in `src/` — only manifest +
  tooling additions).
- Both x86_64 and aarch64 cross-builds clean against the full
  profile.
- Core profile bundle parses standalone (`note: bundle has
  unresolved symbols (expected for consumer-included bundles;
  stdlib is supplied by the consumer's `[deps] stdlib` list)`).
  No transitive pulls from `src/error.cyr` or `src/format.cyr`
  needed — answering the proposal's open question #4.

### References

- ADR forthcoming if a third such profile or override pattern
  lands; today both profile-mechanism and the yukti/patra
  git overrides share the "fast-moving sibling dep" shape
  documented in `docs/adr/0001-yukti-git-override.md`.

## [0.9.0] — 2026-04-30

Pre-1.0 release candidate. Closes the in-vani v1.0.0 work; the
remaining v1.0.0 freeze criteria (#1 multi-hardware coverage, #2
cyrius-doom integration tag, #3 second consumer, #4 API surface
diff captured at freeze, #5/#6 freeze-time docs) are now external
or release-time concerns.

### Added

- **aarch64 cross-build unblocked.** Migrated all `src/*.cyr`,
  `programs/*.cyr`, `tests/tcyr/*.tcyr`, `tests/bcyr/*.bcyr` raw
  syscall sites (73 total) to the stdlib's arch-translating
  wrappers: `syscall(1, ...)` → `sys_write(...)` (35 sites);
  `syscall(2, ...)` → `sys_open(...)` (3); `syscall(3, ...)` →
  `sys_close(...)` (2); `syscall(16, ...)` → `syscall(SYS_IOCTL,
  ...)` (20 — no stdlib wrapper, but the constant is arch-correct
  on both peers); `syscall(60, ...)` → `sys_exit(...)` (11). The
  two `syscall(228, ...)` (`clock_gettime`) sites in
  `programs/throughput.cyr` and `programs/latency_test.cyr` stay
  raw — those are real-HW measurement programs that only ever
  build on x86_64. Same playbook yukti's 2.1.3 cut used.
- **CI cross-build gate**: `.github/workflows/ci.yml` re-enables
  the `Cross-build aarch64` step (was deferred at 0.3.0). The
  release workflow ships `vani-X.Y.Z-smoke-aarch64-linux` ELF
  alongside the x86_64 smoke binary and SHA256SUMS.
- **API surface snapshot** at `docs/api-surface.snapshot` (106
  public symbols across `src/alsa.cyr`, `src/buffer.cyr`,
  `src/capture.cyr`, `src/device.cyr`, `src/error.cyr`,
  `src/format.cyr`, `src/mixer.cyr`, `src/playback.cyr`).
  Captures the v0.9.0 baseline that v1.0.0's freeze will diff
  against. Format mirrors `cyrius api-surface` ("module::name/arity"
  per line, sorted, public = `fn NAME(...)` not prefixed with `_`).

### Changed

- `[deps]` block adds `[deps.patra]` git override at tag `1.9.2`
  for aarch64 portability. Cyrius 5.7.48 bundles patra 1.9.0,
  which uses raw `SYS_OPEN` (undefined on aarch64's generic
  syscall table — that table only exposes `SYS_OPENAT`). 1.9.2
  migrated to stdlib `sys_open` wrappers. Removed `patra` from
  the `stdlib = [...]` list to avoid double-resolution. Drop
  the override once cyrius re-bundles patra ≥ 1.9.2 — same
  trigger shape as the existing yukti override.

### Verified

- **Second P(-1) scaffold-hardening sweep** for v0.9.0 (audit
  `docs/audit/2026-04-30-v0.9.0-audit.md`). Cleanliness gates,
  test sweep (258/258), distlib diff-clean against the new
  v0.9.0 header, bench baseline within noise of the 0.3.0
  baseline (no syscall-wrapper overhead — calls inline or
  DCE-strip). aarch64 cross-build now produces a valid ARM
  ELF; verified locally before re-enabling CI.
- All 6 silent real-HW programs (`probe`, `caps`, `throughput`,
  `mixer_test`, `latency_test`, `devices`) PASS on the dev box
  (HDA Generic, 8 PCM endpoints) after the syscall migration —
  no behavioral regression.

## [0.3.0] — 2026-04-30

First public release. Foundation, full HW_PARAMS / SW_PARAMS,
mixer scaffold, latency presets, real-HW verification on onboard
HDA Generic, and yukti integration all roll up into this cut —
the v0.1.0 / v0.2.0 / v0.3.0 milestones from the development
roadmap were never tagged individually, so 0.3.0 ships them
together as the first release on record.

### Verified

- **Second P(-1) scaffold-hardening sweep** for the v0.3.0 cut
  (audit `docs/audit/2026-04-30-v0.3.0-audit.md`). One LOW
  finding (CI lacked defense-in-depth lock-file presence guard)
  fixed in this sweep with a new "Lock file present" step in
  `.github/workflows/ci.yml`. No HIGH / MED findings. CVE window
  unchanged from prior sweep (same date, hours apart). Bench
  baseline within noise of prior commit `e031c0d` — minor
  improvements from the cyrius 5.7.40 → 5.7.48 toolchain bump.
- **Cleanliness pass** as P(-1) prerequisite: renamed
  `test_ioctl_type_is_A` → `_is_a` and `test_ctl_ioctl_type_is_U`
  → `_is_u` (cyrlint snake_case rule); `cyrius fmt` rewrites on
  `src/alsa.cyr`, `src/device.cyr`, `src/mixer.cyr`,
  `programs/latency_test.cyr`, `tests/tcyr/vani.tcyr`,
  `tests/bcyr/vani.bcyr`; `dist/vani.cyr` regenerated.
- **GitHub Actions CI/release pipeline** mirroring yukti's
  three-job CI (build/security/docs) and tag-driven release
  flow. Vani-specific deltas: vet runs on `programs/smoke.cyr`
  (no CLI binary), single `dist/vani.cyr` drift check (no
  `-core` profile), no kernel-safe tripwire / fuzz steps,
  aarch64 cross-build deferred with comment pointer to the
  v0.4.x roadmap section. Smoke ELF shipped as
  `vani-X.Y.Z-smoke-x86_64-linux` so consumers can sanity-check
  the toolchain produced a working artifact.

### Added

- **v0.3.0 yukti integration** — `vani_open_yukti(desc)` is now a
  thin adapter from a yukti `AudioDeviceInfo` descriptor to a
  `VaniDevice` handle. yukti owns device identity end-to-end (card,
  device, direction, hw_id); vani's only job is "open this endpoint
  and wrap it." Direction is read off the descriptor — passing it
  separately would be redundant and create a typo surface where the
  explicit value disagrees with the descriptor's. The yukti
  `AudioDirection` enum is bit-for-bit identical to vani's
  `VaniDirection`, so the value passes through to the wrap helper
  without translation. Pinned by `test_yukti_direction_matches_vani_direction`
  (1:1 invariant) and `test_open_yukti_descriptor_accessor_projection`
  (`AudioInfoOff` field offsets) — both break loudly if yukti
  reshuffles the descriptor in a way that would silently mis-route.
- `programs/devices.cyr` — yukti-driven enumeration tour: lists
  every PCM endpoint via `yukti_audio_devices()` and runs the
  `programs/probe.cyr` open → state → configure → state → prepare
  → state → close sequence against the first playback descriptor
  routed through `vani_open_yukti`. **PASS on dev box** (8 PCM
  endpoints across cards 0/1/2 — HDA analog + HDMI + ACP capture;
  first playback is card 1 device 0 / `pci:0000:04:00.6:dev0:p`).
- Convenience use of yukti's filter API: consumers wanting playback-
  only or capture-only enumeration use `yukti_audio_devices_for_direction(YUKTI_AUDIO_PLAYBACK)`
  directly — yukti is in vani's stdlib include chain so no extra
  import is needed, and a vani-side wrapper would just be a name
  alias.

### Changed

- **Toolchain**: cyrius pin bumped 5.7.39 → 5.7.48.
- **Dependency wiring**: yukti moved from the cyrius stdlib bundle
  to a `[deps.yukti]` git override pinned at tag `2.2.1` (cyrius
  5.7.48 still ships yukti 2.1.1 in its bundled `lib/`). The
  override comment in `cyrius.cyml` notes this should be removed
  once cyrius re-bundles yukti ≥ 2.2.1. The 2.2.1 surface adds
  `yukti_audio_devices` + nine accessors plus the
  `_for_direction` / `_for_card` filters and `audio_devices`
  device_db table that v0.3.0 relies on.
- `src/lib.cyr` now includes `lib/fs.cyr` — yukti's audio
  enumerator uses `dir_list` to walk `/dev/snd`.
- **Breaking** (pre-1.0): `vani_open_yukti` signature changed from
  `(desc, direction)` → `(desc)`. The previous form was a stub
  returning a "pending — see roadmap v0.3.0" error in every code
  path; no real consumers existed.

- Project restarted 2026-04-30 after a partial-push lost the prior tree.
- Manifest moved from legacy `cyrius.toml` to `cyrius.cyml` (5.7.39 pin).
- Flat `src/*.cyr` module layout matching mabda / yukti.
- `src/alsa.cyr` — raw ALSA PCM ioctls (`audio_*` API). Lifted from
  `cyrius/lib/audio.cyr` so vani owns the full audio stack end-to-end.
  Targeting cyrius 5.8.0 to retire the legacy stdlib path — see
  `docs/development/cyrius-stdlib-fold-in.md`.
- `src/error.cyr` — `VaniErr` codes + Result helpers + sakshi observability gate.
- `src/format.cyr` — `VaniFormat` struct, common rates, frame / byte math, AlsaFormat picker.
- `src/buffer.cyr` — pow-of-two byte ring buffer with mask-wrap, occupancy queries.
- `src/device.cyr` — `VaniDevice` handle wrapping `alsa.cyr`; lifecycle + xrun counter.
- `src/playback.cyr` — `vani_play` + `vani_play_from_ring` with XRUN re-prepare retry.
- `src/capture.cyr` — `vani_record` + `vani_record_to_ring` with XRUN re-prepare retry.
- `src/mixer.cyr` — `/dev/snd/controlC{N}` open / close + ioctl number table; volume/mute API stubbed pending v0.3.0 struct packing.
- `programs/smoke.cyr` — link-check for the full include chain.
- `tests/tcyr/vani.tcyr` — CPU-only suite covering error codes, format math, ring buffer, direction constants.
- `docs/development/cyrius-stdlib-fold-in.md` — concrete plan for the
  cyrius 5.8.0 fold-in (add `[deps.vani]` to cyrius/cyrius.cyml,
  delete cyrius/lib/audio.cyr, downstream consumers swap
  `include "lib/audio.cyr"` → `include "lib/vani.cyr"`).

### Fixed

- `audio_write` / `audio_read` declared `var xferi[2]` (2 bytes on
  stack) but wrote 16 bytes through it — bug carried over from
  upstream `cyrius/lib/audio.cyr`. Corrected to `var xferi[16]`
  during the absorb.
- **First P(-1) scaffold-hardening sweep** (audit
  `docs/audit/2026-04-30-audit.md`):
  - HIGH-1 — added missing transitive stdlib deps (`patra`,
    `freelist`, `fs`, `process`) that yukti requires. Build was
    warning "will crash at runtime" on `patra_*` symbols; only
    safe today because `vani_open_yukti` is a stub.
  - MED-1 — `_audio_devpath` (`src/alsa.cyr`) and
    `_vani_ctl_path` (`src/mixer.cyr`) used `card % 10` to
    encode the card digit, silently routing card 10 to card 0.
    Replaced with proper 1-2 digit decimal encoding; cards 100+
    return null so the open() that follows fails cleanly.
  - LOW-1 — bounded `vani_ring_new` and `_next_pow2` at 1 GiB
    (`VANI_RING_MAX_BYTES`). Prevents pathological capacity
    requests from overflowing the doubling loop.
  - DEFENSE-IN-DEPTH (CVE-2025-40269 class) — `audio_write` /
    `audio_read` now reject frame counts above `AUDIO_FRAMES_MAX`
    (2^28 = 256 M frames). Mitigates kernel transfer paths that
    historically did narrower-int arithmetic on
    `frames * bytes_per_frame`.

### Tests

- `tests/tcyr/vani.tcyr` grows an `audit-2026-04-30` group: 8 test
  functions / 20 assertions. Suite total 62 → 82 assertions, all
  passing.
- `programs/probe.cyr` — first real-hardware integration test.
  Walks vani's syscall path end-to-end (open / state-query /
  configure / state-query / close) against `/dev/snd/pcmC{N}D{M}p`
  without producing audio. Verified PASS on the dev box's
  onboard analog out (`pcmC1D0p`).
- `programs/play_tone.cyr` — v0.2.0 acceptance fixture (440 Hz
  square wave, 200 ms, 48 kHz stereo S16_LE). Builds clean and is
  ready to actually emit sound after v0.2.0 #2 (below) — user
  runs it manually since it's audible.

### v0.2.0 progress (in-flight)

- **#2 — full `SNDRV_PCM_IOCTL_HW_PARAMS` (608-byte struct)**:
  done. `audio_set_params` now packs the real ioctl struct with
  ACCESS, FORMAT, SUBFORMAT mask constraints and CHANGES, RATE
  exact-value intervals; period / buffer / fifo left "any" so the
  kernel picks defaults. Verified on real hardware via
  `programs/probe.cyr` — full OPEN → SETUP → PREPARED state
  transition works against onboard analog out (`pcmC1D0p`).
- New constants in `src/alsa.cyr`: `AlsaHwParam` (mask + interval
  param indices), `AlsaSubformat`, `AlsaIntervalFlag`,
  `AlsaHwParamsLayout` (struct offsets pinned).
- Internal helpers: `_hwp_init_any`, `_hwp_mask_set_value`,
  `_hwp_interval_set_exact`, `_alsa_format_for_bits`.
- Test suite gains a `hw_params` group: 8 test functions /
  33 assertions covering struct layout offsets, mask / interval
  manipulation, and bit_depth → AlsaFormat mapping. Total suite
  82 → 115 assertions, all passing.
- `programs/probe.cyr` extended to call `vani_prepare` and verify
  `SETUP → PREPARED` transition on real hardware.

- **#3 — `SNDRV_PCM_IOCTL_HW_REFINE` capability query**: done.
  - `audio_query_caps(dev, hwp)` — fills hwp with all-bits-set,
    runs HW_REFINE, returns the kernel-narrowed view of what the
    device actually supports.
  - `audio_can_set_params(dev, rate, channels, bit_depth)` —
    cheap "is this combo supported" probe via HW_REFINE; no
    state transition.
  - HW_REFINE result readers: `_hwp_mask_has_bit`,
    `_hwp_interval_min`, `_hwp_interval_max`,
    `_hwp_interval_contains`.
  - `_alsa_bits_for_format` — inverse of `_alsa_format_for_bits`.
- **#4 — `vani_format_negotiate(d, preferred)`**: done. Returns
  `Result<VaniFormat>` with channels/rate clamped to device's
  supported range and format quality-walked
  S32→S24→S16→S8→U8 when preferred isn't available. Plus
  `vani_format_is_supported(d, fmt)` for boolean queries.
- `programs/caps.cyr` — capability probe that prints the device's
  supported channel range, rate range, period / buffer ranges,
  and format set, then exercises `vani_format_negotiate` against
  two preferred formats. PASS on real HW (card 1 device 0
  reports stereo-only, 44.1k–192k Hz, S16_LE+S32_LE; negotiation
  correctly clamped 8-channel preferred to 2-channel actual).
- Test suite gains an `hw_refine` group: 10 test fns / 31
  assertions covering mask/interval readers, clamp, and the
  negotiation picker (preferred-supported, fall-back paths,
  empty-mask, quality preference). Total 115 → 146 assertions.

- **#8 — bench harness**: done.
  - `tests/bcyr/vani.bcyr` — 13 CPU-only benches covering format
    math (`bytes_per_frame`, `frames_to_bytes`, `ms_to_frames`,
    `alsa_for`), ring buffer (`ring_used`, `ring_write_64b`,
    `ring_read_64b`, `ring_200ms_playback`), HW_PARAMS struct
    manipulation (`hwp_init_any`, `hwp_mask_set_value`,
    `hwp_interval_set_exact`, `hwp_mask_has_bit`), and
    negotiation (`negotiate_format_pick`).
  - `bench-history.csv` — baseline numbers as of e031c0d.
    Schema matches mabda: `timestamp,commit,branch,benchmark,
    estimate_ns`. Each `cyrius bench tests/bcyr/vani.bcyr`
    emits a `CSV:` line per bench for easy appending.
  - Hot-path numbers (min ns): `alsa_for` 3, `ms_to_frames` 5,
    `ring_used` 7, `hwp_mask_has_bit` 8, `negotiate_format_pick`
    11, `ring_write_64b` 170, `ring_read_64b` 311,
    `hwp_init_any` 924, `ring_200ms_playback` 83451.

- **#9 — throughput / xrun (partial)**: throughput done.
  `programs/throughput.cyr` plays 200 ms of silence and reports
  frames-actually-written, vani_play wall time, drain wall time,
  effective fps, and final xrun count. Real-HW PASS on
  `pcmC1D0p`: 9600/9600 frames, 178746162 ns play wall,
  200111747 ns total (≈ realtime), 0 xruns. Latency-from-
  write-to-audible (needs external loopback) and xrun-rate-
  under-load deferred to v0.4.0 alongside configurable period
  / buffer sizes.

### v0.3.0 progress (in-flight)

- **#2 — `snd_ctl_elem_id` packing**: done.
  `_ctl_elem_id_init(eid, iface, name)` builds the 64-byte ID
  with bounded name length (43 chars + null) and the right iface
  enum. Plus `_ctl_elem_id_get_name` for read-back.
- **#3 — `snd_ctl_elem_value` packing**: done.
  Layout enums for `snd_ctl_elem_id` (64 B), `snd_ctl_elem_info`
  (272 B), `snd_ctl_elem_value` (1224 B), and
  `snd_ctl_elem_list` (80 B = 74 raw + 6 alignment padding).
  All four pinned by tests.
- **#4 — `vani_mixer_set_volume`**: done. Resolves percent
  0..100 to the device's native [min, max] range via
  ELEM_INFO, then writes via ELEM_WRITE for every channel
  (count comes from info).
- **#5 — `vani_mixer_set_mute`**: done. BOOLEAN-typed elements,
  human-direction muted (1 = silenced) translates to ALSA's
  switch convention (0 = muted, 1 = on flow).
- **#6 — `vani_mixer_list_elements`**: done. Two-pass
  ELEM_LIST: first call returns count, second fills the
  `snd_ctl_elem_id` array. Returns a 24-byte list-handle struct
  with `count`, `pids`, `capacity`. Helpers
  `vani_mixer_list_count`, `vani_mixer_list_id_at`,
  `vani_mixer_list_name`.
- **#7 — `vani_mixer_get_volume` / `vani_mixer_get_mute`**:
  done. Mirror of the setters; returns Result<percent>
  (or Result<0|1> for mute).
- `programs/mixer_test.cyr` — read-only enumeration probe.
  Lists every element, queries volume + mute for every INT /
  BOOL control, prints type + range + current value. Real-HW
  PASS on card 1: 38 elements enumerated cleanly (Front /
  Surround / Center / LFE / Headphone / Master / Capture /
  Mic Boost / etc.); jack-detect and channel-map controls
  surface as "info FAIL" — they have non-INT/BOOL types and
  fall outside v0.3.0's scope (lands later when needed).
- Test suite gains a `mixer` group: 10 test fns / 47
  assertions covering struct sizes, field offsets, ioctl
  size+type encoding, iface + elem type enums, name init +
  truncation. Total 162 → 209 assertions.

### v0.4.0 progress (in-flight)

- **#5 — typed `VaniState` enum**: done. `VaniState` mirrors
  `AlsaPcmState` 1:1 (OPEN, SETUP, PREPARED, RUNNING, XRUN,
  DRAINING, PAUSED, SUSPENDED) plus a `VANI_STATE_UNKNOWN`
  sentinel for kernel-returned negatives or out-of-range values.
  Helpers `vani_state_name`, `vani_state_from_raw`,
  `vani_state_typed`. `programs/probe.cyr` and
  `programs/latency_test.cyr` use the typed form.
- **#3 — `SNDRV_PCM_IOCTL_SW_PARAMS` (136 bytes)**: done.
  `AlsaSwParamsLayout` enum pins all 13 field offsets.
  `audio_set_sw_params(dev, start_threshold, stop_threshold,
  avail_min)` packs the struct with sane defaults (period_step=1,
  xfer_align=1, silence=0, boundary=AUDIO_FRAMES_MAX). Higher
  level `vani_set_sw_params` available on the device handle.
- **#2 — configurable period / buffer**: done.
  `audio_set_params_full(..., period_frames, buffer_frames)`
  accepts non-zero values to constrain via
  `SNDRV_PCM_HW_PARAM_PERIOD_SIZE` / `BUFFER_SIZE`; passing 0
  leaves them "any". `audio_set_params` is now a thin wrapper.
  `vani_configure_buffered` exposed at the device layer.
  `_vani_round_period` rounds up to multiples of 16 to dodge
  HDA / USB grain quirks.
- **#4 — suspend / resume**: done. `SNDRV_PCM_IOCTL_RESUME =
  0x00004147` added. `audio_resume(dev)` issues the ioctl;
  returns -ENOSYS on kernels that don't implement it for the
  driver. `vani_resume` falls back to `audio_prepare` in that
  case. `vani_play` / `vani_record` recovery paths now handle
  `SND_PCM_STATE_SUSPENDED` (try resume, retry the I/O once).
- **#6 — low-latency preset**: done.
  `vani_configure_low_latency(d, fmt)` — 10 ms × 4 = 40 ms
  buffer, start_threshold=1 (start ASAP), stop_threshold=
  buffer, avail_min=period. Sub-10 ms is rejected by HDA Generic
  (kernel-side BDL alignment) — pro-audio consumers needing
  ultra-low latency on dedicated USB DACs should call
  `vani_configure_buffered` directly with their interface's
  values. Real-HW PASS on `pcmC1D0p`: 9600/9600 frames, 0 xruns.
- **#7 — casual preset**: done.
  `vani_configure_casual(d, fmt)` — 16 ms × 4 = 64 ms,
  start_threshold = 2 periods (kernel head start),
  stop_threshold = buffer, avail_min = period. Real-HW PASS:
  9600/9600 frames, 0 xruns.
- `programs/latency_test.cyr` — runs both presets back-to-back,
  prints state transitions, write/drain wall time, xrun count.
  Real-HW PASS for both presets.
- Test suite gains a `v0.4.0 state + sw_params` group: 7 test
  fns / 40 assertions covering VaniState mapping, ALSA enum
  equality, raw-int classification, SW_PARAMS struct layout,
  and the RESUME / SW_PARAMS ioctl encodings. Total
  209 → 249 assertions.

### Fixed (in-flight, v0.3.0)

- **POST-AUDIT-2 (HIGH)** — `SNDRV_CTL_IOCTL_ELEM_LIST` had
  `size=280` baked in, but `sizeof(struct snd_ctl_elem_list)`
  is 80 on x86_64 (74 raw bytes + 6 padding for the embedded
  pointer's 8-byte alignment). Same shape as POST-AUDIT-1
  (the WRITEI/READI bug): kernel ioctl dispatcher matches
  the full command number, falls through to `-ENOTTY` when
  the size bits are wrong. Surfaced when `vani_mixer_list_elements`
  was first exercised on real hardware. Fixed:
  `0xC1185510 → 0xC0505510`. Pinned by
  `test_ctl_ioctl_size_encoding` against all 5 ctl ioctls.

### Fixed (post-audit, v0.2.0)

- **POST-AUDIT-1 (HIGH)** — `SNDRV_PCM_IOCTL_WRITEI_FRAMES` and
  `READI_FRAMES` had `size=16` baked into the ioctl number, but
  `struct snd_xferi` is 24 bytes on 64-bit Linux (`result + buf +
  frames`). Kernel dispatcher matched neither case and fell
  through to `-ENOTTY (-25)`, breaking every PCM write/read.
  Carried from upstream `cyrius/lib/audio.cyr`; never noticed
  there because no consumer exercised the path. Fix bumps both
  constants by 0x80000 (size shift), grows `var xferi[16]` to
  `var xferi[24]`, repositions buf/frames to +8/+16, and reads
  the kernel-written `result` field at +0 for the return value.
  Pinned by new tests `test_ioctl_size_encoding_matches_struct_size`
  and `test_ioctl_type_is_A` (16 assertions). Filed in the audit
  doc under "Post-audit findings". Total suite 146 → 162
  assertions.

### Architecture

- vani is now the single audio authority in stdlib (mirrors mabda
  for GPU, yukti for device discovery). Raw ALSA ioctls + typed
  errors + ring buffer + XRUN recovery + mixer all ship from one
  `dist/vani.cyr` bundle.
- `audio` removed from `[deps].stdlib` — vani owns that surface in
  `src/alsa.cyr`.
- yukti and sakshi are stdlib deps (no longer external git pins).
- `lib/` is now a build artifact (gitignored), populated by `cyrius deps`.
