plain=0
[ -t 0 ] && [ -t 1 ] || plain=1
[ -z "${CLAUDE_DTACH:-}" ] && [ -z "${TMUX:-}" ] || plain=1
case ${1:-} in
agents | attach | auth | auto-mode | doctor | gateway | import | install | logs | mcp | plugin | plugins | purge | respawn | rm | setup-token | stop | kill | ultrareview | update | upgrade) plain=1 ;;
esac
for arg in "$@"; do
  case $arg in
  -p | --print | -h | --help | -v | --version | --bg | --background) plain=1 ;;
  esac
done
if [ "$plain" = 1 ]; then
  exec claude "$@"
fi

dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/claude-dtach"
mkdir -p "$dir"
chmod 700 "$dir"
sock=$(mktemp -u "$dir/XXXXXXXX")

exec 3> >(
  trap '' HUP INT TERM
  read -r _ || true
  if pid=$(cat "$sock.pid" 2>/dev/null); then
    kill -HUP "$pid" 2>/dev/null || true
  fi
  rm -f "$sock.pid"
)

# shellcheck disable=SC2016
CLAUDE_DTACH=$sock dtach -c "$sock" -E -r winch sh -c 'echo $$ >"$0.pid"; exec claude "$@"' "$sock" "$@" 3>&-
printf '\033[1A\033[2K'
