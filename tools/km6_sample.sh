#!/system/bin/sh
# km6_sample.sh <seconds> <out.csv> — снимок питания/режима каждые 2 с, только чтение.
DUR=${1:-60}
OUT=${2:-/data/local/tmp/km6_sample.csv}
C=/sys/devices/platform/charger
B=/sys/class/power_supply/battery
rd() { cat "$1" 2>/dev/null || echo NA; }
echo "ts,speed_ctl,fast_chg,ibat_ua,vbat_uv,temp_tenths,status,soc,sc_ibat,enable_sc" > "$OUT"
end=$(( $(date +%s) + DUR ))
while [ "$(date +%s)" -lt "$end" ]; do
  echo "$(date +%s),$(rd $C/chgspeed_ctl),$(rd $C/fast_chg_indicator),$(rd $B/current_now),$(rd $B/voltage_now),$(rd $B/temp),$(rd $B/status),$(rd $B/capacity),$(rd $C/sc_ibat_limit),$(rd $C/enable_sc)" >> "$OUT"
  sleep 2
done
