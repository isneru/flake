url=${1:-${QUTE_URL:-}}
title=${2:-${QUTE_TITLE:-}}
if [ -z "$url" ]; then
  echo "usage: system-manager phone tab <url> [title]" >&2
  exit 1
fi
what=vela
file=$(mktemp)
trap 'rm -f "$file"' EXIT
python3 -c 'import json, sys; print(json.dumps({"url": sys.argv[1], "title": sys.argv[2]}))' "$url" "$title" >"$file"
sent() {
  notify-send -a Vela "Sent to the phone" "${title:-$url}"
  exit 0
}
for host in $(ip -4 route show default | awk '$2 == "via" { print $3 }'); do
  send "$host" && sent
done
online && send phone -o ConnectTimeout=20 -o ProxyCommand="tailscale nc %h %p" && sent
notify-send -a Vela -u critical "Could not reach the phone" "${title:-$url}"
exit 1
