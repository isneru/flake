#!/usr/bin/env bash
kind=$1 src=$2 out=$3 color=$4 factor=${5:-1}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ink=${color:-#e4e4e4} light=0
if [[ $ink =~ ^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$ ]] &&
  ((0x${BASH_REMATCH[1]} * 299 + 0x${BASH_REMATCH[2]} * 587 + 0x${BASH_REMATCH[3]} * 114 < 128000)); then
  light=1
fi
palette=${XDG_DATA_HOME:-$HOME/.local/share}/theme-engine/bare-colors.json
tone() {
  local value
  value=$(jq -r --arg k "$1" '.[$k] // empty' "$palette" 2>/dev/null || true)
  echo "${value:-$2}"
}
bg=$(tone bg '#1c1c1c') bgalt=$(tone bgAlt '#303030') border=$(tone border '#585858')
muted=$(tone fgMuted '#808080') accent=$(tone accent '#5fafff') font=$(tone sans 'sans-serif')
read -r pie1 pie2 pie3 pie4 pie5 pie6 pie7 pie8 < <(for k in blue:#5fafff yellow:#ffaf5f magenta:#d7afff red:#ff5f87 cyan:#5fd7d7 green:#87d787 brightYellow:#d7d75f brightMagenta:#af87ff; do tone "${k%%:*}" "${k#*:}"; done | paste -sd' ')
series="$pie1,$pie2,$pie3,$pie4,$pie5,$pie6,$pie7,$pie8"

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
typst)
  {
    printf '#set page(width: auto, height: auto, margin: 2pt, fill: none)\n#set text(fill: rgb("%s"), font: "%s", size: 10pt)\n' "$ink" "$font"
    cat "$src"
  } >"$tmp/t.typ"
  typst compile --root "$tmp" --ppi $((288 * factor)) "$tmp/t.typ" "$tmp/t.png" 2>"$tmp/err" || {
    head -5 "$tmp/err" >&2
    exit 1
  }
  mv "$tmp/t.png" "$out"
  ;;
sketch)
  inks="fg: rgb(\"$ink\"), muted: rgb(\"$muted\"), accent: rgb(\"$accent\")"
  for k in red:#ff5f87 green:#87d787 yellow:#ffaf5f blue:#5fafff magenta:#d7afff cyan:#5fd7d7; do
    inks+=", ${k%%:*}: rgb(\"$(tone "${k%%:*}" "${k#*:}")\")"
  done
  cp "$SKETCH" "$tmp/sketch.typ"
  cp "$src" "$tmp/source.txt"
  cat >"$tmp/t.typ" <<TYP
#import "sketch.typ": draw
#set page(width: auto, height: auto, margin: 2pt, fill: none)
#set text(font: "$font")
#draw(read("source.txt"), ($inks))
TYP
  typst compile --root "$tmp" --ppi $((288 * factor)) "$tmp/t.typ" "$tmp/t.png" 2>"$tmp/err" || {
    sed -E 's/^error: (panicked with: )?//' "$tmp/err" | head -5 >&2
    exit 1
  }
  mv "$tmp/t.png" "$out"
  ;;
plantuml)
  mode=-darkmode
  ((light)) && mode=
  plantuml -pipe -tpng ${mode:+"$mode"} -SbackgroundColor=transparent -Sdpi=$((192 * factor)) \
    -SdefaultFontName="$font" -SdefaultFontColor="$ink" -SdefaultFontSize=16 \
    -SArrowColor="$ink" -SBorderColor="$muted" -SLifeLineBorderColor="$muted" \
    -SParticipantBackgroundColor="$bgalt" -SActorBackgroundColor="$bgalt" -SDatabaseBackgroundColor="$bgalt" \
    -SQueueBackgroundColor="$bgalt" -SRectangleBackgroundColor="$bgalt" -SComponentBackgroundColor="$bgalt" \
    -SClassBackgroundColor="$bgalt" -SStateBackgroundColor="$bgalt" -SActivityBackgroundColor="$bgalt" \
    -SNoteBackgroundColor="$bgalt" -SNoteBorderColor="$accent" -SPackageBorderColor="$border" \
    -SSequenceGroupBorderColor="$border" -SSequenceGroupHeaderFontColor="$ink" \
    <"$src" >"$tmp/d.png" 2>"$tmp/err" || {
      head -3 "$tmp/err" >&2
      exit 1
    }
  mv "$tmp/d.png" "$out"
  ;;
mermaid)
  dark=true
  ((light)) && dark=false
  cat >"$tmp/c.json" <<JSON
{
  "theme": "base",
  "flowchart": { "useMaxWidth": false },
  "sequence": { "useMaxWidth": false },
  "class": { "useMaxWidth": false },
  "state": { "useMaxWidth": false },
  "er": { "useMaxWidth": false },
  "gantt": { "useMaxWidth": false },
  "journey": { "useMaxWidth": false },
  "timeline": { "useMaxWidth": false },
  "mindmap": { "useMaxWidth": false },
  "gitGraph": { "useMaxWidth": false },
  "requirement": { "useMaxWidth": false },
  "quadrantChart": { "useMaxWidth": false },
  "block": { "useMaxWidth": false },
  "architecture": { "useMaxWidth": false },
  "themeVariables": {
    "darkMode": $dark,
    "background": "$bg",
    "fontFamily": "$font, sans-serif",
    "fontSize": "16px",
    "primaryColor": "$bgalt",
    "primaryTextColor": "$ink",
    "primaryBorderColor": "$muted",
    "secondaryColor": "$bgalt",
    "tertiaryColor": "$bg",
    "mainBkg": "$bgalt",
    "nodeBorder": "$muted",
    "nodeTextColor": "$ink",
    "textColor": "$ink",
    "titleColor": "$ink",
    "lineColor": "$muted",
    "clusterBkg": "$bg",
    "clusterBorder": "$border",
    "edgeLabelBackground": "$bg",
    "noteBkgColor": "$bgalt",
    "noteTextColor": "$ink",
    "noteBorderColor": "$accent",
    "actorBkg": "$bgalt",
    "actorBorder": "$muted",
    "actorTextColor": "$ink",
    "actorLineColor": "$muted",
    "signalColor": "$ink",
    "signalTextColor": "$ink",
    "labelBoxBkgColor": "$bgalt",
    "labelBoxBorderColor": "$muted",
    "labelTextColor": "$ink",
    "loopTextColor": "$ink",
    "activationBkgColor": "$bgalt",
    "activationBorderColor": "$muted",
    "sequenceNumberColor": "$bg",
    "xyChart": {
      "backgroundColor": "transparent",
      "titleColor": "$ink",
      "xAxisTitleColor": "$ink",
      "xAxisLabelColor": "$ink",
      "xAxisTickColor": "$muted",
      "xAxisLineColor": "$muted",
      "yAxisTitleColor": "$ink",
      "yAxisLabelColor": "$ink",
      "yAxisTickColor": "$muted",
      "yAxisLineColor": "$muted",
      "plotColorPalette": "$series"
    },
    "pie1": "${pie1}",
    "pie2": "${pie2}",
    "pie3": "${pie3}",
    "pie4": "${pie4}",
    "pie5": "${pie5}",
    "pie6": "${pie6}",
    "pie7": "${pie7}",
    "pie8": "${pie8}",
    "pieStrokeColor": "$bg",
    "pieOuterStrokeColor": "$bg",
    "pieOpacity": "1",
    "pieSectionTextColor": "$bg",
    "pieTitleTextColor": "$ink",
    "pieLegendTextColor": "$ink"
  }
}
JSON
  mmdc -q -i "$src" -o "$tmp/d.png" -b transparent -s $((2 * factor)) -c "$tmp/c.json" >&2
  mv "$tmp/d.png" "$out"
  ;;
esac

magick "$out" -background "$bg" -flatten -bordercolor "$bg" -border 32 "${out%.png}.view.png"
magick identify -format '%w %h' "$out"
