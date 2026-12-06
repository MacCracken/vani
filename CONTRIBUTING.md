# Contributing to Vani

## Development

1. Install the Cyrius toolchain version pinned in `cyrius.cyml`
   (`[package] cyrius`) — the pin is the only source of truth.
2. `cyrius deps` to vendor the stdlib into `lib/`.
3. `cyrius build programs/smoke.cyr build/vani_smoke` to compile.
4. `cyrius test tests/tcyr/vani.tcyr` — CPU-only, no audio hardware
   needed (this is what CI runs). The real-hardware programs under
   `programs/` need Linux with ALSA and access to `/dev/snd`.
5. `cyrius lint <file>` and `cyrius fmt <file> --check` must be clean.

## License

GPL-3.0-only.
