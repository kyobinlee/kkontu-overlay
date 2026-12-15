# 꼰투 생방송 맥북 셋업 — AI 에이전트용 작업서

이 저장소를 받은 맥북에서 **꼰투TV 복싱 생방송**을 할 수 있게 만드는 것이 일이다.
사람(맥북 주인)이 이 저장소를 주고 「셋업해 줘」라고 하면 이 문서대로 한다. 사람에게는 한국어로, 짧게 말한다.

끝나면 이렇게 되어 있어야 한다.

- OBS 장면에 방송 화면 「꼰투 오버레이」(브라우저 소스, 웹 주소)가 맨 위에 있고, 독 「꼰투 패널」이 등록돼 있다
- OBS 웹소켓이 켜져 있고(포트 4455, 비밀번호 사용) 꼰투 패널이 그 웹소켓에 연결돼 있다
- 단축키·리플레이 Lua 스크립트 두 개가 OBS 에 등록돼 있다
- 울란지 D200 에 「꼰투 생방송」 프리셋이 들어가 있고, 키 13개가 꼰투 플러그인 그림으로 보이며 누르면 방송 화면이 바뀐다
- 송출이 1920×1080 60fps, 애플 하드웨어 H.264, 회선에 맞춘 비트레이트로 맞춰져 있다
- 스트림 키는 **사람이** 넣었다

## 하지 말 것

- 이 저장소에 커밋·푸시하지 않는다. `overlay.html`·`panel.html`·`data/`·`ads/`·`scripts/`·`ulanzi/` 를 고치지 않는다 (방송 화면은 윈도우 PC 에서 관리한다). 고칠 것이 보이면 사람에게 알리기만 한다.
- **스트림 키**를 묻거나, 받아 적거나, 파일·로그·대화에 남기지 않는다. 사람이 OBS 설정 창에 직접 넣는다.
- OBS 웹소켓 비밀번호를 대화나 로그에 찍지 않는다. 스크립트가 클립보드에 넣어 주니 사람에게 붙여 넣으라고만 한다.
- 시스템 설정의 개인정보 보호 권한(손쉬운 사용·입력 모니터링·화면 기록·카메라·마이크) 창은 사람이 누른다. 대신 누르지 않는다.
- OBS 가 켜져 있을 때 `mac/*.command` 를 돌리지 않는다 (OBS 가 꺼질 때 설정을 덮어써서 바꾼 것이 사라진다). 스크립트가 켜져 있으면 「실패」로 멈춘다.
- 사람이 쓰던 장면·소스를 지우거나 옮기지 않는다. 스크립트는 바꾸기 전에 백업을 만든다 (`~/Library/Application Support/obs-studio/basic/scenes_backup_kkontu_*`, 프로필 폴더 `*_backup_kkontu_*`).

## 0. 확인 (바꾸는 것 없음)

```bash
uname -m; sw_vers -productVersion; sysctl -n machdep.cpu.brand_string
ls -d /Applications/OBS.app && defaults read /Applications/OBS.app/Contents/Info CFBundleShortVersionString
ls -d /Applications/*[Uu]lanzi*.app
ls ~/Library/Application\ Support/obs-studio/basic/scenes ~/Library/Application\ Support/Ulanzi/UlanziDeck 2>&1 | head
```

- OBS 가 없으면: 사람에게 https://obsproject.com 에서 맥용(애플 칩이면 Apple Silicon)을 깔아 달라고 한다. OBS 30 이상이어야 한다.
- 울란지 스튜디오가 없으면: https://www.ulanzi.com/pages/downloads 에서 「Ulanzi Studio」 맥용을 깔아 달라고 한다.
- 설정 폴더가 없으면 프로그램을 한 번도 안 켠 것이다. 사람에게 OBS 를 켰다가(첫 「자동 구성 마법사」는 취소) 끄고, 울란지 스튜디오도 한 번 켰다 꺼 달라고 한다. 이때 macOS 가 묻는 카메라·마이크·화면 기록 권한은 「허용」.
- 리플레이를 쓰려면 Source Record 플러그인 맥용(https://obsproject.com/forum/resources/source-record.1285/ 의 macOS .pkg)이 있어야 한다. 없으면 사람에게 깔아 달라고 하고, 나머지는 먼저 진행한다.
- 애플 칩이 아니면(x86_64) 6단계에서 인코더를 사람이 고르게 된다. 미리 알려 둔다.

## 1. 저장소 최신으로

```bash
cd ~/kkontu-overlay && git pull --ff-only
```

(다른 곳에 받았으면 그 폴더. 아래 `~/kkontu-overlay` 는 저장소 폴더를 뜻한다.)

## 2. OBS 끄기

```bash
pgrep -xi obs && osascript -e 'quit app "OBS"'
```

OBS 가 「종료하시겠습니까」를 물으면 사람에게 확인을 받는다 (방송·녹화 중일 수 있다).

## 3. 방송 화면·패널·스크립트 넣기

```bash
bash ~/kkontu-overlay/mac/install.command --list
```

장면 이름이 나온다. 오버레이를 넣을 장면을 사람에게 묻는다. 새로 깐 OBS(장면이 「장면」 하나)면 묻지 않고 전부 넣는다.

```bash
bash ~/kkontu-overlay/mac/install.command --scenes ALL --quiet
# 또는 --scenes "장면1|장면2" --quiet
```

하는 일: 브라우저 소스 「꼰투 오버레이」(https://kyobinlee.github.io/kkontu-overlay/overlay.html, 1920×1080)를 고른 장면 맨 위에 넣고, 독 「꼰투 패널」을 등록하고, `scripts/kkontu_keys.lua`(UI 방식 HTML)·`scripts/kkontu_replay.lua`(리플레이 폴더 `~/Movies/꼰투_리플레이`)를 OBS 스크립트에 등록한다.

## 4. 울란지 D200 + OBS 웹소켓

```bash
bash ~/kkontu-overlay/mac/install_ulanzi.command
```

하는 일: OBS 웹소켓 켜기(비밀번호가 없으면 새로 만듦) → 꼰투 플러그인을 `~/Library/Application Support/Ulanzi/UlanziDeck/Plugins/` 로 복사 → 플러그인에 웹소켓 주소·비밀번호 적기 → 비밀번호를 클립보드에 → 울란지 스튜디오 다시 켜기.

그다음 **사람에게** 부탁한다 (울란지 스튜디오 화면에서):

1. D200 을 USB 로 꽂는다.
2. 프리셋 줄 오른쪽 「+」 > 「로컬 프리셋 가져오기」 > `~/kkontu-overlay/ulanzi/꼰투_생방송.ulanziDeckProfile` 을 고른다.
3. 가져온 「꼰투 생방송」 프리셋을 고른다.

사람이 했다고 하면 넓은 창(현황판) 자리를 잡으려고 **한 번 더** 돌린다. 「넓은 창(현황판) 자리: 1곳」이 나와야 한다.

```bash
bash ~/kkontu-overlay/mac/install_ulanzi.command
```

클립보드의 비밀번호는 다시 돌릴 때마다 다시 들어간다. 사람이 다른 것을 복사하기 전에 6단계 패널 연결을 하게 한다.

## 5. 송출 설정 1080p60

```bash
bash ~/kkontu-overlay/mac/stream_setup.command
```

회선을 재느라 20~40초 걸린다. 지금 쓰는 OBS 프로필에 1920×1080·60fps·애플 하드웨어 H.264·CBR·키프레임 2초·소리 48kHz 160kbps, 비트레이트는 업로드 속도의 60%(6,000~12,000kbps, 유튜브 1080p60 권장 12,000)로 넣는다. 결과의 「확인할 것」을 사람에게 그대로 전한다.

- 방송 장소가 지금 있는 곳과 다르면, 그 장소 회선에서 다시 돌리라고 알려 준다 (`--bitrate 9000` 처럼 직접 정할 수도 있다).
- 유선(이더넷 어댑터)을 권한다. 와이파이면 결과의 비트레이트가 낮게 나올 수 있다.

## 6. OBS 를 켜고 사람과 같이 확인

```bash
open -a OBS
```

사람에게 차례로 부탁한다. 한 번에 목록으로 주고, 막히는 곳에서 돕는다.

1. macOS 가 권한을 물으면 「허용」. 그리고 시스템 설정 > 개인정보 보호 및 보안 > **손쉬운 사용**, **입력 모니터링**에서 OBS 를 켠다 (OBS 가 앞에 없어도 단축키가 먹게). 켰으면 OBS 를 껐다 켠다.
2. OBS 메뉴 **독 > 「꼰투 패널」** 체크.
3. 패널 맨 아래 「OBS 웹소켓 연결」을 펼쳐 비밀번호 칸에 ⌘V(4단계에서 클립보드에 넣은 것) → 「연결」. 한 번 넣으면 기억한다.
4. **스트림 키**: OBS 설정 > 방송 > 서비스 「YouTube - RTMPS」 > 「스트림 키 사용」 > 스트림 키 칸에 넣는다. 키는 꼰투TV 쪽에서 받은 **고정 스트림 키**다 (아래 「스트림 키」 참고).
5. 인텔 맥이면 설정 > 출력 > 방송 > 인코더를 「Apple VT H264 하드웨어 인코더」로.
6. 패널 단추(광고·해설진)와 D200 키를 눌러 방송 화면이 바뀌는지, D200 키 그림이 켜짐/꺼짐으로 바뀌는지 본다.
7. 유튜브 스튜디오에서 비공개 시험 방송을 1~2분 해 보고, 스튜디오의 「스트림 상태」가 「좋음」인지 본다.

에이전트가 직접 확인할 것 (OBS 를 켠 뒤):

```bash
L="$(ls -t ~/Library/Application\ Support/obs-studio/logs/*.txt | head -1)"
grep -nE "base resolution|output resolution|fps:|kkontu|obs-websocket|WebSocket|browser_source|Failed|error" "$L" | head -60
```

- `base resolution: 1920x1080`, `output resolution: 1920x1080`, `fps: 60` 이 보여야 한다.
- `kkontu_keys.lua`·`kkontu_replay.lua` 가 불러와졌다는 줄이 있어야 하고, 스크립트 오류(`Error`)가 없어야 한다.
- 웹소켓 서버가 4455 에서 시작됐다는 줄이 있어야 한다.
- D200 이 반응하지 않으면: 울란지 스튜디오를 껐다 켜고(트레이 아이콘까지 종료), 패널이 「연결됨」(초록)인지, `~/Library/Application Support/Ulanzi/UlanziDeck/Plugins/com.ulanzi.kkontu.ulanziPlugin/plugin/config.js` 가 있는지 본다.

## 스트림 키 — 맥북 밖에서 바꾸는 법

스트림 키는 맥북에 **한 번만** 넣는다. 꼰투TV 유튜브 채널의 **고정(재사용) 스트림 키**를 쓰면 키를 바꿀 일이 없다.
방송 제목·썸네일·공개 범위·어느 예약 방송으로 나갈지는 채널 운영자가 어디서든 **유튜브 스튜디오**에서 정하고, 맥북은 「방송 시작」만 누르면 된다.
키가 새 나갔거나 맥북을 더 쓰지 않게 되면 운영자가 유튜브 스튜디오에서 그 키를 재설정·삭제하면 된다 (맥북에서는 아무것도 안 해도 된다).
다른 채널로 내보내야 할 때만 사람이 OBS 설정 > 방송에서 키를 바꾼다.

## 광고 그림 넣기

방송 화면 좌하단(또는 우하단) 흰 광고 상자(336×67)에는 글자 광고(상호·전화)와 그림 광고(로고·배너)가 차례로 돈다. 그림은 이 저장소의 `ads/` 폴더(웹 주소 `https://kyobinlee.github.io/kkontu-overlay/ads/`)에서 받는다.

**맥북에서 하는 일 — 이미 서버에 있는 그림을 고르기만 한다.**

1. OBS 독 「꼰투 패널」 > 「해설진 · 광고」를 펼친다. 광고 칸 아래에 서버 그림이 단추로 보인다.
2. 단추를 누르면 광고 목록 끝에 `그림: 파일이름` 줄이 붙는다 (쓰는 그림은 초록 테두리). 빼려면 그 줄을 지운다. 줄 순서가 도는 순서고, 「광고 한 장 (초)」가 한 장이 떠 있는 시간이다.
3. 방송 화면은 그림을 비율을 지킨 채 상자에 맞춘다 (가로로 긴 그림은 폭, 세로로 긴 그림은 높이가 꽉 차고 남는 곳은 흰 바탕). 따로 크기를 맞출 필요 없다.
4. 단추가 안 보이거나 새 그림이 안 나오면 독을 새로고침한다 (독에서 오른쪽 단추 > 새로고침). 그래도 없으면 아직 서버에 안 올라간 것이다.

**새 그림을 서버에 올리는 것은 윈도우 PC(꼰투TV 담당자) 몫이다.** 에이전트는 `ads/` 에 파일을 넣거나 커밋·푸시하지 않는다 (위 「하지 말 것」). 사람이 새 광고 그림을 쓰고 싶어 하면:

- 그림 파일(투명 배경 PNG 권장, 상호가 들어간 파일 이름)을 꼰투TV 담당자에게 보내 달라고 하라고 안내한다. 담당자가 윈도우 PC 에서 올리면 1~2분 뒤 맥북 패널에 단추로 나온다.
- 올라왔는지 확인: `curl -s "https://kyobinlee.github.io/kkontu-overlay/ads/%EB%AA%A9%EB%A1%9D.js"` 에 파일 이름이 나오는지 본다.
- 방송 직전이라 급하면, 글자 광고(`상호 | 전화`)를 광고 칸에 한 줄로 적어 대신 쓰게 한다.

`시험_` 으로 시작하는 그림(빨강·파랑·초록)은 시험용이다. 방송 광고 목록에 넣지 않는다.

## 업데이트 (대회마다)

대회 자료·방송 화면은 웹 주소에서 받으므로 OBS 에서 독과 「꼰투 오버레이」 소스를 새로고침하면 끝이다.
Lua 스크립트나 울란지 플러그인이 바뀌었을 때만:

```bash
bash ~/kkontu-overlay/mac/update.command
```

`update.command` 가 무엇을 다시 해야 하는지(스크립트 새로고침, `install_ulanzi.command` 다시 돌리기) 알려 준다.

## 문제가 생기면

- 되돌리기: OBS 를 끄고 `~/Library/Application Support/obs-studio/basic/scenes_backup_kkontu_<날짜>` 안의 파일을 `basic/scenes/` 로, 프로필은 `basic/profiles/<이름>_backup_kkontu_<날짜>` 를 원래 이름으로 되돌린다.
- 자동 셋업이 안 되면 손으로 넣는 방법이 `mac/README.md` 에 있다.
- 모르는 것은 추측해서 설정을 바꾸지 말고 사람에게 묻는다. 사람이 모르면 꼰투TV 담당자에게 이 문서의 몇 단계에서 어떤 글이 나왔는지를 보내게 한다.
