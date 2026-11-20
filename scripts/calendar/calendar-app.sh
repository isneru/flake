if hyprctl -j clients | grep -q '"class": "calendar",'; then
  hyprctl dispatch 'hl.dsp.focus({ window = "class:^(calendar)$" })'
else
  quickshell -c calendar -d
fi
