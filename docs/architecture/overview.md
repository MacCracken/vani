# Vani Architecture

## Layered model

```
consumer (jalwa, dhvani, …)
    ↓
vani  — single bundled module (lib/vani.cyr)
    ├─ src/alsa.cyr     raw ALSA ioctls (open, hw_params, write/read, drain)
    ├─ src/error.cyr    typed VaniErr + Result helpers
    ├─ src/format.cyr   VaniFormat + frame/byte math
    ├─ src/buffer.cyr   pow-of-2 ring buffer
    ├─ src/device.cyr   VaniDevice (wraps alsa)
    ├─ src/playback.cyr XRUN recovery on write
    ├─ src/capture.cyr  XRUN recovery on read
    └─ src/mixer.cyr    /dev/snd/controlC{N}
    ↓
stdlib syscalls.cyr — open/close/ioctl/read/write
    ↓
Linux ALSA kernel module
```

Beside it stands the module `vani-pipewire`, which the code above does not
know and which does not know it ([below](#vani-pipewire)):

```
consumer
    ↓
vani-pipewire  — a bundle of its own (lib/vani-pipewire.cyr), Linux
    ├─ src/pipewire.cyr       the calls, the states, the socket
    └─ src/pipewire_wire.cyr  the bytes of the protocol
    ↓
the desktop's sound server (PipeWire, PulseAudio), over its unix socket
```

Vani is the **single audio authority in stdlib** — same model as
mabda for GPU. The raw ALSA ioctl primitives (`audio_*`) live in
`src/alsa.cyr` rather than a separate stdlib `audio.cyr`. This was
absorbed at v0.1.0 (lifted from the prior `cyrius/lib/audio.cyr`);
that legacy path is now retired and gone. Downstream
code that wants ALSA does `include "lib/vani.cyr"` and gets the
entire stack from one bundle.

## ALSA device model

```
/dev/snd/
  controlC0     — card 0 control device (mixer, info)         ← src/mixer.cyr
  pcmC0D0p      — card 0, device 0, playback                  ← src/device.cyr
  pcmC0D0c      — card 0, device 0, capture                   ← src/device.cyr
  pcmC0D1p      — card 0, device 1, playback (HDMI)
```

## Playback flow

```
1. vani_open_playback(card, device)
       → audio_open_playback (alsa.cyr) → open("/dev/snd/pcmCxDxp", O_WRONLY | O_NONBLOCK)
       → fcntl(F_SETFL) clears O_NONBLOCK before any PREPARE
         (a busy PCM fails at once; transfers still block —
          001-pcm-open-nonblock.md)
2. vani_configure(d, fmt)
       → audio_set_params_fmt(…, vani_format_alsa(fmt), 0, 0) (alsa.cyr)
       → ioctl(SNDRV_PCM_IOCTL_HW_PARAMS); rate / channels / bits cached
3. vani_prepare(d)
       → ioctl(SNDRV_PCM_IOCTL_PREPARE)
4. vani_play(d, buf, frames)
       → ioctl(SNDRV_PCM_IOCTL_WRITEI_FRAMES)
       → on XRUN: vani_xrun_inc → audio_prepare → retry once
5. vani_drain(d) or vani_drop(d)
       → ioctl DRAIN (wait for tail) / DROP (discard)
6. vani_close(d) → ioctl(DROP), close(fd); the transfer scratch is freed
```

All via direct syscalls. No libasound. No middleware.

## Buffer model

```
producer (decoder / synth / mixer)
   ↓ vani_ring_write
RingBuffer  (pow-of-2 bytes, mask-wrap, used / free queries)
   ↓ vani_play_from_ring
audio_write (src/alsa.cyr) → kernel ALSA buffer → DMA → DAC → speakers
```

Configurable ring buffer size trades latency for reliability:

- 64 ms ring  → safe, no underruns, casual playback
-  5 ms ring  → low latency, pro audio, risk of underrun

`vani_ms_to_frames(fmt, ms)` + `vani_frames_to_bytes(fmt, frames)`
compose to size the ring at a target latency for a given format.

The kernel's own ring behind it has a size too. `vani_configure` leaves
it to the kernel, which takes the smallest period the card has and then
the largest buffer of such periods; `vani_configure_buffered` and the
presets ask for sizes. Either way `vani_period_frames(d)` and
`vani_buffer_frames(d)` say what the device runs with, read from the
kernel's answer (1.3.6).

## XRUN recovery

A transfer cut short — by an XRUN, a signal or a stop — returns the
frames it did move: a positive count, which `vani_play` / `vani_record`
pass on as Ok (callers loop until every frame is written). Only a
transfer that moved nothing returns a negative errno; after an underrun
the PCM is in `SND_PCM_STATE_XRUN`. vani's recovery policy for the
negative case:

The classification is a pure function, `_vani_recovery_for(xfer_result,
state)` in `src/error.cyr`, so it can be tested without a device — see
[ADR 0004](../adr/0004-recovery-policy-seam.md). Both transfer paths
classify through it, then act:

| State | Action | Action constant |
|-------|--------|-----------------|
| XRUN | `audio_prepare` → retry once. Increment xrun_count. | `VANI_RECOVERY_REPREPARE` |
| SUSPENDED | `audio_resume`; if the kernel lacks it, `audio_prepare`. Then retry once. | `VANI_RECOVERY_RESUME` |
| DISCONNECTED, or the errno is -ENODEV | `VANI_ERR_DISCONNECTED`, **no retry** — the device is gone. | `VANI_RECOVERY_GONE` |
| RUNNING / PREPARED and the errno is -EINTR | reissue once (no prepare), then classify that attempt. | `VANI_RECOVERY_REISSUE` |
| anything else, or a failed STATUS ioctl | `VANI_ERR_WRITE` / `VANI_ERR_READ`. Not "the handle is dead": a stream in SETUP (after `vani_drain` / `vani_drop`, or a configure with no prepare) needs `vani_prepare(d)`. | `VANI_RECOVERY_FAIL` |

The state comes from `_vani_state_probe`, not the raw STATUS read: once a
card is unplugged every ioctl on its fd answers -ENODEV (and one on a
DISCONNECTED substream -EBADFD), so state 8 is never reported by a
successful STATUS. The probe maps those two errnos to DISCONNECTED.
Through 1.3.0 they read as a failed STATUS, so an unplug came back as
`VANI_ERR_WRITE` / `VANI_ERR_READ` and `VANI_ERR_DISCONNECTED` — despite
the 1.2.1 row above — was reachable only from a test.

Recovery retries once per action: an XRUN or SUSPENDED stream is
recovered and the transfer retried once (an -EINTR reissue may come
first, so one call can make three transfers); if that retry fails, vani
returns `VANI_ERR_UNDERRUN` / `VANI_ERR_OVERRUN`, or `VANI_ERR_SUSPENDED`,
so the caller decides whether to drop samples or back off.

Two of these rows were wrong for several releases and the errors were
instructive. SUSPENDED was documented as "surface it, resume needs
explicit consent" long after the code had started resuming. DISCONNECTED
had no row at all because `SND_PCM_STATE_DISCONNECTED` was missing from
`AlsaPcmState` — so an unplugged device fell into the XRUN-adjacent
generic branch and was treated as *recoverable*. Both fixed at 1.2.1.

## Mixer

The control device is a separate fd from the PCM stream:
`/dev/snd/controlC{N}`. Volume / mute / source-select are exposed
as numeric "elements" via `SNDRV_CTL_IOCTL_ELEM_*`.

The element ID descriptor and the value union are large structs —
`snd_ctl_elem_id` 64 B, `snd_ctl_elem_info` 272 B, `snd_ctl_elem_value`
1224 B, `snd_ctl_elem_list` 80 B, all pinned by tests against the UAPI
headers. Volume and mute read/write shipped at 0.3.0.

Four properties are load-bearing and easy to get wrong:

- **Every value entry point type-gates first.** `ELEM_READ` and
  `ELEM_WRITE` have no kernel-side type check, so reading an INTEGER
  element as BOOLEAN returns a confident, wrong answer. All eight
  accessors issue `ELEM_INFO` and reject the wrong type; `get_mute` was
  the one that did not, until 1.2.0.
- **The element count is bounded before use.** `count` arrives from the
  kernel and drives a `store64` loop into a 1224-byte *stack* buffer.
  A count above the UAPI's `integer.value[128]` extent is rejected
  (Err), and the two-pass `ELEM_LIST` clamps the second pass's `used`
  to what the first pass actually allocated.
- **A name reaches index 0 of a MIXER element only.** The calls by name
  (`vani_mixer_get_volume`, `_set_volume`, `_get_mute`, `_set_mute`)
  address an element by iface MIXER, device 0, subdevice 0, index 0 and
  its name. Entries with a higher index, of another device or on another
  interface share a name with that one or are not found at all —
  `_vani_mixer_list_addressable` says which entries a name reaches.
- **An entry of the listing reaches itself.** The same four calls with
  `_at` take the listing and a position in it (1.3.6). They send the
  entry's id, whose numid is the kernel's own number for the element, and
  the kernel looks at nothing else. `vani_mixer_list_iface`, `_device`
  and `_index` tell two entries of one name apart. A numid is not used
  again while the card is there, so the entry of an element that has gone
  answers an error, never another element. Take a new listing when a card
  was opened again.

## yukti integration

```
yukti: "card 0 has PCM playback at /dev/snd/pcmC0D0p"
   ↓
vani_open_yukti(desc)
   ↓
vani_format_negotiate (HW_REFINE): the capabilities — yukti's
descriptor carries none
   ↓
vani_configure to the negotiated format
   ↓
(a decoder or synth produces PCM frames)
   ↓
vani_play: write PCM frames
   ↓
speakers: sound
```

`vani_open_yukti` takes the descriptor alone — direction comes from the
descriptor, not a second argument. It was `(desc, direction)` before
0.3.0; that signature appears in older docs and is wrong.

vani never scans for hardware. yukti finds it. vani uses it.


## vani-pipewire

Playing through the sound server that has the card. Why it exists and why it
stands apart: [ADR 0006](../adr/0006-a-module-for-the-sound-server.md). How to
use it: the README, "Beside a browser", and the comments above its calls.

**One thread, no waiting.** Every call begins with `_vpw_pump`: send what is
left over, read what is there (16 reads at most), act on each whole packet,
and only when nothing more is there look at the clock. In that order, because
a program that stood in a debugger for a minute finds the answer waiting and
must not blame the server. `open` and `wait` sleep between two pumps, at most
250 ms at a time.

**States.** `AUTH → NAME → CREATE → READY → DEAD`. The three first are one
question each. The first error stays, and the handle does not come back.

**Room** is what the server asked for, added up, less what was written. More
is never written. A frame of sound that the socket takes in part is kept and
sent to its end before anything else, and until then there is no room: nothing
is torn.

**The delay** is asked for every 250 ms, which is also the sign of life: 5
seconds without an answer end the stream. The answer speaks about exactly the
bytes written before the question, since the socket keeps the order, and about
the moment in the middle of its way. From there the time is taken off while
the stream plays and what is written is added. While it plays on, a small
difference moves the value by an eighth, because PipeWire measures once a
cycle.

Four things that only the real servers showed, or that are theirs:

- **PulseAudio needs the credentials with the message.** It accepts a client
  and asks the kernel for them after that (`SO_PASSCRED`). What is sent
  between the two has none, and it refuses. So the module sets the same option
  on its own socket, and the kernel always adds them.
- **PipeWire says UNDERFLOW after a drain,** when its card plays on for a
  moment. The module does not count that as running empty.
- **PipeWire can drop a stream that failed without a word.** The next question
  for the delay is then answered "no such entity", and the module says `GONE`.
- **PulseAudio's null output renders up to 2 seconds of silence ahead** when
  nothing plays. A stream that starts then is heard after that, and the delay
  says so. A card does not do this.

**The tests** play both sides in one thread, over a socket pair and by a clock
that they move themselves (`tests/pipewire/`). `scripts/pipewire-judges.sh`
asks the ones who did not write it: libpulse's `pacat`, PulseAudio and
PipeWire.

## Distribution profiles

Three bundles come out of `cyrius distlib --all`, all committed and all
drift-gated in CI (bundles *and* their `.deps` sidecars):

| Profile | File | Contents | Symbols |
|---------|------|----------|---------|
| full | `dist/vani.cyr` | all eight modules — the whole `vani_*` surface | 118 |
| core | `dist/vani-core.cyr` | `src/alsa.cyr` alone — the raw `audio_*` PCM shim | 25 |
| pipewire | `dist/vani-pipewire.cyr` | `src/pipewire_wire.cyr` and `src/pipewire.cyr` — the module for the desktop's sound server | 12 |

The core profile exists because `src/alsa.cyr` is **self-contained by
construction**: zero cross-module references in its source. That is a
property to preserve, not an accident — adding a call from `alsa.cyr`
into any sibling module silently breaks the single-module bundle.

Core omits the `vani_*` device wrapper, the `vani_play` / `vani_record`
XRUN-recovery wrappers, ring buffer, mixer, typed errors and yukti
integration — the raw PCM shim keeps both directions. It suits consumers
that need only "open / set_params / write / read / drain / close" and do
not want to pay the
full bundle's parse and codegen cost. Originally driven by the
cyrius-doom proposal at `cyrius-doom/docs/proposals/vani-audio-core-profile.md`.

The `.deps` sidecars record the stdlib leaves each bundle needs; a
consumer's `cyrius deps` reads them. A stale sidecar breaks downstream
builds while both `.cyr` files look fine, which is why the drift gate
covers them.

Through the cyrius 6.6.8 distlib the sidecar was computed from every
identifier-shaped word in the bundle, **comments included**, so a word
in a `src/alsa.cyr` comment could add stdlib modules to the core profile
([002](002-distlib-deps-counts-comment-words.md)). Since 6.6.18 the
sidecar is compile-verified and comment words do not move it (re-checked
on the 6.7.18 pin at 1.3.1); 002 is kept as the history.

## The pin is the supply chain

`cyrius build` resolves `include "lib/…"` from
`$CYRIUS_HOME/versions/<pin>/lib` — the version-pinned toolchain
snapshot — **not** from the repo's `./lib/`. The vendored `./lib/` is
editor and IDE support, and the source of the `./lib/ shadows
version-pinned …` warning; nothing else.

Established twice, by experiment: the 1.1.2 audit planted a canary
function in `lib/alloc.cyr` and it never appeared in the binary; the
1.1.4 sweep appended a deliberate **syntax error** to `lib/tagged.cyr`
and the build succeeded, byte-identical.

Two consequences worth internalising:

- Editing `lib/*.cyr` to test a hypothesis does nothing. Change the pin.
- Any A/B that swaps `./lib/` contents measures nothing. Vary
  `cyrius = "X.Y.Z"` in `cyrius.cyml` instead.
