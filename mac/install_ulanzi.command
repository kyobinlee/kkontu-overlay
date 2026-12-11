#!/bin/bash
# 꼰투 — 울란지 D200 꼰투 플러그인 넣기 + OBS 웹소켓 켜기. OBS 를 끄고 실행한다.
#   울란지 프리셋(ulanzi/꼰투_생방송.ulanziDeckProfile)을 가져온 뒤에 한 번 더 돌리면 넓은 창 현황판 자리까지 잡힌다.
#   끝나면 울란지 스튜디오를 껐다 켠다 (플러그인을 다시 읽게).
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$(cd "$HERE/.." && pwd)"
if pgrep -xi obs >/dev/null 2>&1; then
  echo "실패: OBS 가 켜져 있습니다. OBS 를 끄고 다시 실행하세요 (OBS 가 꺼질 때 웹소켓 설정을 덮어씁니다)."
  exit 1
fi
xattr -dr com.apple.quarantine "$DIR" 2>/dev/null
OUT="$(osascript -l JavaScript "$HERE/setup_ulanzi.js" "$DIR")"
echo "$OUT"
case "$OUT" in 실패*) exit 1 ;; esac

# 울란지 스튜디오 다시 켜기
APP="$(ls -d /Applications/*[Uu]lanzi*.app 2>/dev/null | head -1)"
if [ -n "$APP" ]; then
  NAME="$(basename "$APP" .app)"
  osascript -e "quit app \"$NAME\"" >/dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -fi "$APP" >/dev/null 2>&1 || break; sleep 1; done
  open "$APP" && echo "울란지 스튜디오를 다시 켰습니다: $NAME"
else
  echo "(참고) /Applications 에서 울란지 스튜디오를 찾지 못했습니다. 직접 껐다 켜세요."
fi
