if hyprctl -j clients | grep -q '"class": "deadlines",'; then
  hyprctl dispatch 'hl.dsp.focus({ window = "class:^(deadlines)$" })'
else
  quickshell -c deadlines -d
fi
