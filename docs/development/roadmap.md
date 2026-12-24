# Vani Development Roadmap

What to do next, in order. What shipped is in
[`CHANGELOG.md`](../../CHANGELOG.md), what is true now (versions, consumers,
hardware checked so far) is in [`state.md`](state.md), and the audits are in
[`docs/audit/`](../audit/).

**Build and test:**

```sh
cyrius build programs/smoke.cyr build/vani_smoke
cyrius test tests/tcyr/vani.tcyr               # also with --aarch64
cyrius test tests/tcyr/vani_fake_kernel.tcyr   # also with --aarch64
./scripts/agnos-model-test.sh
cyrius bench tests/bcyr/vani.bcyr
cyrius distlib && cyrius distlib core          # both bundles, no diff left
```

**Rules a change must meet.** `CLAUDE.md` has them all. The two that shape
this list: the public surface is frozen at 1.0 ([ADR
0002](../adr/0002-freeze-full-vani-surface-at-1.0.md)), so new calls are added
in a minor and none is changed or removed; and the hardening checklist at the
end of this file runs before every minor.

**How a change reaches its users.** vani is part of the Cyrius standard
library. A program that takes it from there (vansh does) gets a new vani only
when a cyrius release bundles it, and a `[deps.vani]` tag beside the bundled
copy is ignored. The bundled copy is 1.3.2 in cyrius 6.7.24 and 6.8.0, and
1.3.3 in 6.8.1; vani 1.3.4 (2026-12-23) is in no cyrius release yet. Both items
under "Start here" are for vansh, so ask for a cyrius release when they ship.

**Microphones and sound.** The suites use pretend kernels and open no device.
Programs that open a capture device or play sound are run by the maintainer,
at the machine.

## Start here

Both are what a USB microphone can need, and vansh is the consumer. Its
roadmap starts with a first session with such a microphone, and that shows
which of the two is needed first. Without a result from it, keep this order.

### 1. Three-byte 24-bit samples (`S24_3LE`)

- [ ] **Wrong today.** The kernel offers a USB device's three-byte samples as
  `S24_3LE` (format number 32) and as nothing else
  ([sound/usb/format.c](https://raw.githubusercontent.com/torvalds/linux/master/sound/usb/format.c)).
  vani does not know that format. On a device that offers nothing else,
  `vani_format_negotiate` answers `VANI_ERR_FORMAT_UNSUPPORTED`.
- **Approach.** Add the format: 24 bits of signal in 3 bytes. In the raw layer
  24 bits means `S24_LE`, which takes 4 bytes, and the raw handle remembers
  only the bit depth. So the size of a sample has to follow the format, not
  the number of bits. In `_negotiate_format_pick` place it after S32 and S24,
  so that devices that work today get the format they got before. Do not
  convert silently: leave that to the consumer, or offer one small function
  that unpacks a buffer.
- **First step.** Let the raw handle keep the format, add a function in
  `src/alsa.cyr` that gives the storage bytes for a format, and use it where
  `_alsa_phys_bytes_for_bits` decides a frame's size today:
  `audio_write_bytes` and `_vani_device_kernel_bpf` (`src/device.cyr`). The
  second one matters most: it would take the new format for four bytes, and
  every ring transfer would be refused.
- **Also touch:** `_alsa_bits_for_format`, `vani_bytes_per_sample`
  (`src/format.cyr`), the comment in `_negotiate_format_pick`, the format
  names in `programs/caps.cyr`, and the API-surface snapshots.
  `test_negotiate_format_pick_gate_and_ladder` in `tests/tcyr/vani.tcyr` uses
  format 32 as one vani cannot set, so give it another number. On agnos
  `_audio_agnos_fmt_word` refuses the format already, since it is not the
  default for 24 bits: add a row to `tests/agnos/vani_agnos_model.tcyr`.
  `_vani_period_grain` is right as it is.
- **Tried.** Through 1.3.0 negotiation could return this format with a bit
  depth of 0, and `vani_configure` then refused it. 1.3.1 left it out.
- **Done when** a pretend card in `tests/tcyr/vani_fake_kernel.tcyr` that
  offers only this format is negotiated, configured, and read through
  `vani_record` and a ring with 3 bytes per sample; the formats picked for all
  existing pretend cards are unchanged; and both bundles build.

### 2. Reach a mixer control by its number

- [ ] **Wrong today.** The four value calls (`vani_mixer_get_volume`,
  `_set_volume`, `_get_mute`, `_set_mute`) take a name, and a name reaches
  only the first MIXER control that has it. A card's second recorder and the
  switches of HDMI outputs after the first have the same name as the first, so
  nobody can read or set them. Because of this vansh looks at the mixer of
  device 0 only. (R1-57 of the 1.3.1 audit.)
- **Approach.** Add calls that take an entry of the listing. The kernel
  accepts a control's number (numid) alone, so nothing has to be guessed. Also
  hand out an entry's interface, device and index, so that a caller can tell
  two controls of one name apart. USB cards gain too: their names start with
  the part's own name, "Mic Capture Switch"
  ([sound/usb/mixer.c](https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/plain/sound/usb/mixer.c)),
  so a caller has to go through the listing anyway.
- **First step.** Split `vani_mixer_get_mute` and `vani_mixer_set_mute` after
  the lookup, so that the name call and the new call share the rest. Then do
  the same for the volume pair. `vani_mixer_list_id_at` already gives the
  64-byte id, and `_vani_mixer_list_addressable` says which entries a name
  reaches.
- **Done when**, on the pretend kernel, two controls with one name are set
  separately; the maintainer has read the switch of the second HDMI output on
  the development machine; and the comments that call this a roadmap item
  (`src/mixer.cyr`, `docs/architecture/overview.md`) say what is there. vansh
  can then drop its "device 0 only" rule.

## After that

### 3. Report the period and buffer, then choose a better default

- [ ] **Wrong today.** With period and buffer left open, the kernel settles
  them by a fixed rule: the smallest period, then the largest buffer. On the
  development machine's analog card that is a 32-frame period (0.67 ms), about
  1,500 wake-ups a second. A caller cannot see what it got. vansh works around
  it by asking for 512 and 16,384 frames. (R1-13.)
- **Approach.** First the reading, because it only adds calls and shows the
  problem. The values are in the structure the kernel fills. Then a default
  for `vani_configure` that limits both. A floor on the period alone is not
  enough, since the buffer still grows to 480 × 32 frames, which take 320 ms
  to drain. The default is a change of behaviour, so measure it on hardware
  first.
- **First step.** Keep the period and the buffer from the `HW_PARAMS` answer
  in the device handle, and add two getters.
- **Done when** the getters agree with
  `/proc/asound/card*/pcm*/sub*/hw_params` for playback and capture on the
  development machine, and `vani_configure` with nothing asked for no longer
  gives a period under a stated length.

## Waiting

### 4. Hardware runs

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

Still to run, and each adds or changes a row:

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

### 5. Count dropouts under load

- [ ] Waits for a consumer that needs the number, or for a quiet machine. A
  harness that plays for minutes, adds CPU load (a busy thread, or
  `stress-ng`), and counts XRUNs, with a new row in `bench-history.csv` for
  each preset. The useful result is "0 XRUNs at N % load for M minutes", which
  a consumer can compare against. It was left out of the 0.9.0 sweep because
  repeatable CPU load takes more setup than a release gate allows.

### 6. A riscv64 step in CI

- [ ] Waits for the first cyrius release that has `cycc_riscv64`, a build flag
  for it, and sakshi 2.7.3 or later (planned for 6.8.2). Then run `vani.tcyr`
  and `vani_fake_kernel.tcyr` under qemu-riscv64, beside the aarch64 step, and
  build the programs. Until then CI compiles none of vani's riscv64 lines:
  1.3.4's were tested by hand, under qemu and on an Orange Pi RV2.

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

- `README.md`, "Consumers": add **vansh** to the table of programs that call
  vani today: the voice shell, the first that records from a microphone.
- `README.md` (the hardware table) says HDMI was "never round-tripped", and
  `docs/development/state.md` "not yet round-tripped". vansh 0.2.0 was heard
  over HDMI on 2026-12-22.
- `docs/development/state.md`, "Downstream Consumers": add vansh. It is also
  the first live consumer of `src/mixer.cyr`, which that section calls not yet
  exercised by one.
- `CLAUDE.md` calls this file "completed, backlog, future, v1.0 criteria". It
  holds open work, what was turned down, and the two recurring checklists
  below.

## P(-1) — Scaffold hardening (recurring)

Runs before every minor cut. Items 5–7 (CVE research + audit
filing) are non-negotiable, even on a quiet release.

| # | Item | Trigger |
|---|------|---------|
| 0 | Read CHANGELOG, prior audit — know what's been touched | each P(-1) |
| 1 | Cleanliness: `cyrius build programs/smoke.cyr` (0 warnings), `cyrius lint` (0 warnings), `cyrius fmt --check` diff-clean, `cyrius vet programs/smoke.cyr` clean | each P(-1) |
| 2 | Test sweep: `cyrius test tests/tcyr/vani.tcyr` 100 % pass | each P(-1) |
| 3 | `cyrius distlib` + `distlib core` regenerate both bundles **and both `.deps` sidecars** diff-clean | each P(-1) |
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
4. **PulseAudio / PipeWire CVEs** — N/A (vani is ioctl-only),
   but record the answer rather than skip the question.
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
