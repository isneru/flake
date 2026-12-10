state="${XDG_STATE_HOME:-$HOME/.local/state}"
rendered="${XDG_DATA_HOME:-$HOME/.local/share}/theme-engine"
pushed="$state/phone-sync/pushed"
mkdir -p "${pushed%/*}"
crop=$(mktemp)
theme=$(mktemp)
trap 'rm -f "$crop" "$theme"' EXIT

push() {
  what=$1 file=$2
  for host in $(ip -4 route show default | awk '$2 == "via" { print $3 }'); do
    send "$host" && return
  done
  if online && send phone -o ConnectTimeout=20 -o ProxyCommand="tailscale nc %h %p"; then
    return
  fi
  echo "phone-sync: $1 not pushed" >&2
  exit 0
}

sync() {
  [ -f "$3" ] || return 0
  stamp=$(cksum <"$3")
  [ "$stamp" != "$(cat "$pushed$2" 2>/dev/null || true)" ] || return 0
  if [ "$1" = wallpaper ]; then
    python3 -c 'import sys; from PIL import Image, ImageOps; ImageOps.fit(Image.open(sys.argv[1]).convert("RGB"), (1440, 3120)).save(sys.argv[2], "JPEG", quality=92)' "$3" "$crop"
    push "$1" "$crop"
  else
    push "$1" "$3"
  fi
  printf '%s\n' "$stamp" >"$pushed$2"
  changed=1
}

mode() {
  want=$(python3 -c 'import json, sys; c = json.load(open(sys.argv[1]))["bgDim"]; r, g, b = (int(c[i:i + 2], 16) for i in (1, 3, 5)); print("no" if r * 299 + g * 587 + b * 114 > 128000 else "yes")' "$rendered/phone.json" 2>/dev/null) || return 0
  [ "$want" != "$(cat "$pushed-mode" 2>/dev/null || true)" ] || return 0
  [ "$(timeout 5 adb get-state 2>/dev/null)" = device ] || return 0
  timeout 5 adb shell cmd uimode night "$want" >/dev/null && printf '%s\n' "$want" >"$pushed-mode"
}

while :; do
  changed=
  mode
  sync wallpaper "" "$(cat "$state/quickshell/wallpaper" 2>/dev/null || true)"
  sync termux -termux "$rendered/phone-termux.properties"
  family=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["font"])' "$rendered/phone.json" 2>/dev/null || true)
  sync font -font "$(fc-match -f '%{file}' "$family:style=Regular" 2>/dev/null || true)"
  if python3 -c 'import base64, io, json, sys
from pathlib import Path
from PIL import Image, ImageFilter, ImageOps
d = json.load(open(sys.argv[1]))
d["look"] = sys.argv[2]
source = Path(sys.argv[5])
d["wall"] = ("plates+" if source.parent.name == "plates" else "") + source.name
try:
    out = io.BytesIO()
    ImageOps.fit(Image.open(sys.argv[4]).convert("RGB"), (180, 390)).filter(ImageFilter.GaussianBlur(10)).save(out, "JPEG", quality=90)
    d["backdrop"] = base64.b64encode(out.getvalue()).decode()
except OSError:
    pass
json.dump(d, open(sys.argv[3], "w"))' "$rendered/phone.json" "$(cat "$state/quickshell/look" 2>/dev/null || echo flat)" "$theme" "$(cat "$state/quickshell/wallpaper" 2>/dev/null || true)" "$(cat "$state/quickshell/wallpaper-source" 2>/dev/null || true)" 2>/dev/null; then
    sync theme -theme "$theme"
  fi
  [ -n "$changed" ] || exit 0
done
