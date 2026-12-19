// 꼰투 오버레이 — 맥북 OBS 에 넣기 (macOS 에 들어 있는 osascript 로 돈다. 따로 깔 것 없음)
//   실행: mac/install.command (사람이 두 번 누르거나, AI 에이전트가 인수를 주고 부른다)
//   인수: [저장소 폴더] [web|local|list] [장면: 비우면 고르는 창, ALL = 전부, 「이름|이름」] [quiet]
//     list  : 장면 이름만 한 줄에 하나씩 찍고 끝낸다 (아무것도 바꾸지 않음)
//     quiet : 창을 띄우지 않고 결과를 글로 돌려준다 (에이전트용)
// 하는 일: ① OBS 설정 백업  ② 브라우저 소스 「꼰투 오버레이」를 고른 장면 맨 위에 추가  ③ 독 「꼰투 패널」 등록
//          ④ Lua 스크립트 두 개(단축키·리플레이)를 OBS 도구 > 스크립트에 등록 (단축키는 HTML 방식, 리플레이 폴더는 ~/Movies/꼰투_리플레이)
//          ⑤ 리플레이 미디어 소스 「하이라이트」(오버레이 아래·숨김·1920×1080)와 스팅어 전환 「하이라이트」(media/highlight_stinger.mov) 만들기
// 주의: 2026-11-29 윈도우에서 써서 맥에서 돌려 보지 못했다. 안 되면 mac/README.md 의 「손으로 넣기」.
ObjC.import('Foundation');

function run(argv) {
  var app = Application.currentApplication();
  app.includeStandardAdditions = true;
  var dir = argv[0];                                   // git clone 으로 받아 둔 저장소 폴더
  var mode = argv[1] || 'web';
  var local = mode === 'local';                        // local = 받아 둔 파일 방식, 그 밖은 웹 주소 방식
  var want = argv[2] || '';
  var quiet = argv[3] === 'quiet';
  var WEB = 'https://kyobinlee.github.io/kkontu-overlay/';
  var fm = $.NSFileManager.defaultManager;
  var home = ObjC.unwrap($.NSHomeDirectory());
  var root = home + '/Library/Application Support/obs-studio';
  var scenesDir = root + '/basic/scenes';
  var SOURCE = '꼰투 오버레이', DOCK = '꼰투 패널';
  var REPLAY_DIR = home + '/Movies/꼰투_리플레이';

  function exists(p) { return fm.fileExistsAtPath(p); }
  function read(p) { return ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null)); }
  function write(p, s) { return $(s).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null); }
  function uuid() { return ObjC.unwrap($.NSUUID.UUID.UUIDString).toLowerCase(); }
  function stop(msg) {
    if (quiet) return msg;
    app.displayDialog(msg, { buttons: ['확인'], defaultButton: 1, withTitle: '꼰투 오버레이 셋업' });
    return msg;
  }

  if (local && !exists(dir + '/overlay.html')) return stop('실패: overlay.html 이 이 폴더에 없습니다. git clone 으로 받은 폴더 안에서 실행하세요.\n' + dir);
  if (!exists(scenesDir)) return stop('실패: OBS 설정 폴더가 없습니다. OBS 를 한 번 켰다 끈 뒤 다시 실행하세요.\n' + scenesDir);

  // 지금 쓰는 장면 모음 (OBS 31 부터 user.ini, 그 전은 global.ini)
  var iniPath = root + '/user.ini';
  if (!exists(iniPath)) iniPath = root + '/global.ini';
  var ini = exists(iniPath) ? (read(iniPath) || '') : '';
  var file = null;
  var m = /^SceneCollectionFile=(.+)$/m.exec(ini);
  if (m && exists(scenesDir + '/' + m[1].trim() + '.json')) file = scenesDir + '/' + m[1].trim() + '.json';
  if (!file) {
    var names = ObjC.unwrap(fm.contentsOfDirectoryAtPathError(scenesDir, null)).map(function (x) { return ObjC.unwrap(x); })
      .filter(function (n) { return /\.json$/.test(n); });
    if (!names.length) return stop('실패: 장면 모음 파일이 없습니다. OBS 를 한 번 켰다 끈 뒤 다시 실행하세요.');
    file = scenesDir + '/' + names[0];
  }
  var data;
  try { data = JSON.parse(read(file).replace(/^﻿/, '')); } catch (e) { return stop('실패: 장면 모음을 읽지 못했습니다: ' + e); }
  var scenes = data.sources.filter(function (s) { return s.id === 'scene'; });
  if (!scenes.length) return stop('실패: 장면이 하나도 없습니다. OBS 에서 장면을 만든 뒤 다시 실행하세요.');
  var sceneNames = scenes.map(function (s) { return s.name; });

  if (mode === 'list') return '장면 모음: ' + file + '\n' + sceneNames.join('\n');

  var picked;
  if (want === 'ALL') picked = sceneNames;
  else if (want) {
    picked = want.split('|').map(function (x) { return x.trim(); }).filter(Boolean);
    var missing = picked.filter(function (n) { return sceneNames.indexOf(n) < 0; });
    if (missing.length) return stop('실패: 없는 장면: ' + missing.join(', ') + '\n있는 장면:\n' + sceneNames.join('\n'));
  } else {
    if (quiet) return '실패: quiet 에서는 장면을 인수로 줘야 합니다 (ALL 또는 「이름|이름」).\n있는 장면:\n' + sceneNames.join('\n');
    picked = app.chooseFromList(sceneNames, {
      withTitle: '꼰투 오버레이 셋업', withPrompt: '오버레이를 넣을 장면을 고르세요 (여러 개는 ⌘ 를 누른 채)',
      defaultItems: [data.current_scene || sceneNames[0]], multipleSelectionsAllowed: true });
    if (!picked) return '취소';
  }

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

  // 리플레이 미디어 소스 「하이라이트」: 고른 장면마다 오버레이 바로 아래에, 평소 숨김, 1920×1080 에 맞춤
  // (리플레이 스크립트가 지금 송출 장면 안의 이 소스를 켜고 끈다. 이미 있으면 그대로 둔다)
  var MEDIA = '하이라이트';
  var media = data.sources.filter(function (s) { return s.name === MEDIA; })[0];
  if (!media) {
    media = { prev_ver: 0, name: MEDIA, uuid: uuid(), id: 'ffmpeg_source', versioned_id: 'ffmpeg_source',
      settings: { is_local_file: true, local_file: '', looping: false, clear_on_media_end: false, restart_on_activate: true, speed_percent: 100 },
      mixers: 255, sync: 0, flags: 0, volume: 1.0, balance: 0.5, enabled: true, muted: false,
      'push-to-mute': false, 'push-to-mute-delay': 0, 'push-to-talk': false, 'push-to-talk-delay': 0,
      hotkeys: {}, deinterlace_mode: 0, deinterlace_field_order: 0, monitoring_type: 2, private_settings: {} };
    data.sources.push(media);
    changes.push('리플레이 미디어 소스 「' + MEDIA + '」 만들기');
  }
  scenes.forEach(function (sc) {
    if (picked.indexOf(sc.name) < 0) return;
    var st = sc.settings;
    if (st.items.some(function (i) { return i.name === MEDIA; })) return;
    var at = st.items.map(function (i) { return i.name; }).indexOf(SOURCE);
    if (at < 0) at = st.items.length;
    st.id_counter = st.items.reduce(function (a, i) { return Math.max(a, i.id || 0); }, st.id_counter || 0) + 1;
    st.items.splice(at, 0, { name: MEDIA, source_uuid: media.uuid, visible: false, locked: false, rot: 0.0,
      scale_ref: { x: 1920.0, y: 1080.0 }, align: 5, bounds_type: 2, bounds_align: 0, bounds_crop: false,
      crop_left: 0, crop_top: 0, crop_right: 0, crop_bottom: 0, id: st.id_counter, group_item_backup: false,
      pos: { x: 0.0, y: 0.0 }, scale: { x: 1.0, y: 1.0 }, bounds: { x: 1920.0, y: 1080.0 },
      scale_filter: 'disable', blend_method: 'default', blend_type: 'normal',
      show_transition: { duration: 0 }, hide_transition: { duration: 0 }, private_settings: {} });
    changes.push('장면 「' + sc.name + '」 오버레이 아래에 「' + MEDIA + '」(숨김) 넣기');
  });

  // 리플레이가 뜰 때 나오는 스팅어 「하이라이트」 (윈도우 OBS 와 같은 영상·전환 지점 1000ms·소리 모니터+출력·트랙 매트 안 씀)
  // 리플레이 스크립트는 화면 전환 목록의 첫 스팅어를 복사해 쓴다. 지금 쓰는 화면 전환(장면 바꿀 때)은 바꾸지 않는다
  var STINGER = dir + '/media/highlight_stinger.mov';
  data.transitions = data.transitions || [];
  var sting = data.transitions.filter(function (t) { return t.id === 'obs_stinger_transition'; })[0];
  if (exists(STINGER)) {
    if (!sting) {
      data.transitions.push({ name: '하이라이트', id: 'obs_stinger_transition',
        settings: { path: STINGER, transition_point: 1000, audio_monitoring: 2 } });
      changes.push('화면 전환에 스팅어 「하이라이트」 만들기');
    } else if (!sting.settings || !sting.settings.path || /^[A-Za-z]:[\\/]/.test(sting.settings.path) || !exists(sting.settings.path)) {
      sting.settings = sting.settings || {};
      sting.settings.path = STINGER;
      if (!sting.settings.transition_point) sting.settings.transition_point = 1000;
      changes.push('스팅어 「' + sting.name + '」 영상 경로 맞추기');
    }
  }

  // Lua 스크립트 등록 (OBS 는 장면 모음 파일의 modules.scripts-tool 에 경로·설정을 둔다)
  data.modules = data.modules || {};
  var tool = data.modules['scripts-tool'] = data.modules['scripts-tool'] || [];
  [{ file: 'kkontu_keys.lua', settings: { mode: 'html' } },
   { file: 'kkontu_replay.lua', settings: { folder: REPLAY_DIR } }].forEach(function (sc) {
    var path = dir + '/scripts/' + sc.file;
    if (!exists(path)) return;
    var cur = tool.filter(function (t) { return (t.path || '').split('/').pop() === sc.file; })[0];
    if (!cur) {
      tool.push({ path: path, settings: sc.settings });
      changes.push('스크립트 「' + sc.file + '」 등록');
    } else {
      var fix = false;
      if (cur.path !== path) { cur.path = path; fix = true; }
      cur.settings = cur.settings || {};
      Object.keys(sc.settings).forEach(function (k) {
        // 윈도우 경로가 남아 있거나 비어 있을 때만 바꾼다 (사람이 고른 값은 둔다)
        if (!cur.settings[k] || /^[A-Za-z]:[\\/]/.test(cur.settings[k])) { cur.settings[k] = sc.settings[k]; fix = true; }
      });
      if (fix) changes.push('스크립트 「' + sc.file + '」 경로·설정 맞추기');
    }
  });
  if (!exists(REPLAY_DIR)) fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(REPLAY_DIR, true, $(), null);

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
  } else if (exists(iniPath)) {
    // 사용자 지정 독을 한 번도 안 만든 맥에는 이 줄이 없다 → [BasicWindow] 칸에 새로 넣는다
    var line = 'ExtraBrowserDocks=' + JSON.stringify([{ title: DOCK, url: dockUrl, uuid: uuid() }]);
    newIni = /^\[BasicWindow\][ \t]*$/m.test(ini)
      ? ini.replace(/^\[BasicWindow\][ \t]*$/m, '[BasicWindow]\n' + line)
      : ini.replace(/\s*$/, '') + '\n\n[BasicWindow]\n' + line + '\n';
    changes.push('독 「' + DOCK + '」 등록');
  } else changes.push('(건너뜀) 독은 OBS 에서 직접: 독 > 사용자 지정 브라우저 독 > ' + dockUrl);

  if (!changes.length) return stop('이미 들어 있습니다. 바꿀 것이 없습니다.');

  // 백업하고 쓰기
  var df = $.NSDateFormatter.alloc.init; df.dateFormat = 'yyyyMMdd_HHmmss';
  var stamp = ObjC.unwrap(df.stringFromDate($.NSDate.date));
  var backup = root + '/basic/scenes_backup_kkontu_' + stamp;
  fm.copyItemAtPathToPathError(scenesDir, backup, null);
  if (exists(iniPath)) fm.copyItemAtPathToPathError(iniPath, backup + '/' + iniPath.split('/').pop(), null);
  if (!exists(backup)) return stop('실패: 백업을 만들지 못해 아무것도 바꾸지 않았습니다.');
  if (!write(file, JSON.stringify(data, null, 4))) return stop('실패: 장면 모음 파일을 쓰지 못했습니다. 아무것도 바뀌지 않았습니다.\n' + file);
  try { JSON.parse(read(file)); } catch (e) {
    fm.removeItemAtPathError(file, null);
    fm.copyItemAtPathToPathError(backup + '/' + file.split('/').pop(), file, null);
    return stop('실패: 쓰는 중 문제가 생겨 원래대로 되돌렸습니다: ' + e);
  }
  if (newIni && !write(iniPath, newIni)) changes.push('(실패) 독 등록을 쓰지 못함 — OBS 에서 직접: 독 > 사용자 지정 브라우저 독 > ' + dockUrl);
  return stop('끝났습니다.\n\n' + changes.join('\n') + '\n\n백업: ' + backup +
    '\n\n이제 OBS 를 켜고\n1) 메뉴 독 > 「' + DOCK + '」 체크\n2) 패널 맨 아래 「OBS 웹소켓 연결」에 비밀번호(install_ulanzi 가 클립보드에 넣어 둠)를 붙여 넣고 연결\n3) 패널 단추를 눌러 화면이 바뀌는지 확인');
}
