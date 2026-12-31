output=$1
shown=${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/wallpaper
retried=${XDG_RUNTIME_DIR:-/tmp}/wallpaper-output-retried-$output

for _ in $(seq 150); do
  awww query >/dev/null 2>&1 && break
  sleep 0.1
done

for _ in $(seq 50); do
  if awww query | grep -qF ": $output:"; then
    rmdir "$retried" 2>/dev/null || true
    exec awww img -o "$output" "$(<"$shown")"
  fi
  sleep 0.1
done

awww query | grep -q . || exit 0
hyprctl -j monitors | jq -e --arg o "$output" 'any(.name == $o)' >/dev/null || exit 0
mkdir "$retried" 2>/dev/null || exit 0

hyprctl eval "hl.monitor({ output = \"$output\", disabled = true })"
sleep 1
hyprctl reload
