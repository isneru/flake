notes="$HOME/notes"
groups=()
list="${XDG_CONFIG_HOME:-$HOME/.config}/bare/notebooks"
[ -f "$list" ] && mapfile -t groups <"$list"
slug() { printf '%s' "$1" | LC_ALL=C.UTF-8 iconv -f UTF-8 -t ASCII//TRANSLIT | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//; s/-$//'; }
dirs() { find -L "$1" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' 2>/dev/null | sort || true; }
grouped() {
  local g
  for g in "${groups[@]}"; do
    dirs "$notes/$g" | grep -vx archive || true
  done
}

books() {
  local courses others
  courses=$(grouped)
  others=$(dirs "$notes" | grep -vxF -f <(printf '%s\n' "${groups[@]}" "$courses") || true)
  printf '%s\n%s\n' "$courses" "$others" | sed '/^$/d'
}

if [ "${1:-}" = --books ]; then
  books
  exit 0
fi
listing=""
if [ "${1:-}" = --topics ]; then
  listing=1
  shift
fi

home=""
dated=""
book=${1:-}
topic=${2:-}
if [ "${book#/}" != "$book" ]; then
  home=$book
  book=${book##*/}
elif [ -z "$book" ]; then
  echo "usage: note --books | --topics <book> | <book> <topic>" >&2
  exit 1
fi
book=$(slug "$book")
[ -n "$book" ] || exit 0

if [ -z "$home" ]; then
  for g in "${groups[@]}"; do
    [ -d "$notes/$g/$book" ] && home="$notes/$g/$book" && break
  done
fi
if [ -n "$home" ]; then
  root="$home/notes"
  dated=1
else
  home="$notes/$book"
  root="$home"
fi

existing=$(find -L "$root" -type f -name '*.md' ! -path '*/.*' -printf '%T@\t%P\n' 2>/dev/null | sort -rn | cut -f2 | sed 's#/index\.md$##; s/\.md$//' || true)
if [ -n "$listing" ]; then
  printf '%s\n' "$existing" | sed '/^$/d'
  exit 0
fi
if [ -z "$topic" ]; then
  printf '%s\n' "$existing" | sed '/^$/d'
  exit 0
fi
for f in "$root/$topic/index.md" "$root/$topic.md"; do
  [ -f "$f" ] && exec kitty --directory "$home" -e nvim + "$f"
done
name=$(slug "$topic")
[ -n "$name" ] || exit 0

dir="$root/$name"
file="$dir/index.md"
mkdir -p "$dir"
if [ ! -e "$file" ]; then
  printf '# %s\n\n' "$(printf '%s' "$topic" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')" >"$file"
  if [ -n "$dated" ]; then
    months=(janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro)
    printf '_Notas de %s de %s de %s._\n\n' "$(date +%-d)" "${months[$(($(date +%-m) - 1))]}" "$(date +%Y)" >>"$file"
  fi
fi

exec kitty --directory "$home" -e nvim + "$file"
