if hyprctl -j clients | grep -q '"class": "outlook",'; then
  hyprctl dispatch 'hl.dsp.focus({ window = "class:^(outlook)$" })'
else
  quickshell -c outlook -d
fi
