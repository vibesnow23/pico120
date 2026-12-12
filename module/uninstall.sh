#!/system/bin/sh
# Возврат стока при удалении модуля.
DATA=/data/adb/pico120
MODDIR=${0%/*}
RULE=/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt

# rule-файл
if [ -f "$MODDIR/preset/rule_stock.txt" ] && [ -f "$RULE" ]; then
  cp "$MODDIR/preset/rule_stock.txt" "$RULE"
  chmod 0644 "$RULE"
fi

# политика дисплея
setprop persist.sys.smart_refresh_rate 90 2>/dev/null
setprop sys_set_vrshell_max_refreshrate 90 2>/dev/null
settings put system sys_set_vrshell_max_refreshrate 90 >/dev/null 2>&1
settings put system min_refresh_rate 72 >/dev/null 2>&1
settings put system peak_refresh_rate 90 >/dev/null 2>&1
settings delete system user_preferred_refresh_rate >/dev/null 2>&1

# демон и рантайм
OLD=$(cat "$DATA/daemon.pid" 2>/dev/null)
[ -n "$OLD" ] && kill "$OLD" 2>/dev/null

PID=$(pidof com.pico.xr.openxr_runtime)
[ -n "$PID" ] && kill "$PID" 2>/dev/null

rm -f /data/adb/service.d/pico120.sh
rm -rf "$DATA"
exit 0
