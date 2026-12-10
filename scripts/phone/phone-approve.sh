[ "${PAM_USER:-}" = "$user" ] && [ -s "$pem" ] || exit 1
dir=/run/phone-approve
[ -d "$dir" ] || exit 1
req=$(openssl rand -hex 32)
: >"$dir/$req.req"
trap 'rm -f "$dir/$req".*' EXIT
echo "Approve on the phone, or wait to type the password."
for _ in $(seq 120); do
  [ -e "$dir/$req.skip" ] && exit 1
  if [ -s "$dir/$req.sig" ]; then
    sig=$(mktemp)
    base64 -d "$dir/$req.sig" >"$sig" 2>/dev/null &&
      printf 'approve:%s' "$req" | openssl dgst -sha256 -verify "$pem" -signature "$sig" >/dev/null 2>&1
    ok=$?
    rm -f "$sig"
    exit "$ok"
  fi
  sleep 0.25
done
exit 1
