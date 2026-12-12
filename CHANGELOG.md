# Changelog

## v1.1

- Установка как обычного KSU-модуля: zip из Releases, `customize.sh` проверяет
  устройство, создаёт конфиг, сохраняет стоковый rule-файл прошивки.
- Кнопка **«Действие»** в KernelSU переключает 120 Гц ↔ Сток без WebUI.
- `update.json`: обновления модуля из GitHub Releases.
- `uninstall.sh` возвращает не только rule-файл, но и стоковую политику дисплея.
- `tools/install.sh` (adb) и `tools/package.ps1` / `package.sh` для сборки zip.

## v1.0

- Первый публичный релиз: RAM-патчи A–D, rule-файл 120 Гц, пин GPU.
- Демон с циклом 3 с, автостарт через `service.sh` и `service.d`.
- WebUI: режим, тайминги, частота GPU, статус, лог.
