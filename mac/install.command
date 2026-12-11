#!/bin/bash
# 꼰투 오버레이 — 맥북 OBS 에 넣기. OBS 를 끄고 실행한다.
#   사람: 두 번 누르면 장면을 고르는 창이 뜬다.
#   에이전트:  install.command --list                 장면 이름만 보기
#              install.command --scenes ALL --quiet   전부 넣기 (창 없이 결과를 글로)
#              install.command --scenes "장면1|장면2" --quiet
#   --local 을 붙이면 받아 둔 폴더의 파일을 쓰게 넣는다 (인터넷이 없는 곳).
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$(cd "$HERE/.." && pwd)"
MODE=web; SCENES=""; QUIET=""
while [ $# -gt 0 ]; do
  case "$1" in
    local|--local) MODE=local ;;
    --list) MODE=list ;;
    --scenes) SCENES="$2"; shift ;;
    --quiet) QUIET=quiet ;;
  esac
  shift
done
if [ "$MODE" != list ] && pgrep -xi obs >/dev/null 2>&1; then
  if [ -n "$QUIET" ]; then echo "실패: OBS 가 켜져 있습니다. OBS 를 끄고 다시 실행하세요."; exit 1; fi
  osascript -e 'display dialog "OBS 가 켜져 있습니다. OBS 를 끄고 다시 실행하세요." buttons {"확인"} default button 1 with title "꼰투 오버레이 셋업"'
  exit 1
fi
xattr -dr com.apple.quarantine "$DIR" 2>/dev/null
OUT="$(osascript -l JavaScript "$HERE/setup_mac.js" "$DIR" "$MODE" "$SCENES" "$QUIET")"
echo "$OUT"
case "$OUT" in 실패*) exit 1 ;; esac
