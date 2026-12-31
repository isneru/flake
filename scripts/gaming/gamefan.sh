hwmon() {
  for d in /sys/class/hwmon/hwmon*; do
    if [ "$(cat "$d/name")" = "$1" ]; then
      echo "$d"
      return
    fi
  done
  return 1
}

fan=$(hwmon hp) || exit 0
temp=$(hwmon coretemp) || exit 0
fan=$fan/pwm1_enable
temp=$temp/temp1_input

on=85000
off=75000
cooldown=15

trap 'echo 2 > "$fan"' EXIT
trap 'exit 0' TERM INT

cool=0
while true; do
  t=$(cat "$temp")
  mode=$(cat "$fan")
  if [ "$t" -ge "$on" ]; then
    cool=0
    [ "$mode" = 0 ] || echo 0 >"$fan"
  elif [ "$mode" = 0 ]; then
    if [ "$t" -lt "$off" ]; then cool=$((cool + 1)); else cool=0; fi
    if [ "$cool" -ge "$cooldown" ]; then
      echo 2 >"$fan"
      cool=0
    fi
  fi
  sleep 2
done
