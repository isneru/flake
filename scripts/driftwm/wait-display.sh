[ "${XDG_CURRENT_DESKTOP:-}" = driftwm ] || exit 0

for _ in $(seq 40); do
  systemctl --user show-environment | grep -q '^DISPLAY=' && exit 0
  sleep 0.05
done
