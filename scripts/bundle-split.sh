#!/usr/bin/env bash
# bundle-split.sh — vani-pipewire stands beside vani.cyr and vani-core.cyr,
# and neither side holds or needs anything of the other (docs/adr/0006).
#
# vani's rule is "direct ALSA ioctls only", with that one module as its
# exception, so this checks the committed dist/:
#
#   a. no bundle but vani-pipewire.cyr has the module's names in it, and
#      vani-pipewire.cyr has all twelve calls;
#   b. it shares no top-level name with either of the others: functions,
#      globals, constants, enums and their members, structs;
#   c. it opens no device: no /dev/snd and no ioctl;
#   d. a program with both compiles without a warning and answers right in
#      BOTH orders, and one with vani-pipewire.cyr alone does, from
#      exactly the leaves that its .deps names.
#
# The programs of d call the module with an argument that it refuses. They
# look for no sound server and open no device.
#
# Usage: ./scripts/bundle-split.sh [--aarch64|--riscv64] [workdir]
set -euo pipefail
cd "$(dirname "$0")/.."

ARCH=""
RUNNER=""
case "${1:-}" in
    --aarch64) ARCH="--aarch64"; RUNNER="qemu-aarch64"; shift ;;
    --riscv64) ARCH="--riscv64"; RUNNER="qemu-riscv64"; shift ;;
esac
OUT="${1:-build/bundle-split}"
mkdir -p "$OUT"
MODULE=dist/vani-pipewire.cyr
rc=0
fail() { echo "FAIL  $*"; rc=1; }

# --- a, c: what stands where --------------------------------------------------
for b in dist/vani.cyr dist/vani-core.cyr; do
    if grep -niE '(_|^|[^a-z])(vpw_|vani_pipewire|vaniPipewire|_vanipw)' "$b"; then
        fail "$b names something of the module"
    fi
done
calls=$(grep -c '^fn vani_pipewire_' "$MODULE" || true)
[ "$calls" -eq 12 ] || fail "$MODULE has $calls public calls, not 12"
if sed 's/#.*//' "$MODULE" | grep -nE '/dev/|ioctl|SYS_IOCTL'; then
    fail "$MODULE reaches for a device"
fi

# --- b: names -----------------------------------------------------------------
# Every source is in cyrfmt's form: a declaration begins in the first column
# and a member of an enum four spaces in, or behind its enum's brace.
names() {
    awk '
        { sub(/[ \t]*#( .*)?$/, "") }
        /^enum / {
            n = $2; sub(/\{.*/, "", n); print n; inside = 1
            line = $0; if (index(line, "{") == 0) next
            sub(/^[^{]*\{/, "", line); members(line); next
        }
        inside { members($0); next }
        /^(fn|var|const|struct|union) / {
            n = $2; sub(/[^A-Za-z0-9_].*/, "", n); print n
        }
        function members(line,   i, k, part, m) {
            if (index(line, "}")) { inside = 0; sub(/\}.*/, "", line) }
            k = split(line, part, /[;,]/)
            for (i = 1; i <= k; i++) {
                m = part[i]; sub(/^[ \t]+/, "", m); sub(/[^A-Za-z0-9_].*/, "", m)
                if (m != "") print m
            }
        }' "$1" | sort
}
# A reader that misses a kind of declaration would find nothing in common.
printf 'fn f_a(x): i64 {\n    var l = 1;\n}\nvar g_a = 0;    # var no\nconst c_a = 1;\nenum E_a { m_a = 1; m_b = 2; }\nenum E_b {\n    m_c = 0 - 1;    # no\n    m_d;\n}\nstruct s_a {\n    field: i64;\n}\n' > "$OUT/sample.cyr"
[ "$(names "$OUT/sample.cyr" | tr '\n' ' ')" = "E_a E_b c_a f_a g_a m_a m_b m_c m_d s_a " ] \
    || fail "the reader of names misreads its own sample: $(names "$OUT/sample.cyr" | tr '\n' ' ')"
names "$MODULE" > "$OUT/module.names"
twice=$(uniq -d "$OUT/module.names")
[ -z "$twice" ] || fail "$MODULE declares twice: $twice"
for b in dist/vani.cyr dist/vani-core.cyr; do
    names "$b" > "$OUT/other.names"
    both=$(comm -12 <(uniq "$OUT/module.names") <(uniq "$OUT/other.names"))
    [ -z "$both" ] || fail "$b and $MODULE both declare: $both"
    echo "ok    $b ($(wc -l < "$OUT/other.names") names) and $MODULE ($(wc -l < "$OUT/module.names")) share none"
done

# --- d: programs --------------------------------------------------------------
# $1 the program's name, $2 whether vani's other code is in it; its includes
# are in $OUT/head. Exits 42 when every answer is right: an empty file would
# run and exit 0. Not behind a pipe: a failure in there would be lost.
check() {
    local name=$1 vani=$2
    {
        cat "$OUT/head"
        echo 'fn main(): i64 {'
        echo '    alloc_init();'
        if [ "$vani" = 1 ]; then
            echo '    if (audio_bit_depth(0) > 0) { return 1; }'
            echo '    if (SND_PCM_FORMAT_S16_LE != 2 || SND_PCM_FORMAT_FLOAT_LE != 14) { return 2; }'
        fi
        echo '    if (vani_pipewire_open(48000, 3, 2, "a", 0, 0) != VANI_PIPEWIRE_INVALID) { return 3; }'
        echo '    if (streq(vani_pipewire_err_name(VANI_PIPEWIRE_NOBODY), "no sound server") != 1) { return 4; }'
        echo '    if (vani_pipewire_write(0, 0, 1) != VANI_PIPEWIRE_INVALID) { return 5; }'
        echo '    return 42;'
        echo '}'
        echo 'var r = main();'
        echo 'sys_exit(r);'
    } > "$OUT/$name.cyr"
    # shellcheck disable=SC2086  # ARCH is one flag or nothing
    if ! cyrius build --no-deps $ARCH "$OUT/$name.cyr" "$OUT/$name.bin" > "$OUT/$name.log" 2>&1; then
        cat "$OUT/$name.log"; fail "$name does not compile"; return 0
    fi
    if grep -q 'warning' "$OUT/$name.log"; then
        cat "$OUT/$name.log"; fail "$name compiles with a warning"; return 0
    fi
    local got=0
    $RUNNER "$OUT/$name.bin" || got=$?
    if [ "$got" -ne 42 ]; then fail "$name exited $got, not 42"; return 0; fi
    echo "ok    $name ${ARCH#--}"
}
both() { printf 'include "%s"\ninclude "%s"\n' "$1" "$2" > "$OUT/head"; }
both dist/vani.cyr "$MODULE"; check vani-then-module 1
both "$MODULE" dist/vani.cyr; check module-then-vani 1
both dist/vani-core.cyr "$MODULE"; check core-then-module 1
both "$MODULE" dist/vani-core.cyr; check module-then-core 1
{
    grep -v -e '^#' -e '^$' "${MODULE%.cyr}.deps" | sed 's|.*|include "lib/&.cyr"|'
    sed '/^include "lib\//d' "$MODULE"
} > "$OUT/head"
check module-alone 0

[ "$rc" -eq 0 ] || echo "::error::vani-pipewire and the other bundles must not hold or need each other (docs/adr/0006)"
exit "$rc"
