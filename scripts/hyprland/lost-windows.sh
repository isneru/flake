list() {
  read -r sw sh < <(xwininfo -root | awk '/^  Width:/ { w = $2 } /^  Height:/ { h = $2 } END { print w, h }')
  xwininfo -root -children | awk -v sw="$sw" -v sh="$sh" '
    /^ +0x/ && split($(NF - 1), g, /[x+]/) == 4 {
      w = g[1]; h = g[2]; x = g[3]; y = g[4]
      if (w >= 100 && h >= 100 && (x + w <= 0 || y + h <= 0 || x >= sw || y >= sh)) print $1
    }' | while read -r id; do
    xprop -id "$id" WM_STATE | grep -q 'window state: Withdrawn' || continue
    title=$(xdotool getwindowname "$id")
    cls=$(xprop -id "$id" WM_CLASS | sed -n 's/.*", "\(.*\)"$/\1/p')
    [[ -n $title ]] || continue
    jq -nc --arg id "$id" --arg title "$title" --arg cls "$cls" '{ id: $id, title: $title, cls: $cls }'
  done | jq -sc .
}

restore() {
  local id=$1 title cls addr
  title=$(xdotool getwindowname "$id")
  cls=$(xprop -id "$id" WM_CLASS | sed -n 's/.*", "\(.*\)"$/\1/p')
  xdotool windowmap "$id"
  for _ in $(seq 20); do
    addr=$(hyprctl -j clients | jq -r --arg t "$title" --arg c "$cls" \
      'first(.[] | select(.xwayland and .class == $c and .title == $t) | .address) // empty')
    [[ -n $addr ]] && break
    sleep 0.05
  done
  [[ -n $addr ]] || exit 1
  hyprctl dispatch "hl.dsp.window.float({ action = \"unset\", window = \"address:$addr\" })"
  hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })"
}

if (($#)); then
  restore "$1"
else
  list
fi
