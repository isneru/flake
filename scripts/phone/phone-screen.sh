need() {
  [ "$(adb get-state 2>/dev/null)" = device ] && return
  notify-send -a Phone "Plug the phone in" "Mirroring and the webcam go over USB (adb)."
  exit 1
}
case ${1:-screen} in
screen)
  need
  exec scrcpy --window-title=Phone --stay-awake
  ;;
camera)
  facing=${2:-back}
  running=$(systemctl --user list-units 'phone-camera@*' --state=active,activating --plain --no-legend | awk '{ print $1 }')
  if [ -n "$running" ]; then
    systemctl --user stop "$running"
    [ "$running" = "phone-camera@$facing.service" ] && exit 0
  fi
  [ "$facing" = off ] && exit 0
  need
  systemctl --user start "phone-camera@$facing.service"
  ;;
*)
  echo "usage: system-manager phone screen [screen | camera [back|front|off]]" >&2
  exit 1
  ;;
esac
