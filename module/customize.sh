#!/system/bin/sh
# KernelSU customize.sh — выполняется при установке модуля из zip.
# Переменная $MODPATH и функции ui_print/set_perm* предоставляются KernelSU.

command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }

ui_print "*******************************"
ui_print "  PICO 4 Ultra 120 Hz"
ui_print "*******************************"

DEV=$(getprop ro.product.device)
MODEL=$(getprop ro.product.model)
SDK=$(getprop ro.build.version.sdk)
ui_print "- устройство: $MODEL ($DEV), SDK $SDK"

case "$DEV" in
  sparrow) : ;;
  *)
    ui_print "! Это не PICO 4 Ultra (sparrow)."
    ui_print "! Модуль поставится, но смещения патча могут не совпасть."
    ui_print "! ratepatch проверяет оригинальные инструкции и в таком случае"
    ui_print "! просто ничего не пропатчит."
    ;;
esac

if ! pm list packages 2>/dev/null | grep -q 'com.pico.xr.openxr_runtime'; then
  ui_print "! Пакет com.pico.xr.openxr_runtime не найден — 120 Гц работать не будет."
fi

# --- конфиг ---
DATA=/data/adb/pico120
mkdir -p "$DATA"
[ -f "$DATA/mode" ] || echo 120 > "$DATA/mode"
[ -f "$DATA/tth" ]  || echo safe > "$DATA/tth"
[ -f "$DATA/gpu" ]  || echo 599000000 > "$DATA/gpu"
ui_print "- конфиг: $DATA"

# --- сохранить стоковый rule-файл этой прошивки ---
RULE=/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt
if [ -f "$RULE" ]; then
  cp -f "$RULE" /data/local/tmp/PXRDisplayRuleValueFile.orig 2>/dev/null

  SAME=0
  if command -v md5sum >/dev/null 2>&1; then
    A=$(md5sum "$RULE" 2>/dev/null | cut -d' ' -f1)
    B=$(md5sum "$MODPATH/preset/rule_120.txt" 2>/dev/null | cut -d' ' -f1)
    [ -n "$A" ] && [ "$A" = "$B" ] && SAME=1
  else
    cmp -s "$RULE" "$MODPATH/preset/rule_120.txt" && SAME=1
  fi

  if [ "$SAME" = "0" ]; then
    cp -f "$RULE" "$MODPATH/preset/rule_stock.txt"
    ui_print "- стоковый rule-файл сохранён"
  else
    ui_print "- в системе уже 120-rule, сток берём из комплекта"
  fi
else
  ui_print "- каталог rule ещё не создан (первый запуск user 0?)"
  ui_print "  стоковый rule возьмётся из комплекта при первом старте демона"
fi

# --- обновление ---
# Старый демон не трогаем: KSU распаковывает новую версию в modules_update,
# а работающий демон продолжает жить до перезагрузки.
rm -f "$DATA/policy_mode"

# --- права ---
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh"    0 0 0755
set_perm "$MODPATH/customize.sh"  0 0 0755
set_perm "$MODPATH/action.sh"     0 0 0755
set_perm "$MODPATH/uninstall.sh"  0 0 0755
set_perm "$MODPATH/bin/daemon.sh" 0 0 0755
set_perm "$MODPATH/bin/ctl.sh"    0 0 0755
set_perm "$MODPATH/bin/ratepatch" 0 0 0755

# резервный запуск через service.d
mkdir -p /data/adb/service.d
cp -f "$MODPATH/service.d.sh" /data/adb/service.d/pico120.sh
set_perm /data/adb/service.d/pico120.sh 0 0 0755

ui_print "- готово: перезагрузи устройство или подожди 3 с"
ui_print "- WebUI: KernelSU → Модули → PICO 4 Ultra 120 Hz → Открыть"
