# Provenance

- The mechanism (`chgspeed_ctl` `owner:speed`, levels 1/2/3) is read from the
  device's own `/vendor/etc/init/init.charger.rc` and from the MTK charger
  driver strings in `/vendor/bin/hw/vendor.mediatek.hardware.power-service`
  (`1 driver: multi-charge`). No vendor code is redistributed: the stock APKs,
  the vendor binaries, the decompiled smali and the strings dumps used during
  the analysis were deleted from the repository; `evidence/` keeps only the
  author's own measurements plus short quoted lines of the device's own
  configuration (`evidence/07_init_charger_rc.txt`) and driver log messages.
- Mode names and values come from the stock app
  `/system_ext/app/BatteryLab/BatteryLab.apk`
  (`com.transsion.threecharging.ThreeSpeedFastCharging`, values `"2"` smart,
  `"3"` low temperature).
- All scripts in this repository are written for this module. Skeleton and
  build/test conventions follow the author's `volte-mtk-fix` project; no code
  from third parties.

## License

The module sources in this repository are released under GPL-3.0-or-later (see
`LICENSE`). Vendor binaries, decompiled smali and other device files are not
part of the repository and are not covered by this license.
