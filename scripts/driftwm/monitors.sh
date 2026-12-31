conf=${XDG_CONFIG_HOME:-$HOME/.config}/driftwm
rules=${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/monitors
[ -r "$conf/base.toml" ] || exit 0
[ -r "$rules" ] || rules=/dev/null

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/driftwm-monitors.lock"
flock 9

{
  cat "$conf/base.toml"
  awk -F '\t' '
    function entry(name, mode, position, scale, turn, part) {
      split(mode, part, "@")
      if (mode == "") mode = name == "eDP-1" ? "max" : "preferred"
      else if (part[2] != "") mode = sprintf("%s@%d", part[1], part[2] + 0.5)
      printf "\n[[outputs]]\nname = \"%s\"\nmode = \"%s\"\n", name, mode
      printf "scale = %.2f\n", scale == "" ? 1 : scale
      if (split(position, part, "x") == 2) printf "position = [%d, %d]\n", part[1], part[2]
      if (turn != "") printf "transform = \"%s\"\n", turns[turn + 1]
      seen[name] = 1
    }
    BEGIN { split("normal 90 180 270 flipped flipped-90 flipped-180 flipped-270", turns, " ") }
    $1 != "" { entry($1, $2, $3, $4, $5) }
    END {
      if (!("eDP-1" in seen)) entry("eDP-1")
      entry("*")
    }
  ' "$rules"
} >"$conf/config.toml.new"

if cmp -s "$conf/config.toml.new" "$conf/config.toml"; then
  rm "$conf/config.toml.new"
else
  mv "$conf/config.toml.new" "$conf/config.toml"
fi

[ "${XDG_CURRENT_DESKTOP:-}" = driftwm ] || exit 0

off=$(awk -F '\t' '$8 == "1" { print $1 }' "$rules")
wlr-randr --json | jq -r --arg off "$off" '
  ($off | split("\n")) as $off
  | (all(.[]; .name | IN($off[]))) as $none
  | map({ name, enabled, want: ($none or (.name | IN($off[]) | not)) })
  | map(select(.enabled != .want)) | sort_by(.want | not)[]
  | "\(.name) --\(if .want then "on" else "off" end)"
' | while read -r name state; do
  wlr-randr --output "$name" "$state"
done
