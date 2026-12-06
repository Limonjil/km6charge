#!/system/bin/sh
# km6charge: keep the requested charging level applied.
# Only node touched: /sys/devices/platform/charger/chgspeed_ctl ("owner:speed").
# No current/voltage limit is ever raised; JEITA and thermal protection stay untouched.
MODDIR=${0%/*}
D=${KM6_STATE:-/data/adb/km6charge}
NODE=${KM6_NODE:-/sys/devices/platform/charger/chgspeed_ctl}
TEMPF=${KM6_TEMP:-/sys/class/power_supply/battery/temp}
STAT=${KM6_STATUS:-/sys/class/power_supply/battery/status}
CHAN=${KM6_CHAN:-/data/media/0/Android/data/com.km6.charge/files}
KEY=tran_charge_mode
MCC=${KM6_MCC:-/sys/class/power_supply/mtk-master-charger}
TICK=10          # cable attached: one status read and one node read
TICK_IDLE=60     # on battery the vendor cannot rewrite the node, nothing to fight
POLL=60          # seconds between reads of the Settings key
HOT=450          # 45.0 C: enter the low-temperature level
COOL=420         # 42.0 C: leave it again
LOGSZ=262144     # rotate service.log above 256 KiB

umask 077
mkdir -p "$D" 2>/dev/null
if [ -f "$D/service.log" ] && [ "$(wc -c <"$D/service.log")" -gt "$LOGSZ" ]; then
  mv -f "$D/service.log" "$D/service.log.1" 2>/dev/null
fi
: >>"$D/service.log" 2>/dev/null
chmod 600 "$D/service.log" 2>/dev/null
log() { echo "[$(date +%H:%M:%S)] $*" >>"$D/service.log" 2>/dev/null; }
state() { echo "$1 ${2:-}" >"$D/state" 2>/dev/null; }

valid() { case "$1" in 1|2|3) return 0 ;; esac; return 1; }

# One ART start per POLL seconds instead of one per tick: the key changes only
# when the user (tile, action button, island agent) writes it.
MC=
refresh() { v=$(settings get system "$KEY" 2>/dev/null); [ -n "$v" ] && MC=$v; }
desired() {
  m=$MC
  [ -z "$m" ] && return 0
  valid "$m" || m=$(cat "$D/mode" 2>/dev/null)
  valid "$m" || m=2
  echo "$m"
}

# speed is the last field of "owner:speed"; some builds prepend a flag field
cur_speed() { sed -n 's/.*:\([0-9]*\)$/\1/p' "$NODE" 2>/dev/null; }

# The same failure is logged once and then retried quietly, so a node that is
# not writable for hours does not fill the log.
apply() { # $1 = 1|2|3
  was=$(cat "$NODE" 2>/dev/null)
  if echo "1:$1" >"$NODE" 2>/dev/null; then
    echo "$1" >"$D/mode" 2>/dev/null
    rm -f "$D/err" 2>/dev/null
    log "apply 1:$1 was=$was now=$(cat "$NODE" 2>/dev/null)"
  elif [ "$(cat "$D/err" 2>/dev/null)" != write ]; then
    echo write >"$D/err" 2>/dev/null
    log "ERROR cannot write $NODE (was=$was); retrying quietly until it works"
  fi
}

# The tile must not spawn su (Magisk toasts on every grant), so it talks to us
# through files in its own external dir: "cmd" in, "state" out.
fast_check() {
  FST=0
  [ -r "$MCC/online" ] && [ -r "$MCC/voltage_now" ] || return 0
  [ "$(cat "$MCC/online" 2>/dev/null)" = 1 ] || return 0
  uv=$(cat "$MCC/voltage_now" 2>/dev/null)
  case "$uv" in ''|*[!0-9]*) return 0 ;; esac
  # the node reports microvolts on some builds and millivolts on others
  [ "$uv" -gt 100000 ] && uv=$((uv / 1000))
  [ "$uv" -ge 6000 ] && FST=1
  return 0
}

publish() { # $1 level actually applied, $2 node level, $3 raw temperature
  [ -d "$CHAN" ] || return 0
  fast_check
  s="level=$1 node=$2 fast=$FST temp=$3"
  [ "$s" = "$(cat "$D/pub" 2>/dev/null)" ] && return 0
  printf '%s\n' "$s" >"$CHAN/state" 2>/dev/null && printf '%s\n' "$s" >"$D/pub" 2>/dev/null
}

take_cmd() {
  [ -f "$CHAN/cmd" ] || return 0
  n=$(cat "$CHAN/cmd" 2>/dev/null)
  rm -f "$CHAN/cmd" 2>/dev/null
  if valid "$n"; then
    MC=$n
    settings put system "$KEY" "$n" 2>/dev/null
    log "tile asked for $n"
  else
    log "tile cmd ignored: '$n'"
  fi
}

# The node appears when the charger driver probes. A missing node is a reason to
# keep waiting and to say so, not to die and leave the UI promising a level that
# nothing applies.
i=0
while [ ! -e "$NODE" ]; do
  i=$((i+1))
  state no-node "$i"
  [ $((i % 30)) = 1 ] && log "waiting for $NODE (${i} x 2s)"
  sleep 2
done
echo $$ >"$D/pid"

ovr=$(cat "$D/ovr" 2>/dev/null); [ "$ovr" = 3 ] || ovr=
tbad=0
lastst=
since=0
refresh
log "start node=$(cat "$NODE" 2>/dev/null) desired=$(desired)"

while :; do
  [ -f "$MODDIR/disable" ] && { echo 0:2 >"$NODE" 2>/dev/null; state disabled; log "module disabled, restored 0:2"; exit 0; }
  take_cmd

  st=$(cat "$STAT" 2>/dev/null)
  case "$st" in Discharging) tick=$TICK_IDLE ;; *) tick=$TICK ;; esac
  if [ "$st" != "$lastst" ]; then
    refresh
    lastst=$st
    since=0
  fi
  since=$((since+tick))
  [ "$since" -ge "$POLL" ] && { refresh; since=0; }

  m=$(desired)
  if [ -z "$m" ]; then
    i=$((i+1))
    [ "${KM6_ONCE:-0}" = 1 ] && [ "$i" -gt 3 ] && exit 0
    refresh
    sleep 2
    continue
  fi

  t=$(cat "$TEMPF" 2>/dev/null)
  case "$t" in ''|*[!0-9]*) tok=0 ;; *) tok=1 ;; esac
  if [ -n "$ovr" ]; then
    if [ "$tok" = 1 ] && [ "$t" -le "$COOL" ]; then
      ovr=
      rm -f "$D/ovr" 2>/dev/null
      log "temp=$t <= $COOL: override off, back to $m"
    fi
  elif [ "$tok" = 1 ] && [ "$t" -gt "$HOT" ] && [ "$m" != 3 ]; then
    ovr=3
    echo 3 >"$D/ovr" 2>/dev/null
    log "temp=$t > $HOT: override $m -> 3 (wish kept in $KEY)"
  elif [ "$tok" = 0 ] && [ "$tbad" = 0 ]; then
    tbad=1
    log "WARN temp unreadable ($TEMPF), guard paused"
  fi
  [ "$tok" = 1 ] && tbad=0
  [ -n "$ovr" ] && m=$ovr

  [ "$(cur_speed)" != "$m" ] && apply "$m"
  state ok "$m"
  publish "$m" "$(cur_speed)" "$t"

  [ "${KM6_ONCE:-0}" = 1 ] && exit 0

  # wake up early so a tile tap is applied in ~2 s instead of one full tick
  w=0
  while [ "$w" -lt "$tick" ]; do
    [ -f "$CHAN/cmd" ] && break
    sleep 2
    w=$((w + 2))
  done
done
