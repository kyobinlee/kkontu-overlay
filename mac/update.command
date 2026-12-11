#!/bin/bash
# 꼰투 오버레이 업데이트 — 새 Lua 스크립트·울란지 플러그인·셋업 파일을 받는다 (git pull).
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE/.." || exit 1
OLD="$(git rev-parse HEAD)"
git pull --ff-only || exit 1
CHANGED="$(git diff --name-only "$OLD" HEAD)"
echo ""
echo "업데이트 끝. OBS 에서 독과 「꼰투 오버레이」 소스를 새로고침하세요."
echo "$CHANGED" | grep -q '^scripts/' && echo "- Lua 스크립트가 바뀌었습니다: OBS 도구 > 스크립트에서 새로고침(↻)."
echo "$CHANGED" | grep -q '^ulanzi/' && echo "- 울란지 플러그인이 바뀌었습니다: OBS 를 끄고 mac/install_ulanzi.command 를 다시 돌리세요."
echo "$CHANGED" | grep -q '^mac/setup_stream' && echo "- 송출 설정 파일이 바뀌었습니다: 필요하면 OBS 를 끄고 mac/stream_setup.command."
[ -t 0 ] && { echo ""; read -n 1 -s -r -p "아무 키나 누르면 닫힙니다."; }
exit 0
