what=sessions
file=$(mktemp)
trap 'rm -f "$file"' EXIT
printf '%s' "$1" >"$file"
for host in $(ip -4 route show default | awk '$2 == "via" { print $3 }'); do
  send "$host" && exit 0
done
online && send phone -o ConnectTimeout=20 -o ProxyCommand="tailscale nc %h %p"
