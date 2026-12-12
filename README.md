# PICO 4 Ultra 120 Hz (KernelSU module, experimental)

Разгон дисплея PICO 4 Ultra до **120 Гц** без прошивки: правится только `/data`,
в `/system` ничего не пишется. Всё живёт в RAM-патче процесса компоновщика плюс
rule-файл конфигурации дисплея.

- Устройство: PICO 4 Ultra (прошивка PICO OS на базе Android 14, компоновщик `libpxrcompositor.so`)
- Root: KernelSU (в т.ч. LKM late-load через DFRoot)
- Панель: 4320×2160, режимы 72 / 89 / 120 fps
- Никаких записей в `/system`, нетронутый boot-раздел, откат в одну кнопку

> ⚠️ Экспериментально. Патчится живой процесс в памяти по фиксированным смещениям
> конкретной сборки `libpxrcompositor.so`. На другой версии прошивки смещения
> могут не совпасть — патч проверяет оригинальные инструкции и просто не применится,
> но всё равно используйте на свой риск. Автор не несёт ответственности за
> последствия. Гарантии нет.

## Что делает

1. **RAM-патчи A–D** в `com.pico.xr.openxr_runtime` (`libpxrcompositor.so`):

   | # | смещение | что правится |
   |---|---|---|
   | A | `0x9ccd0` | `fcmp s9, s0` → `fcmp s9, s9` — принимать 120 как валидный rate |
   | B | `0x9cb28` | рампа `fadd s8, s0, s1` → `ldr s8, [x0, #0x10]` — прыжок сразу на целевой rate |
   | C | `0x248b8` | неизвестный rate: `fadd s0, s0, s8` → `ldr s0, [x19, #0x10]` |
   | D | `0x9c900` | `tbnz` → `b` — применять частоту всегда, без «форса» |

   Это обходит `HMDService_setRefreshRateBlock`, который иначе отдаёт `-103`
   и подставляет `121` вместо запрошенной частоты.

2. **Rule-файл** `/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt`
   с блоком 120 Гц. От стока отличается только таймингами (`linkageValue`
   6.5/2.3 → 7.0/2.6).

3. **Пин GPU** (`devfreq/min_freq` = 599 или 545 МГц). Без него при троттлинге
   `FrmTime` выходит за бюджет 8.33 мс, и по краям passthrough появляются
   чёрные полосы.

4. **Демон** (цикл 3 с) переприменяет патч после рестарта рантайма и после
   перезагрузки. Автостарт: KernelSU `service.sh` + резервный
   `/data/adb/service.d/pico120.sh`.

## Установка

### Через KernelSU (обычный модуль)

1. Скачать `pico120-v1.1.zip` со страницы [Releases](https://github.com/vibesnow23/pico120/releases).
2. KernelSU → Модули → «Установить из хранилища» → выбрать zip.
3. Перезагрузить устройство (модуль поднимется сам).

`customize.sh` при установке проверит устройство, создаст `/data/adb/pico120`
и сохранит стоковый rule-файл именно твоей прошивки.

### Через adb (без перезагрузки)

```sh
adb push module /data/local/tmp/
adb push tools/install.sh /data/local/tmp/install_pico120.sh
adb shell su -c "sh /data/local/tmp/install_pico120.sh /data/local/tmp/module"
```

После этого:

```
KernelSU → Модули → PICO 4 Ultra 120 Hz → Открыть
```

В WebUI: режим `120 Гц` / `Сток`, тайминги `7.0/2.6` / `9.25/3.47`, пин GPU
`599` / `545` / `не трогать`, лог демона, живой статус.

Кнопка **«Действие»** в KernelSU переключает `120 Гц ↔ Сток` без WebUI.

Обновления: в `module.prop` прописан `updateJson`, KernelSU сам увидит новые
релизы из этого репозитория.

## Переключение режимов — асимметричное

- **Сток → 120 Гц** работает на ходу: патч поднимает частоту, рантайм
  перезапускается (~15 с, экран гаснет).
- **120 → Сток на ходу невозможен.** В VR дисплеем владеет компоновщик, вниз
  частоту он не отдаёт: `HMDService_setRefreshRateBlock` возвращает `-103`,
  а шелл `com.pvr.vrshell` при каждом старте просит 120 через
  `SetVRShellRefreshRate`. Настройки (`min/peak_refresh_rate`), пропсы
  (`persist.sys.smart_refresh_rate`, `sys_set_vrshell_max_refreshrate`),
  `cmd display set-user-preferred-display-mode` и рестарт шелла панель вниз не
  переводят — после краткого `fps=72` она возвращается на 120 через ~105 мс.
  Загрузочный режим панели в cmdline — `..._2160p_90hz_video` (90 Гц).

  Поэтому «Сток» сразу пишет стоковый rule-файл и политику дисплея, но панель
  встаёт на 90 **после перезагрузки**. В статусе при этом горит
  «нужна перезагрузка».

## Политика дисплея

| | 120 | сток |
|---|---|---|
| `persist.sys.smart_refresh_rate` | 120 | 90 |
| `sys_set_vrshell_max_refreshrate` (prop + setting) | 120 | 90 |
| `min_refresh_rate` / `peak_refresh_rate` | 120 / 120 | 72 / 90 |
| `user_preferred_refresh_rate` | 120.0 | удаляется |

## Сборка ratepatch

```sh
NDK=$ANDROID_NDK_HOME
$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android21-clang \
    -O2 -static -o ratepatch src/ratepatch.c
```

Или `tools/build-ratepatch.sh` (подставьте свой путь к NDK).

## Структура

```
module/                 готовый KSU-модуль (корень установочного zip)
  module.prop
  customize.sh          проверка устройства и первичная настройка при установке
  action.sh             кнопка «Действие»: 120 ↔ Сток
  service.sh            автостарт при загрузке
  service.d.sh          резервный автостарт (KernelSU service.d)
  uninstall.sh          возврат стока при удалении
  bin/daemon.sh         цикл 3 с: rule → патч A–D → GPU → статус
  bin/ctl.sh            команды для WebUI
  bin/ratepatch         собранный aarch64-бинарь
  preset/*.txt          rule-файлы: 120, wide, сток
  webroot/index.html    WebUI
src/ratepatch.c         исходник патчера
tools/install.sh        установщик на устройстве (adb)
tools/package.ps1       сборка zip (Windows)
tools/package.sh        сборка zip (Linux/macOS)
tools/build-ratepatch.sh
update.json             манифест обновлений для KernelSU
CHANGELOG.md
docs/REVERSE-ENGINEERING.md   заметки по реверсу и экспериментам
```

## Откат

- WebUI → «Сток (после ребута)», затем перезагрузка.
- Удалить модуль в KernelSU: `uninstall.sh` вернёт стоковый rule-файл и
  стоковую политику дисплея.
- Вручную: `sh /data/adb/modules/pico120/bin/ctl.sh set mode 90` и ребут.

## Известные ограничения

- «Рябь» ~0.7 с при переключении passthrough — перезапуск RGB-камеры и
  SLAM-сессии платформой, на стоке тоже есть, софтом не лечится.
- Патч живёт в RAM: после `kill` рантайма демон возвращает его за ≤3 с.
- 120 Гц греет сильнее: skin ~55 °C, Thermal Status 3.
- При батарее ≤40 % рантайм сам уходит на 72 Гц.
