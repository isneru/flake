if [ ! -t 1 ]; then
  exec eza "$@"
fi
layout=--grid
for arg in "$@"; do
  case $arg in
  --) break ;;
  --long | --oneline | --grid | --tree) layout= ;;
  --*) ;;
  -*[l1GT]*) layout= ;;
  esac
done
eza --color=always --icons=always --width "${COLUMNS:-$(tput cols)}" ${layout:+"$layout"} "$@" | perl -CSD -pe '
  BEGIN {
    %dir = map { chr(hex) => 1 } qw(e5fa e5fb e5fc e5fd e5ff ebe5 f01f0 f024c f024d f024f f069d f08ac f08de f0c82 f0fce f108 f10b5 f115 f1359 f179e f19fc f1f8);
    %both = map { chr(hex) => 1 } qw(e67a e777 f03d);
  }
  s{((?:\e\[[0-9;]*m)?)([\x{E000}-\x{F8FF}\x{F0000}-\x{FFFFD}])(?=(?:\e\[[0-9;]*m)?\x20)}{
    $1 . (($dir{$2} || ($both{$2} && $1 =~ /\[(?:1;)?34m/)) ? "\x{1000D7}" : "\x{1000C0}")
  }ge'
exit "${PIPESTATUS[0]}"
