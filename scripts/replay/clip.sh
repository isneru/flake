secs="${1:-30}"
sock="$XDG_RUNTIME_DIR/replay.sock"

say() { quickshell ipc call bare say "$1" "$2" >/dev/null 2>&1 || true; }

if ! [[ $secs =~ ^[0-9]+$ ]] || ((secs < 1 || secs > 120)); then
  echo "usage: system-manager clip [seconds, 1 to 120]" >&2
  exit 2
fi

if ! gsr-cli -ipc "$sock" status >/dev/null 2>&1; then
  say "Clip not saved" "The replay buffer is not running"
  exit 1
fi

if file="$(gsr-cli -ipc "$sock" save-replay "$secs")"; then
  say "Saved the last ${secs}s" "$(basename "$file")"
else
  say "Clip not saved" "$file"
  exit 1
fi
