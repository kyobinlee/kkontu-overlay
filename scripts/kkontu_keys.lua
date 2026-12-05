--[[
  꼰투 방송 키 (kkontu_keys.lua)  v0.4  2026-11-26  (HTML 방식: 양선수 소개도 HTML 오버레이)

  ① UI 순서 진행기 — 경기 번호를 기억하고, 키 하나로 이 순서를 넘긴다.
       양선수 프로필(「2. 양선수 소개」 장면의 N경기 영상) → 홍 프로필 → 청 프로필 → 타이머 → 경기 끝 → 다음 경기
     경기마다 맞는 이미지·영상만 켜고 나머지 경기 것은 끄며, 필요한 장면 전환도 같이 한다.
  ② 경기 순서 변경 — 타이머까지 간 경기는 「끝난 경기」로 기억한다.
       다음 경기 = 아직 안 한 경기 중 가장 앞 번호. 순서가 바뀌면 「경기 바꾸기」로 실제 할 경기를 고른다
       (스튜디오 모드면 그 경기 양선수 프로필이 미리보기에 떠서 송출 전에 확인할 수 있다).
       예) 3·4경기가 바뀜 → 2경기 끝 → 경기 바꾸기로 4 → 4경기 끝 → 자동으로 3 → 그다음 5
  ③ 명령 키보드 8키 기본 배치: Ctrl+Shift+Alt+F1~F8 (F5~F8 은 kkontu_replay.lua)
  ④ HTML 방식일 때 카드·타이머 명령을 운영 패널(panel.html)에 전달하고, 패널의 「경기 순서」 칸에서 경기를 고르면 받는다.
     전달 길: 숨은 소스 「kkontu_명령」의 설정 (스크립트 → 패널: kk_*, 패널 → 스크립트: to_lua_*)

  Companion·웹소켓에서 부를 단축키 이름: kkontu.<명령>  (예: kkontu.ui_next)
]]

local obs = obslua
local CMD_SOURCE = "kkontu_명령"

-- 명령, 설명, 기본 키 (CSA = Ctrl+Shift+Alt)
local COMMANDS = {
    { "ui_next",      "방송: UI 다음 단계 (프로필 → 홍 → 청 → 타이머 → 경기 끝 → 다음 경기)", "CSA+F1" },
    { "ui_prev",      "방송: UI 이전 단계",                         "CSA+F2" },
    { "match_pick",   "방송: 경기 바꾸기 (남은 경기 차례로, 미리보기에 프로필)", "CSA+F3" },
    { "ui_off",       "방송: 프로필·타이머 모두 끄기",                 "CSA+F4" },
    { "ui_profile",   "방송: 양선수 프로필 (이 경기)",                nil },
    { "ui_red",       "방송: 홍 프로필 (이 경기)",                    nil },
    { "ui_blue",      "방송: 청 프로필 (이 경기)",                    nil },
    { "ui_timer",     "방송: 타이머 (이 경기)",                       nil },
    { "match_next",   "방송: 다음 경기 (안 한 경기 중 앞 번호)",        nil },
    { "match_prev",   "방송: 이전 번호 경기",                         nil },
    { "round_start",  "방송: 라운드 시작 (HTML 타이머)",               nil },
    { "wait",         "방송: 대기 시계 켜기·끄기 (HTML)",              nil },
    { "auto_toggle",  "방송: 휴식 자동 진행 켜기·끄기 (HTML)",         nil },
    { "timer_toggle", "방송: 타이머 멈춤·재개 (HTML)",                nil },
    { "rest",         "방송: 휴식 바로 시작 (HTML)",                  nil },
    { "replay_badge", "방송: REPLAY 표시 켜기·끄기 (HTML)",           nil },
    -- 스트림덱(울란지 D200)용: 패널 「경기」 박스의 단추와 같은 동작 (패널 독 + 웹소켓 연결 필요)
    { "pair_toggle",  "스트림덱: 양선수 소개 켜기·끄기",               "CSA+1" },
    { "red",          "스트림덱: 홍 카드 켜기·끄기",                   "CSA+2" },
    { "blue",         "스트림덱: 청 카드 켜기·끄기",                   "CSA+3" },
    { "timer_show",   "스트림덱: 타이머 (멈춰 있으면 라운드 시작)",     "CSA+4" },
    { "cast",         "스트림덱: 해설진 켜기·끄기",                    "CSA+6" },
    { "ad",           "스트림덱: 광고 켜기·끄기",                      "CSA+7" },
    { "rest_frame",   "스트림덱: 대기화면 (틀+시계+BGM) 켜기·끄기",     "CSA+8" },
    { "next_match",   "스트림덱: 다음 경기 (번호 +1)",                 "CSA+W" },
    { "prev_match",   "스트림덱: 이전 경기 (번호 -1)",                 "CSA+E" },
    { "clear_all",    "스트림덱: 화면 UI 모두 내리기",                 "CSA+R" },
}
local LOCAL = { ui_next = true, ui_prev = true, ui_profile = true, ui_red = true, ui_blue = true,
                ui_timer = true, ui_off = true, match_prev = true, match_next = true, match_pick = true }

local STEPS = { "ready", "profile", "red", "blue", "timer", "done" }
local STEP_LABEL = { ready = "준비", profile = "양선수 프로필", red = "홍 프로필", blue = "청 프로필",
                     timer = "타이머", done = "경기 끝" }

local cfg = {}
local hotkeys = {}
local requests = {}
local counter = 0
local cmd_src = nil
local match_no = 1
local step = 1           -- STEPS 의 번호 (1 = ready)
local played = {}        -- [경기 번호] = true  (타이머까지 간 경기)
local last_to_lua = nil
local tick_n = 0

local function log(fmt, ...) obs.script_log(obs.LOG_INFO, string.format(fmt, ...)) end

-- ───────── 키 조합 ─────────
-- "CSA+F1" → { key = "OBS_KEY_F1", control = true, shift = true, alt = true }
local function parse_key(spec)
    local mods, key = spec:match("^([CSA]*)%+(.+)$")
    if not mods then mods, key = "", spec end
    return { key = "OBS_KEY_" .. key, control = mods:find("C") ~= nil,
             shift = mods:find("S") ~= nil, alt = mods:find("A") ~= nil }
end

local function bind(id, spec)
    local k = parse_key(spec)
    local arr = obs.obs_data_array_create()
    local b = obs.obs_data_create()
    obs.obs_data_set_string(b, "key", k.key)
    obs.obs_data_set_bool(b, "control", k.control)
    obs.obs_data_set_bool(b, "shift", k.shift)
    obs.obs_data_set_bool(b, "alt", k.alt)
    obs.obs_data_array_push_back(arr, b)
    obs.obs_data_release(b)
    obs.obs_hotkey_load(id, arr)
    obs.obs_data_array_release(arr)
end

-- ───────── 패널로 보내기 ─────────
-- 장면 모음이 다 읽힌 뒤에만 찾거나 만든다. 먼저 만들면 저장돼 있던 같은 이름 소스가
-- 「kkontu_명령 2」로 밀려나 OBS 를 켤 때마다 하나씩 늘어난다 (2026-11-26 실제 OBS 로그에서 확인).
local ready = false
local function ensure_source()
    if cmd_src ~= nil then return cmd_src end
    if not ready then return nil end
    cmd_src = obs.obs_get_source_by_name(CMD_SOURCE)
    if cmd_src == nil then
        local s = obs.obs_data_create()
        obs.obs_data_set_int(s, "width", 2)
        obs.obs_data_set_int(s, "height", 2)
        cmd_src = obs.obs_source_create("color_source_v3", CMD_SOURCE, s, nil)
        obs.obs_data_release(s)
        log("명령 전달용 소스 「%s」를 만들었다 (장면에 넣지 않아도 됨)", CMD_SOURCE)
    end
    return cmd_src
end

-- ───────── 경기 목록 ─────────
local function names(tpl, n)
    local out = {}
    for part in tpl:gmatch("[^|]+") do
        local p = part:gsub("^%s+", ""):gsub("%s+$", "")
        table.insert(out, (p:gsub("{n}", tostring(n))))
    end
    return out
end

local function source_exists(name)
    local s = obs.obs_get_source_by_name(name)
    if s == nil then return false end
    obs.obs_source_release(s)
    return true
end

-- 소스가 하나라도 있는 경기 번호 (HTML 방식이면 1..max 전부)
local function available()
    local out = {}
    for k = 1, cfg.max_match do
        local ok = cfg.mode == "html"
        if not ok then
            for _, tpl in ipairs({ cfg.profile_tpl, cfg.red_tpl, cfg.timer_tpl }) do
                for _, nm in ipairs(names(tpl, k)) do
                    if source_exists(nm) then ok = true break end
                end
                if ok then break end
            end
        end
        if ok then table.insert(out, k) end
    end
    return out
end

local function join(list)
    local t = {}
    for _, v in ipairs(list) do table.insert(t, tostring(v)) end
    return table.concat(t, ",")
end

local function played_list()
    local out = {}
    for k = 1, cfg.max_match do if played[k] then table.insert(out, k) end end
    return out
end

local function send(cmd, arg)
    local src = ensure_source()
    if src == nil then return end
    counter = counter + 1
    local s = obs.obs_data_create()
    obs.obs_data_set_string(s, "kk_cmd", cmd)
    obs.obs_data_set_string(s, "kk_arg", arg or "")
    obs.obs_data_set_int(s, "kk_n", counter)
    obs.obs_data_set_int(s, "kk_match", match_no)
    obs.obs_data_set_string(s, "kk_step", STEPS[step])
    obs.obs_data_set_string(s, "kk_played", join(played_list()))
    obs.obs_data_set_string(s, "kk_avail", join(available()))
    obs.obs_source_update(src, s)
    obs.obs_data_release(s)
end

local function report(extra)
    local label = STEP_LABEL[STEPS[step]] .. (extra or "")
    log("UI: %d경기 · %s  (끝난 경기: %s)", match_no, label, join(played_list()))
    send("ui_status", label)
end

-- ───────── 장면·소스 ─────────
-- 장면 원본에, program=true 면 지금 송출 중인 장면(스튜디오 모드 복제본 포함)에도 같은 일을 한다
local function each_scene(scene_name, fn, program)
    local src = obs.obs_get_source_by_name(scene_name)
    if src ~= nil then
        local sc = obs.obs_scene_from_source(src)
        if sc ~= nil then fn(sc) end
        obs.obs_source_release(src)
    end
    if program == false then return end
    local tr = obs.obs_get_output_source(0)
    if tr ~= nil then
        if obs.obs_source_get_type(tr) == obs.OBS_SOURCE_TYPE_TRANSITION then
            local act = obs.obs_transition_get_active_source(tr)
            if act ~= nil then
                local sc = obs.obs_scene_from_source(act)
                if sc ~= nil then fn(sc) end
                obs.obs_source_release(act)
            end
        end
        obs.obs_source_release(tr)
    end
end

-- tpl 에 맞는 소스 중 이 경기(n)만 켜고 나머지 경기 것은 끈다 (n=nil 이면 모두 끔)
local function only_match(scene_name, tpl, n, program)
    if tpl == "" then return 0 end
    local found = 0
    each_scene(scene_name, function(sc)
        for k = 1, cfg.max_match do
            for _, nm in ipairs(names(tpl, k)) do
                local item = obs.obs_scene_find_source_recursive(sc, nm)
                if item ~= nil then
                    local on = (n ~= nil and k == n)
                    if obs.obs_sceneitem_visible(item) ~= on then obs.obs_sceneitem_set_visible(item, on) end
                    if on then found = found + 1 end
                end
            end
        end
    end, program)
    return found
end

local function program_name()
    local s = obs.obs_frontend_get_current_scene()
    if s == nil then return "" end
    local n = obs.obs_source_get_name(s)
    obs.obs_source_release(s)
    return n
end

local function go_scene(name)
    if name == "" or program_name() == name then return end
    local s = obs.obs_get_source_by_name(name)
    if s ~= nil then
        obs.obs_frontend_set_current_scene(s)
        obs.obs_source_release(s)
    else
        log("장면 「%s」이 없다", name)
    end
end

-- 스튜디오 모드면 고른 경기의 양선수 프로필을 미리보기에만 띄운다 (송출은 그대로)
local function preview_profile()
    if not obs.obs_frontend_preview_program_mode_active() then return false end
    if program_name() == cfg.profile_scene then return false end   -- 송출 중인 장면이면 건드리지 않음
    only_match(cfg.profile_scene, cfg.profile_tpl, match_no, false)
    local s = obs.obs_get_source_by_name(cfg.profile_scene)
    if s ~= nil then
        obs.obs_frontend_set_current_preview_scene(s)
        obs.obs_source_release(s)
        return true
    end
    return false
end

-- 장면 안의 소스를 껐다 켜서 처음부터 재생시킨다 (미디어 소스 「활성화될 때 다시 시작」)
local function restart_item(scene_name, source_name)
    if source_name == nil or source_name == "" then return end
    local found = false
    each_scene(scene_name, function(sc)
        local item = obs.obs_scene_find_source_recursive(sc, source_name)
        if item ~= nil then
            found = true
            obs.obs_sceneitem_set_visible(item, false)
            obs.obs_sceneitem_set_visible(item, true)
        end
    end)
    local src = obs.obs_get_source_by_name(source_name)
    if src ~= nil then
        obs.obs_source_media_restart(src)
        obs.obs_source_release(src)
    end
    if not found then log("주의: 「%s」 장면에 배경 영상 「%s」이 없다", scene_name, source_name) end
end

-- ───────── 단계 실행 ─────────
local function warn_missing(found, what)
    if found == 0 then log("주의: %d경기 %s 소스를 찾지 못했다 (이름 규칙 확인)", match_no, what) end
end

local function apply_step()
    local st = STEPS[step]
    local html = cfg.mode == "html"
    if st == "ready" then
        if html then send("cards_off") end
    elseif st == "profile" then
        if html then
            -- 경기별 영상은 모두 끄고, 배경 영상·사진·글자는 HTML 오버레이가 그린다.
            -- (배경 영상을 OBS 소스로 틀고 싶을 때만 설정에 소스 이름을 적는다. 그때는 오버레이 영상과 소리가 겹치니 한쪽만)
            only_match(cfg.profile_scene, cfg.profile_tpl, nil)
            restart_item(cfg.profile_scene, cfg.profile_bg)
            send("pair")
        else
            warn_missing(only_match(cfg.profile_scene, cfg.profile_tpl, match_no), "양선수 프로필")
        end
        go_scene(cfg.profile_scene)
    elseif st == "red" or st == "blue" then
        if html then
            send("card_" .. st)
        else
            warn_missing(only_match(cfg.main_scene, cfg.red_tpl, st == "red" and match_no or nil) +
                         only_match(cfg.main_scene, cfg.blue_tpl, st == "blue" and match_no or nil), STEP_LABEL[st])
            only_match(cfg.main_scene, cfg.timer_tpl, nil)
        end
        go_scene(cfg.main_scene)
    elseif st == "timer" then
        played[match_no] = true
        if html then
            send("cards_off")
            send("timer_go")
        else
            only_match(cfg.main_scene, cfg.red_tpl, nil)
            only_match(cfg.main_scene, cfg.blue_tpl, nil)
            warn_missing(only_match(cfg.main_scene, cfg.timer_tpl, match_no), "타이머")
        end
        go_scene(cfg.main_scene)
    elseif st == "done" then
        if html then
            send("all_off")
        else
            only_match(cfg.main_scene, cfg.red_tpl, nil)
            only_match(cfg.main_scene, cfg.blue_tpl, nil)
            only_match(cfg.main_scene, cfg.timer_tpl, nil)
        end
    end
    report()
end

local function set_match(n, how)
    match_no = n
    step = 1
    if cfg.mode == "html" then send("match", tostring(n)) end
    apply_step()
    if cfg.mode ~= "html" and preview_profile() then report(" · 미리보기에 프로필") end
    if how then log("경기 %d 선택 (%s)", n, how) end
end

-- 아직 안 한 경기 중 가장 앞 번호
local function next_unplayed()
    for _, k in ipairs(available()) do
        if not played[k] and k ~= match_no then return k end
    end
    return nil
end

-- 「경기 바꾸기」: 안 한 경기를 지금 경기 다음 번호부터 차례로 (끝에 가면 처음으로)
local function pick_next()
    local list = {}
    for _, k in ipairs(available()) do if not played[k] then table.insert(list, k) end end
    if #list == 0 then log("남은 경기가 없다") return end
    local pick = list[1]
    for _, k in ipairs(list) do if k > match_no then pick = k break end end
    set_match(pick, "경기 바꾸기")
end

local function goto_step(name)
    for i, s in ipairs(STEPS) do if s == name then step = i end end
    apply_step()
end

local function run_local(cmd)
    if cmd == "ui_next" then
        if STEPS[step] == "done" then
            local n = next_unplayed()
            if n then set_match(n, "다음 경기") else log("모든 경기가 끝났다") report(" · 남은 경기 없음") end
        else
            step = step + 1
            apply_step()
        end
    elseif cmd == "ui_prev" then
        if step > 1 then step = step - 1 end
        apply_step()
    elseif cmd == "ui_profile" then goto_step("profile")
    elseif cmd == "ui_red" then goto_step("red")
    elseif cmd == "ui_blue" then goto_step("blue")
    elseif cmd == "ui_timer" then goto_step("timer")
    elseif cmd == "ui_off" then goto_step("done")
    elseif cmd == "match_pick" then pick_next()
    elseif cmd == "match_next" then
        local n = next_unplayed()
        if n then set_match(n, "다음 경기") end
    elseif cmd == "match_prev" then
        if match_no > 1 then set_match(match_no - 1, "이전 번호") end
    end
end

-- 패널 → 스크립트 (패널이 「kkontu_명령」 설정에 to_lua_* 를 쓴다)
local function poll_panel()
    local src = ensure_source()
    if src == nil then return end
    local s = obs.obs_source_get_settings(src)
    local n = obs.obs_data_get_int(s, "to_lua_n")
    local cmd = obs.obs_data_get_string(s, "to_lua_cmd")
    local arg = obs.obs_data_get_string(s, "to_lua_arg")
    obs.obs_data_release(s)
    if last_to_lua == nil then last_to_lua = n return end
    if n == last_to_lua then return end
    last_to_lua = n
    local k = tonumber(arg)
    if cmd == "goto" and k then set_match(k, "패널")
    elseif cmd == "played" and k then played[k] = true report()
    elseif cmd == "unplayed" and k then played[k] = nil report()
    elseif cmd == "reset_played" then played = {} report()
    elseif cmd == "status" then report()
    elseif LOCAL[cmd] then run_local(cmd)
    end
end

local function tick()
    while #requests > 0 do
        local cmd = table.remove(requests, 1)
        if LOCAL[cmd] then run_local(cmd) else send(cmd) end
    end
    tick_n = tick_n + 1
    -- OBS 가 켜진 뒤 스크립트만 다시 읽으면 「다 읽음」 신호가 안 오므로 10초 뒤에는 준비된 것으로 본다
    if not ready and tick_n > 330 then ready = true end
    if tick_n % 5 == 0 then poll_panel() end
end

-- 밀려난 「kkontu_명령 2」… 를 지운다 (예전에 생긴 것 정리)
local function drop_strays()
    for i = 2, 9 do
        local s = obs.obs_get_source_by_name(CMD_SOURCE .. " " .. i)
        if s ~= nil then
            obs.obs_source_remove(s)
            obs.obs_source_release(s)
            log("남은 소스 「%s %d」를 지웠다", CMD_SOURCE, i)
        end
    end
end

local function on_frontend(event)
    if event == obs.OBS_FRONTEND_EVENT_FINISHED_LOADING or event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGED then
        ready = true
        drop_strays()
    elseif event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGING or event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CLEANUP
        or event == obs.OBS_FRONTEND_EVENT_EXIT then
        ready = false
        if cmd_src ~= nil then obs.obs_source_release(cmd_src) cmd_src = nil end
        last_to_lua = nil
    end
end

-- ───────── 8키 배치 ─────────
local function bind_defaults(props, prop)
    for _, c in ipairs(COMMANDS) do
        local id = hotkeys["kkontu." .. c[1]]
        if id and c[3] then bind(id, c[3]) end
    end
    log("명령 키보드 기본 배치를 넣었다: Ctrl+Shift+Alt+F1 다음 · F2 이전 · F3 경기 바꾸기 · F4 모두 끄기")
    return false
end

-- ───────── OBS 스크립트 함수 ─────────
function script_description()
    return [[<b>꼰투 방송 키</b> v0.4 — 명령 키보드 (Ctrl+Shift+Alt+)<br>
<b>F1</b> UI 다음: 양선수 프로필 → 홍 → 청 → 타이머 → 경기 끝 → 다음 경기(안 한 경기 중 앞 번호)<br>
<b>F2</b> 이전 단계 · <b>F3</b> 경기 바꾸기(순서 변경, 미리보기에 프로필) · <b>F4</b> 모두 끄기<br>
F5~F8 리플레이는 kkontu_replay.lua 쪽 단추로]]
end

local function add_scene_list(props, key, label)
    local p = obs.obs_properties_add_list(props, key, label, obs.OBS_COMBO_TYPE_EDITABLE, obs.OBS_COMBO_FORMAT_STRING)
    local scenes = obs.obs_frontend_get_scene_names()
    if scenes ~= nil then for _, n in ipairs(scenes) do obs.obs_property_list_add_string(p, n, n) end end
end

function script_properties()
    local props = obs.obs_properties_create()
    local m = obs.obs_properties_add_list(props, "mode", "UI 방식", obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(m, "지금 자료 (경기별 PNG·타이머 영상 OBS 소스)", "obs")
    obs.obs_property_list_add_string(m, "HTML (양선수 소개·홍·청 카드·타이머를 HTML 오버레이로)", "html")
    obs.obs_properties_add_int(props, "start_match", "지금 경기 번호", 1, 50, 1)
    obs.obs_properties_add_button(props, "go", "이 경기 번호로 준비", function() set_match(cfg.start_match, "설정") return false end)
    obs.obs_properties_add_button(props, "reset", "끝난 경기 기록 지우기 (대회 시작 때)", function() played = {} report() return false end)
    add_scene_list(props, "profile_scene", "양선수 프로필 장면")
    obs.obs_properties_add_text(props, "profile_tpl", "양선수 프로필 소스 이름 ({n}=경기 번호, | 로 여러 개)", obs.OBS_TEXT_DEFAULT)
    obs.obs_properties_add_text(props, "profile_bg", "HTML 방식: 배경 영상을 OBS 소스로 틀 때만 그 이름 (비우면 오버레이가 직접 틂)", obs.OBS_TEXT_DEFAULT)
    add_scene_list(props, "main_scene", "경기 장면")
    obs.obs_properties_add_text(props, "red_tpl", "홍 프로필 소스 이름", obs.OBS_TEXT_DEFAULT)
    obs.obs_properties_add_text(props, "blue_tpl", "청 프로필 소스 이름", obs.OBS_TEXT_DEFAULT)
    obs.obs_properties_add_text(props, "timer_tpl", "타이머 소스 이름", obs.OBS_TEXT_DEFAULT)
    obs.obs_properties_add_int(props, "max_match", "경기 수 최대", 1, 50, 1)
    obs.obs_properties_add_button(props, "bind", "기본 키 배치 다시 넣기 (Ctrl+Shift+Alt + F1~F4 · 스트림덱 1 2 3 4 6 7 8 W)", bind_defaults)
    return props
end

function script_defaults(s)
    obs.obs_data_set_default_string(s, "mode", "obs")
    obs.obs_data_set_default_int(s, "start_match", 1)
    obs.obs_data_set_default_string(s, "profile_scene", "2. 양선수 소개")
    obs.obs_data_set_default_string(s, "profile_tpl", "{n}경기_양선수소개")
    obs.obs_data_set_default_string(s, "profile_bg", "")
    obs.obs_data_set_default_string(s, "main_scene", "2. 기본화면")
    obs.obs_data_set_default_string(s, "red_tpl", "{n}_경기_경기중_홍코너.png|{n}_경기_경기중_홍코너")
    obs.obs_data_set_default_string(s, "blue_tpl", "{n}_경기_경기중_청코너.png|{n}_경기_경기중_청코너")
    obs.obs_data_set_default_string(s, "timer_tpl", "{n}경기_타이머")
    obs.obs_data_set_default_int(s, "max_match", 20)
end

function script_update(s)
    cfg.mode = obs.obs_data_get_string(s, "mode")
    cfg.start_match = obs.obs_data_get_int(s, "start_match")
    cfg.profile_scene = obs.obs_data_get_string(s, "profile_scene")
    cfg.profile_tpl = obs.obs_data_get_string(s, "profile_tpl")
    cfg.profile_bg = obs.obs_data_get_string(s, "profile_bg")
    cfg.main_scene = obs.obs_data_get_string(s, "main_scene")
    cfg.red_tpl = obs.obs_data_get_string(s, "red_tpl")
    cfg.blue_tpl = obs.obs_data_get_string(s, "blue_tpl")
    cfg.timer_tpl = obs.obs_data_get_string(s, "timer_tpl")
    cfg.max_match = obs.obs_data_get_int(s, "max_match")
end

function script_load(s)
    for _, c in ipairs(COMMANDS) do
        local name, cmd = "kkontu." .. c[1], c[1]
        local id = obs.obs_hotkey_register_frontend(name, c[2], function(pressed)
            if pressed then table.insert(requests, cmd) end
        end)
        local arr = obs.obs_data_get_array(s, name)
        local saved = arr ~= nil and obs.obs_data_array_count(arr) or 0
        obs.obs_hotkey_load(id, arr)
        obs.obs_data_array_release(arr)
        -- 아직 키가 안 묶인 명령은 기본 조합을 넣는다 (새로 생긴 스트림덱 키가 바로 먹게)
        if saved == 0 and c[3] then bind(id, c[3]) end
        hotkeys[name] = id
    end
    match_no = obs.obs_data_get_int(s, "start_match")
    if match_no < 1 then match_no = 1 end
    obs.obs_frontend_add_event_callback(on_frontend)
    obs.timer_add(tick, 30)
end

function script_save(s)
    for name, id in pairs(hotkeys) do
        local arr = obs.obs_hotkey_save(id)
        obs.obs_data_set_array(s, name, arr)
        obs.obs_data_array_release(arr)
    end
end

function script_unload()
    obs.timer_remove(tick)
    if cmd_src ~= nil then obs.obs_source_release(cmd_src) cmd_src = nil end
end
