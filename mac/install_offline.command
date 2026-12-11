#!/bin/bash
# 인터넷이 없는 곳에서: 받아 둔 폴더의 파일을 쓰게 넣는다. 되돌릴 때는 install.command.
HERE="$(cd "$(dirname "$0")" && pwd)"
bash "$HERE/install.command" --local "$@"
