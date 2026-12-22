CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/screenshots"
LIBRARY="${XDG_PICTURES_DIR:-$HOME/media/images}/screenshots"
KEEP=20

bare() { quickshell ipc call bare "$@" >/dev/null 2>&1 || true; }

prune() {
  shopt -s nullglob
  local shots=("$CACHE"/screenshot-*.png)
  if [ "${#shots[@]}" -gt "$KEEP" ]; then
    rm -f -- "${shots[@]:0:${#shots[@]}-KEEP}"
  fi
}

if [ "${1:-}" = "--save" ]; then
  mkdir -p "$LIBRARY"
  dest="$LIBRARY/${2##*/}"
  cp -- "$2" "$dest"
  bare shotSaved "$dest"
  exit 0
fi

MODE="${1:-full}"

if [ "$MODE" = select ]; then
  mkdir -p "$CACHE"
  FILE="$CACHE/screenshot-$(date +%Y%m%d-%H%M%S).png"
  output=$(hyprctl -j activeworkspace | jq -r .monitor)
  grim -l 0 -o "$output" "$FILE"
  prune
  quickshell ipc call shot edit "$FILE" "$output" >/dev/null
  exit 0
fi

geom=""
case "$MODE" in
region)
  freeze
  geom=$(slurp -w 2 -b '#00000066' -c '#FFFFFFFF' -s '#FFFFFF26') || exit 0
  sleep 0.2
  ;;
esac

mkdir -p "$CACHE"
FILE="$CACHE/screenshot-$(date +%Y%m%d-%H%M%S).png"

args=()
if [ -n "$geom" ]; then
  args=(-g "$geom")
fi
grim "${args[@]}" - | tee "$FILE" | wl-copy -t image/png
thaw

prune

bare screenshot "$FILE"
