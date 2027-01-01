# Request: sound on a desktop where PipeWire has the card — resolved

**Status:** **RESOLVED** in vani 1.3.7 (2027-01-01). The maintainer chose the second way, vani learns it, as a module
with a bundle of its own: `dist/vani-pipewire.cyr`, in cyrius `lib/vani-pipewire.cyr`. The rule stays for vani's other
code ([ADR 0006](../../../adr/0006-a-module-for-the-sound-server.md)). The four things that kiran needs: 1.
`vani_pipewire_open(48000, 2, fmt, name, 0, 1000)` · 2. `vani_pipewire_write` and `vani_pipewire_avail`, neither of which
waits · 3. `vani_pipewire_delay` · 4. a negative number from every call, and no wait over the one that `open` was told.
One thing in the text below is not so on Linux: `audio_write_nb` waits there, and `audio_avail` always says 2^28. Real
room and delay for the card are in the roadmap. CHANGELOG [1.3.7].
**Filed:** 2027-01-01, from kiran, whose 2.1.0 plays its sound through vani. The maintainer wished for it that day, before this rule was
looked up.
**Severity:** Medium for programs on a desktop, none for AGNOS. Nothing is wrong in vani 1.3.6.
**Needed by:** kiran, for games that are played on an ordinary Linux desktop.

## Summary

vani opens the card's PCM itself. On most desktops PipeWire holds the card while anything plays, and most codecs have one subdevice. So a game
that starts while a browser plays gets a busy card (`O_NONBLOCK`, ADR 0005) and stays silent, and while a game plays, everybody else does.

## The rule

`CLAUDE.md` says "Direct ALSA ioctls only — no PulseAudio, no PipeWire", and the audits count on it. So one of these has to be chosen:

| Way | What it means |
|---|---|
| **A library beside vani** (kiran's proposal) | It speaks PulseAudio's protocol over the socket that PipeWire offers too, without any C library, and takes the same frames. vani stays as it is, and a program asks the one first and then the other |
| **vani learns it** | One library for a program to know. The rule goes, and with it a part of what the audits say |
| **Neither** | Right for AGNOS. On a desktop, a program has the card or is silent |

## What kiran needs of it, wherever it is

1. Open for 48,000 frames a second, two channels, 16 bits or f32, with a name that the desktop's mixer shows.
2. Write without waiting, and ask how many frames there is room for, as `audio_write_nb` and `audio_avail` do.
3. Say how long it takes until a frame is heard, for films.
4. An answer, and not a wait, when there is nobody to play to, or when they go.
