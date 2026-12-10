node=$(for d in /sys/class/video4linux/video*; do
  [ "$(cat "$d/name" 2>/dev/null)" = Phone ] && echo "$d" && break
done)
poke() { [ -n "$node" ] && echo change >"$node/uevent" 2>/dev/null || true; }
qs() { quickshell ipc call camera "$@" >/dev/null 2>&1 || true; }
saved="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/phone-camera-settings"
restore() {
  [ -f "$saved" ] || return 0
  while IFS='=' read -r key value; do
    [ "$value" = null ] || adb shell settings put system "$key" "$value" >/dev/null 2>&1 || return 0
  done <"$saved"
  rm -f "$saved"
}

if [ "${1:-}" = "done" ]; then
  poke
  qs off
  restore
  if [ "${SERVICE_RESULT:-success}" != success ]; then
    notify-send -a Phone -u critical "Phone webcam stopped" "$(journalctl --user -u "phone-camera@*" -n 3 -o cat --no-pager 2>/dev/null | tail -n 1)"
  fi
  exit 0
fi

if [ -z "$node" ]; then
  notify-send -a Phone -u critical "No loopback camera" "v4l2loopback is not loaded; reboot after the switch."
  exit 1
fi
facing=${1:-back}
if [ ! -f "$saved" ]; then
  for key in intelligent_sleep_mode lift_to_wake; do
    echo "$key=$(adb shell settings get system "$key" | tr -d '\r')"
  done >"$saved"
fi
adb shell settings put system intelligent_sleep_mode 0
adb shell settings put system lift_to_wake 0
while :; do
  began=$(date +%s)
  scrcpy --video-source=camera --camera-facing="$facing" --camera-size=1920x1080 \
    --no-audio --no-playback --no-window --v4l2-sink="/dev/${node##*/}" &
  pid=$!
  for _ in $(seq 100); do
    kill -0 "$pid" 2>/dev/null || break
    if [ "$(cat "$node/state" 2>/dev/null)" = capture ]; then
      poke
      qs on "$facing"
      break
    fi
    sleep 0.2
  done
  status=0
  wait "$pid" || status=$?
  [ "$status" -ne 0 ] && [ $(($(date +%s) - began)) -ge 10 ] || exit "$status"
  sleep 2
  [ "$(adb get-state 2>/dev/null)" = device ] || exit "$status"
done
