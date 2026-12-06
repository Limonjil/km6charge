#!/system/bin/sh
# km6_measure.sh [outdir] — авто-прогон уровней chg_speed 1/2/3 + стоковый 0:2.
# Пишет только chgspeed_ctl; в конце возвращает 0:2 (стоковое «авто»).
OUT=${1:-/data/local/tmp/km6_charge}
D=/sys/devices/platform/charger/chgspeed_ctl
C=/sys/devices/platform/charger
B=/sys/class/power_supply/battery
[ -w "$D" ] || { echo "chgspeed_ctl not writable"; exit 1; }
mkdir -p "$OUT"

sample() { # $1 tag, $2 seconds
  f="$OUT/$1.csv"
  echo "ts,speed_ctl,fast_chg,ibat_ua,vbat_uv,temp,status,soc,sc_ibat,enable_sc" > "$f"
  end=$(( $(date +%s) + $2 ))
  while [ "$(date +%s)" -lt "$end" ]; do
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
      "$(date +%s)" "$(cat $D 2>/dev/null)" "$(cat $C/fast_chg_indicator 2>/dev/null)" \
      "$(cat $B/current_now 2>/dev/null)" "$(cat $B/voltage_now 2>/dev/null)" \
      "$(cat $B/temp 2>/dev/null)" "$(cat $B/status 2>/dev/null)" \
      "$(cat $B/capacity 2>/dev/null)" "$(cat $C/sc_ibat_limit 2>/dev/null)" \
      "$(cat $C/enable_sc 2>/dev/null)" >> "$f"
    sleep 2
  done
}

run() { echo "$2" > "$D"; sleep 15; sample "$1" 60; }

sample 00_stock_auto 60
run a1_superfast 1:1
run a2_smart 1:2
run a3_lowtemp 1:3
run b3_lowtemp 1:3
run b2_smart 1:2
run b1_superfast 1:1
echo 0:2 > "$D"
sample 99_stock_auto_end 30
echo "done; restored $(cat $D)"
