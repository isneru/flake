state=${1:-on}

if [ "${XDG_CURRENT_DESKTOP:-}" = driftwm ]; then
  wlopm "--$state" '*'
else
  hyprctl dispatch "hl.dsp.dpms({ action = \"$state\" })"
fi
