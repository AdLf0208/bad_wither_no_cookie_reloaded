#!/usr/bin/env bash
# In-game check for bwncr 0.2.6, the flat SDK package (mod API 0.2), Minecraft 26.4.1.
#
# What this scenario can prove:
#   1. the `/bwncr` command exists only with the mod (control below), and the
#      loaded defaults match upstream (all four switches on, empty custom list);
#   2. the policy silences exactly the upstream names, with their case quirks,
#      and leaves everything else alone;
#   3. `/bwncr silence` / `/bwncr allow` edit the custom list and rewrite
#      config/bwncr-common.toml;
#   4. `/bwncr-listen` + `/bwncr-heard` really observe the sounds this client
#      hears (a `/playsound` round trip), which is upstream's `/listen`, and the
#      capture stays the client's own: a LAN guest cannot read the host's
#      discovery command;
#   4c. the Options > Mods page shows the switch toggles, and clicking them
#      persists per-key settings files;
#   4d. `debugMode` writes one `[bwncr] debug:` server-log line per intercepted
#      name (and none while it is off);
#   5. the control run on an unmodified, launcher-built game sees no `bwncr`
#      command, so the replies above come from the port.
#
# NEGATIVE=1 keeps the scenario but expects the wither spawn to be ALLOWED; the
# run MUST fail, proving the assertion is not vacuous.
# SELFTEST=1 runs the assertions against a wrong transcript; it MUST fail too.
#
# The *silencing itself* is only observable with a sound engine: `play_sound` is
# asked as the client's engine takes a sound, which needs a client that plays
# audio. This scenario therefore proves the decision (`/bwncr check`) and the
# feed (a real played sound), and the audible half is checked in the 0.1.0
# evidence only as far as the packet route went — record that honestly, do not
# assert what cannot fail. AUDIO=1 keeps HORIZON_NO_AUDIO unset so the sound
# engine starts (the default here, unlike other ports' headless scripts).
#
# Since the SDK migration (2026-11-18) the mod is a flat `.hmod` the launcher
# compiles into the game, so GAME must name a game the launcher built with it:
#   horizon-launcher native-build ports/bwncr --instance <instance> --trust-native-code
# and then `GAME=<that horizon-client> tools/e2e.sh`. There is no `--dev-mod`:
# the package carries its code and its `assets/` together.
#
# Run through the registry:
#   ports/tools/build-slot.sh e2e --job bwncr-sdk --port ports/bwncr -- tools/e2e.sh
set -euo pipefail

CLONE=/home/adlf/Desktop/all_the_mods_10_rust_rewrite
PORT=$CLONE/ports/bwncr
SHARED=$CLONE/ports/_shared/bin/horizon-ee172b7
CTL=${CTL:-$SHARED/horizon-ctl}
# A launcher-built game carrying this package. The old default (the retired
# `tools/horizon.py build` output) no longer exists; the script fails with
# "missing binary" rather than running an unmodded game, which is intended.
GAME=${GAME:-$PORT/target/horizon-cargo/fast/horizon-client}
CONTROL_GAME=${CONTROL_GAME:-$SHARED/horizon-client}
RES=${RES:-${HORIZON_RES:-/home/adlf/.cache/horizon-e2e/root/data/horizon-launcher/versions/nightly-2026-12-24-ee172b7/.local/horizon-client/26.4.1}}
SOCK=${SOCK:-/tmp/opencode/bwncr-e2e.sock}
GSOCK=${GSOCK:-/tmp/opencode/bwncr-e2e-guest.sock}
LOG=${LOG:-/tmp/opencode/bwncr-e2e.log}
NEGATIVE=${NEGATIVE:-0}
SELFTEST=${SELFTEST:-0}
AUDIO=${AUDIO:-1}
WORLD=${WORLD:-BwncrE2E}
CONTROL_WORLD=${CONTROL_WORLD:-BwncrControl}

mkdir -p "$(dirname "$LOG")"
exec > >(tee "$LOG") 2>&1

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

ctl() { "$CTL" --socket "$SOCK" "$@"; }
gctl() { "$CTL" --socket "$GSOCK" "$@"; }

SCRATCH=""
SCRATCH2=""
PIDFILE=/tmp/opencode/bwncr-e2e.pid
# Launch the game and remember its pid: the game keeps writing to this log
# while it shuts down, and EXIT:<status> must be the log's last line.
launch_game() { # launch_game <game binary> [extra args...]
    local game=$1
    shift
    local json
    json=$("$CTL" --socket "$SOCK" launch --game "$game" "$@")
    jq -r '.launch.pid // empty' <<<"$json" >"$PIDFILE"
}
cleanup() {
    local rc=$? pid
    ctl quit >/dev/null 2>&1 || true
    gctl quit >/dev/null 2>&1 || true
    pid=$(cat "$PIDFILE" 2>/dev/null || true)
    if [ -n "${pid:-}" ]; then
        for _ in $(seq 1 100); do
            kill -0 "$pid" 2>/dev/null || break
            sleep 0.2
        done
    fi
    sleep 1
    [ -n "$SCRATCH" ] && rm -rf "$SCRATCH" 2>/dev/null || true
    [ -n "$SCRATCH2" ] && rm -rf "$SCRATCH2" 2>/dev/null || true
    rm -f "$PIDFILE" 2>/dev/null || true
    echo "EXIT:$rc"
}
trap cleanup EXIT

# The last N chat lines, one per line.
chat_lines() { ctl messages 40 | jq -r '.chat[]'; }

# Runs a chat line and waits for the tick that answers it.
say() {
    ctl chat "$1" >/dev/null
    ctl wait 4 >/dev/null
}

check_text() { # check_text <transcript> <substring> <why>
    if ! grep -qF -- "$2" <<<"$1"; then
        echo "--- text was ---" >&2
        echo "$1" >&2
        fail "$3: missing '$2'"
    fi
    echo "OK: $3"
}

expect_chat() { # expect_chat <substring> <why>
    check_text "$(chat_lines)" "$1" "$2"
}

if [ "$SELFTEST" = 1 ]; then
    echo "== selftest: the assertion must reject a wrong transcript =="
    # The "(selftest, must fail)" marker is what the hosted workflow reads to
    # accept this leg's non-zero exit as the intended inversion (template-pipeline.yml).
    check_text "bwncr: something else" "bwncr: this line is not in the chat" "selftest (selftest, must fail)"
    echo "selftest did not fail"
    exit 1
fi

[ -x "$CTL" ] || fail "missing horizon-ctl: $CTL"
[ -x "$GAME" ] || fail "missing launcher-built game: $GAME (horizon-launcher is not installed here; see the header)"
[ -x "$CONTROL_GAME" ] || fail "missing unmodified game: $CONTROL_GAME"
[ -d "$RES/assets" ] || fail "missing prepared resources: $RES"
[ -f "$PORT/bwncr.hmod" ] || fail "missing package: $PORT/bwncr.hmod"
command -v jq >/dev/null || fail "missing jq"

SCRATCH=$(mktemp -d /tmp/opencode/bwncr-home.XXXXXX)
mkdir -p "$SCRATCH"
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
# `play_sound` is asked as the client's sound engine takes a sound, so the
# engine must start: no HORIZON_NO_AUDIO unless AUDIO=0.
if [ "$AUDIO" = 0 ]; then export HORIZON_NO_AUDIO=1; fi
export HORIZON_LAUNCHER_NO_SELF_UPDATE=1
mkdir -p "$(dirname "$SOCK")"
rm -f "$SOCK"
cd "$SCRATCH"

echo "== launch (world $WORLD, the launcher-built game) =="
# --offscreen, not --headless: the Options > Mods phase drives ctl ui/click-button,
# which wait for drawn frames (ui_control.rs) — a headless game draws none and the
# commands hang. Frames also let the harness screenshot the page for the vision leg.
launch_game "$GAME" \
    --world "$WORLD" --seed 20261109 --creative --offscreen --wait --resources "$RES"
ctl wait-ready 120

echo "== 1. the defaults are upstream's =="
say "/bwncr status"
expect_chat "bwncr: silenceWither=on silenceTrader=on silenceDragon=on silenceLightning=on custom=0 debug=off" \
    "status reports upstream's defaults"

echo "== 2. the policy silences the upstream names and only them =="
say "/bwncr check entity.wither.spawn"
expect_chat "bwncr: entity.wither.spawn -> SILENCE (silenceWither)" "wither spawn"
if [ "$NEGATIVE" = 1 ]; then
    # A scenario that cannot fail is not evidence: this run MUST exit 1.
    expect_chat "bwncr: entity.wither.spawn -> ALLOW" "NEGATIVE=1 expects an allow"
    echo "NEGATIVE CONTROL DID NOT FAIL"
    exit 1
fi
say "/bwncr check minecraft:entity.wither.death"
expect_chat "bwncr: minecraft:entity.wither.death -> SILENCE (silenceWither)" "wither death, prefixed"
say "/bwncr check ENTITY.WITHER.DEATH"
expect_chat "bwncr: ENTITY.WITHER.DEATH -> SILENCE (silenceWither)" "wither death, case-insensitive"
say "/bwncr check minecraft:entity.llama.ambient"
expect_chat "bwncr: minecraft:entity.llama.ambient -> SILENCE (silenceTrader)" "llama ambient"
say "/bwncr check entity.ender_dragon.death"
expect_chat "bwncr: entity.ender_dragon.death -> SILENCE (silenceDragon)" "dragon death"
say "/bwncr check minecraft:entity.lightning_bolt.thunder"
expect_chat "bwncr: minecraft:entity.lightning_bolt.thunder -> SILENCE (silenceLightning)" "thunder"
say "/bwncr check minecraft:entity.cow.ambient"
expect_chat "bwncr: minecraft:entity.cow.ambient -> ALLOW" "an unrelated sound is allowed"

echo "== 3. the custom list edits and rewrites the config =="
say "/bwncr silence entity.cow.ambient"
expect_chat "bwncr: silenceUs += entity.cow.ambient (now 1)" "custom list append"
say "/bwncr check minecraft:entity.cow.ambient"
expect_chat "bwncr: minecraft:entity.cow.ambient -> SILENCE (silenceUs)" "custom rule"
say "/bwncr allow entity.cow.ambient"
expect_chat "bwncr: silenceUs -= entity.cow.ambient (now 0)" "custom list remove"
say "/bwncr check minecraft:entity.cow.ambient"
expect_chat "bwncr: minecraft:entity.cow.ambient -> ALLOW" "custom rule removed"
CONFIG_FILE=$(find "$SCRATCH" -name 'bwncr-common.toml' -type f -print -quit 2>/dev/null || true)
[ -n "$CONFIG_FILE" ] || fail "the config file bwncr-common.toml was not written under $SCRATCH"
grep -q '^silenceWither = true$' "$CONFIG_FILE" || fail "config lost silenceWither=true"
grep -q '^silenceUs = \[""\]$' "$CONFIG_FILE" || fail "config lost the default silenceUs entry"
echo "OK: config $CONFIG_FILE carries the defaults"

echo "== 4. /bwncr-listen observes the sounds this client hears =="
say "/bwncr-listen"
expect_chat "bwncr: listen on" "listen on"
ctl command "playsound minecraft:entity.cow.ambient master @a ~ ~ ~ 1 1" >/dev/null
ctl wait 6 >/dev/null
# Live: the name is already in chat here, before any /bwncr-heard command runs.
expect_chat "bwncr-listen: minecraft:entity.cow.ambient" "the played sound printed live, no heard command yet"
say "/bwncr-heard 8"
expect_chat "minecraft:entity.cow.ambient" "the played sound reached the feed"
say "/bwncr-listen"
expect_chat "bwncr: listen off" "listen off"
ctl command "playsound minecraft:entity.pig.ambient master @a ~ ~ ~ 1 1" >/dev/null
ctl wait 6 >/dev/null
if chat_lines | grep -qF "bwncr-listen: minecraft:entity.pig.ambient"; then
    fail "listen off still printed a live line for the pig ambient"
fi
echo "OK: listen off prints nothing live"

echo "== 4c. the Options > Mods page carries the switches as toggles =="
# Upstream registers NeoForge's ConfigurationScreen over its config spec; Horizon's
# counterpart is the mod's page in Options > Mods. Drive it with ctl: open the page,
# read the widget dump, click the Debug Mode toggle on (the debug phase below needs
# the overlay on), flip Silence Wither off and back on, and read each value back
# from the persisted per-key settings file (.horizon-mod-data/bwncr/<key>).
OPT_REPLY=$(timeout 30 "$CTL" --socket "$SOCK" options mods 2>&1 || true)
echo "options mods reply: $OPT_REPLY"
# The world is paused behind the options screen, so `ctl wait` (tick-based) would
# hang; settle in wall-clock time instead. Every GUI ctl call is timeout-bounded:
# ui/click-button wait for drawn frames, and a bounded failure must fail fast with
# the dump in the log, never hang the job.
sleep 3
ui_dump() { timeout 30 "$CTL" --socket "$SOCK" ui 2>/dev/null || true; }
UI=$(ui_dump)
echo "--- mods list ui dump ---"
echo "$UI"
if ! grep -qF "Silence Wither" <<<"$UI"; then
    # The mods page is a searchable list; a lone search match auto-selects, which
    # enables its Config button. Type the id fragment into the search field.
    CLICK_REPLY=$(timeout 30 "$CTL" --socket "$SOCK" click field-0 2>&1 || true)
    echo "click search field reply: $CLICK_REPLY"
    for ch in b w n c r; do
        timeout 10 "$CTL" --socket "$SOCK" key "$ch" tap >/dev/null 2>&1 || true
    done
    sleep 2
    UI=$(ui_dump)
    echo "--- ui after search ---"
    echo "$UI"
    CONFIG_ENABLED=$(jq -r '[.widgets[]? | select(.label == "Config") | .enabled] | first // empty' <<<"$UI" 2>/dev/null || true)
    echo "Config button enabled: $CONFIG_ENABLED"
    if [ "$CONFIG_ENABLED" != "true" ]; then
        # Fallback: click the first list row (alphabetical: Bad Wither…, Horizon, Minecraft).
        ROW_REPLY=$(timeout 30 "$CTL" --socket "$SOCK" click-at 86 48 2>&1 || true)
        echo "click first row reply: $ROW_REPLY"
        sleep 2
        UI=$(ui_dump)
        echo "--- ui after row click ---"
        echo "$UI"
    fi
    CFG_REPLY=$(timeout 30 "$CTL" --socket "$SOCK" click-button "Config" 2>&1 || true)
    echo "click Config reply: $CFG_REPLY"
    sleep 3
    UI=$(ui_dump)
fi
echo "--- options ui dump ---"
echo "$UI"
check_text "$UI" "Silence Wither" "the mods page shows the Silence Wither toggle"
check_text "$UI" "Debug Mode" "the mods page shows the Debug Mode toggle"
SHOT_DIR=${SHOT_DIR:-/tmp/opencode/bwncr-shots}
mkdir -p "$SHOT_DIR"
ctl screenshot "$SHOT_DIR/bwncr-options-mods.png" >/dev/null 2>&1 || true
echo "screenshot: $SHOT_DIR/bwncr-options-mods.png (vision leg: read-open the exported frame against the ui dump)"
click_toggle() { # click_toggle <label>: button by label, else by widget id from the dump
    local reply id
    reply=$(timeout 30 "$CTL" --socket "$SOCK" click-button "$1" 2>&1 || true)
    echo "click-button $1 reply: $reply"
    sleep 2
    if grep -q '"error"' <<<"$reply"; then
        id=$(ui_dump | jq -r --arg l "$1" '[.widgets[]? | select(.label == $l) | .id] | first // empty' 2>/dev/null || true)
        echo "fallback widget id for $1: $id"
        if [ -n "$id" ]; then
            reply=$(timeout 30 "$CTL" --socket "$SOCK" click "$id" 2>&1 || true)
            echo "click $id reply: $reply"
            sleep 2
        fi
    fi
}
click_toggle "Debug Mode"
echo "--- ui after Debug Mode click ---"
cl_ui=$(ui_dump); echo "$cl_ui"
SETTINGS_DIR=$(find "$SCRATCH" -type d -path '*/.horizon-mod-data/bwncr' -print -quit 2>/dev/null || true)
[ -n "$SETTINGS_DIR" ] || fail "no .horizon-mod-data/bwncr settings dir under $SCRATCH after the Debug Mode click (ui: $(ui_dump | head -c 600))"
ls -la "$SETTINGS_DIR" 2>/dev/null || true
grep -qx 'true' "$SETTINGS_DIR/debug_mode" \
    || fail "debug_mode setting did not persist true (dir: $(ls "$SETTINGS_DIR" 2>/dev/null); ui: $(ui_dump | head -c 600))"
echo "OK: Debug Mode toggle persisted debug_mode=true"
click_toggle "Silence Wither"
grep -qx 'false' "$SETTINGS_DIR/silence_wither" \
    || fail "silence_wither setting did not persist false (dir: $(ls "$SETTINGS_DIR" 2>/dev/null); ui: $(ui_dump | head -c 600))"
echo "OK: Silence Wither toggle persisted silence_wither=false"
click_toggle "Silence Wither"
grep -qx 'true' "$SETTINGS_DIR/silence_wither" \
    || fail "silence_wither setting did not flip back to true (dir: $(ls "$SETTINGS_DIR" 2>/dev/null); ui: $(ui_dump | head -c 600))"
echo "OK: Silence Wither toggle persisted silence_wither=true again"
SCREEN_NOW=$(ctl state 2>/dev/null | jq -r '.screen // empty' || true)
for _try in 1 2 3 4 5; do
    [ "$SCREEN_NOW" = "playing" ] && break
    for lbl in Done Back; do
        EXIT_REPLY=$(timeout 30 "$CTL" --socket "$SOCK" click-button "$lbl" 2>&1 || true)
        echo "exit click-button $lbl reply: $EXIT_REPLY"
        sleep 2
        SCREEN_NOW=$(ctl state 2>/dev/null | jq -r '.screen // empty' || true)
        [ "$SCREEN_NOW" = "playing" ] && break
    done
    [ "$SCREEN_NOW" = "playing" ] && break
    ctl key esc tap >/dev/null 2>&1 || true
    sleep 2
    SCREEN_NOW=$(ctl state 2>/dev/null | jq -r '.screen // empty' || true)
done
[ "$SCREEN_NOW" = "playing" ] && ctl wait 4 >/dev/null || true
if [ "$SCREEN_NOW" != "playing" ]; then
    fail "leaving the options page did not return to playing (screen: $SCREEN_NOW; ui: $(ui_dump | head -c 400))"
fi
echo "OK: back in the world with the toggles as set"

echo "== 4d. debugMode writes every intercepted name to the server log =="
SERVER_LOG=$(find "$SCRATCH" -name 'latest.log' -type f -print -quit 2>/dev/null || true)
[ -n "$SERVER_LOG" ] || fail "no server latest.log under $SCRATCH"
if grep -qF '[bwncr] debug:' "$SERVER_LOG"; then
    fail "a [bwncr] debug line was logged while debugMode is off"
fi
echo "OK: no [bwncr] debug line while debugMode is off"
sed -i 's/^debugMode = false$/debugMode = true/' "$CONFIG_FILE"
grep -q '^debugMode = true$' "$CONFIG_FILE" || fail "the config edit did not set debugMode=true"
say "/bwncr reload"
expect_chat "debug=on" "reload applies debugMode=true"
ctl command "playsound minecraft:entity.cow.ambient master @a ~ ~ ~ 1 1" >/dev/null
ctl command "playsound minecraft:entity.wither.spawn master @a ~ ~ ~ 1 1" >/dev/null
ctl wait 10 >/dev/null
for _ in $(seq 1 20); do
    grep -qF 'debug: minecraft:entity.cow.ambient' "$SERVER_LOG" 2>/dev/null && break
    sleep 0.5
done
grep -qF '[bwncr] debug: minecraft:entity.cow.ambient' "$SERVER_LOG" \
    || fail "no cow debug line in $SERVER_LOG (tail: $(tail -n 5 "$SERVER_LOG" 2>/dev/null))"
grep -qF '[bwncr] debug: minecraft:entity.wither.spawn' "$SERVER_LOG" \
    || fail "no wither-spawn debug line in $SERVER_LOG (tail: $(tail -n 5 "$SERVER_LOG" 2>/dev/null))"
echo "OK: debugMode logged the allowed cow ambient and the silenced wither spawn by name"

echo "== 4b. the capture is this client's own: a guest cannot read the host's =="
# Upstream's rule is a client listener; the old port exposed the toggle and the feed as
# server commands, so a LAN guest could switch on the host client's capture and read its
# sound names. The commands are now in each client's own tree.
gctl quit >/dev/null 2>&1 || true
rm -f "$GSOCK" 2>/dev/null || true
LAN=$(ctl lan open 0 commands || true)
echo "  lan open: $LAN"
PORT_NUMBER=$(jq -r '.port // "null"' <<<"$LAN" 2>/dev/null || echo null)
[ "$PORT_NUMBER" != "null" ] || fail "the host did not open its world to LAN: $LAN"
GUEST_HOME=$(mktemp -d /tmp/opencode/bwncr-guest.XXXXXX)
GUEST_LAUNCH=$(HORIZON_HOME=$GUEST_HOME/home "$CTL" --socket "$GSOCK" launch --game "$GAME" --headless \
    --resources "$RES" --no-pause 2>&1 || true)
echo "  guest launch: $GUEST_LAUNCH"
grep -q '"ok":true' <<<"$GUEST_LAUNCH" || fail "the guest game did not start: $GUEST_LAUNCH"
CONNECT=$(gctl connect "127.0.0.1:$PORT_NUMBER" Guest || true)
echo "  connect: $CONNECT"
gctl wait-for loaded --timeout 300 >/dev/null \
    || fail "the guest never loaded: $(gctl status | jq -c '{screen, server}' 2>/dev/null || true)"
gctl wait 40 >/dev/null
gctl chat "/bwncr-listen" >/dev/null
gctl wait 6 >/dev/null
gctl messages 12 | jq -r '.chat[]' | grep -q "bwncr: listen on" \
    || fail "the guest's client command did not answer in its own chat"
ctl chat "/bwncr-listen" >/dev/null
ctl wait 6 >/dev/null
# A sound only the host's client is sent: the guest never hears it.
ctl command "playsound minecraft:entity.pig.ambient master @s ~ ~ ~ 1 1" >/dev/null
ctl wait 10 >/dev/null
ctl chat "/bwncr-heard 8" >/dev/null
ctl wait 6 >/dev/null
check_text "$(chat_lines)" "minecraft:entity.pig.ambient" "the host's own capture records it"
gctl chat "/bwncr-heard 8" >/dev/null
gctl wait 6 >/dev/null
GUEST_HEARD=$(gctl messages 16 | jq -r '.chat[]' | grep -m1 '^bwncr: heard' || true)
if grep -qF "minecraft:entity.pig.ambient" <<<"$GUEST_HEARD"; then
    fail "the guest read the host client's sounds: $GUEST_HEARD"
fi
gctl chat "/bwncr-listen" >/dev/null
ctl chat "/bwncr-listen" >/dev/null
ctl wait 6 >/dev/null
gctl quit >/dev/null 2>&1 || true
rm -rf "$GUEST_HOME" 2>/dev/null || true
echo "  the guest's own toggle recorded nothing of the host's: $(grep -c . <<<"$GUEST_HEARD") lines, none with the pig"

echo "== 5. control: the unmodified game has no bwncr command =="
ctl quit >/dev/null 2>&1 || true
sleep 2
rm -f "$SOCK"
SCRATCH2=$(mktemp -d /tmp/opencode/bwncr-control.XXXXXX)
mkdir -p "$SCRATCH2"
(
    cd "$SCRATCH2"
    export HORIZON_HOME=$SCRATCH2/game
    export HORIZON_LAUNCHER_HOME=$SCRATCH2/launcher
    export XDG_DATA_HOME=$SCRATCH2/data
    export XDG_CONFIG_HOME=$SCRATCH2/config
    export HORIZON_NO_AUDIO=1
    export HORIZON_LAUNCHER_NO_SELF_UPDATE=1
    launch_game "$CONTROL_GAME" \
        --world "$CONTROL_WORLD" --seed 20261109 --creative --headless --wait \
        --resources "$RES"
    ctl wait-ready 120
    ctl chat "/bwncr status" >/dev/null
    ctl wait 4 >/dev/null
    lines=$(chat_lines)
    echo "--- control chat ---"
    echo "$lines"
    if grep -qF -- "bwncr:" <<<"$lines"; then
        fail "the unmodded game answered a bwncr command"
    fi
    echo "OK: the unmodded game has no bwncr command"
    ctl quit >/dev/null 2>&1 || true
)
rm -rf "$SCRATCH2" 2>/dev/null || true
SCRATCH2=""

echo "PASS: defaults, upstream rules, custom list, config file, Options > Mods toggles, live listen prints, debug log lines, the client-local listen feed a guest cannot read, unmodded control"
