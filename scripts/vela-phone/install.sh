key="${XDG_DATA_HOME:-$HOME/.local/share}/phone-launcher/key.jks"
signed=$(mktemp --suffix=.apk)
trap 'rm -f "$signed" "$signed.idsig"' EXIT

if [ ! -f "$key" ]; then
  echo "phone-vela: no signing key at $key; run system-manager phone install first" >&2
  exit 1
fi
apksigner sign --ks "$key" --ks-pass pass:android --out "$signed" "$apk"

if [ "$(adb get-state 2>/dev/null)" = device ]; then
  adb install -r "$signed"
  adb shell pm grant dev.neru.vela android.permission.POST_NOTIFICATIONS
  pub=$(adb shell content query --uri content://dev.neru.vela.key | tr -d '\r' | sed -n 's/^Row: 0 key=//p')
  if [ -z "$pub" ]; then
    echo "phone-vela: could not read the app's public key" >&2
    exit 1
  fi
  if grep -qxF "$pub" "$keys" 2>/dev/null; then
    echo "phone-vela: installed; the key was already authorized"
  else
    echo "$pub" >>"$keys"
    echo "phone-vela: installed; added its key to $keys, run just switch to authorize it"
  fi
elif what=apk file=$signed && online && send phone -o ConnectTimeout=20 -o ProxyCommand="tailscale nc %h %p"; then
  echo "phone-vela: sent over the tailnet, tap Update on the phone"
else
  echo "phone-vela: no adb device, and the phone is not reachable on the tailnet" >&2
  exit 1
fi
