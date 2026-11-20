output=$1
shown=${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/wallpaper

for _ in $(seq 50); do
  awww query | grep -qF ": $output:" && break
  sleep 0.1
done

exec awww img -o "$output" "$(<"$shown")"
