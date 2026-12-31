signal=CONT
[ "${1:-}" = freeze ] && signal=STOP

case "${1:-} ${2:-}" in
"thaw ") app='[0-9]+' ;;
"freeze "[0-9]* | "thaw "[0-9]*) app=$2 ;;
*)
  echo "usage: system-manager game freeze <steam app id> | thaw [<steam app id>]" >&2
  exit 2
  ;;
esac

mapfile -t found < <(grep -lzxsE "SteamAppId=$app" /proc/[0-9]*/environ || true)
for file in "${found[@]}"; do
  pid=${file#/proc/}
  kill "-$signal" "${pid%/environ}" 2>/dev/null || true
done
