what=clip
file=$(mktemp)
trap 'rm -f "$file"' EXIT
if ! wl-paste --no-newline --type text >"$file" 2>/dev/null || [ ! -s "$file" ]; then
  notify-send -a Phone "Nothing to send" "The clipboard holds no text."
  exit 1
fi
for host in $(ip -4 route show default | awk '$2 == "via" { print $3 }'); do
  send "$host" && exit 0
done
online && send phone -o ConnectTimeout=20 -o ProxyCommand="tailscale nc %h %p" && exit 0
notify-send -a Phone -u critical "Could not reach the phone" "The clipboard was not sent."
exit 1
