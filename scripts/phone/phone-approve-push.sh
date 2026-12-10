ask() {
  id=$1
  what=approve
  file=$(mktemp)
  python3 - "$id" "${XDG_RUNTIME_DIR}/polkit-request" >"$file" <<'EOF'
import json, sys
try:
    request = json.load(open(sys.argv[2]))
except (OSError, ValueError):
    request = {}
print(json.dumps({"id": sys.argv[1], "message": request.get("message", ""), "action": request.get("action", "")}))
EOF
  for host in $(ip -4 route show default | awk '$2 == "via" { print $3 }'); do
    send "$host" && rm -f "$file" && return
  done
  online && send phone -o ConnectTimeout=10 -o ProxyCommand="tailscale nc %h %p" && rm -f "$file" && return
  rm -f "$file"
  : >"/run/phone-approve/$id.skip"
}

for req in /run/phone-approve/*.req; do
  id=$(basename "$req" .req)
  [[ $id =~ ^[0-9a-f]{64}$ ]] || continue
  [ -e "/run/phone-approve/$id.sent" ] && continue
  : >"/run/phone-approve/$id.sent"
  ask "$id" &
done
wait
