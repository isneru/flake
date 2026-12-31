#!/usr/bin/env bash
set -euo pipefail

steps=$(awk '
  /^## Installing on a new machine/ { on = 1; next }
  on && /^## / { exit }
  on && /^ *```sh/ { n++; grab = (n == 2 || n == 3); next }
  on && /^ *```/ { grab = 0; next }
  grab { sub(/^   /, ""); print }
' "$1")

[ -n "$steps" ] || {
  echo "no install steps found in $1" >&2
  exit 1
}

steps=${steps//<user>/alice}
steps=${steps//<host>/example}
steps=${steps//<full name>/Alice Example}
steps=${steps//git rm -r/rm -r}
steps=${steps//git mv/mv}
bash -euo pipefail -c "$steps"

for dir in scripts/*/; do
  name=$(basename "$dir")
  [ -d "modules/$name" ] || {
    echo "the README install steps delete modules/$name but leave $dir behind" >&2
    exit 1
  }
done

left=$(grep -rnE 'Diogo|hp-wmi' hosts || true)
if [ -n "$left" ]; then
  printf 'the README install steps leave this laptop or its owner behind:\n%s\n' "$left" >&2
  exit 1
fi

left=$(grep -rnwE --exclude-dir=installer 'victus|users\.neru|"neru"|/home/neru|neru@' flake.nix hosts modules scripts |
  grep -vF 'require("neru")' || true)
if [ -n "$left" ]; then
  printf 'the README install steps leave the old user or host behind:\n%s\n' "$left" >&2
  exit 1
fi
