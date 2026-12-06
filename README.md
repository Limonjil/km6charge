# KM6 charging modes

[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
[![Android 15](https://img.shields.io/badge/Android-15%20(GSI)-3ddc84.svg)](#требования)
[![Magisk | KernelSU | APatch](https://img.shields.io/badge/root-Magisk%20%7C%20KernelSU%20%7C%20APatch-orange.svg)](#установка)
[![version](https://img.shields.io/badge/version-0.1.0-lightgrey.svg)](CHANGELOG.md)

**Русский** · [**English**](#english)

Модуль для Magisk / KernelSU / APatch, который возвращает на GSI три штатных
режима зарядки Tecno KM6 (MediaTek): сверхбыстрый, умный и низкотемпературный.
Модуль пишет ровно один вендорский sysfs-узел и ничего не поднимает по току и
напряжению.

![Плитка «Зарядка» в шторке](docs/tile.png)

## Режимы

| Режим | Что делает | Ток батареи | Мощность | Батарея |
|---|---|---|---|---|
| `1` сверхбыстрая | максимум, что отдаёт штатный адаптер | 5.8–6.2 A | 26–27 Вт | 31–36 °C |
| `2` умная | штатный профиль, тот же потолок | 5.2–6.2 A | 23–27 Вт | 33 °C |
| `3` низкотемпературная | медленнее и холоднее | 3.5–4.2 A | 15–18 Вт | 32–33 °C |

Замеры — на штатном 45 Вт адаптере, SoC 43→61 %, методика и сырые csv в
[`CHARGING_MODES.md`](CHARGING_MODES.md). На 5 В адаптере все три режима
одинаковы: стек и так упирается в его возможности.

## Как переключать

1. **Плитка «Зарядка» в шторке** (`dist/km6charge-tile.apk`). Тап: умная →
   низкотемпературная → сверхбыстрая. **Root плитке не нужен**: она кладёт
   `cmd` в свою папку `Android/data/com.km6.charge/files`, демон забирает файл
   за секунду-две, пишет ключ и узел и публикует рядом `state`
   (`level=2 node=2 fast=1 temp=333`), из которого плитка и рисует подпись.
   «Не применено» — узел не принял запись, «служба не отвечает» — демон молчит.
2. **Кнопка «Действие»** в менеджере root — тот же цикл, если плитка не нужна.
3. **Ключ в system settings** — им может управлять любой root-код:

```sh
su -c 'settings put system tran_charge_mode 1'   # 1|2|3
settings get system tran_charge_mode
```

Обычное приложение записать этот ключ не может: Android разрешает только
«публичные» system-настройки, остальные отбивает
`IllegalArgumentException: You cannot keep your settings in the secure settings.`
Читать ключ можно без root.

## Как это работает

`service.sh` держит узел применённым. На кабеле он раз в 10 с читает
`battery/status` и узел и переписывает уровень, если стек его сбросил (типичный
случай — `1:2` после переподключения кабеля). На батарее цикл раз в 60 с.
Ключ перечитывается раз в минуту и сразу при смене статуса зарядки, поэтому
«голый» `settings put` применяется в пределах минуты, а плитка — за пару секунд.

Если `battery/temp` выше 45.0 °C, модуль временно держит `3` и возвращается к
выбранному уровню, когда батарея остынет до 42.0 °C. Сам ключ при этом не
переписывается. Нечитаемая температура не включает и не снимает защиту.

Узел: `/sys/devices/platform/charger/chgspeed_ctl`, запись `owner:speed`
(`1:N`), чтение обычно `0:N` — `owner` выставляет и вендорский стек
(`vendor.hardware.trancharge-service`, `init.charger.rc`), поэтому модуль его
не проверяет и не считает «своим».

## Требования

- GSI на Android 15 (проверено на LineageOS GSI, arm64, 4 KB pages,
  SELinux Enforcing); Android 16/17 не проверялись.
- Tecno KM6 (MediaTek). На другом устройстве модуль не найдёт узел и честно
  напишет об этом в лог, но пользы не будет.
- Любой из менеджеров: Magisk 27+, KernelSU, APatch.

## Установка

```sh
# Magisk
magisk --install-module dist/km6charge-v0.1.0.zip
# KernelSU
ksud module install dist/km6charge-v0.1.0.zip
# APatch
apd module install dist/km6charge-v0.1.0.zip
```

Либо просто установить zip в приложении менеджера. Recovery-установка работает
только в Magisk: KernelSU и APatch её не поддерживают. После установки — ребут.
Плитка ставится отдельно как обычный APK:

```sh
adb install -r dist/km6charge-tile.apk
```

и добавляется в шторку через «Изменить плитки».

| | Magisk | KernelSU | APatch |
|---|---|---|---|
| Установка zip | да | да | да |
| Демон и запись в узел | **проверено** | не проверялось | не проверялось |
| Плитка (f2s-канал) | **проверено** | не проверялось | не проверялось |
| `system/`-оверлей | не нужен | не нужен | не нужен |
| Удаление | `uninstall.sh` | `uninstall.sh` | `uninstall.sh` |

## Замеры

| Режим | I батареи | U | P | T батареи |
|---|---|---|---|---|
| `1:1` | 6.15 A | 4.43 V | 27.3 Вт | 31.5 °C |
| `1:2` | 6.12 A | 4.43 V | 27.2 Вт | 33.4 °C |
| `1:3` | 4.19 A | 4.32 V | 18.1 Вт | 33.5 °C |
| `3` (сток, штатный переключатель) | 3.48 A | 4.26 V | 14.8 Вт | 32.4 °C |

Полные таблицы и методика — [`CHARGING_MODES.md`](CHARGING_MODES.md).

## Ограничения

- Модуль не поднимает лимиты тока и напряжения, не трогает JEITA и тепловую
  защиту — драйвер держит свои пределы.
- Меняется ровно один узел; `/system`, `/vendor`, `/odm` не трогаются.
- Пункта в «Настройках → Батарея» нет: переключатель — плитка и кнопка
  «Действие». Пункт внутри «Настроек» потребовал бы LSPosed или патча
  Settings.apk.
- Уровни 4..6, которые умеет вендорский `init.charger.rc`, сток никогда не
  выставляет — модуль их тоже не использует.
- `uninstall.sh` выполняется в `post-fs-data`, когда сервис настроек ещё не
  поднят: он пишет `0:2`, удаляет состояние, но **ключ оставляет**. Ключ
  безвреден (никто его не читает) и переживает переустановку вместе с выбором.
  Удалить вручную: `su -c 'settings delete system tran_charge_mode'`.
- Плитка подписана локальным ключом разработчика `~/.android/km6-tile.jks`
  (alias `k`, пароль `android`; путь переопределяется `ISLAND_KS*` в
  `tile/build.sh`). Другая подпись = удалить и поставить APK заново.

## Структура

```
module/module.prop     метаданные модуля
module/service.sh      применяет режим и держит его применённым
module/action.sh       кнопка «Действие»: следующий режим
module/uninstall.sh    возврат 0:2 и удаление состояния
tile/                  плитка: исходники (com.km6.charge) и свой build.sh
tests/run.sh           тесты скриптов на заглушках (toybox/busybox sh)
tools/summarize.py     сводка по csv со стенда
dist/                  собранный zip и APK + SHA256SUMS
```

## Сборка и тесты

```sh
sh tests/run.sh     # скрипты модуля на заглушках
sh tile/build.sh    # dist/km6charge-tile.apk
sh build.sh         # dist/km6charge-v<ver>.zip + SHA256SUMS
```

`build.sh` собирает zip из временной копии `module/`, поэтому неудачная сборка
не оставляет полузаписанный релиз; без Info-ZIP он собирает тот же архив через
python 3 (прямые слэши, права 0644, фиксированная дата — хэш воспроизводим).

## Откат

Удалить модуль в менеджере → `uninstall.sh` пишет `0:2` и удаляет
`/data/adb/km6charge`. Ключ остаётся (см. «Ограничения»). Ничего в `/system`,
`/vendor` и `/odm` не меняется.

## Лицензия

[GPL-3.0-or-later](LICENSE). Модуль не содержит вендорского кода: файлы
устройства в репозиторий не входят, происхождение механизма описано в
[`PROVENANCE.md`](PROVENANCE.md).

---

<a id="english"></a>

# KM6 charging modes (English)

A Magisk / KernelSU / APatch module that restores the three stock charging
modes of the Tecno KM6 (MediaTek) on GSI firmware: super fast, smart and low
temperature. It writes exactly one vendor sysfs node and raises no current or
voltage limit.

**[Русский](#km6-charging-modes)** · [Changelog](CHANGELOG.md) · [Provenance](PROVENANCE.md)

## Modes

| Mode | What it does | Battery current | Power | Battery temp |
|---|---|---|---|---|
| `1` super fast | as much as the stock brick allows | 5.8–6.2 A | 26–27 W | 31–36 °C |
| `2` smart | stock profile, same ceiling | 5.2–6.2 A | 23–27 W | 33 °C |
| `3` low temperature | slower and cooler | 3.5–4.2 A | 15–18 W | 32–33 °C |

Measured on the stock 45 W brick, 43→61 % SoC; raw data and method in
[`CHARGING_MODES.md`](CHARGING_MODES.md) (Russian). On a 5 V brick all three
modes are identical — the stack is limited by the brick anyway.

## Switching

1. **QS tile “Зарядка”** (`dist/km6charge-tile.apk`). Tap cycles smart → low
   temp → super fast. **The tile needs no root**: it drops a `cmd` file into its
   own `Android/data/com.km6.charge/files`, the daemon picks it up within a
   second or two, writes the setting and the node, and publishes `state`
   (`level=2 node=2 fast=1 temp=333`) that the tile renders. “Не применено”
   means the node refused the write, “служба не отвечает” means the daemon is
   silent.
2. **Manager Action button** — the same cycle.
3. **The system setting** — any root code can drive it:

```sh
su -c 'settings put system tran_charge_mode 1'   # 1|2|3
settings get system tran_charge_mode
```

A normal app cannot write this key (Android allows only “public” system
settings), but it can read it.

## How it works

`service.sh` keeps the node applied: every 10 s while a cable is attached, every
60 s on battery, and it re-reads the key once a minute so a bare
`settings put` takes effect within a minute while the tile applies in ~2 s.
Above 45.0 °C it holds level `3` and returns to your choice at 42.0 °C without
ever rewriting the setting. If the temperature node is unreadable, the guard
stays out of the way instead of silently latching.

The node is `/sys/devices/platform/charger/chgspeed_ctl`, written as `1:N`
(`owner:speed`). Reads usually come back as `0:N` because the vendor stack also
owns the node, so the module never treats `owner` as its own marker.

## Requirements

- GSI on Android 15 (tested on LineageOS GSI, arm64, 4 KB pages, SELinux
  Enforcing). Android 16/17 untested.
- Tecno KM6 (MediaTek). On any other device the module finds no node and says so
  in the log instead of pretending.
- Magisk 27+, KernelSU or APatch.

## Install

```sh
magisk --install-module dist/km6charge-v0.1.0.zip   # Magisk
ksud module install dist/km6charge-v0.1.0.zip       # KernelSU
apd module install dist/km6charge-v0.1.0.zip        # APatch
```

or install the zip from the manager app. Recovery install works on Magisk only.
Reboot afterwards, then install the tile as a normal APK
(`adb install -r dist/km6charge-tile.apk`) and add it in “Edit tiles”.

| | Magisk | KernelSU | APatch |
|---|---|---|---|
| Zip install | yes | yes | yes |
| Daemon and node write | **verified** | untested | untested |
| Tile (file channel) | **verified** | untested | untested |
| `system/` overlay | not needed | not needed | not needed |
| Uninstall | `uninstall.sh` | `uninstall.sh` | `uninstall.sh` |

## Limitations

- No current/voltage ceiling is raised, JEITA and thermal protection are left
  alone; the driver keeps its own caps.
- One node only; `/system`, `/vendor` and `/odm` are not touched.
- No item in Settings → Battery: the switchers are the tile and the Action
  button. An in-Settings switch would need LSPosed or a patched Settings.apk.
- Vendor levels 4..6 exist in `init.charger.rc` but stock never uses them, and
  neither does the module.
- `uninstall.sh` runs at `post-fs-data`, before the settings service is up: it
  writes `0:2`, removes its state, and **leaves the setting**. The key is inert
  (nothing reads it) and survives a reinstall together with your choice. Remove
  it by hand: `su -c 'settings delete system tran_charge_mode'`.
- The tile is signed with the author's local key `~/.android/km6-tile.jks`
  (alias `k`, password `android`, override with `ISLAND_KS*` in
  `tile/build.sh`). A different key means uninstall + reinstall the APK.

## Build and test

```sh
sh tests/run.sh     # module scripts against stubs (toybox/busybox sh)
sh tile/build.sh    # dist/km6charge-tile.apk
sh build.sh         # dist/km6charge-v<ver>.zip + SHA256SUMS
```

`build.sh` stages a copy of `module/` first, so a failed build never leaves a
half-written release; without Info-ZIP it builds the same archive through
python 3 (forward slashes, 0644 modes, fixed timestamp — reproducible hash).

## Rollback

Remove the module in the manager: `uninstall.sh` writes `0:2` and deletes
`/data/adb/km6charge`. The setting stays (see Limitations). Nothing in
`/system`, `/vendor` or `/odm` changes.

## License

[GPL-3.0-or-later](LICENSE). No vendor code is included: device files are not
part of the repository, and where the mechanism comes from is documented in
[`PROVENANCE.md`](PROVENANCE.md).
