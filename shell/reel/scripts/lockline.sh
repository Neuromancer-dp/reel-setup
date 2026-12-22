#!/bin/sh
# The date on the lock screen, in Japanese when anime mode is on
if jq -e '.anime and (.animeText != false)' "$HOME/.local/state/reel/settings.json" >/dev/null 2>&1; then
    set -- 日 月 火 水 木 金 土; shift "$(date +%w)"
    echo "$(date '+%-m月%-d日') $1曜日"
else date '+%A, %-d %B'; fi
