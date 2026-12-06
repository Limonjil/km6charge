#!/system/bin/sh
# Magisk "Action" button: cycle 1 -> 2 -> 3 -> 1 and apply the level at once.
# 1 = super fast, 2 = smart (stock default), 3 = low temperature.
D=${KM6_STATE:-/data/adb/km6charge}
NODE=${KM6_NODE:-/sys/devices/platform/charger/chgspeed_ctl}
KEY=tran_charge_mode
mkdir -p "$D" 2>/dev/null

cur=$(settings get system "$KEY" 2>/dev/null)
case "$cur" in
  1|2|3) ;;
  *) cur=$(cat "$D/mode" 2>/dev/null) ;;
esac
case "$cur" in
  1) next=2 ;;
  2) next=3 ;;
  3) next=1 ;;
  *) next=2 ;;
esac
case "$next" in
  1) name="сверхбыстрая" ;;
  2) name="умная" ;;
  3) name="низкотемпературная" ;;
esac

settings put system "$KEY" "$next" 2>/dev/null
echo "$next" >"$D/mode" 2>/dev/null

# The level is applied only if the write really lands: a button that says
# "done" while nothing changed is worse than no button.
if echo "1:$next" >"$NODE" 2>/dev/null; then
  echo "Режим зарядки: $next ($name)"
  echo "chgspeed_ctl: $(cat "$NODE" 2>/dev/null)"
else
  echo "Запись в узел не прошла: режим $next ($name) сохранён, узел сейчас недоступен."
  echo "service.sh повторит попытку на следующем тике, причина — в $D/service.log."
fi
