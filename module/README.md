# PICO 4 Ultra — экспериментальные 120 Гц (модуль KernelSU)

Режим 120 Гц без прошивки: правится только `/data`, в `/system` ничего не пишется.

## Что делает

1. Подменяет rule-файл
   `/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt`
   на версию с блоком 120 Гц (TTH 7.0 / 2.6, bias 0/0).
2. Держит RAM-патч A–D в процессе `com.pico.xr.openxr_runtime`
   (`libpxrcompositor.so`): разрешает 120 Гц и прыгает сразу на целевой rate
   вместо плавного рамп-перехода.
3. Пинит минимальную частоту GPU (599 или 545 МГц) — без этого при троттлинге
   (`FrmTime` > 8.33 мс) по краям passthrough появляются чёрные полосы.
4. Переприменяет всё после рестарта рантайма и после перезагрузки
   (демон с циклом 3 с, запускается из `service.sh`).

## Управление

KernelSU → Модули → PICO 4 Ultra 120 Hz → «Открыть» (WebUI):

- **Режим дисплея**: `120 Гц` / `Сток (после ребута)`.
  Переход **на 120** работает на ходу: rule-файл + RAM-патч, рантайм
  перезапускается (~15 с). Переход **на сток** на ходу панель не опускает —
  в VR частотой владеет компоновщик, вниз он её не отдаёт (`HMDService_setRefreshRateBlock`
  возвращает `-103`). Модуль сразу пишет стоковые пропсы/настройки и rule-файл,
  но панель встанет на 90 только после перезагрузки. В статусе при этом
  показывается «нужна перезагрузка».

Кнопка **«Действие»** в карточке модуля делает то же переключение
`120 ↔ Сток` без захода в WebUI.
- **Тайминги (TTH)**: 7.0 / 2.6 (обычный) или 9.25 / 3.47 (широкий,
  если полосы всё же появляются).
- **Частота GPU**: 599 / 545 МГц / не трогать.
- **Обслуживание**: перезапуск рантайма, лог демона.

## Файлы

```
/data/adb/modules/pico120/          модуль (module.prop, service.sh, bin/, preset/, webroot/)
/data/adb/service.d/pico120.sh      резервный запуск демона (KernelSU service.d)
/data/adb/pico120/mode             120 | 90
/data/adb/pico120/tth              safe | wide
/data/adb/pico120/gpu              599000000 | 545000000 | off
/data/adb/pico120/policy_mode      какой режим уже накатан в пропсы/настройки
/data/adb/pico120/status.txt       статус для WebUI
/data/adb/pico120/daemon.log       лог демона
```

## Политика дисплея по режимам

Демон при смене режима (и один раз после старта) приводит пропсы и настройки
к целевому режиму — иначе шелл `com.pvr.vrshell` просит 120 через
`SetVRShellRefreshRate` и панель не отпускает:

| | 120 | сток |
|---|---|---|
| `persist.sys.smart_refresh_rate` | 120 | 90 |
| `sys_set_vrshell_max_refreshrate` (prop + setting) | 120 | 90 |
| `min_refresh_rate` / `peak_refresh_rate` | 120 / 120 | 72 / 90 |
| `user_preferred_refresh_rate` | 120.0 | удаляется |

## Ручное управление (adb)

```sh
adb shell su -c "sh /data/adb/modules/pico120/bin/ctl.sh set mode 120"
adb shell su -c "sh /data/adb/modules/pico120/bin/ctl.sh set tth wide"
adb shell su -c "sh /data/adb/modules/pico120/bin/ctl.sh set gpu 545000000"
adb shell su -c "sh /data/adb/modules/pico120/bin/ctl.sh status"
```

## Откат

- В WebUI: «Сток (после ребута)» — вернёт rule-файл, стоковую политику и
  перезапустит рантайм; панель встанет на 90 после перезагрузки.
- Полностью: удалить модуль в KernelSU (`uninstall.sh` вернёт стоковый rule-файл).

## Загрузка и root

Root на устройстве держит DFRoot (`df.root` 4.7): у приложения есть
`BootReceiver` на `LOCKED_BOOT_COMPLETED`/`BOOT_COMPLETED`, оно поднимается
само и загружает KernelSU как LKM (`ksud late-load`). После этого KernelSU
выполняет stage-скрипты: `service.sh` модуля, плюс резервный
`/data/adb/service.d/pico120.sh`. Поэтому после ребута модуль должен подняться
сам. Если вдруг не поднялся — открыть DFRoot, дать root, затем проверить
`/data/adb/pico120/status.txt`.

## Ограничения

- «Рябь» ~0.7 с при переключении passthrough — это перезапуск RGB-камеры и
  SLAM-сессии платформой, не лечится и на стоке присутствует.
- **Понижение частоты только ребутом.** 120 → 90 на ходу невозможно:
  компоновщик не отдаёт панель вниз, `min/peak_refresh_rate`, пропсы,
  `cmd display set-user-preferred-display-mode` и рестарт шелла не помогают.
  Загрузочный режим панели в cmdline — `..._2160p_90hz_video`.
- Патч живёт в RAM: после `kill` рантайма демон применяет его заново
  (до 3 с), в это окно панель может быть на стоковой частоте.
- 120 Гц заметно греет: skin ~55 °C, Thermal Status 3, GPU лучше не пинить
  на максимум при игре на зарядке.
