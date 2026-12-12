#!/system/bin/sh
# Управление модулем из WebUI.
DATA=/data/adb/pico120
CMD=$1
KEY=$2
VAL=$3

case "$CMD" in
  set)
    case "$KEY" in
      mode) echo "$VAL" > "$DATA/mode" ;;
      tth)  echo "$VAL" > "$DATA/tth" ;;
      gpu)  echo "$VAL" > "$DATA/gpu"; rm -f "$DATA/gpu_off_done" ;;
      *) exit 2 ;;
    esac
    ;;
  get)
    cat "$DATA/$KEY" 2>/dev/null ;;
  status)
    cat "$DATA/status.txt" 2>/dev/null ;;
  log)
    tail -n 40 "$DATA/daemon.log" 2>/dev/null ;;
  restart)
    PID=$(pidof com.pico.xr.openxr_runtime)
    [ -n "$PID" ] && kill "$PID"
    ;;
  *)
    exit 2 ;;
esac
