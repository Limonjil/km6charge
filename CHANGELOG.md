# Changelog

## Unreleased

- License changed to GPL-3.0-or-later; README rewritten in Russian and English.
- The tile no longer calls `su` at all, so it never triggers the
  “superuser granted” prompt or toast — not on a shade open and not on a tap.
  It writes a `cmd` file into its own
  `Android/data/com.km6.charge/files`, and `service.sh` (already root) applies
  it within ~2 s, writes the setting and the node, and publishes
  `state` (`level=… node=… fast=… temp=…`) next to it. The tile renders from
  that file plus the readable `tran_charge_mode` key.
- Charger voltage is normalised from both µV and mV builds before the
  “fast adapter” verdict, so a 5 V supply is reported as slow and a 9 V one as
  fast.

## v0.1.0 — 2026-11-10

- First version: applies stock charging level (`1` super fast, `2` smart,
  `3` low temperature) by writing `/sys/devices/platform/charger/chgspeed_ctl`
  as `1:N`; rechecks the node every 10 s while the cable is attached and every
  60 s otherwise, because the vendor stack resets it to `1:2` on attach.
- `service.sh` never gives up: if the node is missing at boot it waits and keeps
  retrying, and if a write fails it logs once and retries quietly. It stops
  cleanly (writing `0:2`) when the module is disabled in the manager, rotates
  `service.log` at 256 KB, and waits for the settings service at boot instead of
  applying the default level while it is down.
- The user's level is polled from the `tran_charge_mode` system setting once a
  minute, so any app can switch it without root: `su -c 'settings put system
  tran_charge_mode N'`.
- Above 45.0 °C the daemon holds level `3` in `$MODDIR` state until the battery
  cools to 42.0 °C, then returns to the level you chose. The setting is never
  rewritten, so the tile does not lie about your choice.
- QS tile `Зарядка` (`dist/km6charge-tile.apk`) cycles the three levels: one
  `su` call writes the setting and the node together, then the label is read
  back from the node and shows «не применено» when the write did not take. The
  tile needs root because Android lets an app write only public system settings
  (`java.lang.IllegalArgumentException: You cannot keep your settings in the
  secure settings.`); without root the tap is refused with a toast.
- `uninstall.sh` restores `0:2`, removes state, and leaves the `tran_charge_mode`
  setting alone — the manager runs it before the settings service is up.
- Local development note: the tile is signed with the author's local key
  (`tile/build.sh`, `ISLAND_KS*`), not a release key.
