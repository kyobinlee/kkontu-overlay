# 꼰투 오버레이 — 맥북

화면과 패널은 웹 주소에서 받는다. 맥북에는 OBS 에 주소 두 개를 넣는 일과, (쓸 때만) Lua 스크립트 두 개가 있으면 된다.
이 폴더는 `git clone` 으로 한 번 받고, 그 뒤로는 `git pull` 로 새로 받는다.

## 처음 한 번

터미널(Spotlight 에서 「터미널」)을 열고 아래 두 줄을 차례로 넣는다. OBS 는 꺼 둔다.

```bash
git clone https://github.com/kyobinlee/kkontu-overlay.git ~/kkontu-overlay
bash ~/kkontu-overlay/mac/install.command
```

- `git` 이 없다는 창이 뜨면 「설치」를 누르고, 끝난 뒤 첫 줄을 다시 넣는다 (애플 명령어 도구, 몇 분 걸린다).
- 장면 목록이 뜨면 오버레이를 넣을 장면을 고른다 (여러 개는 ⌘ 를 누른 채).
- OBS 를 켜고 메뉴 독 > 「꼰투 패널」 체크.
- 패널 단추(광고 등)를 눌러 화면이 바뀌는지 본다. 안 바뀌면 아래 「웹소켓」 을 한다.

바꾸기 전 OBS 설정은 `~/Library/Application Support/obs-studio/basic/scenes_backup_kkontu_날짜` 에 백업된다.
이 자동 셋업은 맥에서 돌려 보지 못했다 (윈도우에서 논리만 시험). 안 되면 맨 아래 「손으로 넣기」.

## 업데이트

대회 자료와 화면은 웹에서 받으므로 **OBS 에서 독과 「꼰투 오버레이」 소스를 새로고침**하면 끝이다. 받을 것이 없다.

Lua 스크립트나 셋업 파일이 바뀌었을 때만:

```bash
cd ~/kkontu-overlay && git pull
```

또는 Finder 에서 `kkontu-overlay/mac/update.command` 를 두 번 누른다. 그 뒤 OBS 도구 > 스크립트에서 새로고침(↻).

## 웹소켓 (리플레이·단축키·스트림덱을 쓸 때, 또는 패널 단추가 안 먹을 때)

도구 > WebSocket 서버 설정 > 「서버 사용」, 「연결 정보 표시」에서 비밀번호 복사 → 패널 맨 아래 「OBS 웹소켓 연결」에 붙여 넣고 「연결」. 주소는 `ws://127.0.0.1:4455` 그대로. 한 번 넣으면 기억한다.

## 스크립트 (키보드·스트림덱·리플레이를 쓸 때만)

도구 > 스크립트 > + 로 두 파일을 넣는다. 한 번 넣으면 `git pull` 로 내용만 바뀐다.

- `~/kkontu-overlay/scripts/kkontu_keys.lua` — 단축키. 「UI 방식」을 HTML 로.
- `~/kkontu-overlay/scripts/kkontu_replay.lua` — 리플레이. **「리플레이 폴더」를 맥의 폴더로 다시 고른다** (기본값은 윈도우 경로다). Source Record 플러그인(맥용)과 미디어 소스 「하이라이트」가 있어야 한다.

## 인터넷이 없는 곳

받아 둔 폴더에 화면 파일이 다 들어 있다. OBS 를 끄고:

```bash
cd ~/kkontu-overlay && git pull        # 인터넷이 될 때 미리 한 번
bash ~/kkontu-overlay/mac/install_offline.command
```

이 방식은 **웹소켓 연결이 꼭 필요하다**. 다시 웹 주소 방식으로 돌아가려면 `install.command`.

## 손으로 넣기

1. 소스 + > 브라우저 > 이름 「꼰투 오버레이」, URL `https://kyobinlee.github.io/kkontu-overlay/overlay.html`, 너비 1920 · 높이 1080, 「OBS를 통해 오디오 조절」 체크. 소스 목록 맨 위로. 다른 장면에는 복사 > 「붙여넣기 (참조)」.
2. 독 > 사용자 지정 브라우저 독 > 이름 「꼰투 패널」, URL `https://kyobinlee.github.io/kkontu-overlay/panel.html`

## 윈도우와 다른 점

- **영문·숫자 글꼴**이 조금 다르다 (윈도우 Bahnschrift 대신 맥의 DIN Alternate). 한글은 같다.
- **단축키**: 맥은 F1~F12 가 밝기·음량 키라, 설정 > 키보드에서 「F1, F2 등을 표준 기능 키로 사용」을 켜거나 스트림덱으로 누른다.
- 리플레이 스크립트의 저장 키 대신 누르기(Ctrl+H)는 맥에서 확인하지 못했다.
