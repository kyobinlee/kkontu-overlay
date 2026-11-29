#!/bin/bash
# 꼰투 오버레이 업데이트 — 새 Lua 스크립트와 화면 파일을 받는다 (git pull).
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE/.." || exit 1
git pull --ff-only && echo "" && echo "업데이트 끝. OBS 를 켜 둔 상태면 독과 「꼰투 오버레이」 소스를 새로고침하고, 스크립트는 도구 > 스크립트에서 새로고침(↻) 하세요."
echo ""; read -n 1 -s -r -p "아무 키나 누르면 닫힙니다."
