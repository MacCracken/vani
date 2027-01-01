# 0006 — A module of its own plays through the desktop's sound server

> **Status**: Accepted
> **Date**: 2027-01-01

## Context

vani opens the card's PCM itself. On most desktops PipeWire holds the card
while anything plays, and most codecs have one subdevice. So a program that
starts while a browser plays gets a busy card (since 1.2.6 at once, [ADR
0005](0005-nonblocking-pcm-open.md)) and stays silent, and while it has the
card, everybody else is silent. kiran filed that as a request ([the
filing](../development/issues/archive/2027-01-01-sound-beside-pipewire.md)).

It meets a rule: "direct ALSA ioctls only, no PulseAudio, no PipeWire". The
audits count on it. Three ways were open: a library beside vani, vani learns
it, or neither. The maintainer chose the second, as a module of its own.

Then three smaller questions: which protocol, what the module may use of
vani, and who decides between server and card.

## Decision

**`vani-pipewire` is a third bundle, `dist/vani-pipewire.cyr`, and the one
exception to the rule.** `src/pipewire_wire.cyr` and `src/pipewire.cyr` are in
no other bundle and not in `src/lib.cyr`. They name nothing of vani's other
code, and that names nothing of them; `scripts/bundle-split.sh` holds it in
CI. A program without the include carries nothing of it.

**It speaks PulseAudio's native protocol, version 23 and no other, over the
unix socket.** PipeWire's pulse server and PulseAudio both answer it. A
server that says less than 23 is refused, so every message has one layout.
No C library.

**The program decides.** It asks the server first and the card second, with
one `if` (README, "Beside a browser"). The module does not open a card, and
no call tries both.

## Consequences

- **The stack is** consumer → vani → kernel, **or** consumer → vani-pipewire →
  sound server. Everything that the rule and the audits say about `vani.cyr`
  and `vani-core.cyr` stays true. The module has [an audit of its
  own](../audit/2027-01-01-v1.3.7-pipewire-audit.md).
- **New input from outside:** what a sound server sends. Each length and number
  in it is checked, and two fuzzers ask.
- **The pulse server has to be there.** With PipeWire it is a package of its
  own (`pipewire-pulse`). Browsers and games need it, so a desktop has it;
  where it is missing, the program goes to the card as before.
- **It takes the numbers of `AlsaFormat` and answers errno numbers,** not
  `VaniFormat` and `VaniErr`. Those are in the full bundle, which brings
  yukti and patra; the raw layer uses the same numbers as the module.
- **Linux alone.** Elsewhere the open answers -38, so the same program runs on
  AGNOS and goes to the card there.
- **A test can reach a real sound server by mistake.** None may call
  `vani_pipewire_open` with the environment it was started in.
- Reversible: a program that leaves the include away is where it was. The
  twelve calls are frozen like the others ([ADR
  0002](0002-freeze-full-vani-surface-at-1.0.md)).

**Revisit if** PipeWire's own protocol gets a stable way to play that needs no
shared memory and no thread, or if a server drops version 23.

## Alternatives considered

- **PipeWire's own protocol.** Sound travels in shared memory there, and the
  program has to answer in every cycle of the server, often within 21 ms, in
  a thread of its own. A late answer is heard by everybody who plays. The
  record that both sides write is, in its own documentation, "currently an
  internal data structure". It does not fit a library with one thread and no
  waiting.
- **A newer version of PulseAudio's protocol.** 24 to 35 add shared memory,
  encodings and messages between objects. Nothing of it is needed. Less than
  23 will not do: PipeWire tells a client that its stream was ended only from
  23 on.
- **One call that tries the server and then the card.** It would need a card
  and a device number, which only yukti or the program knows, and with them
  the rest of vani. And what to do when a server is there and does not answer
  is the program's choice.
- **One layer over both.** The two do not mean the same: on Linux
  `audio_write_nb` waits and `audio_avail` always says 2^28. A layer would hide
  that one side waits and the other does not.
- **Sending the user's cookie.** libpulse does. The cookie is a key to the
  user's sound server, and giving it to the wrong peer is a known mistake
  (CVE-2026-141196). Both servers let a program of the same user in without it.
- **A library beside vani, or nothing.** The maintainer's choice was against
  both: one library for a program to know, and games that are heard.

## References

- `src/pipewire.cyr`, `src/pipewire_wire.cyr` — the module; the comments above
  the calls are its manual
- `tests/tcyr/vani_pipewire.tcyr`, `vani_pipewire_find.tcyr`, `tests/pipewire/`,
  `fuzz/pipewire_*.fcyr`, `scripts/pipewire-judges.sh`
- PulseAudio's `PROTOCOL` file and `src/pulsecore/protocol-native.c`; PipeWire's
  `src/modules/module-protocol-pulse`, `doc/dox/internals/protocol.dox`
