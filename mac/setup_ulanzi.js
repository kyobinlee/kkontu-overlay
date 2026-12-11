// 꼰투 — 맥북에 울란지 D200 꼰투 플러그인 넣기 + OBS 웹소켓 켜기 (osascript 로 돈다)
//   실행: mac/install_ulanzi.command (OBS 를 끄고)    인수: [저장소 폴더]
// 하는 일
//   ① OBS 웹소켓 켜기: ~/Library/Application Support/obs-studio/plugin_config/obs-websocket/config.json
//      서버 사용·포트 4455·비밀번호 사용. 비밀번호가 없으면 새로 만든다. 있던 비밀번호·포트는 그대로 둔다.
//   ② 저장소의 ulanzi/com.ulanzi.kkontu.ulanziPlugin 을 울란지 플러그인 폴더로 복사
//      (~/Library/Application Support/Ulanzi/UlanziDeck/Plugins — 윈도우의 %APPDATA%\Ulanzi\UlanziDeck\Plugins)
//   ③ 플러그인의 plugin/config.js 에 OBS 웹소켓 주소·비밀번호를 적는다 (이 맥에만 있고 저장소에는 올라가지 않는다)
//   ④ 「꼰투」 프리셋의 넓은 창(3_2) 자리를 찾아 plugin/window.js 에 적는다 → 넓은 창에 경기 현황판
//      프리셋을 아직 안 가져왔으면 0곳으로 나온다. 프리셋을 가져온 뒤 이 파일을 다시 돌린다.
//   ⑤ 웹소켓 비밀번호를 클립보드에 넣는다 (꼰투 패널 맨 아래 「OBS 웹소켓 연결」에 붙여 넣는 용도). 화면·글에는 찍지 않는다.
ObjC.import('Foundation');

function run(argv) {
  var app = Application.currentApplication();
  app.includeStandardAdditions = true;
  var dir = argv[0];
  var fm = $.NSFileManager.defaultManager;
  var home = ObjC.unwrap($.NSHomeDirectory());
  var NAME = 'com.ulanzi.kkontu.ulanziPlugin';
  var SRC = dir + '/ulanzi/' + NAME;
  var UL = home + '/Library/Application Support/Ulanzi/UlanziDeck';
  var DST = UL + '/Plugins/' + NAME;
  var OBS = home + '/Library/Application Support/obs-studio';
  var WS = OBS + '/plugin_config/obs-websocket/config.json';
  var out = [];

  function exists(p) { return fm.fileExistsAtPath(p); }
  function read(p) { return ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null)); }
  function write(p, s) { return $(s).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null); }
  function mkdirs(p) { return fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(p, true, $(), null); }
  function ls(p) { var a = fm.contentsOfDirectoryAtPathError(p, null); return a ? ObjC.unwrap(a).map(function (x) { return ObjC.unwrap(x); }) : []; }
  function json(p) { try { return JSON.parse(read(p).replace(/^﻿/, '')); } catch (e) { return null; } }
  function newPassword() {
    var s = '', abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
    while (s.length < 16) {
      ObjC.unwrap($.NSUUID.UUID.UUIDString).replace(/-/g, '').match(/../g).forEach(function (h) {
        if (s.length < 16) s += abc[parseInt(h, 16) % abc.length];
      });
    }
    return s;
  }

  if (!exists(SRC + '/manifest.json')) return '실패: 플러그인 원본이 없습니다: ' + SRC + '\n저장소를 git pull 로 새로 받으세요.';
  if (!exists(OBS)) return '실패: OBS 설정 폴더가 없습니다. OBS 를 깔고 한 번 켰다 끈 뒤 다시 실행하세요.';
  if (!exists(UL)) return '실패: 울란지 프로그램(Ulanzi Studio) 폴더가 없습니다: ' + UL + '\n울란지 스튜디오를 깔고 한 번 켰다 끈 뒤 다시 실행하세요.';

  // ① OBS 웹소켓
  var ws = exists(WS) ? json(WS) : {};
  if (ws === null) return '실패: OBS 웹소켓 설정 파일을 읽지 못했습니다: ' + WS;
  var wsChanged = false;
  if (ws.server_enabled !== true) { ws.server_enabled = true; wsChanged = true; }
  if (!ws.server_port) { ws.server_port = 4455; wsChanged = true; }
  if (ws.auth_required !== false && !ws.server_password) { ws.auth_required = true; ws.server_password = newPassword(); wsChanged = true; }
  if (ws.first_load !== false) { ws.first_load = false; wsChanged = true; }   // 처음 켤 때 OBS 가 비밀번호를 새로 만들지 않게
  if (typeof ws.alerts_enabled === 'undefined') ws.alerts_enabled = false;
  if (wsChanged) {
    mkdirs(WS.replace(/\/[^\/]+$/, ''));
    if (exists(WS)) fm.copyItemAtPathToPathError(WS, WS + '.backup_kkontu', null);
    if (!write(WS, JSON.stringify(ws, null, 4))) return '실패: OBS 웹소켓 설정을 쓰지 못했습니다: ' + WS;
    out.push('OBS 웹소켓: 서버 사용·포트 ' + ws.server_port + '·비밀번호 ' + (ws.auth_required ? '사용' : '안 씀') + ' 로 맞춤');
  } else out.push('OBS 웹소켓: 이미 켜져 있음 (포트 ' + ws.server_port + ')');
  var pw = ws.auth_required === false ? '' : ws.server_password;

  // ② 플러그인 복사
  mkdirs(UL + '/Plugins');
  if (exists(DST)) fm.removeItemAtPathError(DST, null);
  if (!fm.copyItemAtPathToPathError(SRC, DST, null)) return '실패: 플러그인을 복사하지 못했습니다: ' + DST;
  out.push('플러그인: ' + DST);

  // ③ config.js
  var cfg = 'window.KKONTU_OBS = {\n  url: "ws://127.0.0.1:' + ws.server_port + '",\n  password: ' + JSON.stringify(pw) + ',\n};\n';
  if (!write(DST + '/plugin/config.js', cfg)) return '실패: config.js 를 쓰지 못했습니다';
  out.push('플러그인 OBS 연결 정보(config.js): 적음');

  // ④ 넓은 창 자리
  var wins = [], seen = {};
  ls(UL).filter(function (d) { return /^Profiles/i.test(d); }).forEach(function (pd) {          // 보통 ProfilesV2
    ls(UL + '/' + pd).filter(function (n) { return /\.ulanziProfile$/.test(n); }).forEach(function (prof) {
      var top = json(UL + '/' + pd + '/' + prof + '/manifest.json');
      if (!top || !/^꼰투/.test(top.Name || '')) return;
      ls(UL + '/' + pd + '/' + prof + '/Profiles').forEach(function (pg) {
        var page = json(UL + '/' + pd + '/' + prof + '/Profiles/' + pg + '/manifest.json');
        ((page && page.Controllers) || []).forEach(function (c) {
          var w = (c.Actions || {})['3_2'];
          if (w && /smallwindow\.window$/.test(w.Action || '') && !seen[w.ActionID]) {
            seen[w.ActionID] = true;
            wins.push({ uuid: w.Action, key: '3_2', actionid: w.ActionID });
          }
        });
      });
    });
  });
  write(DST + '/plugin/window.js', 'window.KKONTU_WINDOWS = ' + JSON.stringify(wins) + ';\n');
  out.push('넓은 창(현황판) 자리: ' + wins.length + '곳' + (wins.length ? '' : ' — 「꼰투 생방송」 프리셋을 가져온 뒤 이 파일을 다시 돌리세요'));

  // ⑤ 클립보드
  if (pw) { app.setTheClipboardTo(pw); out.push('웹소켓 비밀번호를 클립보드에 넣음 (꼰투 패널 맨 아래 「OBS 웹소켓 연결」에 ⌘V)'); }
  return '끝났습니다.\n' + out.join('\n');
}
