for _ in $(seq 100); do
  [ -e "$XDG_RUNTIME_DIR/quickshell-lock-shown" ] && break
  grep -qs unlocked "$XDG_RUNTIME_DIR/quickshell-lock" && break
  sleep 0.1
done

awww-daemon &
vesktop &
wait
