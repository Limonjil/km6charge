#!/bin/sh
# Stub-environment tests for module/*.sh. No device needed.
# Usage: sh tests/run.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
MOD="$ROOT/module"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAIL=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; FAIL=$((FAIL+1)); }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$3', got '$2')"; fi; }

# --- stubs: settings (get/put/delete system KEY), node and temp files ---
mkdir -p "$TMP/bin" "$TMP/state"
cat >"$TMP/bin/settings" <<'EOF'
#!/bin/sh
F="$SETTINGS_FILE"
case "$1" in
  get) [ -f "$F" ] && cat "$F" || echo null ;;
  put) printf '%s' "$4" >"$F" ;;
  delete) rm -f "$F" ;;
esac
EOF
chmod +x "$TMP/bin/settings"
export PATH="$TMP/bin:$PATH"
export SETTINGS_FILE="$TMP/settings"
export KM6_STATE="$TMP/state"
export KM6_NODE="$TMP/chgspeed"
export KM6_TEMP="$TMP/temp"
export KM6_STATUS="$TMP/status"
export KM6_CHAN="$TMP/chan"
export KM6_MCC="$TMP/mcc"
reset_env() {
  printf '0:2' >"$KM6_NODE"; printf '300' >"$KM6_TEMP"; printf 'Charging' >"$KM6_STATUS"
  mkdir -p "$KM6_CHAN" "$KM6_MCC"
  printf '1' >"$KM6_MCC/online"; printf '9000000' >"$KM6_MCC/voltage_now"
  rm -f "$KM6_CHAN/cmd" "$KM6_CHAN/state"
  rm -f "$SETTINGS_FILE" "$KM6_STATE/mode" "$KM6_STATE/ovr" "$KM6_STATE/pub" "$KM6_STATE/service.log" "$KM6_STATE/service.log.1"
}
log_has() { grep -q -- "$1" "$KM6_STATE/service.log" 2>/dev/null && echo yes || echo no; }
log_count() { n=$(grep -c -- "$1" "$KM6_STATE/service.log" 2>/dev/null); echo "${n:-0}"; }

# --- 1. syntax and line endings ---
for f in "$MOD/service.sh" "$MOD/action.sh" "$MOD/uninstall.sh" "$ROOT/build.sh" "$0"; do
  if sh -n "$f" 2>/dev/null; then ok "sh -n $(basename "$f")"; else bad "sh -n $(basename "$f")"; fi
done
if grep -rlq $'\r' "$MOD" 2>/dev/null; then bad "CRLF found in module/"; else ok "module/ is LF"; fi

# --- 2. required files ---
for f in module.prop service.sh action.sh uninstall.sh; do
  [ -f "$MOD/$f" ] && ok "module/$f present" || bad "module/$f missing"
done
for f in README.md CHANGELOG.md LICENSE PROVENANCE.md build.sh; do
  [ -f "$ROOT/$f" ] && ok "$f present" || bad "$f missing"
done

# --- 3. service.sh applies the default level when the node differs ---
reset_env; printf '0:3' >"$KM6_NODE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "default level applied" "$(cat "$KM6_NODE")" "1:2"
chk "mode file written" "$(cat "$KM6_STATE/mode" 2>/dev/null)" "2"

# --- 3b. an already correct node is not rewritten ---
reset_env; printf '1:2' >"$KM6_NODE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "matching node left alone" "$(cat "$KM6_NODE")" "1:2"

# --- 4. service.sh honours the setting key ---
reset_env; printf '3' >"$SETTINGS_FILE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "setting 3 applied" "$(cat "$KM6_NODE")" "1:3"

# --- 5. hot battery: drop to the low-temperature level, keep the wish ---
reset_env; printf '1' >"$SETTINGS_FILE"; printf '500' >"$KM6_TEMP"; printf '0:1' >"$KM6_NODE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "hot guard drops to 3" "$(cat "$KM6_NODE")" "1:3"
chk "hot guard keeps the wish" "$(cat "$SETTINGS_FILE")" "1"
chk "override recorded" "$(cat "$KM6_STATE/ovr" 2>/dev/null)" "3"

# --- 5b. same setting, normal temperature keeps super fast ---
reset_env; printf '1' >"$SETTINGS_FILE"; printf '300' >"$KM6_TEMP"; printf '0:2' >"$KM6_NODE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "super fast applied when cool" "$(cat "$KM6_NODE")" "1:1"
chk "no override when cool" "$( [ -f "$KM6_STATE/ovr" ] && echo set || echo none )" "none"

# --- 5c. cooled down: the override is dropped and the wish returns ---
reset_env; printf '1' >"$SETTINGS_FILE"; printf '410' >"$KM6_TEMP"; printf '1:3' >"$KM6_NODE"
printf '3' >"$KM6_STATE/ovr"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "wish restored after cooling" "$(cat "$KM6_NODE")" "1:1"
chk "override cleared" "$( [ -f "$KM6_STATE/ovr" ] && echo set || echo none )" "none"

# --- 5d. unreadable temperature neither guards nor forgets ---
reset_env; printf '1' >"$SETTINGS_FILE"; printf '??' >"$KM6_TEMP"; printf '0:2' >"$KM6_NODE"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "bad temp: wish applied" "$(cat "$KM6_NODE")" "1:1"
chk "bad temp logged once" "$(log_count 'temp unreadable')" "1"

# --- 5e. early boot: settings not up yet, node stays untouched ---
mkdir -p "$TMP/down"
printf '#!/bin/sh\nexit 0\n' >"$TMP/down/settings"
chmod +x "$TMP/down/settings"
reset_env; printf '0:3' >"$KM6_NODE"
PATH="$TMP/down:$PATH" KM6_ONCE=1 timeout 20 sh "$MOD/service.sh"
chk "no write while settings is down" "$(cat "$KM6_NODE")" "0:3"

# --- 5f. missing node: keep waiting, do not die ---
reset_env; rm -f "$KM6_NODE"
timeout 3 sh "$MOD/service.sh"
chk "missing node: still running" "$?" "124"
chk "missing node: state says so" "$(cut -d' ' -f1 "$KM6_STATE/state" 2>/dev/null)" "no-node"
chk "missing node: logged" "$(log_has 'waiting for')" "yes"

# --- 5g. a failing write is logged once, not every tick ---
reset_env; rm -f "$KM6_NODE"; mkdir "$KM6_NODE"; printf '1' >"$SETTINGS_FILE"
KM6_ONCE=1 sh "$MOD/service.sh"; KM6_ONCE=1 sh "$MOD/service.sh"
chk "write error deduplicated" "$(log_count 'ERROR cannot write')" "1"
rmdir "$KM6_NODE"

# --- 5h. the log is rotated instead of growing forever ---
reset_env; printf '0:3' >"$KM6_NODE"; head -c 300000 /dev/zero | tr '\0' 'x' >"$KM6_STATE/service.log"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "log rotated" "$( [ -f "$KM6_STATE/service.log.1" ] && echo yes || echo no )" "yes"

# --- 5i. disabled module: the level is restored and the loop ends ---
reset_env; printf '1' >"$SETTINGS_FILE"; printf '1:1' >"$KM6_NODE"
mkdir -p "$TMP/mod"; touch "$TMP/mod/disable"
cp "$MOD/service.sh" "$TMP/mod/service.sh"
timeout 5 sh "$TMP/mod/service.sh"
chk "disable restores stock auto" "$(cat "$KM6_NODE")" "0:2"

# --- 6. action.sh cycles 2 -> 3 -> 1 -> 2 ---
reset_env; printf '2' >"$SETTINGS_FILE"
sh "$MOD/action.sh" >/dev/null; chk "action 2->3" "$(cat "$KM6_NODE")" "1:3"
sh "$MOD/action.sh" >/dev/null; chk "action 3->1" "$(cat "$KM6_NODE")" "1:1"
sh "$MOD/action.sh" >/dev/null; chk "action 1->2" "$(cat "$KM6_NODE")" "1:2"

# --- 6b. action.sh says so when the node write fails ---
reset_env; printf '2' >"$SETTINGS_FILE"; rm -f "$KM6_NODE"; mkdir "$KM6_NODE"
out=$(sh "$MOD/action.sh" 2>&1)
case "$out" in
  *"не прошла"*) ok "action reports a failed node write" ;;
  *) bad "action reports a failed node write (got '$out')" ;;
esac
rmdir "$KM6_NODE"

# --- 7. uninstall restores stock auto and is safe to run twice ---
reset_env; printf '3' >"$SETTINGS_FILE"; printf '1:3' >"$KM6_NODE"; printf '999999' >"$KM6_STATE/pid"
sh "$MOD/uninstall.sh" >/dev/null
chk "uninstall restores 0:2" "$(cat "$KM6_NODE")" "0:2"
[ -d "$KM6_STATE" ] && bad "state dir not removed" || ok "state dir removed"
sh "$MOD/uninstall.sh" >/dev/null
chk "uninstall is repeatable" "$?" "0"
chk "uninstall leaves the key alone" "$(cat "$SETTINGS_FILE" 2>/dev/null)" "3"
# --- 8. the tile talks to the daemon through files, it never calls su ---
reset_env; printf '2' >"$SETTINGS_FILE"; printf '0:2' >"$KM6_NODE"; printf '3' >"$KM6_CHAN/cmd"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "tile cmd applied to the node" "$(cat "$KM6_NODE")" "1:3"
chk "tile cmd written to the key" "$(cat "$SETTINGS_FILE")" "3"
chk "tile cmd consumed" "$( [ -f "$KM6_CHAN/cmd" ] && echo left || echo gone )" "gone"
chk "tile cmd logged" "$(log_has 'tile asked for 3')" "yes"
chk "state published for the tile" "$(cat "$KM6_CHAN/state" 2>/dev/null)" "level=3 node=3 fast=1 temp=300"

# --- 8b. a slow adapter is reported, so the tile can say so ---
reset_env; printf '2' >"$SETTINGS_FILE"; printf '5000000' >"$KM6_MCC/voltage_now"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "slow adapter reported" "$(cat "$KM6_CHAN/state" 2>/dev/null)" "level=2 node=2 fast=0 temp=300"

# --- 8c. a nonsense cmd is ignored, not applied and not retried ---
reset_env; printf '2' >"$SETTINGS_FILE"; printf '0:2' >"$KM6_NODE"; printf '9' >"$KM6_CHAN/cmd"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "bad tile cmd ignored" "$(cat "$KM6_NODE")" "0:2"
chk "bad tile cmd logged once" "$(log_count 'cmd ignored')" "1"

# --- 8e. the charger node reports mV on some builds, uV on others ---
reset_env; printf '2' >"$SETTINGS_FILE"; printf '5043' >"$KM6_MCC/voltage_now"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "5 V adapter in mV is slow" "$(cat "$KM6_CHAN/state" 2>/dev/null)" "level=2 node=2 fast=0 temp=300"
reset_env; printf '2' >"$SETTINGS_FILE"; printf '9000' >"$KM6_MCC/voltage_now"
KM6_ONCE=1 sh "$MOD/service.sh"
chk "9 V adapter in mV is fast" "$(cat "$KM6_CHAN/state" 2>/dev/null)" "level=2 node=2 fast=1 temp=300"

# --- 8d. the tile source must not spawn su any more ---
if grep -q 'ProcessBuilder' "$ROOT/tile/src/com/km6/charge/ChargeTile.java"; then
  bad "tile spawns su"
else
  ok "tile never calls su"
fi

printf '\n%s\n' "$( [ "$FAIL" -eq 0 ] && echo 'all tests passed' || echo "$FAIL test(s) failed" )"
[ "$FAIL" -eq 0 ]
