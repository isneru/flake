port=$1 token=$2 url=$3
frame="scale=512:512:force_original_aspect_ratio=decrease,format=rgba,pad=512:512:(ow-iw)/2:(oh-ih)/2:color=0x00000000"
ua="Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36"

send() {
  (
    exec >"/dev/tcp/127.0.0.1/$port"
    printf '%s %s\n' "$token" "$1"
    if [ -n "${2:-}" ]; then cat "$2"; fi
  ) 2>/dev/null || true
}

fail() {
  send "fail $*"
  exit 1
}

work=$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/sticker.XXXXXX") || fail "could not make a temporary directory"
trap 'wait; send done; rm -rf "$work"' EXIT

for tool in curl jq yt-dlp ffmpeg ffprobe magick; do
  command -v "$tool" >/dev/null || fail "$tool is missing, run in Termux: pkg install curl jq yt-dlp ffmpeg imagemagick"
done
encoders=$(ffmpeg -hide_banner -encoders 2>&1) || fail "ffmpeg does not run ($(head -1 <<<"$encoders")), run in Termux: pkg upgrade"
grep -q libwebp_anim <<<"$encoders" || fail "Termux's ffmpeg has no libwebp_anim encoder, run in Termux: pkg upgrade"

get() {
  curl -fsL --max-time 120 --max-filesize $((50 << 20)) -A "$ua" -o "$2" "$1"
}

rungs=()
for fps in 15 10; do
  for quality in 80 60 40 25 10; do
    rungs+=("10 $fps $quality")
  done
done
rungs+=("6 10 40" "6 10 25" "6 10 10" "4 8 25" "4 8 10")

fit() {
  local part="${2%.webp}.part.webp" rung seconds fps quality
  for rung in "${rungs[@]}"; do
    read -r seconds fps quality <<<"$rung"
    if ! ffmpeg -v error -y -i "$1" -an -t "$seconds" -vf "fps=$fps,$frame" -c:v libwebp_anim -loop 0 -quality "$quality" "$part"; then
      rm -f "$part"
      return 1
    fi
    if [ "$(stat -c %s "$part")" -le $((500 << 10)) ]; then
      mv "$part" "$2"
      cut=$seconds
      return 0
    fi
  done
  rm -f "$part"
  return 1
}

sound() {
  local peak
  peak=$(ffmpeg -hide_banner -i "$1" -vn -t "$cut" -af volumedetect -f null - 2>&1 | sed -n 's/.*max_volume: \(-\{0,1\}[0-9]*\).*/\1/p')
  [ -n "$peak" ] && ((peak > -60)) || return 1
  ffmpeg -v error -y -i "$1" -vn -map_metadata -1 -t "$cut" -ac 1 -c:a libopus -b:a 64k -f ogg "$2" && [ -s "$2" ]
}

convert() {
  local frames cut src=$1
  if [ "$(head -c 12 "$1" | tail -c 4)" = WEBP ]; then
    src=$1.flat.webp
    magick "$1" -coalesce -define webp:lossless=true "$src" || src=$1
  fi
  frames=$(ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$src" || true)
  if ! [[ $frames =~ ^[0-9]+$ ]] || ((frames < 2)); then
    send "status skipped one, it is not animated"
  elif ! fit "$src" "$1.webp"; then
    send "status skipped one, it does not fit under 500 KB"
  elif ! grep -qa ANMF "$1.webp"; then
    send "status skipped one, it converts to a single frame"
  else
    if sound "$1" "$1.opus"; then
      send "sound $2" "$1.opus"
    fi
    send "sticker $2" "$1.webp"
  fi
}

media=()
files=()
send "status fetching"

if [[ $url =~ ^https?://([a-z0-9-]+\.)?(x|twitter|fxtwitter|vxtwitter|fixupx|fixvx)\.com/[^/]+/status(es)?/([0-9]+) ]]; then
  mapfile -t media < <(
    curl -fsL --max-time 30 -A "$ua" "https://api.fxtwitter.com/status/${BASH_REMATCH[4]}" | jq -r '
      .tweet | (., .quote) | objects | .media.all[]? | select(.type == "gif" or .type == "video")
      | ([.variants[]? | select(.content_type == "video/mp4")] | sort_by(.bitrate)) as $v
      | (($v | map(select(.bitrate <= 2500000)) | last) // ($v | first) | .url?) // .url'
  )
else
  meta=$(curl -fsL --max-time 60 --max-filesize $((50 << 20)) -A "$ua" -o "$work/page" -w '%{content_type}\n%{url_effective}' "$url" || true)
  type=${meta%%$'\n'*}
  final=${meta#*$'\n'}
  if [[ $type =~ ^(image/|video/) ]]; then
    files+=("$work/page")
  elif [[ $final =~ ^https?://([a-z0-9-]+\.)?giphy\.com/(gifs|stickers|embed)/([^/?#]*-)?([A-Za-z0-9]+)([/?#]|$) ]]; then
    if [ "${BASH_REMATCH[2]}" = stickers ]; then
      media+=("https://media.giphy.com/media/${BASH_REMATCH[4]}/giphy.gif")
    else
      media+=("https://media.giphy.com/media/${BASH_REMATCH[4]}/giphy.mp4")
    fi
  elif [ -s "$work/page" ]; then
    tags=$(grep -oE '<meta[^>]+>' "$work/page" || true)
    for name in 'og:video:secure_url' 'og:video:url' 'og:video' 'twitter:player:stream' 'og:image'; do
      found=$(grep -E "(property|name)=\"$name\"" <<<"$tags" | grep -oE 'content="[^"]+"' | head -1 || true)
      found=${found#content=\"}
      found=${found%\"}
      found=${found//&amp;/&}
      if [[ $found =~ \.(mp4|webm|mov|gif)([?#]|$) ]]; then
        media+=("$found")
        break
      fi
    done
  fi
fi

for i in "${!media[@]}"; do
  ((i < 8)) || break
  if get "${media[i]}" "$work/m$i"; then
    files+=("$work/m$i")
  fi
done

if ((${#files[@]} == 0)); then
  mapfile -t files < <(
    yt-dlp -q --no-warnings --no-progress --no-simulate --print after_move:filepath \
      -f 'bv*[height<=720]+ba/b[height<=720]/bv*[height<=720]/bv*+ba/b/bv*' --max-filesize 50M --playlist-items 1:8 \
      -o "$work/y%(autonumber)s.%(ext)s" "$url" 2>/dev/null
  )
fi

((${#files[@]} > 0)) || fail "no GIF or video found at that link"

send "status converting ${#files[@]}"
for i in "${!files[@]}"; do
  [ -s "${files[i]}" ] && convert "${files[i]}" "$i" &
done
