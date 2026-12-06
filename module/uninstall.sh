#!/system/bin/sh
# Restore the stock auto level (0:2), stop service.sh and drop the state dir.
# This runs at post-fs-data on Magisk, KernelSU and APatch: the settings service
# is not up yet and no module process survives a reboot, so nothing here may
# depend on either. The Settings key is left as the user set it, on purpose.
D=${KM6_STATE:-/data/adb/km6charge}
NODE=${KM6_NODE:-/sys/devices/platform/charger/chgspeed_ctl}

# A stale PID from the previous boot must not kill whatever inherited it.
pid=$(cat "$D/pid" 2>/dev/null)
if [ -n "$pid" ] && grep -aq km6charge "/proc/$pid/cmdline" 2>/dev/null; then
  kill "$pid" 2>/dev/null
fi

was=$(cat "$NODE" 2>/dev/null)
if echo 0:2 >"$NODE" 2>/dev/null; then
  echo "chgspeed_ctl: $was -> $(cat "$NODE" 2>/dev/null)"
else
  echo "WARN: cannot write $NODE (was $was)"
fi

rm -rf "$D"
echo "km6charge removed, charging is back to stock auto"
