#!/usr/bin/env bash
kind=$1 src=$2 out=$3 color=$4 factor=${5:-1}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ink=${color:-#e4e4e4} light=0
if [[ $ink =~ ^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$ ]] &&
  ((0x${BASH_REMATCH[1]} * 299 + 0x${BASH_REMATCH[2]} * 587 + 0x${BASH_REMATCH[3]} * 114 < 128000)); then
  light=1
fi

case $kind in
math)
  body=$(LC_ALL=C sed -E \
    -e 's/(^|[^\\A-Za-z])([A-Za-z]*(\xC3[\x80-\xBF][A-Za-z]*)+)/\1\\text{\2}/g' \
    -e 's/\\(begin|end)\{(align|alignat|flalign|split)\*?\}/\\\1{aligned}/g' \
    -e 's/\\(begin|end)\{(gather|multline)\*?\}/\\\1{gathered}/g' \
    -e 's/\\(begin|end)\{equation\*?\}//g' \
    -e 's/\\tag\*\{([^}]*)\}/\\qquad\\text{\1}/g' \
    -e 's/\\tag\{([^}]*)\}/\\qquad\\text{(\1)}/g' "$src")
  # shellcheck disable=SC1003
  if [[ $body == *'\\'* && $body != *'\begin'* ]]; then
    body="\\begin{gathered}$body\\end{gathered}"
  fi
  cat >"$tmp/m.tex" <<TEX
\\documentclass{article}\\usepackage{amsmath,amssymb,mathtools,bm,cancel,mathrsfs,pifont,xcolor}\\usepackage[only,llbracket,rrbracket]{stmaryrd}
\\begin{document}\\setbox0\\hbox{\$\\displaystyle $body\$}
\\pdfpagewidth=\\dimexpr\\wd0+2pt\\relax \\pdfpageheight=\\dimexpr\\ht0+\\dp0+2pt\\relax
\\pdfhorigin=1pt \\pdfvorigin=1pt \\shipout\\vbox{\\box0}\\end{document}
TEX
  if ! pdflatex -interaction=nonstopmode -halt-on-error -output-directory "$tmp" "$tmp/m.tex" >"$tmp/log" 2>&1; then
    grep -m1 -A1 '^!' "$tmp/log" >&2 || echo "pdflatex failed" >&2
    exit 1
  fi
  printf '#set page(width: auto, height: auto, margin: 0pt, fill: none)\n#image("m.pdf")\n' >"$tmp/w.typ"
  typst compile --ppi $((288 * factor)) "$tmp/w.typ" "$tmp/m.png" >&2
  magick "$tmp/m.png" -fill "$color" -colorize 100 "$out"
  ;;
plantuml)
  mode=-darkmode
  ((light)) && mode=
  plantuml -pipe -tpng ${mode:+"$mode"} -SbackgroundColor=transparent -Sdpi=$((96 * factor)) <"$src" >"$tmp/d.png" 2>"$tmp/err" || {
    head -3 "$tmp/err" >&2
    exit 1
  }
  mv "$tmp/d.png" "$out"
  ;;
mermaid)
  cat >"$tmp/c.json" <<JSON
{
  "themeVariables": {
    "xyChart": {
      "backgroundColor": "transparent",
      "titleColor": "$ink",
      "xAxisTitleColor": "$ink",
      "xAxisLabelColor": "$ink",
      "xAxisTickColor": "#808080",
      "xAxisLineColor": "#808080",
      "yAxisTitleColor": "$ink",
      "yAxisLabelColor": "$ink",
      "yAxisTickColor": "#808080",
      "yAxisLineColor": "#808080",
      "plotColorPalette": "#5fafff,#ffaf5f,#87d787,#d7afff,#ff5f87,#5fd7d7,#d7d75f,#af87ff"
    },
    "pie1": "#5fafff",
    "pie2": "#ffaf5f",
    "pie3": "#87d787",
    "pie4": "#d7afff",
    "pie5": "#ff5f87",
    "pie6": "#5fd7d7",
    "pie7": "#d7d75f",
    "pie8": "#af87ff",
    "pieStrokeColor": "#1c1c1c",
    "pieOuterStrokeColor": "#1c1c1c",
    "pieOpacity": "1",
    "pieSectionTextColor": "#1c1c1c",
    "pieTitleTextColor": "$ink",
    "pieLegendTextColor": "$ink"
  }
}
JSON
  theme=dark
  ((light)) && theme=neutral
  mmdc -q -i "$src" -o "$tmp/d.png" -t "$theme" -b transparent -s $((2 * factor)) -c "$tmp/c.json" >&2
  mv "$tmp/d.png" "$out"
  ;;
esac

magick identify -format '%w %h' "$out"
