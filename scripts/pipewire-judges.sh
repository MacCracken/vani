#!/usr/bin/env bash
# pipewire-judges.sh — vani-pipewire judged by others than its own tests
#
# The pretend server of the tests and the module have one author, who can
# make the same mistake on both sides. So:
#
#   ./scripts/pipewire-judges.sh             pacat, the real libpulse client,
#                                            plays to the pretend server, at the
#                                            versions 23 and 35; then our own
#                                            programs do, as programs
#   ./scripts/pipewire-judges.sh pulseaudio  our client plays to the real
#   ./scripts/pipewire-judges.sh pipewire    PulseAudio, or to the real PipeWire:
#                                            every sample arrives, the delay can
#                                            be, drains end, and a server that is
#                                            killed is noticed
#
# ⛔ Nothing here reaches the sound server of the desktop it runs on, and
# nothing is heard: every server is one that this script started, in a
# folder of its own, with an output that plays nothing and without any
# module that would open a card. Every program gets that folder as its
# whole environment.
#
# A judge that is not installed is named, and the script exits 1. The
# packages of Debian and Ubuntu: pulseaudio-utils for pacat and parec,
# pulseaudio, and pipewire-pulse with wireplumber.
set -euo pipefail
cd "$(dirname "$0")/.."

SERVER="${1:-}"
case "$SERVER" in
    ''|pulseaudio|pipewire) ;;
    *) echo "usage: $0 [pulseaudio|pipewire]" >&2; exit 2 ;;
esac

D=$(mktemp -d)
mkdir -p "$D/home" "$D/rt" "$D/bin"
chmod 700 "$D/rt"
PIDS=""
stop() {
    for p in $PIDS; do kill "$p" 2>/dev/null || true; done
    for p in $PIDS; do wait "$p" 2>/dev/null || true; done
    PIDS=""
}
trap 'stop; rm -r "$D"' EXIT
rc=0
fail() { echo "FAIL  $*"; rc=1; }

# A command that knows this folder and nothing of the desktop's. `behind`
# becomes the command, so "behind ... &" gives its own process number.
alone() { ( behind "$@" ); }
behind() {
    exec env -i PATH="$PATH" HOME="$D/home" XDG_RUNTIME_DIR="$D/rt" XDG_CONFIG_HOME="$D/home" \
        XDG_STATE_HOME="$D/home" PULSE_CLIENTCONFIG=/dev/null PULSE_COOKIE="$D/home/cookie" \
        ${LD_LIBRARY_PATH:+LD_LIBRARY_PATH="$LD_LIBRARY_PATH"} "$@"
}
has() {
    for t in "$@"; do
        command -v "$t" > /dev/null && continue
        fail "$t is not installed: this judge was not heard"
        return 1
    done
}
socket() {      # wait until the socket $1 is there
    local i=0
    while [ ! -S "$1" ]; do
        sleep 0.05
        i=$((i + 1))
        [ "$i" -lt 200 ] || { fail "no socket $1"; return 1; }
    done
}
build() { cyrius build "$1" "$D/bin/$(basename "$1" .cyr)" > "$D/build.log" 2>&1 || { cat "$D/build.log"; exit 1; }; }

build tests/pipewire/pretend_main.cyr
build tests/pipewire/judge.cyr
build programs/pipewire_probe.cyr

# One client against the pretend server. $1 what it is, $2 the version,
# $3 the bytes that have to come, the rest is the client.
against_pretend() {
    local what=$1 version=$2 bytes=$3
    shift 3
    local s="$D/rt/$what"
    "$D/bin/pretend_main" serve "$s" "$version" "$bytes" > "$D/server.log" 2>&1 &
    local server=$!
    PIDS="$server"
    socket "$s" || return 0
    local got=0
    alone PULSE_SERVER="unix:$s" timeout 20 "$@" > "$D/client.log" 2>&1 || got=$?
    local judged=0
    wait "$server" || judged=$?
    PIDS=""
    rm -f "$s"
    if [ "$got" -ne 0 ] || [ "$judged" -ne 0 ]; then
        cat "$D/client.log" "$D/server.log"
        fail "$what at version $version: client $got, server $judged"
    else
        echo "ok    $what, $(cat "$D/server.log")"
    fi
}

if [ -z "$SERVER" ]; then
    if has pacat; then
        "$D/bin/pretend_main" pattern 192000 > "$D/noise.raw"
        for v in 23 35; do
            against_pretend pacat "$v" 192000 pacat --playback --raw --rate=48000 --format=s16le \
                --channels=2 --latency-msec=100 --client-name=pacat "$D/noise.raw"
        done
    fi
    # Our own client as a program, with a real clock and a real environment.
    # The probe plays zeros, so the server's pattern does not fit: it has to
    # say "wrong" and nothing else.
    for v in 23 35; do
        "$D/bin/pretend_main" serve "$D/rt/probe" "$v" 38400 > "$D/server.log" 2>&1 &
        PIDS=$!
        if socket "$D/rt/probe"; then
            alone PULSE_SERVER="$D/rt/probe" timeout 20 "$D/bin/pipewire_probe" > "$D/client.log" 2>&1 \
                || { cat "$D/client.log"; fail "pipewire_probe at version $v"; }
            wait "$PIDS" || true
            if grep -q 'bytes 38400 .* heard 38400, malformed 0, unasked 0,' "$D/server.log"; then
                echo "ok    pipewire_probe, $(cat "$D/server.log")"
            else
                cat "$D/server.log"; fail "pipewire_probe at version $v"
            fi
        fi
        PIDS=""
        rm -f "$D/rt/probe"
    done
    got=0
    alone "$D/bin/pipewire_probe" > "$D/client.log" 2>&1 || got=$?
    if [ "$got" -eq 2 ] && grep -q 'no sound server' "$D/client.log"; then
        echo "ok    pipewire_probe, and nobody is there"
    elif [ -S /run/pulse/native ]; then
        echo "----  this machine has a PulseAudio for the whole system: 'nobody' cannot be tried"
    else
        cat "$D/client.log"; fail "pipewire_probe without a server exited $got"
    fi
    exit "$rc"
fi

# --- the real servers -----------------------------------------------------------
# One second of noise, and what the output's monitor recorded of it.
# 0: every sample arrived. 1: not. 2: not, and the stream ran empty.
play_and_record() {
    local monitor=$1
    # the recorder first, and its stream needs a moment to stand
    behind parec --record --raw --rate=48000 --format=s16le --channels=2 \
        --latency-msec=50 --device="$monitor" "$D/heard.raw" > "$D/parec.log" 2>&1 &
    local rec=$!
    PIDS="$PIDS $rec"
    sleep 2
    local got=0
    alone VANI_PIPEWIRE_JUDGE=null-sink timeout 60 "$D/bin/judge" play > "$D/client.log" 2>&1 || got=1
    sleep 1
    kill "$rec" 2>/dev/null || true
    wait "$rec" 2>/dev/null || true
    "$D/bin/judge" find "$D/heard.raw" > "$D/find.log" 2>&1 || got=1
    if [ "$got" = 1 ] && grep -q 'ran empty [1-9]' "$D/client.log"; then return 2; fi
    return "$got"
}

# $1 the server's name, $2 the one to stop, $3 its output's monitor. Its
# socket is there.
judge_server() {
    local name=$1 pid=$2 monitor=$3
    # A machine that stood still for a tenth of a second leaves a gap, which
    # the client counts. Then the same again, three times at most.
    local got=2 try=0
    while [ "$got" = 2 ] && [ "$try" -lt 3 ]; do
        got=0
        try=$((try + 1))
        play_and_record "$monitor" || got=$?
    done
    if [ "$got" = 0 ]; then
        echo "ok    $name: $(tr '\n' ';' < "$D/client.log")"
        echo "ok    $name: every sample arrived: $(cat "$D/find.log")"
    else
        cat "$D/client.log" "$D/find.log" "$D/parec.log"
        fail "$name: what was recorded is not what was sent"
    fi
    alone timeout 20 "$D/bin/pipewire_probe" > "$D/client.log" 2>&1 \
        || { cat "$D/client.log"; fail "$name: pipewire_probe"; }
    # and now the server dies
    behind VANI_PIPEWIRE_JUDGE=null-sink "$D/bin/judge" until-it-dies > "$D/client.log" 2>&1 &
    local judge=$!
    sleep 2
    kill -9 "$pid"
    wait "$pid" 2>/dev/null || true
    if wait "$judge"; then
        echo "ok    $name, killed: $(tail -n 1 "$D/client.log")"
    else
        cat "$D/client.log"; fail "$name: the client did not see that the server went"
    fi
}

if [ "$SERVER" = pulseaudio ] && has pulseaudio parec; then
    # No cookie, no card, one output that plays nothing.
    # --use-pid-file=no: nothing of the desktop's is looked at either.
    mkdir -p "$D/rt/pulse"
    behind pulseaudio -n --daemonize=no --exit-idle-time=-1 --use-pid-file=no --disable-shm=yes \
        -L "module-null-sink sink_name=nothing rate=48000 format=s16le channels=2" \
        -L "module-native-protocol-unix socket=$D/rt/pulse/native auth-cookie-enabled=0" \
        > "$D/pulse.log" 2>&1 &
    pa=$!
    PIDS="$pa"
    if socket "$D/rt/pulse/native"; then
        echo "      $(pulseaudio --version)"
        judge_server PulseAudio "$pa" nothing.monitor
    else
        cat "$D/pulse.log"
    fi
    stop
    rm -rf "$D/rt/pulse"
fi

if [ "$SERVER" = pipewire ] && has pipewire pipewire-pulse wireplumber parec pactl; then
    # WirePlumber before 0.5 has its settings elsewhere. It would not read the
    # ones below, and look for the cards of this machine.
    case "$(wireplumber --version)" in
        *"libwireplumber 0."[0-4].*) fail "WirePlumber is older than 0.5: not started"; exit 1 ;;
    esac
    # Our own settings: an output that plays nothing, and nothing that looks
    # for a card. WirePlumber links the streams; its monitors of ALSA and
    # Bluetooth are off.
    mkdir -p "$D/home/pipewire/pipewire.conf.d" "$D/home/wireplumber/wireplumber.conf.d"
    cat > "$D/home/pipewire/pipewire.conf.d/nothing.conf" <<'CONF'
context.objects = [
  { factory = adapter
    args = {
      factory.name = support.null-audio-sink
      node.name = nothing
      media.class = Audio/Sink
      object.linger = true
      audio.position = [ FL FR ]
      audio.rate = 48000
      monitor.channel-volumes = false
    } }
]
CONF
    cat > "$D/home/wireplumber/wireplumber.conf.d/nothing.conf" <<'CONF'
wireplumber.profiles = {
  main = {
    hardware.audio = disabled
    hardware.bluetooth = disabled
    hardware.video-capture = disabled
  }
}
CONF
    behind pipewire > "$D/pw.log" 2>&1 &
    PIDS="$!"
    socket "$D/rt/pipewire-0" || cat "$D/pw.log"
    behind wireplumber > "$D/wp.log" 2>&1 &
    PIDS="$PIDS $!"
    behind pipewire-pulse > "$D/pp.log" 2>&1 &
    pp=$!
    PIDS="$PIDS $pp"
    if socket "$D/rt/pulse/native"; then
        i=0
        until alone pactl list short sinks 2>/dev/null | grep -q nothing || [ "$i" -ge 100 ]; do
            sleep 0.1
            i=$((i + 1))
        done
        echo "      $(pipewire-pulse --version | tail -n 1), $(wireplumber --version | tail -n 1)"
        alone pactl list short sinks || true
        judge_server PipeWire "$pp" nothing.monitor
        [ "$rc" -eq 0 ] || tail -n 40 "$D/pw.log" "$D/wp.log" "$D/pp.log"
    else
        cat "$D/pw.log" "$D/wp.log" "$D/pp.log"
    fi
    stop
fi
exit "$rc"
