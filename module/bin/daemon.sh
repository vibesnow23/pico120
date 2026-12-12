#!/system/bin/sh
# Демон режима 120 Гц.
# Читает настройки из /data/adb/pico120, применяет rule-файл, RAM-патч A-D и пин GPU.

BIN=${0%/*}
MODDIR=${BIN%/*}
DATA=/data/adb/pico120
PRESET=$MODDIR/preset
RATE=$BIN/ratepatch
RULE=/data/misc/user/0/etc/pxrconfig/rule/PXRDisplayRuleValueFile.txt
GPU=/sys/class/kgsl/kgsl-3d0
FPS=/sys/devices/platform/soc/soc:qcom,dsi-display-primary/fps

mkdir -p "$DATA" "$PRESET"
echo $$ > "$DATA/daemon.pid"
rm -f "$DATA/gpu_off_done"

[ -f "$DATA/mode" ] || echo 120 > "$DATA/mode"
[ -f "$DATA/tth" ]  || echo safe > "$DATA/tth"
[ -f "$DATA/gpu" ]  || echo 599 > "$DATA/gpu"

log() { echo "$(date +%H:%M:%S) $*"; }

# --- пресеты rule-файла -------------------------------------------------
ensure_presets() {
  if [ ! -f "$PRESET/rule_stock.txt" ]; then
    if [ -f /data/local/tmp/PXRDisplayRuleValueFile.orig ]; then
      cp /data/local/tmp/PXRDisplayRuleValueFile.orig "$PRESET/rule_stock.txt"
      log "preset: stock from /data/local/tmp"
    fi
  fi
  if [ ! -f "$PRESET/rule_120.txt" ] && [ -f "$RULE" ]; then
    if grep -q '"value": "120"' "$RULE"; then
      cp "$RULE" "$PRESET/rule_120.txt"
      log "preset: 120 from current rule"
    fi
  fi
  if [ ! -f "$PRESET/rule_120_wide.txt" ] && [ -f "$PRESET/rule_120.txt" ]; then
    sed -e 's/"linkageValue": "7.0"/"linkageValue": "9.25"/' \
        -e 's/"linkageValue": "2.6"/"linkageValue": "3.47"/' \
        "$PRESET/rule_120.txt" > "$PRESET/rule_120_wide.txt"
    log "preset: wide generated"
  fi
}

rule_md5() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }

apply_rule() {
  SRC="$1"
  [ -f "$SRC" ] || return 0
  [ -f "$RULE" ] || return 0
  A=$(rule_md5 "$SRC")
  B=$(rule_md5 "$RULE")
  [ -n "$A" ] || return 0
  if [ "$A" != "$B" ]; then
    cp "$SRC" "$RULE"
    chmod 0644 "$RULE"
    log "rule applied: $SRC -> restart runtime"
    PID=$(pidof com.pico.xr.openxr_runtime)
    [ -n "$PID" ] && kill "$PID"
    sleep 2
  fi
}

# --- политика дисплея --------------------------------------------------
# Панель в VR держит компоновщик: вверх (72/90 -> 120) частоту поднимает
# RAM-патч на ходу, вниз (120 -> 90) — только перезагрузка. Поэтому здесь
# мы лишь приводим пропсы/настройки к целевому режиму, чтобы после ребута
# панель встала правильно и шелл не просил 120.
POLICY=$DATA/policy_mode
SET=/system/bin/settings

policy_now() {
  if [ "$1" = "120" ]; then
    setprop persist.sys.smart_refresh_rate 120
    setprop sys_set_vrshell_max_refreshrate 120
    $SET put system sys_set_vrshell_max_refreshrate 120 >/dev/null 2>&1
    $SET put system min_refresh_rate 120 >/dev/null 2>&1
    $SET put system peak_refresh_rate 120 >/dev/null 2>&1
    $SET put system user_preferred_refresh_rate 120.0 >/dev/null 2>&1
  else
    setprop persist.sys.smart_refresh_rate 90
    setprop sys_set_vrshell_max_refreshrate 90
    $SET put system sys_set_vrshell_max_refreshrate 90 >/dev/null 2>&1
    $SET put system min_refresh_rate 72 >/dev/null 2>&1
    $SET put system peak_refresh_rate 90 >/dev/null 2>&1
    $SET delete system user_preferred_refresh_rate >/dev/null 2>&1
  fi
}

# Пишем политику только при смене режима (или после старта демона:
# policy_mode удаляется в начале, т.к. пропсы не переживают ребут).
apply_policy() {
  WANT="$1"
  CUR=$(cat "$POLICY" 2>/dev/null)
  [ "$CUR" = "$WANT" ] && return 0
  policy_now "$WANT"
  echo "$WANT" > "$POLICY"
  log "policy applied: $WANT"
}

# --- GPU ---------------------------------------------------------------
pin_gpu() {
  WANT="$1"
  MAX=$(cat "$GPU/devfreq/max_freq" 2>/dev/null)
  MIN=$(cat "$GPU/devfreq/min_freq" 2>/dev/null)
  [ -n "$MAX" ] || return 0
  if [ "$WANT" = "off" ]; then
    if [ ! -f "$DATA/gpu_off_done" ]; then
      echo 285000000 > "$GPU/devfreq/min_freq" 2>/dev/null
      touch "$DATA/gpu_off_done"
    fi
    return 0
  fi
  [ "$MAX" -ge "$WANT" ] 2>/dev/null || return 0
  if [ "$MIN" != "$WANT" ]; then
    echo "$WANT" > "$GPU/devfreq/min_freq" 2>/dev/null
  fi
}

# --- статус ------------------------------------------------------------
write_status() {
  MODE=$(cat "$DATA/mode" 2>/dev/null)
  TTH=$(cat "$DATA/tth" 2>/dev/null)
  GPUSET=$(cat "$DATA/gpu" 2>/dev/null)
  PID=$(pidof com.pico.xr.openxr_runtime)
  PANEL=$(cat "$FPS" 2>/dev/null)
  PATCH="none"
  if [ -n "$PID" ]; then
    if $RATE "$PID" state 2>/dev/null | grep -q "state=PATCHED"; then
      PATCH="PATCHED"
    else
      PATCH="not patched"
    fi
  else
    PATCH="no process"
  fi
  GMIN=$(cat "$GPU/devfreq/min_freq" 2>/dev/null)
  GCUR=$(cat "$GPU/devfreq/cur_freq" 2>/dev/null)
  GTEMP=$(cat "$GPU/temp" 2>/dev/null)
  # Панель ниже 120 без ребута не опускается — предупреждаем интерфейс.
  REBOOT=0
  if [ "$MODE" != "120" ] && [ -n "$PANEL" ] && [ "$PANEL" -ge 100 ] 2>/dev/null; then
    REBOOT=1
  fi
  {
    echo "updated=$(date +%H:%M:%S)"
    echo "mode=$MODE"
    echo "tth=$TTH"
    echo "gpu_set=$GPUSET"
    echo "panel_fps=$PANEL"
    echo "runtime_pid=${PID:-none}"
    echo "patch=$PATCH"
    echo "gpu_min=$GMIN"
    echo "gpu_cur=$GCUR"
    echo "gpu_temp=$GTEMP"
    echo "reboot_needed=$REBOOT"
  } > "$DATA/status.tmp" 2>/dev/null
  mv "$DATA/status.tmp" "$DATA/status.txt" 2>/dev/null
}

log "daemon start pid=$$"
ensure_presets

# после ребута непереходные пропсы сброшены — накатываем политику заново
rm -f "$POLICY"

while true; do
  MODE=$(cat "$DATA/mode" 2>/dev/null)
  TTH=$(cat "$DATA/tth" 2>/dev/null)
  GPUSET=$(cat "$DATA/gpu" 2>/dev/null)

  # политику до rule-файла: apply_rule может убить рантайм, и новый шелл
  # должен прочитать уже правильные пропсы
  apply_policy "$MODE"

  if [ "$MODE" = "120" ]; then
    case "$TTH" in
      wide) apply_rule "$PRESET/rule_120_wide.txt" ;;
      *)    apply_rule "$PRESET/rule_120.txt" ;;
    esac
    PID=$(pidof com.pico.xr.openxr_runtime)
    if [ -n "$PID" ]; then
      if ! $RATE "$PID" state 2>/dev/null | grep -q "state=PATCHED"; then
        $RATE "$PID" full >/dev/null 2>&1
        log "patch applied pid=$PID"
      fi
    fi
    pin_gpu "$GPUSET"
  else
    apply_rule "$PRESET/rule_stock.txt"
  fi

  write_status
  sleep 3
done
