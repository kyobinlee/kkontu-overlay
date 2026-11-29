#!/bin/bash
# 꼰투 오버레이 — 맥북 OBS 에 넣기 (웹 주소 방식). OBS 를 끄고 실행한다.
#   인수로 local 을 주면 받아 둔 폴더의 파일을 쓰게 넣는다 (인터넷이 없는 곳).
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$(cd "$HERE/.." && pwd)"
if pgrep -xi obs >/dev/null 2>&1; then
  osascript -e 'display dialog "OBS 가 켜져 있습니다. OBS 를 끄고 다시 실행하세요." buttons {"확인"} default button 1 with title "꼰투 오버레이 셋업"'
  exit 1
fi
xattr -dr com.apple.quarantine "$DIR" 2>/dev/null
osascript -l JavaScript "$HERE/setup_mac.js" "$DIR" "${1:-web}"
