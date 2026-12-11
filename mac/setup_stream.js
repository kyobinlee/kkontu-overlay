// 꼰투 — 맥북 OBS 송출 설정을 1080p60 으로 맞춘다 (osascript 로 돈다). OBS 를 끄고 실행한다.
//   실행: mac/stream_setup.command    인수: [칩(arm64|x86_64)] [macOS 주 버전] [비트레이트 kbps, 0=회선 측정]
// 맞추는 것 (지금 쓰는 프로필 하나만, 바꾸기 전 프로필 폴더를 통째로 백업)
//   영상: 기본·출력 1920×1080, 60fps, NV12·709·제한 범위
//   출력: 고급 모드, 애플 하드웨어 H.264(애플 칩), CBR(macOS 13+, 아니면 ABR), 키프레임 2초, high 프로필, B 프레임
//   비트레이트: 회선 업로드를 재서 60% (6,000~12,000kbps, 유튜브 1080p60 권장 12,000). 재지 못하면 9,000
//   소리: 48kHz 스테레오, 160kbps
//   방송 서비스: 비어 있을 때만 「YouTube - RTMPS」. **스트림 키는 절대 쓰지 않는다** (사람이 OBS 설정 > 방송에 직접 넣는다)
ObjC.import('Foundation');

function run(argv) {
  var app = Application.currentApplication();
  app.includeStandardAdditions = true;
  var arch = argv[0] || '', macMajor = parseInt(argv[1] || '0', 10), forced = parseInt(argv[2] || '0', 10);
  var fm = $.NSFileManager.defaultManager;
  var home = ObjC.unwrap($.NSHomeDirectory());
  var root = home + '/Library/Application Support/obs-studio';
  var out = [], warn = [];

  function exists(p) { return fm.fileExistsAtPath(p); }
  function read(p) { return ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null)); }
  function write(p, s) { return $(s).writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null); }
  function json(p) { try { return JSON.parse(read(p).replace(/^﻿/, '')); } catch (e) { return null; } }
  // ini 의 [칸] 안 키를 바꾸거나 넣는다
  function setIni(ini, sec, key, val) {
    var lines = ini.split('\n'), start = -1, end = lines.length;
    for (var i = 0; i < lines.length; i++) {
      var h = /^\[(.+)\]\s*$/.exec(lines[i]);
      if (h) { if (start >= 0) { end = i; break; } if (h[1] === sec) start = i; }
    }
    if (start < 0) return ini.replace(/\s*$/, '') + '\n\n[' + sec + ']\n' + key + '=' + val + '\n';
    for (var j = start + 1; j < end; j++) {
      if (lines[j].split('=')[0] === key) { lines[j] = key + '=' + val; return lines.join('\n'); }
    }
    lines.splice(start + 1, 0, key + '=' + val);
    return lines.join('\n');
  }

  var iniPath = exists(root + '/user.ini') ? root + '/user.ini' : root + '/global.ini';
  if (!exists(iniPath)) return '실패: OBS 설정이 없습니다. OBS 를 깔고 한 번 켰다 끈 뒤 다시 실행하세요.';
  var ini = read(iniPath) || '';
  var pm = /^ProfileDir=(.+)$/m.exec(ini);
  var profDir = null;
  if (pm && exists(root + '/basic/profiles/' + pm[1].trim() + '/basic.ini')) profDir = root + '/basic/profiles/' + pm[1].trim();
  if (!profDir) {
    var a = fm.contentsOfDirectoryAtPathError(root + '/basic/profiles', null);
    var names = a ? ObjC.unwrap(a).map(function (x) { return ObjC.unwrap(x); }).filter(function (n) { return exists(root + '/basic/profiles/' + n + '/basic.ini'); }) : [];
    if (!names.length) return '실패: OBS 프로필이 없습니다. OBS 를 한 번 켰다 끈 뒤 다시 실행하세요.';
    profDir = root + '/basic/profiles/' + names[0];
  }

  // 비트레이트
  var kbps = forced;
  if (!kbps) {
    var up = 0;
    try {
      var r = JSON.parse(app.doShellScript('/usr/bin/networkQuality -c 2>/dev/null'));
      up = Math.round((r.ul_throughput || 0) / 1000);
    } catch (e) {}
    if (up > 0) {
      kbps = Math.floor(Math.min(12000, Math.max(6000, up * 0.6)) / 500) * 500;
      out.push('회선 업로드 ' + Math.round(up / 1000) + 'Mbps → 비트레이트 ' + kbps + 'kbps');
      if (up * 0.6 < 6000) warn.push('업로드가 ' + Math.round(up / 1000) + 'Mbps 로 1080p60 에 모자랍니다. 유선 연결·다른 회선을 먼저 확인하세요 (6,000kbps 로 넣었지만 끊길 수 있음).');
    } else {
      kbps = 9000;
      warn.push('회선을 재지 못해 9,000kbps 로 넣었습니다. 방송 장소에서 stream_setup.command 를 다시 돌리세요.');
    }
  } else out.push('비트레이트 ' + kbps + 'kbps (직접 정함)');

  // 백업
  var df = $.NSDateFormatter.alloc.init; df.dateFormat = 'yyyyMMdd_HHmmss';
  var backup = profDir + '_backup_kkontu_' + ObjC.unwrap(df.stringFromDate($.NSDate.date));
  fm.copyItemAtPathToPathError(profDir, backup, null);
  if (!exists(backup)) return '실패: 프로필 백업을 만들지 못해 아무것도 바꾸지 않았습니다.';

  // basic.ini
  var bpath = profDir + '/basic.ini';
  var b = read(bpath) || '';
  [['Video', 'BaseCX', 1920], ['Video', 'BaseCY', 1080], ['Video', 'OutputCX', 1920], ['Video', 'OutputCY', 1080],
   ['Video', 'FPSType', 0], ['Video', 'FPSCommon', 60], ['Video', 'ColorFormat', 'NV12'], ['Video', 'ColorSpace', '709'],
   ['Video', 'ColorRange', 'Partial'],
   ['Output', 'Mode', 'Advanced'],
   ['AdvOut', 'TrackIndex', 1], ['AdvOut', 'ApplyServiceSettings', 'true'], ['AdvOut', 'Rescale', 'false'],
   ['AdvOut', 'Track1Bitrate', 160],
   ['Audio', 'SampleRate', 48000], ['Audio', 'ChannelSetup', 'Stereo']].forEach(function (x) { b = setIni(b, x[0], x[1], x[2]); });
  var apple = arch === 'arm64';
  if (apple) b = setIni(b, 'AdvOut', 'Encoder', 'com.apple.videotoolbox.videoencoder.ave.avc');
  else warn.push('인텔 맥입니다. 인코더는 OBS 설정 > 출력 > 방송 > 인코더에서 「Apple VT H264 하드웨어 인코더」를 직접 고르세요 (없으면 x264, 프리셋 veryfast — CPU 가 버거우면 720p60).');
  if (!write(bpath, b)) return '실패: basic.ini 를 쓰지 못했습니다. 백업: ' + backup;
  out.push('영상 1920×1080 60fps · 고급 출력 · 소리 48kHz 160kbps' + (apple ? ' · 애플 하드웨어 H.264' : ''));

  // 방송 인코더 설정
  var epath = profDir + '/streamEncoder.json';
  var enc = (exists(epath) && json(epath)) || {};
  enc.rate_control = macMajor >= 13 ? 'CBR' : 'ABR';
  enc.bitrate = kbps;
  enc.keyint_sec = 2;
  enc.profile = 'high';
  enc.bframes = true;
  if (!apple) enc.preset = enc.preset || 'veryfast';
  if (!write(epath, JSON.stringify(enc, null, 4))) return '실패: streamEncoder.json 을 쓰지 못했습니다. 백업: ' + backup;
  out.push('방송 인코더: ' + enc.rate_control + ' ' + kbps + 'kbps · 키프레임 2초 · high');

  // 방송 서비스 (키는 건드리지 않는다)
  var spath = profDir + '/service.json';
  var svc = exists(spath) ? json(spath) : null;
  var hasKey = !!(svc && svc.settings && svc.settings.key);
  if (!svc || !svc.settings || (!hasKey && !svc.settings.service)) {
    svc = { type: 'rtmp_common', settings: { service: 'YouTube - RTMPS', server: 'rtmps://a.rtmps.youtube.com:443/live2', protocol: 'RTMPS', key: '' } };
    write(spath, JSON.stringify(svc, null, 4));
    out.push('방송 서비스: YouTube - RTMPS (스트림 키는 비어 있음)');
  } else out.push('방송 서비스: 있던 설정 그대로 (' + (svc.settings.service || svc.type) + ')');
  if (!hasKey) warn.push('스트림 키가 아직 없습니다. 사람이 OBS 설정 > 방송 > 스트림 키에 유튜브 「고정 스트림 키」를 넣어야 합니다.');

  return '끝났습니다.\n프로필: ' + profDir + '\n' + out.join('\n') + (warn.length ? '\n\n확인할 것:\n- ' + warn.join('\n- ') : '') + '\n백업: ' + backup;
}
