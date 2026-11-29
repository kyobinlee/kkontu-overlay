// 꼰투 오버레이 — 맥북 OBS 에 넣기 (macOS 에 들어 있는 osascript 로 돈다. 따로 깔 것 없음)
//   실행: mac/install.command (웹 주소 방식) · mac/install_offline.command (받아 둔 파일 방식)   인수: [저장소 폴더, web|local]
// 하는 일: ① OBS 설정 백업  ② 브라우저 소스 「꼰투 오버레이」를 고른 장면 맨 위에 추가  ③ 독 「꼰투 패널」 등록
// 주의: 2026-11-29 에 윈도우에서 써서 맥에서 돌려 보지 못했다. 안 되면 「맥북_설치.md」의 손으로 넣는 방법을 쓴다.
ObjC.import('Foundation');

function run(argv) {
  var app = Application.currentApplication();
  app.includeStandardAdditions = true;
  var dir = argv[0];                                   // git clone 으로 받아 둔 저장소 폴더
  var local = argv[1] === 'local';                     // local = 받아 둔 파일 방식, 그 밖은 웹 주소 방식
  var WEB = 'https://kyobinlee.github.io/kkontu-overlay/';
  var fm = $.NSFileManager.defaultManager;
  var home = ObjC.unwrap($.NSHomeDirectory());
  var root = home + '/Library/Application Support/obs-studio';
  var scenesDir = root + '/basic/scenes';
  var SOURCE = '꼰투 오버레이', DOCK = '꼰투 패널';

  function exists(p) { return fm.fileExistsAtPath(p); }
  function read(p) { return ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null)); }
  function write(p, s) { return $.NSString.alloc.initWithUTF8String(s).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null); }
  function uuid() { return ObjC.unwrap($.NSUUID.UUID.UUIDString).toLowerCase(); }
  function stop(msg) { app.displayDialog(msg, { buttons: ['확인'], defaultButton: 1, withTitle: '꼰투 오버레이 셋업' }); return msg; }

  if (local && !exists(dir + '/overlay.html')) return stop('overlay.html 이 이 폴더에 없습니다. git clone 으로 받은 폴더 안에서 실행하세요.\n' + dir);
  if (!exists(scenesDir)) return stop('OBS 설정 폴더가 없습니다. OBS 를 한 번 켰다 끈 뒤 다시 실행하세요.\n' + scenesDir);

  // 지금 쓰는 장면 모음
  var iniPath = root + '/user.ini';
  if (!exists(iniPath)) iniPath = root + '/global.ini';
  var ini = exists(iniPath) ? (read(iniPath) || '') : '';
  var file = null;
  var m = /^SceneCollectionFile=(.+)$/m.exec(ini);
  if (m && exists(scenesDir + '/' + m[1].trim() + '.json')) file = scenesDir + '/' + m[1].trim() + '.json';
  if (!file) {
    var names = ObjC.unwrap(fm.contentsOfDirectoryAtPathError(scenesDir, null)).map(function (x) { return ObjC.unwrap(x); })
      .filter(function (n) { return /\.json$/.test(n); });
    if (!names.length) return stop('장면 모음 파일이 없습니다. OBS 를 한 번 켰다 끈 뒤 다시 실행하세요.');
    file = scenesDir + '/' + names[0];
  }
  var data;
  try { data = JSON.parse(read(file).replace(/^﻿/, '')); } catch (e) { return stop('장면 모음을 읽지 못했습니다: ' + e); }
  var scenes = data.sources.filter(function (s) { return s.id === 'scene'; });
  if (!scenes.length) return stop('장면이 하나도 없습니다. OBS 에서 장면을 만든 뒤 다시 실행하세요.');

  var picked = app.chooseFromList(scenes.map(function (s) { return s.name; }), {
    withTitle: '꼰투 오버레이 셋업', withPrompt: '오버레이를 넣을 장면을 고르세요 (여러 개는 ⌘ 를 누른 채)',
    defaultItems: [data.current_scene || scenes[0].name], multipleSelectionsAllowed: true });
  if (!picked) return '취소';

  var changes = [];
  var src = data.sources.filter(function (s) { return s.name === SOURCE; })[0];
  var html = dir + '/overlay.html';
  var url = WEB + 'overlay.html';
  if (!src) {
    src = { prev_ver: 0, name: SOURCE, uuid: uuid(), id: 'browser_source', versioned_id: 'browser_source',
      settings: { is_local_file: local, local_file: html, url: url, width: 1920, height: 1080, shutdown: false, restart_when_active: false, reroute_audio: true },
      mixers: 255, sync: 0, flags: 0, volume: 1.0, balance: 0.5, enabled: true, muted: false,
      'push-to-mute': false, 'push-to-mute-delay': 0, 'push-to-talk': false, 'push-to-talk-delay': 0,
      hotkeys: {}, deinterlace_mode: 0, deinterlace_field_order: 0, monitoring_type: 0, private_settings: {} };
    data.sources.push(src);
    changes.push('소스 「' + SOURCE + '」 만들기');
  } else if (!!src.settings.is_local_file !== local || (local ? src.settings.local_file !== html : src.settings.url !== url)) {
    src.settings.is_local_file = local; src.settings.local_file = html; src.settings.url = url;
    changes.push('소스 「' + SOURCE + '」 를 ' + (local ? '받아 둔 파일' : '웹 주소') + '로 맞추기');
  }
  scenes.forEach(function (sc) {
    if (picked.indexOf(sc.name) < 0) return;
    var st = sc.settings;
    st.items = st.items || [];
    if (st.items.some(function (i) { return i.name === SOURCE; })) return;
    var max = st.items.reduce(function (a, i) { return Math.max(a, i.id || 0); }, st.id_counter || 0);
    st.id_counter = max + 1;
    st.items.push({ name: SOURCE, source_uuid: src.uuid, visible: true, locked: true, rot: 0.0,
      scale_ref: { x: 1920.0, y: 1080.0 }, align: 5, bounds_type: 0, bounds_align: 0, bounds_crop: false,
      crop_left: 0, crop_top: 0, crop_right: 0, crop_bottom: 0, id: st.id_counter, group_item_backup: false,
      pos: { x: 0.0, y: 0.0 }, scale: { x: 1.0, y: 1.0 }, bounds: { x: 0.0, y: 0.0 },
      scale_filter: 'disable', blend_method: 'default', blend_type: 'normal',
      show_transition: { duration: 0 }, hide_transition: { duration: 0 }, private_settings: {} });
    changes.push('장면 「' + sc.name + '」 맨 위에 넣기');
  });

  // 독
  var dockUrl = local ? 'file://' + encodeURI(dir + '/panel.html') : WEB + 'panel.html';
  var newIni = null;
  var dm = /^ExtraBrowserDocks=(.*)$/m.exec(ini);
  if (dm) {
    var docks = [];
    try { docks = dm[1].trim() ? JSON.parse(dm[1].replace(/\\"/g, '"')) : []; } catch (e) { docks = null; }
    if (docks && !docks.some(function (d) { return d.url === dockUrl; })) {
      docks = docks.filter(function (d) { return d.title !== DOCK; });
      docks.push({ title: DOCK, url: dockUrl, uuid: uuid() });
      newIni = ini.replace(dm[0], 'ExtraBrowserDocks=' + JSON.stringify(docks));
      changes.push('독 「' + DOCK + '」 등록');
    }
  } else changes.push('(건너뜀) 독은 OBS 에서 직접: 독 > 사용자 지정 브라우저 독 > ' + dockUrl);

  if (!changes.length) return stop('이미 들어 있습니다. 바꿀 것이 없습니다.');

  // 백업하고 쓰기
  var stamp = ObjC.unwrap($.NSDateFormatter.alloc.init.stringFromDate($.NSDate.date)) || '';
  var df = $.NSDateFormatter.alloc.init; df.dateFormat = 'yyyyMMdd_HHmmss';
  stamp = ObjC.unwrap(df.stringFromDate($.NSDate.date));
  var backup = root + '/basic/scenes_backup_kkontu_' + stamp;
  fm.copyItemAtPathToPathError(scenesDir, backup, null);
  if (exists(iniPath)) fm.copyItemAtPathToPathError(iniPath, backup + '/' + iniPath.split('/').pop(), null);
  if (!exists(backup)) return stop('백업을 만들지 못해 아무것도 바꾸지 않았습니다.');
  write(file, JSON.stringify(data, null, 4));
  try { JSON.parse(read(file)); } catch (e) {
    fm.removeItemAtPathError(file, null);
    fm.copyItemAtPathToPathError(backup + '/' + file.split('/').pop(), file, null);
    return stop('쓰는 중 문제가 생겨 원래대로 되돌렸습니다: ' + e);
  }
  if (newIni) write(iniPath, newIni);
  return stop('끝났습니다.\n\n' + changes.join('\n') + '\n\n백업: ' + backup +
    '\n\n이제 OBS 를 켜고\n1) 메뉴 독 > 「' + DOCK + '」 체크\n2) 패널 단추를 눌러 화면이 바뀌는지 확인\n3) 안 바뀌거나 리플레이·단축키를 쓸 때: 도구 > WebSocket 서버 설정 > 서버 사용, 패널 맨 아래 「OBS 웹소켓 연결」에 그 비밀번호');
}
