# Contributing to Vani

## Development

1. Install the Cyrius toolchain version pinned in `cyrius.cyml`
   (`[package] cyrius`) — the pin is the only source of truth.
2. `cyrius deps` to vendor the stdlib into `lib/`.
3. `cyrius build programs/smoke.cyr build/vani_smoke` to compile.
4. `cyrius test tests/tcyr/vani.tcyr` — CPU-only, no audio hardware
   needed (this is what CI runs). The real-hardware programs under
   `programs/` need Linux with ALSA and access to `/dev/snd`.
5. `cyrius test tests/tcyr/vani_pipewire.tcyr`, `vani_pipewire_find.tcyr`,
   `cyrius fuzz` and `./scripts/pipewire-judges.sh` for the module
   `vani-pipewire`. They play to a pretend sound server. No test may call
   `vani_pipewire_open` with the environment it was started in: it would
   reach your own.
6. CI runs the suites and the fuzzers a second time in cyrius's optimized
   build: put `CYRIUS_RELEASE=1` in front of either command.
7. `cyrius lint <file>` and `cyrius fmt <file> --check` must be clean.

## License

GPL-3.0-only.
