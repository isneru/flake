usage() {
  echo "usage: system-manager wallhaven save <id> <jpg|png> | hues <id>..." >&2
  exit 2
}

hue() {
  curl -fsS -m 20 "https://th.wallhaven.cc/lg/${1:0:2}/$1.jpg" |
    magick jpg:- -colorspace HSV -filter Catrom -resize 150x150 -set colorspace sRGB -depth 8 rgb:- |
    od -An -v -tu1 -w3 |
    awk -v id="$1" '
      {
        a = $1 / 255 * 2 * atan2(0, -1)
        w = $2 * $3
        x += cos(a) * w; y += sin(a) * w; sat += $2 / 255
      }
      END {
        if (!NR) exit 1
        t = (x || y) ? atan2(y, x) / (2 * atan2(0, -1)) : 0
        printf "%s %.4f %.4f\n", id, t < 0 ? t + 1 : t, sat / NR
      }'
}

save() {
  local dir="$HOME/media/images/wallpapers"
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/palette"
  local name="wallhaven-$1_1920x1080.png"
  if [ ! -f "$dir/$name" ]; then
    mkdir -p "$dir" "$cache"
    curl -fsS --retry 2 --connect-timeout 10 -m 120 "https://w.wallhaven.cc/full/${1:0:2}/wallhaven-$1.$2" |
      magick "$2:-" -resize '1920x1080^' -gravity center -extent 1920x1080 -strip "png:$cache/$name.part"
    mv "$cache/$name.part" "$dir/$name"
  fi
  printf '%s\n' "$dir/$name"
}

cmd="${1:-}"
[ $# -gt 1 ] || usage
shift
case "$cmd" in
save)
  [[ $1 =~ ^[a-z0-9]+$ && ${2:-} =~ ^(jpg|png)$ ]] || usage
  save "$1" "$2"
  ;;
hues)
  for id in "$@"; do
    [[ $id =~ ^[a-z0-9]+$ ]] || usage
  done
  export -f hue
  # shellcheck disable=SC2016
  printf '%s\n' "$@" | xargs -P 8 -I {} bash -c 'set -o pipefail; hue "$1"' _ {}
  ;;
*) usage ;;
esac
