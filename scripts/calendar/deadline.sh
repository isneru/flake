ISEP="$HOME/notes/isep"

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
add)
  course=${2:-} title=${3:-}
  [ -n "$course" ] && [ -d "$ISEP/$course" ] && [ -n "$title" ] || exit 1
  when=$(due "${4:-}") || exit 2
  slug=$(printf '%s' "$title" | tr -s '/[:space:]' '-' | sed 's/^-//; s/-$//' | tr '[:upper:]' '[:lower:]')
  file="$ISEP/$course/deadlines/$slug/index.md"
  mkdir -p "${file%/*}"
  line=9
  if [ "${5:-}" = presentation ]; then
    line=10
    [ -e "$file" ] || printf -- '---\nkind: presentation\ndue: %s\nfor: %s\n---\n# %s\n\n## Preparar\n\n- [ ] \n\n## Ordem\n\n## Perguntas prováveis\n' "$when" "${6:-}" "$title" >"$file"
  elif [ "${5:-}" = test ] || [ "${5:-}" = exam ]; then
    line=11
    [ -e "$file" ] || printf -- '---\nkind: %s\ndue: %s\n---\n# %s\n\n## Matéria\n\n## Estudar\n\n- [ ] \n' "$5" "$when" "$title" >"$file"
  else
    [ -e "$file" ] || printf -- '---\nkind: delivery\ndue: %s\n---\n# %s\n\n## Entregar\n\n- [ ] \n\n## Enunciado\n\n## Repo\n\n## Grupo\n' "$when" "$title" >"$file"
  fi
  exec kitty --directory "$ISEP/$course" -e nvim +"$line" "$file"
  ;;
open) exec kitty --directory "${2%/deadlines/*}" -e nvim "$2" ;;
*)
  echo "usage: deadline add <course> <title> <due> [delivery | presentation <for> | test | exam] | open <file>" >&2
  exit 1
  ;;
esac
