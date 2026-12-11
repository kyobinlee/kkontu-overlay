#!/bin/bash
# 꼰투 — 맥북 OBS 송출을 1080p60 으로 맞춘다. OBS 를 끄고 실행한다 (회선을 재느라 20~40초 걸린다).
#   stream_setup.command               회선을 재서 비트레이트를 정한다 (방송 장소에서 다시 돌리면 그 회선에 맞춘다)
#   stream_setup.command --bitrate 9000  비트레이트를 직접 정한다
# 스트림 키는 건드리지 않는다.
HERE="$(cd "$(dirname "$0")" && pwd)"
KBPS=0
[ "$1" = "--bitrate" ] && KBPS="$2"
if pgrep -xi obs >/dev/null 2>&1; then
  echo "실패: OBS 가 켜져 있습니다. OBS 를 끄고 다시 실행하세요 (OBS 가 꺼질 때 설정을 덮어씁니다)."
  exit 1
fi
ARCH="$(uname -m)"
MACV="$(sw_vers -productVersion | cut -d. -f1)"
echo "맥: $(sysctl -n machdep.cpu.brand_string 2>/dev/null) · $ARCH · macOS $(sw_vers -productVersion) · 메모리 $(( $(sysctl -n hw.memsize) / 1073741824 ))GB"
OUT="$(osascript -l JavaScript "$HERE/setup_stream.js" "$ARCH" "$MACV" "$KBPS")"
echo "$OUT"
case "$OUT" in 실패*) exit 1 ;; esac
