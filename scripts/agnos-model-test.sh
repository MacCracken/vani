#!/usr/bin/env bash
# agnos-model-test.sh — run vani's agnos arms on the host, over a model of
# the agnos snd band.
#
# The Linux suite never compiles vani's `#ifdef CYRIUS_TARGET_AGNOS` arms,
# and an agnos binary cannot run on the build host. So this copies
# src/alsa.cyr and src/error.cyr with that define renamed to
# VANI_AGNOS_MODEL into build/agnos_model/ — the stdlib stays Linux, only
# those two files' arms switch — and runs
# tests/agnos/vani_agnos_model.tcyr, which defines the model sys_snd_*
# calls (tests/agnos/agnos_kernel.cyr) and asserts the agnos contracts:
# the snd_config shape word, can_set through snd_config, the 2^20 write
# cap, -EBADFD on an unconfigured handle, drop as close + open +
# re-config, the closed-handle answers, and (1.3.2, src/error.cyr)
# observability enabling on agnos's reference clock. Added at 1.3.1, when
# the repair review found every agnos repair revertable with CI green.
#
# Usage: ./scripts/agnos-model-test.sh   (from anywhere; runs in the repo)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
mkdir -p build/agnos_model
for f in alsa error; do
    sed 's/CYRIUS_TARGET_AGNOS/VANI_AGNOS_MODEL/g' "src/$f.cyr" > "build/agnos_model/$f.cyr"
    if ! grep -q 'VANI_AGNOS_MODEL' "build/agnos_model/$f.cyr"; then
        echo "error: src/$f.cyr has no CYRIUS_TARGET_AGNOS arms to model" >&2
        exit 1
    fi
done
cyrius test tests/agnos/vani_agnos_model.tcyr
