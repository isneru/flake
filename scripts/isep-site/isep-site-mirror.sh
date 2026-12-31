work=${CACHE_DIRECTORY:?}
limit=26214400

cd "$NOTES"
served=()
for d in */; do served+=("${d%/}"); done

walk() { find -L "${served[@]}" \( -name '.*' -o -name node_modules \) -prune -o "$@"; }

filters=()
for d in "${served[@]}"; do filters+=(--include="/$d/"); done
mkdir -p "$work/files"
rsync -rLt --delete --delete-excluded --max-size="$limit" \
  --exclude='.*' --exclude=node_modules "${filters[@]}" --exclude='/*' ./ "$work/files/"

pages=$work/pages
rm -rf "$pages"
mkdir -p "$pages/_page" "$pages/_site/lib" "$pages/_site/fonts"

while IFS= read -r -d '' f; do
  rm -f "$work/files/$f"
  mkdir -p "$pages/_big/$(dirname "$f")"
  echo >"$pages/_big/$f"
done < <(walk -type f -size +"$limit"c -print0)

get() {
  local url
  url=$(jq -rn --arg p "$1" '$p | split("/") | map(@uri) | join("/")')
  mkdir -p "$pages/_page/$1"
  [[ -n $1 && -d $1 ]] && url+=/
  curl -fsS --path-as-is -o "$pages/_page/$1/index.html" "http://127.0.0.1:$PORT/$url"
}

get ""
while IFS= read -r -d '' p; do get "$p"; done < <(walk \( -type d -o -type f -name '*.md' ! -path '*/*/index.md' \) -print0)

status=$(curl -sS -o "$pages/_missing.html" -w '%{http_code}' "http://127.0.0.1:$PORT/_offline")
[[ $status == 404 ]] || {
  echo "expected 404 for the missing page, got $status" >&2
  exit 1
}

cp -r --no-preserve=mode "$SITE"/. "$pages/_site/"
cp -r --no-preserve=mode "$LIBS"/. "$pages/_site/lib/"
cp -r --no-preserve=mode "$FONTS"/. "$pages/_site/fonts/"
cp --no-preserve=mode "$THEME" "$pages/_site/theme.css"
[[ -f ${THEME%/*}/favicon.svg ]] && cp --no-preserve=mode "${THEME%/*}/favicon.svg" "$pages/_site/favicon.svg"
mkdir -p "$pages/_site/render"
if [[ -d $RENDERED ]]; then
  find "$RENDERED" -maxdepth 1 -name '*.svg' -exec cp --no-preserve=mode -t "$pages/_site/render/" {} +
fi

rm -rf "$work/assets"
cp -al "$work/files" "$work/assets"
cp -a "$pages"/. "$work/assets/"

sum=$({
  echo "$CONFIG"
  cd "$work/assets" && find . -type f -print0 | sort -z | xargs -0 sha256sum
} | sha256sum)
if [[ -f $work/deployed && $(<"$work/deployed") == "$sum" ]]; then
  echo "unchanged since the last upload"
  exit 0
fi

export HOME=$work XDG_CONFIG_HOME=$work/config WRANGLER_SEND_METRICS=false
CLOUDFLARE_API_TOKEN=$(<"$CREDENTIALS_DIRECTORY/token")
export CLOUDFLARE_API_TOKEN
install -m 644 "$CONFIG" "$work/wrangler.json"
cd "$work"
wrangler deploy --config "$work/wrangler.json"
echo "$sum" >"$work/deployed"
