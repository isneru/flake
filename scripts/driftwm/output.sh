if [ "${XDG_CURRENT_DESKTOP:-}" = driftwm ]; then
  driftwm msg --json state |
    jq -r 'first(.Ok.State.outputs[] | select(.active)) | "\(.name) \(.size[0]) \(.size[1])"'
else
  hyprctl monitors -j | jq -r 'first(.[] | select(.focused)) | "\(.name) \(.width) \(.height)"'
fi
