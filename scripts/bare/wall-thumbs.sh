dir="$HOME/media/images/wallpapers"
plates="${XDG_DATA_HOME:-$HOME/.local/share}/theme-engine/plates"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/palette/wall"
mkdir -p "$cache/plates"
find -L "$plates" -maxdepth 1 -type f -name '*.jpg' -printf '%f\n' 2>/dev/null | while IFS= read -r p; do
  [ -f "$cache/plates/$p" ] && continue
  if gdk-pixbuf-thumbnailer -s 640 "$plates/$p" "$cache/plates/$p"; then printf 'plates/%s\n' "$p"; else rm -f "$cache/plates/$p"; fi
done
find "$cache" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | while IFS= read -r n; do
  if [ ! -e "$dir/$n" ]; then rm -f -- "$cache/$n"; fi
done
stale=$(find -L "$dir" -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | while IFS= read -r n; do
  if [ ! -f "$cache/$n" ] || [ "$dir/$n" -nt "$cache/$n" ]; then
    printf '%s\n' "$n"
  fi
done)
[ -n "$stale" ] || exit 0
# shellcheck disable=SC2016
printf '%s\n' "$stale" | xargs -d '\n' -P 4 -I {} sh -c \
  'gdk-pixbuf-thumbnailer -s 640 "$1/$3" "$2/.$3.tmp" && mv -f "$2/.$3.tmp" "$2/$3" || rm -f "$2/.$3.tmp"' \
  _ "$dir" "$cache" {}
printf '%s\n' "$stale"
