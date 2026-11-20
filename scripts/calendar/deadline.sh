ISEP="$HOME/notes/isep"

list() {
  local f meta due title course when state now
  now=$(date '+%Y-%m-%d %H:%M')
  for f in "$ISEP"/*/deadlines/*.md; do
    [ -f "$f" ] || continue
    meta=$(awk '
      /^---$/ && n < 2 { n++; next }
      n == 1 && /^due:/ { d = $0; sub(/^due:[ \t]*/, "", d); gsub(/["\047]/, "", d) }
      n == 2 && t == "" && /^#[ \t]/ { t = $0; sub(/^#[ \t]+/, "", t) }
      END { print d "\t" t }' "$f")
    due=${meta%%$'\t'*}
    title=${meta#*$'\t'}
    course=${f%/deadlines/*}
    course=${course##*/}
    state=""
    if [[ $due =~ ^([0-9]{2})/([0-9]{2})/([0-9]{4})\ ([0-9]{2}:[0-9]{2})$ ]] &&
      due="${BASH_REMATCH[3]}-${BASH_REMATCH[2]}-${BASH_REMATCH[1]} ${BASH_REMATCH[4]}" &&
      when=$(date -d "$due" '+%a %e %b  %H:%M' 2>/dev/null); then
      [[ $due < $now ]] && state=overdue
    else
      due="0000"
      when="?"
      state=unparsed
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$due" "$f" "$when" "${course^^}" "${title:-$(basename "$f" .md)}" "$state"
  done | sort | cut -f2-
}

due() {
  local text=$1 when=$1
  if [[ $text =~ ^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})(.*)$ ]]; then
    when="${BASH_REMATCH[3]}-${BASH_REMATCH[2]}-${BASH_REMATCH[1]}${BASH_REMATCH[4]}"
  elif [[ $text =~ ^([0-9]{1,2})/([0-9]{1,2})(.*)$ ]]; then
    when="${BASH_REMATCH[2]}/${BASH_REMATCH[1]}${BASH_REMATCH[3]}"
  fi
  [ -n "$text" ] && date -d "$when" '+%d/%m/%Y %H:%M' 2>/dev/null
}

case "${1:-}" in
list) list ;;
courses) find -L "$ISEP" -mindepth 1 -maxdepth 1 -type d ! -name '.*' ! -name archive -printf '%f\n' 2>/dev/null | sort ;;
due) due "${2:-}" ;;
add)
  course=${2:-} title=${3:-}
  [ -n "$course" ] && [ -d "$ISEP/$course" ] && [ -n "$title" ] || exit 1
  when=$(due "${4:-}") || exit 2
  slug=$(printf '%s' "$title" | tr -s '/[:space:]' '-' | sed 's/^-//; s/-$//')
  file="$ISEP/$course/deadlines/$slug.md"
  mkdir -p "${file%/*}"
  [ -e "$file" ] || printf -- '---\ndue: %s\n---\n# %s\n\n' "$when" "$title" >"$file"
  exec kitty --directory "$ISEP/$course" -e nvim + "$file"
  ;;
open) exec kitty --directory "${2%/deadlines/*}" -e nvim "$2" ;;
*)
  echo "usage: deadline list | courses | due <text> | add <course> <title> <due> | open <file>" >&2
  exit 1
  ;;
esac
