# Vani Development Roadmap

What to do next, in order. What shipped is in
[`CHANGELOG.md`](../../CHANGELOG.md), what is true now (versions, consumers,
hardware checked so far) is in [`state.md`](state.md), and the audits are in
[`docs/audit/`](../audit/).

**Build and test:**

```sh
cyrius build programs/smoke.cyr build/vani_smoke
cyrius test tests/tcyr/vani.tcyr               # also with --aarch64 and --riscv64
cyrius test tests/tcyr/vani_fake_kernel.tcyr   # also with --aarch64 and --riscv64
./scripts/agnos-model-test.sh
cyrius test tests/tcyr/vani_pipewire.tcyr      # the module; also vani_pipewire_find.tcyr
cyrius fuzz                                    # the module's two fuzzers
./scripts/pipewire-judges.sh                   # pacat against the pretend sound server
cyrius bench tests/bcyr/vani.bcyr
cyrius distlib --all                           # the three bundles, no diff left
```

**Rules a change must meet.** `CLAUDE.md` has them all. The two that shape
this list: the public surface is frozen at 1.0 ([ADR
0002](../adr/0002-freeze-full-vani-surface-at-1.0.md)), so a call may be added,
in a patch too (since 1.3.6), and none is changed or removed; and the hardening
checklist at the end of this file runs before every minor.

**How a change reaches its users.** vani is part of the Cyrius standard
library. A program that takes it from there (vansh does) gets a new vani only
when a cyrius release bundles it, and a `[deps.vani]` tag beside the bundled
copy is ignored. The bundled copy is 1.3.5 in cyrius 6.8.7 and 1.3.6 in 6.8.8.
vani 1.3.7 is to be bundled with cyrius 6.8.9, its module as
`lib/vani-pipewire.cyr`.

**Microphones and sound.** The suites use pretend kernels and open no device.
Programs that open a capture device or play sound are run by the maintainer,
at the machine. ⛔ No test calls `vani_pipewire_open` with the environment it was
started in: it would reach the sound server of whoever runs it.

## Start here

### 1. A better default for period and buffer

- [ ] **Wrong today.** With period and buffer left open, the kernel settles
  them by a fixed rule: the smallest period, then the largest buffer. On the
  development machine's analog card that is a 32-frame period (0.67 ms), about
  1,500 wake-ups a second. A caller can read what it got since 1.3.6
  (`vani_period_frames`, `vani_buffer_frames`), but it still gets it. vansh asks
  for 512 and 16,384 frames instead. (R1-13.)
- **Approach.** A default for `vani_configure` that limits both. A floor on the
  period alone is not enough, since the buffer still grows to 480 × 32 frames,
  which take 320 ms to drain.
- **Waits for** a measurement at the machine, and then for the maintainer's
  word: the default changes what a program does that asks for nothing. An agent
  can neither open the device nor decide it.
- **First step.** The maintainer runs `probe` as it stands in "Hardware runs"
  below. Its "sizes" line is the present default of that card.
- **Done when** `vani_configure` with nothing asked for no longer gives a period
  under a stated length, measured on the analog card and on HDMI, and the
  comments on `vani_configure` and `audio_set_params_fmt` say what it asks for.

## Waiting

### 2. Hardware runs

Waits for the maintainer at the machine. The nodes under `/dev/snd` belong to
`root:audio`, so a run needs a desktop session at the seat, or an access rule
for the one node (`sudo setfacl -m u:$USER:rw /dev/snd/pcmC1D0c`). An agent
must not open a capture device, even with access.

| Card | Direction | Format | Last run | Result |
|---|---|---|---|---|
| Analog (card 1) | Playback | S16_LE, stereo, 44.1 kHz | 2026-06-29 | Heard: cyrius-doom |
| Analog (card 1) | Playback | S16_LE, stereo, 48 kHz | 2026-09-26 | `probe`, `caps`, `throughput`, `latency_test` and `busy_open` passed, silent |
| Analog, headset | Capture | not written down, 48 kHz | 2026-12-22 | vansh 0.2.0 with the bundled vani 1.3.2 heard a person whistle |
| HDMI (card 0) | Playback | S16_LE, stereo, 48 kHz | 2026-12-22 | Heard: vansh 0.2.0, same vani |
| HDMI (card 0), this repo's programs | Playback | | | Not tried |
| Any, S24_LE and the other formats | Both | | | Not tried |
| USB | Both | | | Not tried |

Still to run, and each adds or changes a row. Build a program first:
`cyrius build programs/probe.cyr build/vani_probe`.

- [ ] **The module `vani-pipewire` on a desktop** (1.3.7). It has played to
  PulseAudio 17 and PipeWire 1.6 with an output that plays nothing, and never to an ear. It
  needs a pulse server: with PipeWire that is the package `pipewire-pulse`.
  First silent, `cyrius build programs/pipewire_probe.cyr build/vani_pipewire_probe`
  and `./build/vani_pipewire_probe`. Then **aloud**, with a browser playing:
  `cyrius build programs/pipewire_tone.cyr build/vani_pipewire_tone` and
  `./build/vani_pipewire_tone 10000`. Both must be heard, the mixer must show
  "vani tone", and the tone must go on when it is moved to another output there.

- [ ] **The sizes that 1.3.6 reports**, against the kernel's own numbers:
  `./build/vani_probe 1 0` and `./build/vani_probe 1 0 c` (analog, playback and
  capture), `./build/vani_probe 0 3` (HDMI). Silent; `c` opens the microphone and
  reads no sample. It prints the getters beside
  `/proc/asound/card*/pcm*/sub0/hw_params`, passes when they are the same and
  fails when they differ. If it says "NOT compared", another subdevice was used.
- [ ] **The switch of the second HDMI output**: `./build/vani_mixer_test 0`
  (`programs/mixer_test.cyr`). It only reads. The line
  "IEC958 Playback Switch,1" must show that switch's own state; compare with
  `amixer -c 0 contents`.
- [ ] **A USB device with packed 24-bit samples** (`S24_3LE`):
  `./build/vani_probe <card> 0 c` must say `fmt=32 bits=24` and a `bpf` of 3 for
  each channel, if the device offers nothing else. Then a recording with vansh.
- [ ] **The programs aloud on the analog card**, from a desktop session: the
  ones in the table's second row, and `play_tone`, `mixer_test` and
  `vanitone`. Nothing on record says that somebody heard one of them since the
  1.2.x fixes. One of those was in `vani_play_from_ring`, which lost sound
  after a short write. No program here uses a ring, so that one needs dhvani's
  player, or a program that plays a tone through a ring.
- [ ] **`caps` on the capture devices of cards 1 and 2.** It opens playback
  only today, so give it an argument for the direction first. This is also the
  first run on a real card of the search for the nearest channel count and
  rate in `vani_format_negotiate`, which so far ran against a model of the
  kernel's rules (R1-04, R2-02).
- [ ] **The capture half of `busy_open`** on `pcmC1D0c`. It reads 100 ms into
  memory and discards them.
- [ ] **Playback with S24_LE**, and with the formats that are not the default
  for their width (U8, S16_BE, FLOAT_LE). Two old defects, the frame size of
  S24_LE and a format that never reached the kernel, are fixed, but only the
  CPU suite has seen them work.
- [ ] **HDMI audio:** `probe`, `play_tone` and `throughput` on
  `pcmC0D{3,7,8,9}p`. HDMI has its own IEC958 controls and channel maps.
- [ ] **USB audio:** the same three programs on any USB sound device the
  maintainer has. It goes through `snd-usb-audio`, which has other limits on
  the period and other control names. vansh's session with a USB microphone
  covers capture; copy its format, rate and result into the table.

**Done when** the table has a dated row for every card in the machine, and
says "not tried" for USB until somebody has.

### 3. Count dropouts under load

- [ ] Waits for a consumer that needs the number, or for a quiet machine. A
  harness that plays for minutes, adds CPU load (a busy thread, or
  `stress-ng`), and counts XRUNs, with a new row in `bench-history.csv` for
  each preset. The useful result is "0 XRUNs at N % load for M minutes", which
  a consumer can compare against. It was left out of the 0.9.0 sweep because
  repeatable CPU load takes more setup than a release gate allows.

### 4. vani-pipewire: what nobody has asked for yet

- [ ] **Waits for** a program that needs one of these. Each is a message or two
  of the same protocol, and none changes a call that is there.
  - Recording through the server, for a microphone that PipeWire has. First of
    the list: vansh records.
  - Pause and flush. Today a program stops writing, and the rest is heard for at
    most the buffer, a tenth of a second; a film that jumps hears the old place as long.
  - Choosing an output, and the stream's own volume.
  - More than two channels, and the other sample formats.
  - The cookie, for a PulseAudio that runs as another user. Today it answers
    "no access". A second AUTH after that answer, and never in the first.

### 5. Real room and delay for the card, on Linux

- [ ] **Wrong today.** On Linux `audio_write_nb` is `audio_write` and waits, and
  `audio_avail` always says 268,435,456. So a program cannot ask the card what
  it can ask the sound server: how much room there is, and when a frame is heard.
- **Approach.** The STATUS ioctl answers both already, `avail` at offset 64 and
  `delay` at 56, and the raw layer does not read them. Two new calls,
  `vani_avail_frames(d)` and `vani_delay_frames(d)`. The two old ones stay as they
  are: programs count on the wait.
- **Waits for** a run on a card, which an agent must not open.
- **Done when** a program shows a film's picture by the card's own clock, and the
  two numbers agree with `/proc/asound/card*/pcm*/sub*/status`.

## Looked at and not worth it

- **A preset for periods under 10 ms** (`vani_configure_pro_audio`, 5 ms × 4 =
  20 ms, on USB). No consumer needs it. The analog card refused such periods
  because of a step of 128 bytes in the driver; USB cards often go down to 256
  frames, and `vani_configure_buffered` can already ask for that. Come back
  when a consumer names the delay it needs.
- **Detecting plug and unplug inside vani.** yukti lists devices with a name
  that survives replugging, and has a listener for the kernel's events. vani
  only has to report the loss, and does (`VANI_ERR_DISCONNECTED`).
- **`: Result` on the 28 functions that return one** (R1-68). `cyrius header`
  refuses them without it. The code comes out byte-identical, but the compiler
  then stops catching a body that returns a raw value where two are bound.
  Checked again on cyrius 6.8.0 at 1.3.3: both still hold.
  Leave it until somebody needs the header.

Argued against on the merits during the 1.2.0 sweep:

- Factoring the 17 agnos `#ifdef` seams, the four `val[1224]` mixer preambles,
  or the EPIPE retry blocks in playback/capture. Each was examined; none
  improves clarity, and CLAUDE.md's refactor policy says wait for evidence.
- Removing the five zero-call-site stdlib includes (`args`, `hashmap`, `io`,
  `fs`, `chrono`) — verified they do not shrink `dist/*.deps`.
- Adopting `io.cyr`'s `xopen` / `file_open` at the three sites cyrlint flags.
  All three are inside `#ifdef CYRIUS_TARGET_AGNOS` arms that never reach
  `sys_open`; adoption is a no-op on Linux and would push
  `dist/vani-core.deps` from 4 leaves to 6.
- Deleting the seven now-redundant ioctl sub-assertions. They name the
  drifting field in the failure message ("HW_PARAMS=608 (got 352…)"), which
  the full-equality assertions cannot.

And in the 1.3.1 sweep (the arguments are in the
[audit](../audit/2026-12-06-v1.3.1-audit.md)):

- **Range-checking card / device on agnos** (R1-34, contested). agnos has one
  output and documents both numbers as ignored; a 0..99 check imports a Linux
  path-encoding limit and still routes cards 1..99 to the same stream.
- **Classing `BUFFER_FULL` / `BUFFER_EMPTY` as recoverable** (R1-25). A caller
  that retries while an error is "recoverable" would spin on a full ring
  without draining it; 1.3.1 rewrote the predicate's comment instead (`false`
  = no device-side recovery, not "handle dead").
- **Auto-preparing a stream in SETUP inside `vani_play` / `vani_record`**
  (R5-02). A `vani_drop` from a control thread must stop a writer blocked in
  WRITEI, not be silently undone by its retry; alsa-lib's `snd_pcm_recover`
  hands that case back too. Documented on `vani_drain` / `vani_drop` instead.

## Small corrections to make

- `CLAUDE.md` calls this file "completed, backlog, future, v1.0 criteria". It
  holds open work, what was turned down, and the two recurring checklists
  below.
- `CLAUDE.md` forbids PulseAudio and PipeWire under *Key Principles* and under
  *Rules*, without the exception that [ADR
  0006](../adr/0006-a-module-for-the-sound-server.md) makes; it speaks of two
  profiles and two bundles, which are three; and its trees lack the module's
  files, `tests/pipewire/`, `fuzz/` and the new scripts.

## P(-1) — Scaffold hardening (recurring)

Runs before every minor cut. Items 5–7 (CVE research + audit
filing) are non-negotiable, even on a quiet release.

| # | Item | Trigger |
|---|------|---------|
| 0 | Read CHANGELOG, prior audit — know what's been touched | each P(-1) |
| 1 | Cleanliness: `cyrius build programs/smoke.cyr` (0 warnings), `cyrius lint` (0 warnings), `cyrius fmt --check` diff-clean, `cyrius vet programs/smoke.cyr` clean | each P(-1) |
| 2 | Test sweep: every file of `tests/tcyr/`, the agnos model, `cyrius fuzz` and `scripts/pipewire-judges.sh` 100 % pass, plain and with `CYRIUS_RELEASE=1` | each P(-1) |
| 3 | `cyrius distlib --all` regenerates the three bundles **and their `.deps` sidecars** diff-clean | each P(-1) |
| 4 | Benchmark baseline: `cyrius bench tests/bcyr/vani.bcyr` against `bench-history.csv` | each P(-1) |
| 5 | **External CVE / 0-day research (web)** — see scope below | each P(-1) |
| 6 | Internal deep review — gaps, correctness, FFI struct offsets, ioctl size encoding | each P(-1) |
| 7 | Security audit — file findings in `docs/audit/YYYY-MM-DD-audit.md` | each P(-1) |
| 8 | Regression assertions for HIGH / MED findings | each P(-1) |
| 9 | Post-review benchmarks — prove any wins | each P(-1) |
| 10 | Documentation audit — CLAUDE.md, roadmap, CHANGELOG, audit index | each P(-1) |

A clean sweep still ships an audit doc — at minimum: "swept,
clean as of YYYY-MM-DD against kernel X.Y, no new ALSA / sound
CVEs since prior sweep."

## Security & CVE sweep cadence

Each P(-1) sweep covers:

1. **Linux kernel ALSA CVEs since prior sweep** — `cve.org`,
   `oss-security@`, kernel security ML for `ALSA`,
   `snd_pcm_*`, `snd_ctl_*`, `sound/core`, `sound/pcm`,
   `sound/usb`, `sound/hda`. Map each hit to vani's ioctl
   surface — does our path touch the affected code, what
   input could trigger it.
2. **ALSA UAPI struct drift** — diff
   `include/uapi/sound/asound.h` between the kernel range we
   support and current mainline. Vani's ioctl numbers and
   struct offsets in `src/alsa.cyr` + `src/mixer.cyr` must
   still match. The two HIGH-severity post-audit findings
   from 2026-04-30 (WRITEI/READI/ELEM_LIST size mis-encoding)
   are exactly the bug class this sweep catches; pinning
   tests in `tests/tcyr/vani.tcyr::test_ioctl_size_encoding_*`
   guard against regression.
3. **USB-audio class CVEs** — `linux-usb` ML, `sound/usb/*`.
   Relevant when device handle came from a USB sound card via
   yukti.
4. **PulseAudio / PipeWire CVEs** — N/A for `vani.cyr` and
   `vani-core.cyr` (ioctls only), but record the answer rather
   than skip the question. For the module `vani-pipewire`:
   reports on CLIENTS of PulseAudio's native protocol (libpulse,
   its bindings, other clients), each held against the table in
   the [module's audit](../audit/2027-01-01-v1.3.7-pipewire-audit.md).
5. **Cyrius compiler CVEs** — track cyrius CHANGELOG for
   security-tagged entries.
6. **Static analysis sweep** — re-run `cyrius vet` +
   `cyrius lint` against the full src/ tree. New rules added
   between sweeps catch new bug classes for free.

**Findings doc**: `docs/audit/YYYY-MM-DD-audit.md` per sweep,
with severity (CRIT / HIGH / MED / LOW), file, line, class,
mitigation. HIGH+ findings block the next minor cut until
fixed and regression-tested.

**Cadence**: minimum once per minor bump; additionally any time
a public CVE drops against ALSA core / sound/pcm / sound/control
that scores ≥ 7.0. The cadence is calendar-loose: trigger is
"new release approaching" or "new CVE landed", not a fixed
date.
