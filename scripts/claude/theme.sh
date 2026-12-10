settings=$HOME/.claude/settings.json
current=$(cat "$settings" 2>/dev/null || echo '{}')
[ "$(jq -r '.theme // ""' <<<"$current")" = custom:system ] && exit 0
jq '.theme = "custom:system"' <<<"$current" >"$settings.tmp"
mv "$settings.tmp" "$settings"
