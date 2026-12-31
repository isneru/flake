class=$1

if [ "${XDG_CURRENT_DESKTOP:-}" = driftwm ]; then
  id=$(driftwm msg --json state | jq -r --arg c "$class" \
    '[.Ok.State | (.windows + .pinned + .fullscreen)[] | select(.app_id == $c)][0].id // empty')
  [ -n "$id" ] || exit 1
  read -r x y < <(driftwm msg --json state | jq -r --argjson i "$id" \
    '.Ok.State | select(.fullscreen != []) | .windows[] | select(.id == $i) | "\(.position[0]) \(.position[1])"') || true
  if [ -n "${x:-}" ]; then
    driftwm msg camera -- "$x" "$y" >/dev/null
  fi
  driftwm msg focus --id "$id" >/dev/null
  exit 0
fi

hyprctl -j clients | jq -e --arg c "$class" 'any(.class == $c)' >/dev/null || exit 1
hyprctl dispatch "hl.dsp.focus({ window = \"class:^($class)\$\" })"
