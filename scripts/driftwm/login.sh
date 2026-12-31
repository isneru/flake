rm -f "$XDG_RUNTIME_DIR/quickshell-lock" "$XDG_RUNTIME_DIR/quickshell-lock-shown"

session=$(loginctl show-user "$(id -u)" --property Display --value)
if [ "$(loginctl show-session "$session" --property Service --value)" = sddm ]; then
  echo unlocked >"$XDG_RUNTIME_DIR/quickshell-lock"
fi
