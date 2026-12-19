# 꼰투 생방송 — 맥북

방송 화면과 패널은 웹 주소에서 받는다. 맥북에는 OBS 설정·Lua 스크립트 두 개·울란지 D200 플러그인·송출 설정이 있으면 된다.
이 폴더는 `git clone` 으로 한 번 받고, 그 뒤로는 `git pull` 로 새로 받는다.

## AI 에이전트로 셋업 (권장)

터미널(Spotlight 에서 「터미널」)에서 받은 뒤, 쓰는 AI 에이전트(Claude Code·Codex 등)를 그 폴더에서 켜고 「셋업해 줘」라고 한다.

```bash
git clone https://github.com/kyobinlee/kkontu-overlay.git ~/kkontu-overlay
cd ~/kkontu-overlay
```

에이전트는 저장소 맨 위의 `AGENTS.md`(작업서)대로 한다: 오버레이·패널·스크립트 → 울란지 D200 + OBS 웹소켓 → 1080p60 송출 설정 → 확인.
사람이 할 일은 중간에 에이전트가 부탁한다: 프로그램 설치, macOS 권한 「허용」, 울란지 프리셋 가져오기, 패널에 비밀번호 붙여 넣기, **스트림 키 넣기**.

- `git` 이 없다는 창이 뜨면 「설치」를 누르고, 끝난 뒤 첫 줄을 다시 넣는다 (애플 명령어 도구, 몇 분 걸린다).

## 직접 셋업 (에이전트 없이)

OBS 를 끄고 차례로:

```bash
bash ~/kkontu-overlay/mac/install.command          # 장면 고르는 창 → 오버레이·패널 독·Lua 스크립트 두 개
bash ~/kkontu-overlay/mac/install_ulanzi.command   # OBS 웹소켓 켜기 + 울란지 D200 꼰투 플러그인
bash ~/kkontu-overlay/mac/stream_setup.command     # 1080p60 송출 설정 (회선 재기 20~40초)
```

- 울란지 스튜디오: 「+」 > 「로컬 프리셋 가져오기」 > `ulanzi/꼰투_생방송.ulanziDeckProfile` → 그 뒤 `install_ulanzi.command` 를 한 번 더 (넓은 창 현황판 자리).
- OBS 를 켜고 독 > 「꼰투 패널」 체크 → 패널 맨 아래 「OBS 웹소켓 연결」에 ⌘V(비밀번호가 클립보드에 들어 있다) → 연결.
- OBS 설정 > 방송 > 스트림 키에 유튜브 **고정 스트림 키**. 키를 바꿀 일이 없게 하고, 방송 제목·예약은 채널 운영자가 유튜브 스튜디오에서 정한다 (`AGENTS.md` 「스트림 키」).
- 자세한 순서·확인 방법은 `AGENTS.md` 와 같다.

바꾸기 전 OBS 설정은 `~/Library/Application Support/obs-studio/basic/scenes_backup_kkontu_날짜`(장면)·`basic/profiles/<이름>_backup_kkontu_날짜`(송출 설정)에 백업된다.
이 자동 셋업은 맥에서 돌려 보지 못했다 (윈도우에서 논리만 시험). 안 되면 아래 「손으로 넣기」.

## 업데이트

대회 자료와 화면은 웹에서 받으므로 **OBS 에서 독과 「꼰투 오버레이」 소스를 새로고침**하면 끝이다. 받을 것이 없다.
Lua 스크립트·울란지 플러그인·셋업 파일이 바뀌었을 때만 `mac/update.command` (두 번 누르거나 `bash`). 무엇을 다시 해야 하는지 알려 준다.

## 인터넷이 없는 곳

받아 둔 폴더에 화면 파일이 다 들어 있다. OBS 를 끄고:

```bash
cd ~/kkontu-overlay && git pull        # 인터넷이 될 때 미리 한 번
bash ~/kkontu-overlay/mac/install_offline.command
```

이 방식은 **웹소켓 연결이 꼭 필요하다**. 다시 웹 주소 방식으로 돌아가려면 `install.command`.

## 손으로 넣기 (자동 셋업이 안 될 때)

1. 소스 + > 브라우저 > 이름 「꼰투 오버레이」, URL `https://kyobinlee.github.io/kkontu-overlay/overlay.html`, 너비 1920 · 높이 1080, 「OBS를 통해 오디오 조절」 체크. 소스 목록 맨 위로. 다른 장면에는 복사 > 「붙여넣기 (참조)」.
2. 독 > 사용자 지정 브라우저 독 > 이름 「꼰투 패널」, URL `https://kyobinlee.github.io/kkontu-overlay/panel.html`
3. 도구 > WebSocket 서버 설정 > 「서버 사용」, 「연결 정보 표시」에서 비밀번호 복사 → 패널 맨 아래 「OBS 웹소켓 연결」에 붙여 넣고 「연결」. 주소는 `ws://127.0.0.1:4455` 그대로.
4. 도구 > 스크립트 > + 로 `scripts/kkontu_keys.lua`(「UI 방식」 HTML)·`scripts/kkontu_replay.lua`(「리플레이 폴더」를 맥의 폴더로).
5. 울란지: `ulanzi/com.ulanzi.kkontu.ulanziPlugin` 폴더를 `~/Library/Application Support/Ulanzi/UlanziDeck/Plugins/` 로 복사, 그 안 `plugin/config.example.js` 를 `config.js` 로 복사해 비밀번호를 적고, 울란지 스튜디오를 껐다 켠 뒤 프리셋을 가져온다.
6. 설정 > 출력: 고급, 인코더 「Apple VT H264 하드웨어」, CBR, 비트레이트 9000(회선 업로드의 60% 이하), 키프레임 2초 / 설정 > 비디오: 1920×1080, 60.

## 윈도우와 다른 점

- **영문·숫자 글꼴**이 조금 다르다 (윈도우 Bahnschrift 대신 맥의 DIN Alternate). 한글은 같다.
- **단축키**: 맥은 F1~F12 가 밝기·음량 키라, 설정 > 키보드에서 「F1, F2 등을 표준 기능 키로 사용」을 켜거나 스트림덱으로 누른다.
  조합의 Ctrl 은 맥에서도 **control(⌃)** 이고, Alt 는 **option(⌥)** 이다 (⌘ 아님).
- **권한**: OBS 가 앞에 없을 때도 단축키·스트림덱 키가 먹으려면 시스템 설정 > 개인정보 보호 및 보안 > **손쉬운 사용**과 **입력 모니터링**에서 OBS 를 켠다. 켠 뒤 OBS 를 다시 켠다.
- **리플레이 저장 키**: Source Record 저장 키는 윈도우처럼 **control+H** 로 둔다. **⌘H 는 맥에서 OBS 창을 숨기는 키**라 쓰지 않는다.
  스크립트의 「Source Record 저장 키」 칸에는 `Ctrl+H` 그대로 (⌘ 를 꼭 써야 하면 `Cmd+H` 처럼 적는다). 대신 누르기는 맥에서 아직 확인하지 못했다.
- **리플레이 소리 소스**: 목록에 맥의 오디오 입력·캡처 장치도 나온다 (2026-12-11 추가).
- **리플레이 소스·대기화면 카메라**: 소스 이름이 윈도우와 다르니, 패널 「OBS 웹소켓 연결」 아래 「이 PC의 OBS 소스 고르기」에서 리플레이 미디어 소스와 대기화면 뒤 카메라를 한 번 고른다 (그 맥에 기억된다).
- **하이라이트 묶음(VLC 소스)**: 맥에는 VLC 앱(`/Applications/VLC.app`)이 깔려 있어야 OBS 에 VLC 소스가 생긴다.
- **Source Record**: 맥용(.pkg) 플러그인을 따로 깐다.
- **스트림덱(울란지 D200)**: 키 13개가 전부 꼰투 플러그인 동작이라(단축키가 아님) 맥에서도 같다. 플러그인 폴더만 맥 위치(`~/Library/Application Support/Ulanzi/UlanziDeck/Plugins/`)로 간다.
