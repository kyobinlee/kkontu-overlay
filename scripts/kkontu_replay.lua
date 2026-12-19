--[[
  꼰투 인스턴트 리플레이 (kkontu_replay.lua)  v0.2  2026-11-26

  v0.2 (운영 패널 panel.html 과 「kkontu_명령」 소스 설정으로 주고받음: 패널 → rp_cmd/rp_arg/rp_n, 스크립트 → rp_state/rp_out_n)
    · 저장한 파일마다 경기·라운드 꼬리표 (패널이 라운드 시작 때 알려 줌) → 「이번 라운드 전부」(설정 속도 50%), 「경기 전체」(100%)
    · 파일마다 틀기/안 틀기 (패널 목록의 체크)
    · 리플레이 카메라 고르기 = 그 카메라의 Source Record 필터 켜기/끄기, 저장 길이(기본 4초)·폴더·파일 이름(카메라 이름) 맞추기
    · 「지금 장면 안에서 소스 켜기」 방식에도 전환 효과 (스팅어/페이드)

  지금 구조:  Source Record 필터(카메라별 10초 버퍼, Ctrl+H 저장)
            → 리플레이 폴더에 mkv
            → 「Directory watch media」 필터가 「하이라이트」 미디어 소스에 최신 파일을 넣음
            → 사람이 「하이라이트」 눈을 켜고(50% 속도) 끝나면 끔
  이 스크립트가 대신하는 것:
    · 폴더 감시 (파일 쓰기가 끝났는지 크기로 확인한 뒤 목록에 올림)
    · 저장 → 새 파일이 들어오면 바로 재생 → 끝나면 자동으로 숨기기/원래 장면 복귀
    · 이전/다음 리플레이 고르기, 속도 바꾸기
    · 같은 순간에 여러 카메라가 저장한 파일을 한 「순간」으로 묶어 앵글 차례 재생
    · 이번 방송에서 저장한 리플레이로 「하이라이트 묶음」(VLC) 재생 목록 만들기
    · Source Record 필터들의 저장 폴더·파일 이름(카메라 이름 붙이기)을 한 번에 맞추기

  설치: OBS > 도구 > 스크립트 > + > 이 파일.  단축키는 설정 > 단축키 에서 「리플레이:」로 시작하는 항목.
  웹소켓/HTML 패널에서 부를 때 단축키 이름: kkontu_replay.save_play / play_last / prev / next / stop / reel / speed
]]

local obs = obslua

-- ───────────────────────── 설정값 ─────────────────────────
local cfg = {
    folder = "",
    media = "하이라이트",
    mode = "item",          -- item: 지금 장면 안에서 소스 보이기 / scene: 리플레이 장면으로 전환
    replay_scene = "",
    speed = 50,
    auto_play = false,       -- 저장 버튼 없이도 새 파일이 들어오면 바로 재생
    auto_return = true,
    hold_ms = 300,           -- 재생이 끝나고 숨기기/복귀까지 기다리는 시간
    save_mode = "inject",    -- inject: Source Record 저장 키를 스크립트가 대신 누름 / none: 같은 키에 묶어 함께 누름 / obs: OBS 기본 리플레이 버퍼
    inject_key = "Ctrl+H",
    group_sec = 3,           -- 이 초 안에 저장된 파일은 같은 순간(여러 앵글)
    angles = "first",        -- first: 앵글 하나만 / all: 앵글 차례로
    prefer_angle = "",       -- first 일 때 파일 이름에 이 글자가 든 앵글을 먼저
    reel_source = "하이라이트 묶음",
    audio_src = "",          -- 리플레이에 같이 녹음할 소리 소스 (비우면 카메라 자체 소리 = 보통 무음)
    reel_count = 0,          -- 0 이면 이번 세션 전부
    ext = "mkv,mp4,mov",
    round_max = 0,           -- (옛 설정) 지금은 이번 라운드에 저장한 것 중 체크된 것을 모두 튼다
    save_sec = 4,            -- Source Record 리플레이 버퍼 길이(초)
    item_tr = "stinger",     -- 소스 켜기 방식의 전환: stinger(프로그램 전환의 스팅어 복사) / fade / none
    tr_ms = 400,
    dip_ms = 300,            -- 여러 클립을 이어 틀 때 클립 사이를 이 시간 동안 어둡게 넘긴다 (0 = 끔, 바로 바뀜)
    hide_ms = 700,           -- 리플레이가 끝나거나 끌 때: 「하이라이트」 스팅어 없이 이 시간 동안 서서히 원래 화면으로
}
local CMD_SOURCE = "kkontu_명령"

-- ───────────────────────── 상태 ─────────────────────────
local files = {}            -- path -> {path,name,t,size,stable,ready,session}
local ready_list = {}       -- 쓰기 끝난 파일, 이름순
local moments = {}          -- { {t=, files={...}} , ... } 시간순
local cursor = 0            -- 지금 고른 순간 번호
local queue = {}            -- 재생 대기 중인 파일
local playing = false
local play_started = 0
local ended_at = nil
local pending_save_at = nil -- 저장을 요청한 시각(os.time)
local prev_scene_name = nil
local speed_override = nil
local tick_n = 0
local injecting = false
local requests = {}         -- 단축키 스레드 → 타이머로 넘기는 요청
local loaded_at = os.time()
local round_mark = nil      -- 「라운드 시작 표시」를 누른 시각(os.time)
local marks = {}            -- { {t=, m=, r=} } 라운드가 시작된 시각과 경기·라운드
local cur_m, cur_r = 1, 1   -- 지금 경기·라운드
local cur_seq = 0           -- 라운드를 새로 시작할 때마다 1씩 는다 (「현재 라운드」 묶음의 기준)
local play_speed = nil      -- 이번 재생 묶음의 속도 (nil 이면 설정값)
local now_name = nil        -- 지금 재생 중인 파일
local dirty = true          -- 패널에 목록을 다시 보내야 함
local last_rp_n = nil
local out_n = 0
local ready_at = nil        -- 장면 모음이 다 읽힌 뒤(소스를 건드려도 되는 때)
local synced = false
local tr_show, tr_hide = nil, nil
local seen_play = false     -- 이번 파일이 실제로 재생되기 시작한 것을 봤는지
local dip = nil             -- 클립 사이 어둡게 넘기는 중: { phase = "out" | "wait" | "in", t0 = }
local DIP_NAME = "꼰투 리플레이 클립 전환"
local audio_prev_muted = nil -- 「오늘 하이라이트 전체」 동안 리플레이 소스의 음소거를 풀기 전 상태 (nil = 손대지 않음)
local stop_media_at = nil   -- 숨기는 전환이 끝난 뒤에 미디어를 멈출 시각

local function now() return obs.os_gettime_ns() / 1e9 end

local hotkeys = {}
local HOTKEYS = {
    { "kkontu_replay.save_play", "리플레이: 저장하고 바로 재생", "save_play" },
    { "kkontu_replay.play_last", "리플레이: 마지막 것 다시 재생", "play_last" },
    { "kkontu_replay.prev",      "리플레이: 이전 순간",          "prev" },
    { "kkontu_replay.next",      "리플레이: 다음 순간",          "next" },
    { "kkontu_replay.stop",      "리플레이: 멈추고 숨기기/복귀",  "stop" },
    { "kkontu_replay.reel",      "리플레이: 하이라이트 묶음 갱신", "reel" },
    { "kkontu_replay.speed",     "리플레이: 속도 설정값↔100% 전환", "speed" },
    { "kkontu_replay.save",      "리플레이: 저장만 (저장 키를 대신 누름)", "save" },
    { "kkontu_replay.round_mark", "리플레이: 라운드 시작 표시",      "round_mark" },
    { "kkontu_replay.play_round", "리플레이: 이번 라운드 저장분 모두 재생", "play_round" },
    { "kkontu_replay.play_match", "리플레이: 이 경기 저장분 모두 재생 (100%)", "play_match" },
    { "kkontu_replay.play_today", "리플레이: 오늘 저장분 모두 재생 (100%, 소리 포함)", "play_today" },
}

local function log(fmt, ...)
    obs.script_log(obs.LOG_INFO, string.format(fmt, ...))
end

-- ───────────────────────── 파일 이름·시간 ─────────────────────────
-- 「2026-10-31 15-15-29.mkv」, 「2026-10-31 15-15-29 캠2.mkv」 모두 읽는다
local function name_time(name)
    local y, mo, d, h, mi, s = name:match("(%d%d%d%d)%-(%d%d)%-(%d%d)[ _T](%d%d)%-(%d%d)%-(%d%d)")
    if not y then return nil end
    return os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d),
                     hour = tonumber(h), min = tonumber(mi), sec = tonumber(s) })
end

-- 파일 이름에서 카메라 이름 (「2026-11-26 21-04-36 blackmagic2.mkv」 → blackmagic2)
local function cam_of(name)
    local base = name:gsub("%.[^%.]+$", "")
    local rest = base:gsub("^%d%d%d%d%-%d%d%-%d%d[ _T]%d%d%-%d%d%-%d%d%s*", "")
    return rest
end

-- 저장 시각으로 그 파일이 몇 경기 몇 라운드 것인지 정한다
local function tag(f)
    local t = f.t or os.time()
    local m, r, q = cur_m, cur_r, cur_seq
    for _, mk in ipairs(marks) do
        if mk.t <= t + 1 then m, r, q = mk.m, mk.r, mk.seq end
    end
    f.m, f.r, f.seq, f.on, f.cam = m, r, q, true, cam_of(f.name)
    dirty = true
end

local function ext_ok(name)
    local e = (name:match("%.([^%.]+)$") or ""):lower()
    for x in cfg.ext:gmatch("[^,%s]+") do
        if x:lower() == e then return true end
    end
    return false
end

local function rebuild_moments()
    table.sort(ready_list, function(a, b)
        local ta, tb = a.t or 0, b.t or 0
        if ta ~= tb then return ta < tb end
        return a.name < b.name
    end)
    moments = {}
    local cur = nil
    for _, f in ipairs(ready_list) do
        local t = f.t or 0
        if cur and math.abs(t - cur.last) <= cfg.group_sec then
            table.insert(cur.files, f)
            cur.last = t
        else
            cur = { t = t, last = t, files = { f } }
            table.insert(moments, cur)
        end
    end
end

-- 폴더를 읽어 새 파일을 찾고, 크기가 두 번 연속 같으면 쓰기가 끝난 것으로 본다
local function scan(first)
    if cfg.folder == "" then return false end
    local dir = obs.os_opendir(cfg.folder)
    if dir == nil then return false end
    local seen = {}
    local changed = false
    while true do
        local ent = obs.os_readdir(dir)
        if ent == nil then break end
        local name = ent.d_name
        if not ent.directory and name ~= "." and name ~= ".." and ext_ok(name) then
            local path = cfg.folder .. "/" .. name
            seen[path] = true
            local size = obs.os_get_file_size(path)
            local f = files[path]
            if f == nil then
                f = { path = path, name = name, t = name_time(name), size = size, stable = 0,
                      ready = false, session = not first }
                files[path] = f
                if first then
                    f.ready = true
                    table.insert(ready_list, f)
                    changed = true
                end
            elseif not f.ready then
                if size > 0 and size == f.size then
                    f.stable = f.stable + 1
                    if f.stable >= 2 then
                        f.ready = true
                        table.insert(ready_list, f)
                        changed = true
                        tag(f)
                        log("새 리플레이: %s (%d경기 %dR)", name, f.m, f.r)
                    end
                else
                    f.stable = 0
                    f.size = size
                end
            end
        end
    end
    obs.os_closedir(dir)
    -- 지워진 파일 정리
    for path, f in pairs(files) do
        if not seen[path] then
            files[path] = nil
            for i, r in ipairs(ready_list) do
                if r == f then table.remove(ready_list, i) break end
            end
            changed = true
            dirty = true
        end
    end
    if changed then rebuild_moments() end
    return changed
end

-- ───────────────────────── 장면·소스 다루기 ─────────────────────────
local function with_source(name, fn)
    local src = obs.obs_get_source_by_name(name)
    if src == nil then return nil end
    local ok, r = pcall(fn, src)
    obs.obs_source_release(src)
    if not ok then log("오류: %s", tostring(r)) end
    return r
end

-- 송출(프로그램)에 실제로 걸린 장면. 스튜디오 모드의 장면 복제 모드에서도 송출 쪽 사본을 잡는다
local function with_program_scene(fn)
    local tr = obs.obs_get_output_source(0)
    if tr == nil then return nil end
    local src = nil
    if obs.obs_source_get_type(tr) == obs.OBS_SOURCE_TYPE_TRANSITION then
        src = obs.obs_transition_get_active_source(tr)
    else
        src = tr
        tr = nil
    end
    local r = nil
    if src ~= nil then
        local scene = obs.obs_scene_from_source(src)
        if scene ~= nil then
            local ok, res = pcall(fn, scene, src)
            if ok then r = res else log("오류: %s", tostring(res)) end
        end
        obs.obs_source_release(src)
    end
    if tr ~= nil then obs.obs_source_release(tr) end
    return r
end

-- 소스 켜기 방식에서도 전환 효과가 걸리게, 리플레이 소스 항목의 보이기/숨기기 전환을 정해 둔다
local function make_transition(tag_name, kind)
    local tr = nil
    if kind == "stinger" then
        local list = obs.obs_frontend_get_transitions()
        if list ~= nil then
            for _, t in ipairs(list) do
                if tr == nil and obs.obs_source_get_unversioned_id(t) == "obs_stinger_transition" then
                    local st = obs.obs_source_get_settings(t)
                    tr = obs.obs_source_create_private("obs_stinger_transition", "꼰투 리플레이 " .. tag_name, st)
                    obs.obs_data_release(st)
                end
            end
            obs.source_list_release(list)
        end
    end
    if tr == nil then tr = obs.obs_source_create_private("fade_transition", "꼰투 리플레이 " .. tag_name, nil) end
    return tr
end

local function drop_transitions()
    if tr_show ~= nil then obs.obs_source_release(tr_show) tr_show = nil end
    if tr_hide ~= nil then obs.obs_source_release(tr_hide) tr_hide = nil end
end

local function apply_item_transition(item)
    local ok, err = pcall(function()
        if cfg.item_tr == "none" then
            obs.obs_sceneitem_set_transition(item, true, nil)
            obs.obs_sceneitem_set_transition(item, false, nil)
            return
        end
        -- 띄울 때는 고른 전환(기본 스팅어 「하이라이트」), 끝날 때는 스팅어 없이 페이드로만 돌아간다
        -- (2026-11-28 사용자: 「끝날땐 하이라이트 안보여야돼」)
        if tr_show == nil then tr_show = make_transition("보이기", cfg.item_tr) end
        if tr_hide == nil then tr_hide = make_transition("숨기기", "fade") end
        obs.obs_sceneitem_set_transition(item, true, tr_show)
        obs.obs_sceneitem_set_transition(item, false, tr_hide)
        obs.obs_sceneitem_set_transition_duration(item, true, cfg.tr_ms)
        obs.obs_sceneitem_set_transition_duration(item, false, cfg.hide_ms)
    end)
    if not ok then log("전환 효과를 걸지 못했다: %s", tostring(err)) end
end

local function set_item_visible(visible)
    return with_program_scene(function(scene)
        local item = obs.obs_scene_find_source_recursive(scene, cfg.media)
        if item == nil then return false end
        apply_item_transition(item)
        obs.obs_sceneitem_set_visible(item, visible)
        return true
    end)
end

local function current_scene_name()
    local s = obs.obs_frontend_get_current_scene()
    if s == nil then return nil end
    local n = obs.obs_source_get_name(s)
    obs.obs_source_release(s)
    return n
end

local function switch_scene(name)
    if name == nil or name == "" then return end
    with_source(name, function(src) obs.obs_frontend_set_current_scene(src) end)
end

local function show_replay()
    if cfg.mode == "scene" and cfg.replay_scene ~= "" then
        local cur = current_scene_name()
        if cur ~= cfg.replay_scene then
            prev_scene_name = cur
            switch_scene(cfg.replay_scene)
        end
    else
        if not set_item_visible(true) then
            log("송출 장면에 「%s」 소스가 없다 — 장면에 넣거나 표시 방식을 「장면 전환」으로", cfg.media)
        end
    end
end

local function hide_replay()
    if cfg.mode == "scene" and cfg.replay_scene ~= "" then
        if prev_scene_name and current_scene_name() == cfg.replay_scene then
            switch_scene(prev_scene_name)
        end
        prev_scene_name = nil
    else
        set_item_visible(false)
    end
end

local function load_file(path)
    with_source(cfg.media, function(src)
        local s = obs.obs_data_create()
        obs.obs_data_set_string(s, "local_file", path)
        obs.obs_data_set_bool(s, "is_local_file", true)
        obs.obs_data_set_bool(s, "looping", false)
        obs.obs_data_set_bool(s, "restart_on_activate", true)
        -- 끝나도 마지막 장면을 그대로 둔다: 끝나자마자 화면이 비면 숨기는 전환이 걸리기 전에 뚝 끊겨 보인다
        obs.obs_data_set_bool(s, "clear_on_media_end", false)
        obs.obs_data_set_int(s, "speed_percent", play_speed or speed_override or cfg.speed)
        obs.obs_source_update(src, s)
        obs.obs_data_release(s)
        obs.obs_source_media_restart(src)
    end)
end

-- 리플레이 소스를 어둡게(1) / 원래대로(0). 색 보정 필터의 밝기를 쓴다. 문제가 생기면 이 기능만 끈다
local function set_dip(v)
    if cfg.dip_ms <= 0 then return end
    with_source(cfg.media, function(src)
        local ok, err = pcall(function()
            local f = obs.obs_source_get_filter_by_name(src, DIP_NAME)
            if f == nil then
                if v <= 0 then return end
                f = obs.obs_source_create_private("color_filter_v2", DIP_NAME, nil)
                if f == nil then error("색 보정 필터를 만들지 못함") end
                obs.obs_source_filter_add(src, f)
            end
            -- 밝기를 빼면(brightness) 어두운 곳만 먼저 꺼지고 초록·파랑 같은 진한 색만 남아 이상하게 보였다 (2026-11-28 방송).
            -- 색 곱하기(color_multiply)는 모든 색을 같은 비율로 줄여 고르게 어두워진다. 값은 회색 한 칸(0~255)을 R·G·B 에 똑같이.
            local g = math.floor(255 * (1 - math.max(0, math.min(1, v))) + 0.5)
            local s = obs.obs_data_create()
            obs.obs_data_set_double(s, "brightness", 0)
            obs.obs_data_set_int(s, "color_multiply", 0xFF000000 + g * 65536 + g * 256 + g)
            obs.obs_source_update(f, s)
            obs.obs_data_release(s)
            obs.obs_source_release(f)
        end)
        if not ok then
            cfg.dip_ms = 0
            log("클립 사이 전환을 끈다 (필터 오류: %s)", tostring(err))
        end
    end)
end

-- 리플레이 소스 소리: 평소에는 음소거(현장 소리 없이 화면만). 「오늘 하이라이트 전체」 때만 풀었다가 끝나면 되돌린다
local function audio_on()
    with_source(cfg.media, function(src)
        if audio_prev_muted == nil then audio_prev_muted = obs.obs_source_muted(src) end
        obs.obs_source_set_muted(src, false)
    end)
end

local function audio_restore()
    if audio_prev_muted == nil then return end
    local prev = audio_prev_muted
    audio_prev_muted = nil
    with_source(cfg.media, function(src) obs.obs_source_set_muted(src, prev) end)
end

local function play_next_in_queue()
    local f = table.remove(queue, 1)
    if f == nil then return false end
    load_file(f.path)
    seen_play = false
    playing = true
    play_started = now()
    ended_at = nil
    now_name = f.name
    stop_media_at = nil
    dirty = true
    log("재생: %s (속도 %d%%)", f.name, play_speed or speed_override or cfg.speed)
    return true
end

local function pick_angles(m)
    if cfg.angles == "all" then
        local q = {}
        for _, f in ipairs(m.files) do table.insert(q, f) end
        return q
    end
    if cfg.prefer_angle ~= "" then
        for _, f in ipairs(m.files) do
            if f.name:find(cfg.prefer_angle, 1, true) then return { f } end
        end
    end
    return { m.files[1] }
end

local function play_moment(i)
    if #moments == 0 then log("리플레이 파일이 아직 없다") return end
    if i < 1 then i = 1 end
    if i > #moments then i = #moments end
    cursor = i
    audio_restore()
    play_speed = nil
    dip = nil set_dip(0)
    queue = pick_angles(moments[i])
    if play_next_in_queue() then show_replay() end
end

-- 꼬리표로 고른 파일들을 저장 순서대로 이어서 재생한다 (체크를 끈 것은 빼고)
local function play_tagged(m, r, speed, label)
    local list = {}
    for _, f in ipairs(ready_list) do
        if f.session and f.on and f.m == m and (r == nil or f.r == r) then table.insert(list, f) end
    end
    if #list == 0 then log("%s: 틀 리플레이가 없다", label) return false end
    audio_restore()
    queue = list
    play_speed = speed
    dip = nil set_dip(0)
    cursor = #moments
    log("%s 리플레이 %d개 재생 (속도 %d%%)", label, #list, speed or cfg.speed)
    if play_next_in_queue() then show_replay() end
    return true
end

-- 지금 라운드(마지막으로 「라운드 시작」한 뒤)에 저장한 것 전부 (설정 속도, 기본 50%)
local function play_round()
    local list = {}
    for _, f in ipairs(ready_list) do
        if f.session and f.on and f.seq == cur_seq then table.insert(list, f) end
    end
    local label = string.format("%d경기 %d라운드", cur_m, cur_r)
    if #list == 0 then log("%s: 틀 리플레이가 없다", label) return false end
    audio_restore()
    queue = list
    play_speed = cfg.speed
    dip = nil set_dip(0)
    cursor = #moments
    log("%s 리플레이 %d개 재생 (속도 %d%%)", label, #list, cfg.speed)
    if play_next_in_queue() then show_replay() end
    return true
end

-- 그 경기에서 저장한 것 전부 (100%)
local function play_match(m)
    m = m or cur_m
    return play_tagged(m, nil, 100, string.format("%d경기 전체", m))
end

-- 그날 저장한 리플레이 전부를 저장 순서대로, 100% 속도에 녹음된 소리까지 (경기가 모두 끝난 뒤 하이라이트)
-- day: "YYYY-MM-DD" (비우면 오늘). 스크립트를 다시 읽어 꼬리표가 없어진 파일도 날짜로 고른다. 체크를 끈 것은 뺀다
local function play_today(day)
    if day == nil or day == "" then day = os.date("%Y-%m-%d") end
    local list = {}
    for _, f in ipairs(ready_list) do
        if f.t and os.date("%Y-%m-%d", f.t) == day and f.on ~= false then table.insert(list, f) end
    end
    if #list == 0 then log("%s 에 저장한 리플레이가 없다", day) return false end
    audio_restore()
    queue = list
    play_speed = 100
    dip = nil set_dip(0)
    cursor = #moments
    audio_on()
    log("%s 하이라이트 전체 %d개 재생 (속도 100%%, 소리 켬)", day, #list)
    if play_next_in_queue() then show_replay() end
    return true
end

local function set_mark(m, r)
    cur_m, cur_r = m, r
    cur_seq = cur_seq + 1
    table.insert(marks, { t = os.time(), m = m, r = r, seq = cur_seq })
    round_mark = os.time()
    dirty = true
    log("라운드 시작 표시: %d경기 %dR %s", m, r, os.date("%H:%M:%S"))
end

local function stop_replay()
    queue = {}
    dip = nil
    audio_restore()
    -- 먼저 전환을 걸어 숨기고, 전환이 지나간 뒤에 미디어를 멈춘다 (바로 멈추면 화면이 비어 뚝 끊긴다)
    if playing then
        hide_replay()
        stop_media_at = now() + (cfg.hide_ms + 300) / 1000
    else
        with_source(cfg.media, function(src) obs.obs_source_media_stop(src) end)
    end
    playing = false
    ended_at = nil
    play_speed = nil
    now_name = nil
    dirty = true
end

local function build_reel()
    local list = {}
    for _, f in ipairs(ready_list) do
        if f.session then table.insert(list, f) end
    end
    if #list == 0 then list = ready_list end
    local from = 1
    if cfg.reel_count > 0 and #list > cfg.reel_count then from = #list - cfg.reel_count + 1 end
    local ok = with_source(cfg.reel_source, function(src)
        local arr = obs.obs_data_array_create()
        for i = from, #list do
            local it = obs.obs_data_create()
            obs.obs_data_set_string(it, "value", list[i].path)
            obs.obs_data_set_bool(it, "hidden", false)
            obs.obs_data_set_bool(it, "selected", false)
            obs.obs_data_array_push_back(arr, it)
            obs.obs_data_release(it)
        end
        local s = obs.obs_data_create()
        obs.obs_data_set_array(s, "playlist", arr)
        obs.obs_source_update(src, s)
        obs.obs_data_release(s)
        obs.obs_data_array_release(arr)
        return true
    end)
    if ok then log("하이라이트 묶음 갱신: %d개", #list - from + 1)
    else log("「%s」 소스를 찾지 못했다", cfg.reel_source) end
end

-- ───────────────────────── 저장 ─────────────────────────
local function parse_combo(text)
    local mods, key = 0, nil
    for part in text:gmatch("[^%+]+") do
        local p = part:gsub("^%s+", ""):gsub("%s+$", "")
        local u = p:upper()
        if u == "CTRL" or u == "CONTROL" then mods = mods + obs.INTERACT_CONTROL_KEY
        elseif u == "SHIFT" then mods = mods + obs.INTERACT_SHIFT_KEY
        elseif u == "ALT" or u == "OPTION" or u == "OPT" then mods = mods + obs.INTERACT_ALT_KEY
        elseif u == "CMD" or u == "COMMAND" then mods = mods + obs.INTERACT_COMMAND_KEY
        else key = "OBS_KEY_" .. u end
    end
    return mods, key
end

local function inject_key(text)
    local mods, key = parse_combo(text)
    if not key then return false end
    local ok, err = pcall(function()
        local combo = obs.obs_key_combination()
        combo.modifiers = mods
        combo.key = obs.obs_key_from_name(key)
        injecting = true
        obs.obs_hotkey_inject_event(combo, true)
        obs.obs_hotkey_inject_event(combo, false)
        injecting = false
    end)
    injecting = false
    if not ok then log("단축키 대신 누르기 실패: %s", tostring(err)) end
    return ok
end

local function request_save()
    if cfg.save_mode == "obs" then
        if obs.obs_frontend_replay_buffer_active() then
            obs.obs_frontend_replay_buffer_save()
        else
            log("OBS 기본 리플레이 버퍼가 꺼져 있다")
        end
    elseif cfg.save_mode == "inject" then
        inject_key(cfg.inject_key)
    end
    -- none: Source Record 단축키(Ctrl+H)를 같은 키에 묶어 두면 함께 눌린다
    pending_save_at = os.time()
end

-- ───────────────────────── 리플레이 카메라 (Source Record 필터) ─────────────────────────
-- 카메라 소스마다 Source Record 필터를 찾는다. 저장 키가 걸린 필터가 있으면 그것만 다룬다 (안 쓰는 옛 필터는 건드리지 않음)
local SR_NAMES = { "Source Record", "Source Record 2", "Source Record 3", "Source Record 4", "Source Record 5", "Source Record 6" }
local function get_cams()
    local cams = {}
    local sources = obs.obs_enum_sources()
    if sources == nil then return cams end
    for _, src in ipairs(sources) do
        local sname = obs.obs_source_get_name(src)
        local found = {}
        for _, fname in ipairs(SR_NAMES) do
            local flt = obs.obs_source_get_filter_by_name(src, fname)
            if flt ~= nil then
                if obs.obs_source_get_unversioned_id(flt) == "source_record_filter" then
                    local st = obs.obs_source_get_settings(flt)
                    local hk = obs.obs_data_get_obj(st, "replay_hotkeys")
                    local n = 0
                    if hk ~= nil then
                        local arr = obs.obs_data_get_array(hk, "ReplayBuffer.Save")
                        if arr ~= nil then n = obs.obs_data_array_count(arr) obs.obs_data_array_release(arr) end
                        obs.obs_data_release(hk)
                    end
                    obs.obs_data_release(st)
                    table.insert(found, { fname = fname, hk = n > 0, enabled = obs.obs_source_enabled(flt) })
                end
                obs.obs_source_release(flt)
            end
        end
        if #found > 0 then
            local use = {}
            for _, x in ipairs(found) do if x.hk then table.insert(use, x) end end
            if #use == 0 then use = found end
            local on = false
            for _, x in ipairs(use) do if x.enabled then on = true end end
            table.insert(cams, { name = sname, filters = use, on = on })
        end
    end
    obs.source_list_release(sources)
    table.sort(cams, function(a, b) return a.name < b.name end)
    return cams
end

-- want: nil 이면 켜고 끄는 것은 그대로 두고 설정만 맞춘다. { [카메라 이름]=true } 면 그 카메라만 켠다
local function apply_cams(want)
    local n = 0
    for _, cam in ipairs(get_cams()) do
        with_source(cam.name, function(src)
            for _, x in ipairs(cam.filters) do
                local flt = obs.obs_source_get_filter_by_name(src, x.fname)
                if flt ~= nil then
                    local st = obs.obs_data_create()
                    if cfg.folder ~= "" then obs.obs_data_set_string(st, "path", cfg.folder) end
                    obs.obs_data_set_string(st, "filename_formatting", "%CCYY-%MM-%DD %hh-%mm-%ss " .. cam.name)
                    obs.obs_data_set_int(st, "replay_duration", cfg.save_sec)
                    -- 키프레임을 1초마다: 기본(약 4초마다)이면 저장분이 키프레임에서 시작하느라 길이가 1.5~7.6초로 들쭉날쭉했다
                    -- (2026-11-28 실측. 짧게 저장된 클립은 전환만 나오고 바로 끝나 보였다)
                    obs.obs_data_set_int(st, "keyint_sec", 1)
                    -- 카메라 소스에는 소리가 없어 저장분이 무음이었다 (2026-11-28 저장분 46개 전부 -91dB).
                    -- 소리 소스를 정해 두면 그 소리(해설·현장 마이크)를 같이 녹음한다 → 「오늘 하이라이트 전체」에서 나온다
                    if cfg.audio_src ~= "" then
                        obs.obs_data_set_bool(st, "different_audio", true)
                        obs.obs_data_set_string(st, "audio_source", cfg.audio_src)
                    end
                    obs.obs_data_set_bool(st, "replay_buffer", true)
                    obs.obs_source_update(flt, st)
                    obs.obs_data_release(st)
                    if want ~= nil then obs.obs_source_set_enabled(flt, want[cam.name] == true) end
                    obs.obs_source_release(flt)
                    n = n + 1
                end
            end
        end)
    end
    dirty = true
    log("Source Record 필터 %d개: 저장 %d초·폴더·파일 이름(카메라 이름) 맞춤%s", n, cfg.save_sec, want and ", 카메라 선택 반영" or "")
end

-- 켜져 있는 Source Record 필터를 껐다 켜서 녹화 인코더를 다시 시작시킨다.
-- 필터 설정(키프레임 간격 등)은 돌고 있는 인코더에는 먹지 않고, 다시 시작할 때 적용된다
-- (2026-11-28: keyint_sec=1 을 넣어도 저장분의 키프레임이 4.17초 간격 그대로였다).
local function restart_filters()
    local n = 0
    for _, cam in ipairs(get_cams()) do
        with_source(cam.name, function(src)
            for _, x in ipairs(cam.filters) do
                local flt = obs.obs_source_get_filter_by_name(src, x.fname)
                if flt ~= nil then
                    if obs.obs_source_enabled(flt) then
                        obs.obs_source_set_enabled(flt, false)
                        obs.obs_source_set_enabled(flt, true)
                        n = n + 1
                    end
                    obs.obs_source_release(flt)
                end
            end
        end)
    end
    log("Source Record 필터 %d개를 다시 시작했다 (새 설정 적용)", n)
end

-- ───────────────────────── 운영 패널과 주고받기 ─────────────────────────
local function jstr(v)
    local t = tostring(v):gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" else return " " end
    end)
    return '"' .. t .. '"'
end

local function report()
    local src = obs.obs_get_source_by_name(CMD_SOURCE)
    if src == nil then return end      -- kkontu_keys.lua 가 만든다. 없으면 패널도 없다
    local parts = {}
    for _, c in ipairs(get_cams()) do
        table.insert(parts, string.format('{"name":%s,"on":%s}', jstr(c.name), c.on and "true" or "false"))
    end
    local fl = {}
    for _, f in ipairs(ready_list) do
        if f.session and f.m then
            table.insert(fl, string.format('{"name":%s,"cam":%s,"t":%s,"m":%d,"r":%d,"q":%d,"on":%s}',
                jstr(f.name), jstr(f.cam or ""), jstr(f.t and os.date("%H:%M:%S", f.t) or ""), f.m, f.r, f.seq or 0, f.on and "true" or "false"))
        end
    end
    local json = string.format('{"m":%d,"r":%d,"seq":%d,"sec":%d,"folder":%s,"speed":%d,"media":%s,"playing":%s,"cams":[%s],"files":[%s]}',
        cur_m, cur_r, cur_seq, cfg.save_sec, jstr(cfg.folder or ""), cfg.speed, jstr(cfg.media or ""), now_name and jstr(now_name) or "null", table.concat(parts, ","), table.concat(fl, ","))
    out_n = out_n + 1
    local st = obs.obs_data_create()
    obs.obs_data_set_string(st, "rp_state", json)
    obs.obs_data_set_int(st, "rp_out_n", out_n)
    obs.obs_source_update(src, st)
    obs.obs_data_release(st)
    obs.obs_source_release(src)
    dirty = false
end

local function panel_command(cmd, arg)
    if cmd == "mark" then
        local m, r = arg:match("^(%d+),(%d+)$")
        if m then set_mark(tonumber(m), tonumber(r)) end
    elseif cmd == "match" then
        -- 다음 경기의 양선수 소개가 나올 때: 「현재 경기」·「현재 라운드」 묶음을 비운다
        local m = tonumber(arg)
        if m and m ~= cur_m then set_mark(m, 1) end
    elseif cmd == "play_round" then play_round()
    elseif cmd == "play_match" then play_match(tonumber(arg))
    elseif cmd == "play_today" then play_today(arg)
    elseif cmd == "toggle" then
        local on, name = arg:match("^([01])|(.+)$")
        for _, f in ipairs(ready_list) do
            if f.name == name then f.on = on == "1" dirty = true end
        end
    elseif cmd == "cams" then
        local want = {}
        for name in arg:gmatch("[^\n]+") do want[name] = true end
        apply_cams(want)
    elseif cmd == "sync" then apply_cams(nil)
    elseif cmd == "media" then
        -- 패널 「이 PC의 OBS 소스 고르기」: PC마다 다른 리플레이 미디어 소스 이름 (OBS 를 닫을 때 스크립트 설정에도 저장)
        if arg ~= "" and arg ~= cfg.media then
            cfg.media = arg
            log("리플레이 미디어 소스: %s (패널에서 고름)", arg)
        end
        dirty = true
    elseif cmd == "list" then dirty = true
    end
end

local function poll_panel()
    local src = obs.obs_get_source_by_name(CMD_SOURCE)
    if src == nil then return end
    local st = obs.obs_source_get_settings(src)
    local n = obs.obs_data_get_int(st, "rp_n")
    local cmd = obs.obs_data_get_string(st, "rp_cmd")
    local arg = obs.obs_data_get_string(st, "rp_arg")
    obs.obs_data_release(st)
    obs.obs_source_release(src)
    if last_rp_n == nil then last_rp_n = n return end
    if n == last_rp_n then return end
    last_rp_n = n
    panel_command(cmd, arg)
end

-- ───────────────────────── 주기 처리 ─────────────────────────
local function handle_request(r)
    if r == "save" then
        if cfg.save_mode == "obs" then
            if obs.obs_frontend_replay_buffer_active() then obs.obs_frontend_replay_buffer_save() end
        else
            inject_key(cfg.inject_key)
        end
        log("저장 요청 (%s)", cfg.save_mode == "obs" and "OBS 리플레이 버퍼" or cfg.inject_key)
    elseif r == "round_mark" then set_mark(cur_m, #marks == 0 and cur_r or cur_r + 1)   -- 패널 없이 키로만 쓸 때: 다음 라운드
    elseif r == "play_round" then play_round()
    elseif r == "play_match" then play_match()
    elseif r == "play_today" then play_today()
    elseif r == "save_play" then request_save()
    elseif r == "play_last" then play_moment(#moments)
    elseif r == "prev" then play_moment((cursor > 1) and cursor - 1 or 1)
    elseif r == "next" then play_moment((cursor < #moments) and cursor + 1 or #moments)
    elseif r == "stop" then stop_replay()
    elseif r == "reel" then build_reel()
    elseif r == "speed" then
        if speed_override then speed_override = nil else speed_override = 100 end
        log("리플레이 속도 %d%%", speed_override or cfg.speed)
    end
end

local function tick()
    while #requests > 0 do handle_request(table.remove(requests, 1)) end

    tick_n = tick_n + 1
    -- 장면 모음이 다 읽힌 뒤부터(켜고 8초 뒤) 패널과 주고받고, Source Record 설정을 한 번 맞춘다
    if ready_at == nil and tick_n > 80 then ready_at = now() end
    if ready_at ~= nil then
        if not synced then synced = true apply_cams(nil) end
        if tick_n % 3 == 0 then poll_panel() end
        if dirty and tick_n % 5 == 0 then report() end
    end
    if tick_n % 5 == 0 then
        local before = #moments
        if scan(false) and #moments > 0 then
            local newest = moments[#moments]
            local fresh = newest.t == nil or newest.t >= loaded_at - 1
            if pending_save_at and (newest.t == nil or newest.t >= pending_save_at - 15) then
                -- 다른 앵글 파일이 조금 늦게 들어올 수 있어 짧게 기다렸다가 재생
                pending_save_at = nil
                play_moment(#moments)
            elseif cfg.auto_play and fresh and #moments ~= before then
                play_moment(#moments)
            end
        end
        if pending_save_at and os.time() - pending_save_at > 20 then
            log("저장 요청 뒤 20초 동안 새 파일이 없다 — Source Record 필터·폴더를 확인")
            pending_save_at = nil
        end
    end

    if stop_media_at ~= nil and now() >= stop_media_at then
        stop_media_at = nil
        if not playing then
            with_source(cfg.media, function(src) obs.obs_source_media_stop(src) end)
            set_dip(0)
        end
    end
    if playing then
        local state = with_source(cfg.media, function(src) return obs.obs_source_media_get_state(src) end)
        local since = now() - play_started
        -- 새 파일을 넣은 직후에는 앞 파일의 「끝남」 상태가 남아 있다. 파일 여는 데 1초 넘게 걸리면 그 상태를 보고
        -- 「벌써 끝났다」고 넘겨 버렸다 (전환만 나오고 영상이 바로 끝나던 문제, 2026-11-28).
        -- 이번 파일이 「재생 중」이 된 것을 본 뒤의 끝남만 끝으로 친다. 6초가 지나도 재생이 안 되면 못 여는 파일로 보고 넘긴다.
        if state == obs.OBS_MEDIA_STATE_PLAYING then seen_play = true end
        local ended = state == obs.OBS_MEDIA_STATE_ENDED or state == obs.OBS_MEDIA_STATE_STOPPED
        local over = (seen_play and ended) or (not seen_play and since > 6.0)
        if dip ~= nil then
            -- 클립 사이: 어둡게 → 다음 파일 넣기 → 재생되면 다시 밝게
            local e = (now() - dip.t0) * 1000
            if dip.phase == "out" then
                set_dip(math.min(1, e / math.max(1, cfg.dip_ms)))
                if e >= cfg.dip_ms then play_next_in_queue() dip = { phase = "wait", t0 = now() } end
            elseif dip.phase == "wait" then
                if seen_play or e > 1500 then dip = { phase = "in", t0 = now() } end
            else
                set_dip(math.max(0, 1 - e / math.max(1, cfg.dip_ms)))
                if e >= cfg.dip_ms then set_dip(0) dip = nil end
            end
        elseif over then
            if #queue > 0 then
                if cfg.dip_ms > 0 then dip = { phase = "out", t0 = now() } else play_next_in_queue() end
            else
                if ended_at == nil then ended_at = now() end
                if (now() - ended_at) * 1000 >= cfg.hold_ms then
                    playing = false
                    ended_at = nil
                    play_speed = nil
                    now_name = nil
                    dirty = true
                    audio_restore()
                    if cfg.auto_return then hide_replay() end
                end
            end
        end
    end
end

-- ───────────────────────── Source Record 필터 정리 ─────────────────────────
local function fix_source_record(props, prop)
    if cfg.folder == "" then log("리플레이 폴더부터 정하세요") return false end
    local sources = obs.obs_enum_sources()
    local n = 0
    if sources ~= nil then
        for _, src in ipairs(sources) do
            local sname = obs.obs_source_get_name(src)
            local names = { "Source Record" }
            for k = 2, 6 do table.insert(names, "Source Record " .. k) end
            for _, fname in ipairs(names) do
                local flt = obs.obs_source_get_filter_by_name(src, fname)
                if flt ~= nil then
                    if obs.obs_source_get_unversioned_id(flt) == "source_record_filter" then
                        local s = obs.obs_data_create()
                        obs.obs_data_set_string(s, "path", cfg.folder)
                        obs.obs_data_set_string(s, "filename_formatting", "%CCYY-%MM-%DD %hh-%mm-%ss " .. sname)
                        obs.obs_source_update(flt, s)
                        obs.obs_data_release(s)
                        n = n + 1
                        log("Source Record 정리: %s / %s", sname, fname)
                    end
                    obs.obs_source_release(flt)
                end
            end
        end
        obs.source_list_release(sources)
    end
    log("Source Record 필터 %d개의 폴더·파일 이름을 맞췄다", n)
    return false
end

-- ───────────────────────── OBS 스크립트 함수 ─────────────────────────
function script_description()
    return [[<b>꼰투 인스턴트 리플레이</b> v0.3<br>
저장 → 새 파일이 들어오면 바로 재생 → 끝나면 숨기기/원래 장면 복귀.<br>
같은 순간의 여러 카메라 파일을 묶고, 이전/다음·속도 전환·하이라이트 묶음 갱신을 단축키로.<br>
단축키: 설정 &gt; 단축키 &gt; 「리플레이:」 항목. 「저장하고 바로 재생」을 Source Record 와 같은 Ctrl+H 에 묶으면 됩니다.]]
end

local function add_source_list(props, key, label, kinds)
    local p = obs.obs_properties_add_list(props, key, label, obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
    local sources = obs.obs_enum_sources()
    if sources ~= nil then
        for _, src in ipairs(sources) do
            local id = obs.obs_source_get_unversioned_id(src)
            if kinds[id] then
                local n = obs.obs_source_get_name(src)
                obs.obs_property_list_add_string(p, n, n)
            end
        end
        obs.source_list_release(sources)
    end
    return p
end

function script_properties()
    local props = obs.obs_properties_create()
    obs.obs_properties_add_path(props, "folder", "리플레이 폴더", obs.OBS_PATH_DIRECTORY, "", nil)
    add_source_list(props, "media", "재생할 미디어 소스", { ffmpeg_source = true })

    local m = obs.obs_properties_add_list(props, "mode", "보여 주는 방식", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(m, "지금 장면 안에서 소스 켜기 (지금 방식, 아래 전환 효과가 걸림)", "item")
    obs.obs_property_list_add_string(m, "리플레이 장면으로 전환 (스팅어 전환)", "scene")

    local sc = obs.obs_properties_add_list(props, "replay_scene", "리플레이 장면 (장면 전환일 때)", obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
    local scenes = obs.obs_frontend_get_scene_names()
    if scenes ~= nil then
        for _, n in ipairs(scenes) do obs.obs_property_list_add_string(sc, n, n) end
    end

    local it = obs.obs_properties_add_list(props, "item_tr", "소스 켜기 방식의 전환 효과", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(it, "스팅어 (화면 전환에 쓰는 스팅어 그대로) — 띄울 때만", "stinger")
    obs.obs_property_list_add_string(it, "페이드", "fade")
    obs.obs_property_list_add_string(it, "없음 (바로 켜고 끔)", "none")
    obs.obs_properties_add_int(props, "tr_ms", "띄울 때 전환 길이 (ms, 페이드일 때)", 0, 3000, 50)
    obs.obs_properties_add_int(props, "dip_ms", "여러 클립 사이를 어둡게 넘기는 길이 (ms, 0=바로 바뀜)", 0, 1000, 50)
    obs.obs_properties_add_int(props, "hide_ms", "끝날 때·끌 때 서서히 사라지는 길이 (ms, 스팅어 없음)", 100, 3000, 50)
    obs.obs_properties_add_int(props, "save_sec", "저장 길이 (초) — Source Record 리플레이 버퍼", 1, 30, 1)
    obs.obs_properties_add_int_slider(props, "speed", "라운드 리플레이·한 개 재생 속도 % (경기 전체는 100%)", 10, 200, 5)
    obs.obs_properties_add_bool(props, "auto_play", "새 파일이 들어오면 저장 단축키 없이도 바로 재생")
    obs.obs_properties_add_bool(props, "auto_return", "끝나면 자동으로 숨기기/원래 장면 복귀")
    obs.obs_properties_add_int(props, "hold_ms", "끝난 뒤 기다림 (ms)", 0, 5000, 100)

    local sv = obs.obs_properties_add_list(props, "save_mode", "저장 방법", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(sv, "Source Record 저장 키를 스크립트가 대신 누름 (권장)", "inject")
    obs.obs_property_list_add_string(sv, "Source Record 와 같은 키에 묶어 함께 누름", "none")
    obs.obs_property_list_add_string(sv, "OBS 기본 리플레이 버퍼 (송출 화면 한 앵글)", "obs")
    obs.obs_properties_add_text(props, "inject_key", "Source Record 저장 키 (예: Ctrl+H)", obs.OBS_TEXT_DEFAULT)

    obs.obs_properties_add_int(props, "group_sec", "같은 순간으로 묶는 간격 (초)", 0, 30, 1)
    local an = obs.obs_properties_add_list(props, "angles", "여러 앵글일 때", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(an, "앵글 하나만", "first")
    obs.obs_property_list_add_string(an, "앵글을 차례로 모두", "all")
    obs.obs_properties_add_text(props, "prefer_angle", "먼저 보여 줄 앵글 (파일 이름 일부)", obs.OBS_TEXT_DEFAULT)

    add_source_list(props, "audio_src", "리플레이에 같이 녹음할 소리 소스 (해설·현장 마이크. 비우면 무음)",
        { wasapi_input_capture = true, wasapi_output_capture = true, dshow_input = true, ffmpeg_source = true,
          -- 맥: 오디오 입력·출력, 화면 녹화 소리, 캡처 장치(카메라·캡처보드)
          coreaudio_input_capture = true, coreaudio_output_capture = true, sck_audio_capture = true,
          av_capture_input = true, ["macos-avcapture"] = true, ["macos-avcapture-fast"] = true })
    add_source_list(props, "reel_source", "하이라이트 묶음 소스 (VLC)", { vlc_source = true })
    obs.obs_properties_add_int(props, "reel_count", "묶음에 넣을 최근 개수 (0=이번 방송 전부)", 0, 200, 1)
    obs.obs_properties_add_text(props, "ext", "읽을 확장자", obs.OBS_TEXT_DEFAULT)

    obs.obs_properties_add_button(props, "keypad", "명령 키보드 기본 배치 넣기 (Ctrl+Shift+Alt+F5 저장 · F6 바로 재생 · F7 멈춤 · F8 다시 재생)", function()
        local map = { ["kkontu_replay.save"] = "OBS_KEY_F5", ["kkontu_replay.save_play"] = "OBS_KEY_F6",
                      ["kkontu_replay.stop"] = "OBS_KEY_F7", ["kkontu_replay.play_last"] = "OBS_KEY_F8" }
        for name, key in pairs(map) do
            local id = hotkeys[name]
            if id then
                local arr = obs.obs_data_array_create()
                local b = obs.obs_data_create()
                obs.obs_data_set_string(b, "key", key)
                obs.obs_data_set_bool(b, "control", true)
                obs.obs_data_set_bool(b, "shift", true)
                obs.obs_data_set_bool(b, "alt", true)
                obs.obs_data_array_push_back(arr, b)
                obs.obs_data_release(b)
                obs.obs_hotkey_load(id, arr)
                obs.obs_data_array_release(arr)
            end
        end
        log("리플레이 명령 키보드 배치를 넣었다 — 저장은 스크립트가 Source Record 저장 키(Ctrl+H)를 대신 누른다")
        return false
    end)
    obs.obs_properties_add_button(props, "fix_sr", "Source Record 필터 맞추기 (저장 길이·폴더·파일 이름에 카메라 이름)", function() apply_cams(nil) restart_filters() return false end)
    obs.obs_properties_add_button(props, "rescan", "폴더 다시 읽기", function()
        files, ready_list, moments, cursor = {}, {}, {}, 0
        scan(true)
        log("리플레이 %d개, 순간 %d개", #ready_list, #moments)
        return false
    end)
    return props
end

function script_defaults(s)
    obs.obs_data_set_default_string(s, "folder", "C:/복싱영상/0. 채널기본포멧/03_생방송_시스템/02_오버레이_그래픽/9. 리플레이영상")
    obs.obs_data_set_default_string(s, "media", "하이라이트")
    obs.obs_data_set_default_string(s, "mode", "item")
    obs.obs_data_set_default_int(s, "speed", 50)
    obs.obs_data_set_default_bool(s, "auto_play", false)
    obs.obs_data_set_default_bool(s, "auto_return", true)
    obs.obs_data_set_default_int(s, "hold_ms", 300)
    obs.obs_data_set_default_string(s, "save_mode", "inject")
    obs.obs_data_set_default_string(s, "inject_key", "Ctrl+H")
    obs.obs_data_set_default_int(s, "group_sec", 3)
    obs.obs_data_set_default_string(s, "angles", "first")
    obs.obs_data_set_default_string(s, "reel_source", "하이라이트 묶음")
    obs.obs_data_set_default_int(s, "reel_count", 0)
    obs.obs_data_set_default_string(s, "ext", "mkv,mp4,mov")
    obs.obs_data_set_default_int(s, "save_sec", 4)
    obs.obs_data_set_default_string(s, "item_tr", "stinger")
    obs.obs_data_set_default_int(s, "tr_ms", 400)
    obs.obs_data_set_default_int(s, "hide_ms", 700)
    obs.obs_data_set_default_int(s, "dip_ms", 300)
    obs.obs_data_set_default_string(s, "audio_src", "마이크/Aux")
end

function script_update(s)
    local old_folder = cfg.folder
    cfg.folder = obs.obs_data_get_string(s, "folder"):gsub("\\", "/"):gsub("/$", "")
    cfg.media = obs.obs_data_get_string(s, "media")
    cfg.mode = obs.obs_data_get_string(s, "mode")
    cfg.replay_scene = obs.obs_data_get_string(s, "replay_scene")
    cfg.speed = obs.obs_data_get_int(s, "speed")
    cfg.auto_play = obs.obs_data_get_bool(s, "auto_play")
    cfg.auto_return = obs.obs_data_get_bool(s, "auto_return")
    cfg.hold_ms = obs.obs_data_get_int(s, "hold_ms")
    cfg.save_mode = obs.obs_data_get_string(s, "save_mode")
    cfg.inject_key = obs.obs_data_get_string(s, "inject_key")
    cfg.group_sec = obs.obs_data_get_int(s, "group_sec")
    cfg.angles = obs.obs_data_get_string(s, "angles")
    cfg.prefer_angle = obs.obs_data_get_string(s, "prefer_angle")
    cfg.reel_source = obs.obs_data_get_string(s, "reel_source")
    local old_audio = cfg.audio_src
    cfg.audio_src = obs.obs_data_get_string(s, "audio_src")
    if cfg.audio_src ~= old_audio then synced = false end
    cfg.reel_count = obs.obs_data_get_int(s, "reel_count")
    cfg.ext = obs.obs_data_get_string(s, "ext")
    local old_tr, old_sec = cfg.item_tr, cfg.save_sec
    cfg.save_sec = obs.obs_data_get_int(s, "save_sec")
    cfg.item_tr = obs.obs_data_get_string(s, "item_tr")
    cfg.tr_ms = obs.obs_data_get_int(s, "tr_ms")
    cfg.hide_ms = obs.obs_data_get_int(s, "hide_ms")
    cfg.dip_ms = obs.obs_data_get_int(s, "dip_ms")
    if cfg.hide_ms < 100 then cfg.hide_ms = 700 end
    if cfg.item_tr ~= old_tr then drop_transitions() end
    if cfg.save_sec ~= old_sec then synced = false end
    dirty = true
    if cfg.folder ~= old_folder then
        files, ready_list, moments, cursor = {}, {}, {}, 0
        scan(true)
        log("리플레이 폴더: %s (기존 %d개)", cfg.folder, #ready_list)
    else
        rebuild_moments()
    end
end

function script_load(s)
    for _, h in ipairs(HOTKEYS) do
        local name, desc, req = h[1], h[2], h[3]
        local id = obs.obs_hotkey_register_frontend(name, desc, function(pressed)
            if not pressed or injecting then return end
            table.insert(requests, req)
        end)
        local arr = obs.obs_data_get_array(s, name)
        local saved = arr ~= nil and obs.obs_data_array_count(arr) or 0
        obs.obs_hotkey_load(id, arr)
        obs.obs_data_array_release(arr)
        hotkeys[name] = id
        -- 스트림덱(울란지 D200)용 기본 조합: 아직 안 묶였으면 Ctrl+Shift+Alt + 9 / 0 / Q
        local dk = ({ ["kkontu_replay.play_round"] = "OBS_KEY_9", ["kkontu_replay.play_match"] = "OBS_KEY_0",
                      ["kkontu_replay.play_today"] = "OBS_KEY_Q" })[name]
        if saved == 0 and dk then
            local a2 = obs.obs_data_array_create()
            local b2 = obs.obs_data_create()
            obs.obs_data_set_string(b2, "key", dk)
            obs.obs_data_set_bool(b2, "control", true)
            obs.obs_data_set_bool(b2, "shift", true)
            obs.obs_data_set_bool(b2, "alt", true)
            obs.obs_data_array_push_back(a2, b2)
            obs.obs_data_release(b2)
            obs.obs_hotkey_load(id, a2)
            obs.obs_data_array_release(a2)
        end
    end
    obs.timer_add(tick, 100)
    log("꼰투 리플레이 시작")
end

function script_save(s)
    if cfg.media ~= "" then obs.obs_data_set_string(s, "media", cfg.media) end   -- 패널에서 고른 미디어 소스를 기억
    for name, id in pairs(hotkeys) do
        local arr = obs.obs_hotkey_save(id)
        obs.obs_data_set_array(s, name, arr)
        obs.obs_data_array_release(arr)
    end
end

function script_unload()
    obs.timer_remove(tick)
    drop_transitions()
end
