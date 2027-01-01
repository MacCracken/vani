# Vani

> **Vani** (Sanskrit: वाणी — voice, speech. Saraswati's name — the goddess of knowledge, music, and art) — Audio device I/O for the Cyrius ecosystem. The voice of the system.

## What it does

- **PCM playback** — write audio samples to sound hardware via ALSA ioctls
- **PCM capture** — read audio samples from microphones / line-in
- **Format negotiation** — sample rate, channel count, bit depth, AlsaFormat
  (packed 24-bit samples, `S24_3LE`, since 1.3.6)
- **Ring buffer** — pow-of-two byte ring for jitter resilience
- **XRUN recovery** — re-prepare and retry on underrun / overrun
- **Mixer control** — `/dev/snd/controlC{N}` volume + mute, by name or by an
  entry of the card's listing
- **Multi-device** — onboard, USB, HDMI output selection (via yukti)
- **Non-blocking sink** — `audio_write_nb` / `audio_avail` for cooperative
  multi-process mixing (agnos; Linux delegates to the blocking write)
- **Two distribution profiles** — the full `vani_*` surface, or the
  raw `audio_*` core bundle (open / set_params / write / read / drain /
  close) for consumers that need no more
- **Beside other programs on a desktop** — the module `vani-pipewire`, a
  bundle of its own, plays through the sound server that has the card
  (PipeWire or PulseAudio; Linux), since 1.3.7

## Design

- **Direct ALSA ioctls** — no PulseAudio, no PipeWire, no middleware. The one
  exception is the module `vani-pipewire`, which the other bundles do not know
  ([ADR 0006](docs/adr/0006-a-module-for-the-sound-server.md)).
- **Single audio authority in stdlib** — vani owns the full stack from
  raw ALSA ioctls (`src/alsa.cyr`) up through typed errors, ring buffer
  and XRUN recovery. Cyrius bundles vani as `lib/vani.cyr`, so
  `include "lib/vani.cyr"` gets the entire audio surface. The legacy
  stdlib `lib/audio.cyr` path is retired and gone.
- **yukti for discovery** — vani never scans `/dev/snd/` itself.
- **Integer PCM** — no floats in the sample path.

## Audio pipeline

```
Playback    naad (synth) ──────────────┐
                                       ├──> dhvani (mix) ──> vani ──> speakers
            shravan (decode a file) ───┘

Capture     mic ──> vani ──> dhvani (process) ──> shravan (encode a file)
```

vani moves **PCM only**, in both directions. Codecs are shravan's job;
vani never sees an encoded stream.

vani is the boundary between digital audio and physical air.
Everything upstream is math. vani is hardware.

## Architecture

```
src/
  lib.cyr       — public include chain
  alsa.cyr      — raw ALSA PCM ioctls (audio_*)
  error.cyr     — VaniErr codes + Result helpers
  format.cyr    — sample format struct + frame/byte math
  buffer.cyr    — pow-of-2 ring buffer
  device.cyr    — VaniDevice handle (wraps alsa.cyr)
  playback.cyr  — write path with XRUN recovery
  capture.cyr   — read path with XRUN recovery
  mixer.cyr     — control device (volume / mute)

  pipewire.cyr       — the module vani-pipewire: playing through the
  pipewire_wire.cyr    desktop's sound server. Not in lib.cyr
```

## Layered model

```
yukti scans /dev/snd/ and /proc/asound/
  → returns audio device descriptors (card, device, subdevice, direction,
    names, hw_id) — no capabilities; vani asks the kernel for those
    (vani_format_negotiate, HW_REFINE)
    → vani opens the device handle (vani_open_playback / vani_open_capture
      / vani_open_yukti)
      → vani configures the format via audio_set_params_fmt (src/alsa.cyr)
        → vani_play / vani_record move PCM frames in or out
          → on XRUN → prepare → retry once; on disconnect → fail, no retry
```

## Beside a browser

On most desktops PipeWire has the card while anything plays. Then
`audio_open_playback` answers 0, and a program that got the card first would
silence everybody else. Ask the sound server first and the card second:

```cyrius
include "lib/vani.cyr"
include "lib/vani-pipewire.cyr"

var snd = 0;       # the stream at the sound server, or 0
var card = 0;      # the card itself, when no server answered

fn sound_open(cardno, device): i64 {
    snd = vani_pipewire_open(48000, 2, SND_PCM_FORMAT_S16_LE, "my game", 0, 1000);
    if (snd > 0) { return 0; }
    snd = 0;
    card = audio_open_playback(cardno, device);
    if (card == 0) { return 0 - 1; }                     # silent, as before
    if (audio_set_params(card, 48000, 2, 16) >= 0) {
        if (audio_prepare(card) >= 0) { return 0; }
    }
    audio_close(card);
    card = 0;
    return 0 - 1;
}

# How many of the frames it took.
fn sound_write(buf, frames): i64 {
    if (snd != 0) { return vani_pipewire_write(snd, buf, frames); }
    return audio_write_nb(card, buf, frames);            # -1 while card is 0
}
```

| Call | Answers |
|---|---|
| `vani_pipewire_open(rate, channels, alsa_fmt, name, buffer_frames, wait_ms)` | a handle, or a negative error |
| `vani_pipewire_write(s, buf, frames)` | the frames it took. Never waits |
| `vani_pipewire_avail(s)` | how many frames there is room for now |
| `vani_pipewire_wait(s, wait_ms)` | the same, but sleeps until there is room |
| `vani_pipewire_delay(s)` | in how many frames the next one written is heard: the clock of a film is what was written, less this |
| `vani_pipewire_drain(s)` | 1 when everything was heard, 0 until then |
| `vani_pipewire_state(s)`, `_xrun_count(s)`, `_buffer_frames(s)`, `_error(s)` | what the stream does, how often it ran empty, its buffer, why it ended |
| `vani_pipewire_close(s)`, `vani_pipewire_err_name(code)` | 0; an error in words |

- 8,000 to 192,000 frames a second, one or two channels, `S16_LE` or
  `FLOAT_LE`. The server converts to what the card has.
- One thread. Nothing waits but `open` and `wait`, each at most as long as it
  is told. When the server goes, or the user ends the stream in the mixer, every
  call says so with a negative number.
- ⚠ A short sound needs `drain`: until the buffer is full or somebody says that
  no more comes, it does not start.
- On Linux `audio_write_nb` is the blocking write, so the last line above waits
  there. On AGNOS there is no such server: the open answers -38, and the same
  program plays on the card.
- `vani-pipewire.cyr` needs nothing of `vani.cyr`, and a program can include it
  alone. The comments in it are its manual.

## The optimized build

vani is source that your program compiles, so the switch is your program's own:
`cyrius build --release` (cyrius 6.8.8 or newer, x86_64) optimizes vani with it.
Over the 16 benches that is 0.51 of the instructions and 0.80 of the time of
vani 1.3.6 on cyrius 6.8.7; the tests and fuzzers run in both builds.

## Hardware targets

All of these are the same code path — vani has no per-device branching
below the yukti descriptor. The distinction is what has actually been
*run on hardware*, which is narrower than what is expected to work:

| Device | Interface | Status |
|--------|-----------|--------|
| Onboard analog (HDA / ALC897) | ALSA PCM | **Verified, audible** — cyrius-doom, 2026-06-29 |
| HDMI audio | ALSA HDMI | **Heard** — vansh 0.2.0, 2026-12-22; not yet run with this repository's own programs |
| USB audio interface | ALSA USB-audio | Not yet tested — no hardware access |
| 3.5mm jack (RPi4) | ALSA BCM2835 | Not yet tested |
| Bluetooth audio | — | Out of scope; needs a BT stack above vani |

Hardware coverage is tracked in
[`docs/development/roadmap.md`](docs/development/roadmap.md); what has
been verified and when is in
[`docs/development/state.md`](docs/development/state.md).

## Consumers

Live — these call vani today:

| Project | Profile | Usage |
|---------|---------|-------|
| **dhvani** | full | AGNOS audio engine. Bridges its f64 buffers to vani's interleaved PCM — the deepest `vani_*` exerciser and the consumer that validates the full frozen surface. |
| **cyrius-doom** | core | Game audio. 24 `audio_*` symbols, the deepest core exerciser. First consumer confirmed **audible on real hardware**. |
| **jalwa** | core (via dhvani) | Music player. Reaches the `audio_*` shim through dhvani's bundle rather than depending on vani directly. |
| **vansh** | full | The voice shell. The first that records from a microphone, and the first that uses the mixer calls. |
| **mishran** | core | AGNOS software mixer / routing daemon. Fans many per-app streams into one vani sink. |
| **cyrius-polyomino** | core | Game SFX. |
| **cyrius-bb** | core | Game SFX. |

Planned, not yet integrated — listed because the pipeline above implies
them, but **no code calls vani yet**: **shravan** (decode → playback),
**naad** (synthesis; currently reaches hardware via dhvani), **shruti**
(DAW capture + playback), **agnoshi** (voice I/O).

Current versions and per-consumer detail live in
[`docs/development/state.md`](docs/development/state.md).

## Build

```bash
cyrius deps                                       # populate lib/ from the pinned snapshot
cyrius build programs/smoke.cyr build/vani_smoke  # link-check
cyrius test tests/tcyr/vani.tcyr                  # CPU suite
cyrius test tests/tcyr/vani_pipewire.tcyr         # the module, against a pretend sound server
cyrius fuzz                                       # and against one that lies
cyrius bench tests/bcyr/vani.bcyr                 # CPU benches
cyrius distlib --all                              # → dist/vani.cyr, vani-core.cyr, vani-pipewire.cyr
```

The toolchain version is pinned by `cyrius = "X.Y.Z"` in `cyrius.cyml`
and nowhere else; CI and the release workflow both read it from there.
Targets built and gated: `x86_64-linux`, `aarch64-linux`, `riscv64-linux`
(since 1.3.5), `agnos`.
Windows/PE is explicitly **not** supported — see
[ADR 0003](docs/adr/0003-no-windows-pe-target.md).

## License

GPL-3.0-only

## Project

Part of [AGNOS](https://agnosticos.org) — the AI-native operating system.
