mode=$(cat "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/fan-mode" 2>/dev/null || echo auto)
[ "$mode" = auto ] || exit 0

case "$1" in
start)
  powerprofilesctl set performance
  systemctl --user start gamefan.service
  ;;
end)
  powerprofilesctl set balanced
  systemctl --user stop gamefan.service
  ;;
esac
