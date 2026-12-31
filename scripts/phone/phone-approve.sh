[ "${PAM_USER:-}" = "$user" ] && [ -s "$pem" ] || exit 1
dir=/run/phone-approve
[ -d "$dir" ] || exit 1
req=$(openssl rand -hex 32)
note=
saved=
if [ "${PAM_SERVICE:-}" = sudo ]; then
  [ -c "${PAM_TTY:-}" ] || exit 1
  umask 022
  exec 3<"$PAM_TTY"
  saved=$(stty -g <&3)
  note=$(tr '\0' ' ' <"/proc/$PPID/cmdline" | jq -Rs '{message: sub("^[^ ]*/"; "")[:300], action: "sudo"}')
fi
trap 'rm -f "$dir/$req".*; [ -z "$saved" ] || stty "$saved" <&3' EXIT
[ -z "$saved" ] || stty -echo <&3
printf '%s' "$note" >"$dir/$req.req"
if [ -n "$saved" ]; then
  echo "Approve on the phone, or press Enter to type the password."
else
  echo "Approve on the phone, or wait to type the password."
fi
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
  if [ -n "$saved" ]; then
    grep -q '^ShdPnd:.*[2367abef]$' "/proc/$PPID/status" && exit 1
    read -r -t 0.25 -u 3 _ && exit 1
  else
    sleep 0.25
  fi
done
exit 1
