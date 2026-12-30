local app_version = require('app_version.min')
local data = require('data.min')
local camera = require('camera.min')
local code = require('code.min')
local battery = require('battery.min')
local text_sprite_block = require('text_sprite_block.min')
local image_sprite_block = require('image_sprite_block.min')
local TextLayout = require("text_layout.min")
local PlainTextView = require("plain_text_view.min")
local XpCoin = require("xp_coin.min")
local PlainTextLayout = require("plain_text_layout.min")
local SpeechLayout = require("speech_layout.min")
local EncounterLayout = require("encounter_layout.min")
local ImageLayout = require("image_layout.min")
local TeleprompterLayout = require("teleprompter_layout.min")

-- Receive guard around brilliant_msg data.lua (which registers its own
-- callback on require; this re-registers a wrapper around it).
-- 1. 0x7E [flag]: the phone clears a half-built message for `flag` before it
--    re-sends that message from its first chunk (GATT busy retry / timeout).
--    Without this, the re-sent first chunk counts as a continuation, the byte
--    count never matches, and that flag is swallowed until Lua restarts.
-- 2. Overshoot: if a flag ever receives more bytes than announced, drop the
--    partial so the next message starts clean instead of wedging.
local ACCUM_RESET_MSG = 0x7E -- HaloDeviceBus.accumResetFlag

local function clear_accum_item(item)
    for k in pairs(item.chunk_table) do
        item.chunk_table[k] = nil
    end
    item.size = 0
    item.recv_bytes = 0
    item.num_chunks = 0
end

-- Ctrl+C break error ("<chunk>:<line>: interrupted" or bare "interrupted").
-- FW 0.8.12 raises it exactly once, so the innermost pcall catches it: any
-- pcall around code that can run long or retry must re-raise it with
-- error(e, 0). Defined first because the send helpers below use it.
local function is_interrupt(err)
    return type(err) == 'string' and string.find(err, 'interrupted$') ~= nil
end

local function send_data_ack()
    while true do
        local ok, err = pcall(frame.bluetooth.send, '\x01\x00\x00')
        if ok then
            break
        end
        if is_interrupt(err) then
            error(err, 0)
        end
        frame.sleep(0.0025)
    end
end

local function guarded_data_accum(raw)
    local msg_flag = string.byte(raw, 1)
    if msg_flag == ACCUM_RESET_MSG then
        -- sendMessage framing: [0x7E][len hi][len lo][target flag]
        local target = string.byte(raw, 4)
        local item = target and data.app_data_accum[target]
        if item ~= nil and item.chunk_table ~= nil then
            clear_accum_item(item)
        end
        send_data_ack()
        return
    end
    data.update_app_data_accum(raw)
    local item = data.app_data_accum[msg_flag]
    if item ~= nil and item.num_chunks ~= nil and item.num_chunks > 0 and
        item.recv_bytes > item.size then
        print('ACCUM:overshoot flag=' .. tostring(msg_flag) .. ' reset')
        clear_accum_item(item)
    end
end

frame.bluetooth.receive_callback(guarded_data_accum)

-- DEVELOPER RESPONSIBILITY: Manually update PKG_VERSION when brilliant_msg package changes
-- Get the 8-char commit SHA from pubspec.lock (brilliant_msg resolved-ref field)
-- Example: resolved-ref: e3ec7efdfd19... → PKG_VERSION = "e3ec7efd"
local PKG_VERSION = "373e5f73"

local SCRIPT_VERSION = "ALWAYS_UPDATE" -- app_version.VERSION
local IS_FRAME = frame.HARDWARE_VERSION == "Frame"
local IS_HALO = not IS_FRAME

local EXPOSURE_NUMBER = 10
local last_print_time = 0
local last_msg_time = 0
local listening = false
local recording = false
-- 0 forces send_halo_batt_if_elapsed to push a report on the next check;
-- reset on connect probe and standby wake so the phone never waits out the
-- full 120s interval for a fresh level.
local last_batt_update = 0
local last_charge_poll = 0
local last_charging = false
local charging_confirm_count = 0
-- True while frame.standby() should ignore AAD and wait for unplug.
local charging_hold = false
-- False after a button wake while still plugged; re-armed when charging ends.
local charging_auto_sleep_armed = true
local CHARGE_POLL_INTERVAL_SEC = 2
local BATT_REPORT_INTERVAL_SEC = 120
local BATTERY_STATUS_MSG = 0x0C
local sleep_started = false
local disconnected = false
local disconnected_time = 0
local last_auto_exp = 0
local photo_status = 'idle' -- 'idle', 'capturing', 'waking', 'processing', 'sending'
-- frame.time.utc() when the last capture was issued. A capture sent right
-- after standby wake can never reach image_ready(); without this the status
-- stayed 'processing' and every later capture was ignored until reset.
local photo_capture_started_at = 0
local PHOTO_PROCESSING_TIMEOUT_SEC = 5
-- Waking the camera takes ~0.4 s (sensor power-up and reset). From the
-- firmware that has frame.camera.is_awake() the wake runs in the background,
-- so the loop (and the mic) keeps going: 'waking' polls until it is done.
local photo_wake_started_at = 0
local PHOTO_WAKE_TIMEOUT_SEC = 2
local capture_settings = nil
local num_exposures = 0
local halo_speaker_volume = 100 -- matches app default of 100% (halo_volume_provider._defaultValue = 1.0)
local halo_speaker_gain = 3 -- low drive against vibration; phone may set 12 via 0x73 A/B
-- mA budget for speaker.start (FW >= 0.8.9). Phone dials 90 when display-off
-- A/B is on (~110 effective with display headroom); else 50 (low drive:
-- above ~50 the frame vibrates and the buzz reaches the mic).
local halo_speaker_budget = 50
local halo_speaker_started = false
-- True while the wake avatar card (SHOW_AVATAR_MSG) is on the glass. The
-- speaker-start speech layout must not paint over it; the phone sends
-- SET_LAYOUT itself once the card's hold is over.
local avatar_card_showing = false
local ui = TextLayout:new()
local current_layout_code = 1

local _pan_x_current, _pan_y_current = frame.display.get_pan()
_pan_x_current = _pan_x_current or 0
_pan_y_current = _pan_y_current or 0
local _pending_pan_x = _pan_x_current
frame.display.set_pan(_pan_x_current, _pan_y_current)


-- calculate delay per packet based on max bluetooth length and audio bitrate
local MTU = frame.bluetooth.max_length() - 1 -- leave 1 byte for flag
if MTU % 2 == 1 then MTU = MTU - 1 end -- make even for audio samples
-- local DELAY_PER_PACKET = MTU / 6000 -- 8kHz/8bit audio with some margin
local DELAY_PER_PACKET = 0.01 -- UI refresh rate now also

-- LC3 encoded frame size in bytes (16kHz, 10ms, 32kbps → 40B/frame). The phone
-- decoder slices the byte stream into fixed-size LC3 frames, so every BLE audio
-- packet in LC3 mode MUST carry a whole number of frames. Otherwise a mid-stream
-- rejoin (e.g. after a standby wake, where packets are dropped during the wake
-- word probe) lands the decoder off a frame boundary and corrupts all audio.
local LC3_FRAME_BYTES = 40

-- Most payload bytes (after the 1-byte message flag) per BLE packet: with the
-- data marker and flag, a notification this size fits one 251-byte link-layer
-- packet, including over the EATT bearers Android uses. Packets that each fit
-- one link-layer packet transfer faster than larger ones split across two, so
-- photo and mic packets are capped at this rather than at the MTU.
local BLE_PACKET_PAYLOAD = 240

-- Payload bytes per photo/audio packet: BLE_PACKET_PAYLOAD, or less if the
-- connection's MTU is smaller (read per call: the MTU can change).
local function ble_packet_payload()
    return math.min(frame.bluetooth.max_length() - 1, BLE_PACKET_PAYLOAD)
end

-- Largest LC3-frame-aligned payload that fits one BLE packet (see
-- ble_packet_payload). Falls back to one frame if the MTU is unexpectedly small.
local function lc3_aligned_mtu()
    local max_payload = ble_packet_payload()
    local aligned = (max_payload // LC3_FRAME_BYTES) * LC3_FRAME_BYTES
    if aligned < LC3_FRAME_BYTES then
        return LC3_FRAME_BYTES
    end
    return aligned
end

-- LC3 packets read per main-loop tick. Picture strips no longer pause the
-- mic: on the 15 ms link both fit, and a cut-off picture must not mute it.
local AUDIO_BURST_MAX = 10

-- Phone to Frame flags
local MESSAGE_RESPONSE_MSG = 0x20
local HOLD_RESPONSE_FLAG = 0x23
local DATA_MSG = 0x22
local TAP_SUBS_FLAG = 0x10
local CHECK_FW_VERSION_FLAG = 0x16
local CHECK_SCRIPT_VERSION_FLAG = 0x17
local START_LISTENING_FLAG = 0x11
local STOP_LISTENING_FLAG = 0x12
local START_RECORDING_FLAG = 0x18
local STOP_RECORDING_FLAG = 0x19
local STOP_TAP_FLAG = 0x13
local CAPTURE_MSG = 0x14
local START_PLAYBACK_FLAG = 0x40
local STOP_PLAYBACK_FLAG = 0x41
local STANDBY_MSG = 0x42
local HALO_SPEAKER_VOLUME_BASE_FLAG = 0x80
local HALO_SPEAKER_VOLUME_MAX_FLAG = 0xE4
local PAN_X_BASE_FLAG = 0x63 
local PAN_Y_BASE_FLAG = 0xE5 
local GET_PAN_FLAG = 0xFA

local TSB_MSG = 0x50
local CLEAR_TSB_MSG = 0x51
local ISB_MSG = 0x52
local CLEAR_ISB_MSG = 0x53
-- Avatar slot: ISB wire format into a cache that survives layout switches,
-- so a wake-word card is one packet instead of an 8-strip upload under mic.
local AVATAR_CACHE_MSG = 0x54
-- 0x55 payload: [utf8 text...] (may be empty). EncounterLayout + cached avatar.
local SHOW_AVATAR_MSG = 0x55
-- 0x56 payload: [utf8 text...]. Gold text rises from the bottom, Mario coin.
local XP_BURST_MSG = 0x56
-- 0x57 payload: [action byte] 0 = direction, 1 = raw. One Motion Sensor
-- reading, printed as `IMU:{json}` (or `IMU:error ...`). This script holds
-- the Lua VM, so a REPL string from the phone never runs while it is up.
local IMU_READ_MSG = 0x57
-- Live text steps. One table: this chunk is at Lua's 200-local limit.
-- Teleprompter (layout 7, view/teleprompter_view.lua):
--   SCRIPT 0x58 payload: [font u8 8|16|24|32][rows u8][ascii words...]; no words = leave.
--   CURSOR 0x59 payload: [word hi][word lo], 1-based current word (0 = none).
-- Live Captions / Translator (layout 8, view/captions_view.lua):
--   CAPTIONS 0x5A payload: [font][x][y][w][h][line h][n] then n x [kind][len][ascii];
--   font 0 = leave.
local HALO_TEXT_MSG = { SCRIPT = 0x58, CURSOR = 0x59, CAPTIONS = 0x5A }
local SET_LAYOUT_MSG = 0x60
local SPEECH_WAVE_MSG = 0x70
-- HUD chrome: capturing-dot bit + UTF-8 body (replaces 3-code LIGHT_STATUS).
-- 0x71 payload: [dot:u8][utf8...]
local LIGHT_STATUS_MSG = 0x71
-- OLED power_save for TTS loudness A/B (phone: 1=off, 0=wake). Keeps mic/speaker live.
local DISPLAY_POWER_SAVE_MSG = 0x72
-- Per-stream speaker gain 0–12 (FW >= 0.8.9). Phone A/B: 3 default, 12 max.
local SPEAKER_GAIN_MSG = 0x73
-- Per-stream speaker budget (mA). Phone: 50 default, 90 with display-off A/B.
local SPEAKER_BUDGET_MSG = 0x74
-- HUD text cell 8–16 (phone Halo Options). Default 8. Firmware glyphs 8 or 16.
local HUD_FONT_MSG = 0x75
-- Dev Tools mic gain A/B. Wire byte 0..20 → gain -10..10 (TxCode is unsigned).
-- Restarts the live AI mic so the new gain applies. Not persisted on device.
local MIC_GAIN_MSG = 0x76
-- Dev Tools firmware AEC A/B (FW >= 0.8.18): 0 = firmware defaults (what
-- ships), 1 = 0.8.17 values, 2 = Halo 04 sitting with gate_kappa 0.40 (that
-- unit only). Device-global until reboot; the script re-applies the defaults
-- when it starts.
local AEC_TUNE_MSG = 0x77

-- Accumulator state for TSB/ISB multi-packet messages (module scope — used by standby UI).
local state = {}

-- Frame to Phone flags
local AUDIO_DATA_NON_FINAL_MSG = 0x05
local AUDIO_DATA_FINAL_MSG = 0x06
local TAP_EVENT_FLAG = 0x09
local CLICK_EVENT_FLAG = 0x0B
local KEEPALIVE_FLAG = 0xFE
-- Keepalive source bytes (appended after 0xFE): 0=timeout, 1=aad, 2=button, 3=tap, 4=bt, 5=charger
local KEEPALIVE_SOURCE_TIMEOUT = 0
local KEEPALIVE_SOURCE_AAD = 1
local KEEPALIVE_SOURCE_BUTTON = 2
local KEEPALIVE_SOURCE_TAP = 3
local KEEPALIVE_SOURCE_BT = 4
local KEEPALIVE_SOURCE_CHARGER = 5

-- frame.wakeup_source() returns exactly one of: 'timeout', 'button', 'ble',
-- 'imu', 'microphone' (AAD) or 'unknown' (PROTOCOL.md). There is no charger
-- source: charging is read from the battery, not the wake.
local function keepalive_source_byte(source)
    if source == 'timeout' then
        return KEEPALIVE_SOURCE_TIMEOUT
    end
    if source == 'microphone' then
        return KEEPALIVE_SOURCE_AAD
    end
    if source == 'button' then
        return KEEPALIVE_SOURCE_BUTTON
    end
    -- TEMP: standby/wake uses button + AAD only — IMU/tap keepalive mapping disabled.
    -- if source == 'imu' then
    --     return KEEPALIVE_SOURCE_TAP
    -- end
    -- 'ble' and anything else: still a wake (the phone completes standby exit),
    -- but never "button" — the phone opens a memory note on a button wake, and
    -- a phone write ('ble') started notes nobody asked for (10-04 03:53).
    return KEEPALIVE_SOURCE_BT
end

local function send_keepalive(source)
    local src_byte = keepalive_source_byte(source)
    pcall(send_data, string.char(KEEPALIVE_FLAG, src_byte))
end

-- Below firmware default (90 dB); 85 dB reduces ambient false wakes vs 70 dB.
local AAD_THRESHOLD_DB = 85
local AAD_SILENT_PERIOD_MS = 1000
local STANDBY_HEARTBEAT_SEC = 15
-- Settle after arm/disarm before sleeping — avoids spurious mic/AAD bursts.
local AAD_ARM_SETTLE_SEC = 0.25
local AAD_DISARM_SETTLE_SEC = 0.35
local PREMATURE_AAD_SETTLE_SEC = 1.0

local function is_spurious_aad_wake(elapsed_sec)
    return elapsed_sec < PREMATURE_AAD_SETTLE_SEC
end

-- Hardware requires a Lua callback to enter AAD mode; do not print to BLE (phone
-- uses "Wakeup source:" + keepalive only — avoids prewake on spurious chip events).
local function on_aad_detected()
end

local function disarm_aad()
    pcall(frame.microphone.aad_callback, nil)
end

-- Arm T5838 for the upcoming standby sleep
local function configure_aad_for_standby(label)
    if not IS_HALO then
        return false
    end
    local ok, err = pcall(
        frame.microphone.aad_callback,
        on_aad_detected,
        AAD_THRESHOLD_DB,
        AAD_SILENT_PERIOD_MS
    )
    if ok then
        return true
    end
    return false
end

local function is_aad_wakeup_source(source)
    return source == 'microphone'
end

-- TEMP: IMU/tap wake disabled — re-enter standby instead of finishing wake.
local function is_tap_or_imu_wakeup_source(source)
    return source == 'imu'
end

local function is_button_wakeup_source(source)
    return source == 'button'
end

local DISPLAY_WAKE_ATTEMPTS = 8
local DISPLAY_WAKE_RETRY_S = 0.03
-- Tracks Halo panel power_save; show() is a no-op on Halo — only power_save wakes OLED.
local display_in_power_save = false
-- Last content owner of OLED sleep. Standby blanks unconditionally.
local DISPLAY_OWNER_NONE = 'none'
local DISPLAY_OWNER_TTS_AB = 'tts_ab'
local DISPLAY_OWNER_STANDBY = 'standby'
local display_owner = DISPLAY_OWNER_NONE

-- Halo panel may reject power_save(false) briefly after frame.standby() returns
-- (same class of issue as mic start). Retry until power_save(false) succeeds.
local function ensure_display_awake()
    for attempt = 1, DISPLAY_WAKE_ATTEMPTS do
        local pcall_ok, err = pcall(frame.display.power_save, false)
        if pcall_ok then
            display_in_power_save = false
            if IS_HALO then
                -- Resume already restores the saved brightness; the setter
                -- writes flash (stalls the system), so only set it on change.
                local got_ok, saved = pcall(frame.display.brightness)
                if not got_ok or saved ~= 50 then
                    pcall(frame.display.brightness, 50)
                end
            else
                pcall(frame.display.show)
            end
            return true
        end
        -- A break landing here must stop the script, not retry the panel
        -- (app log 2026-10-07 17:58: "interrupted" printed, main.lua carried
        -- on, REPL ring filled, script upload failed with code 17).
        if is_interrupt(err) then
            error(err, 0)
        end
        print('Display power_save error (attempt ' .. attempt .. '): ' .. tostring(err))
        frame.sleep(DISPLAY_WAKE_RETRY_S)
    end
    print('DISPLAY_WAKE_FAIL')
    return false
end

local function display_sleep(owner)
    if not IS_HALO then
        return
    end
    display_owner = owner
    pcall(frame.display.clear)
    pcall(frame.display.power_save, true)
    display_in_power_save = true
end

-- Last content owner wins after wake. Standby still blanks via display_sleep.
local function display_wake(owner)
    if not IS_HALO then
        return true
    end
    local ok = ensure_display_awake()
    if ok then
        display_owner = owner
    end
    return ok
end

local function render_wake_layout()
    for attempt = 1, 3 do
        ui:invalidate()
        ui:update()
        ui:render()
        local show_ok, show_err = pcall(frame.display.show)
        if show_ok then
            return true
        end
        if is_interrupt(show_err) then
            error(show_err, 0)
        end
        print('Display show error (attempt ' .. attempt .. '): ' .. tostring(show_err))
        frame.sleep(DISPLAY_WAKE_RETRY_S)
    end
    return false
end

-- Wait for LC3 encoder after mic start, then pump before keepalive so phone
-- can decode prewake PCM while still in standby.
local MIC_WAKE_LC3_WARMUP_SEC = 0.70
local MIC_WAKE_PREKEEPALIVE_BURSTS = 24
local MIC_WAKE_PREKEEPALIVE_MIN_PACKETS = 6
local MIC_WAKE_PUMP_BUDGET_SEC = 0.65

local function pump_mic_lc3_after_warmup()
    if not listening then
        return 0
    end
    -- LC3-frame-aligned so the phone joins this prewake stream on a frame boundary.
    local audio_mtu = lc3_aligned_mtu()
    local packets = 0
    local warmup_deadline = frame.time.utc() + MIC_WAKE_LC3_WARMUP_SEC
    while frame.time.utc() < warmup_deadline do
        local audio_data = frame.microphone.read(audio_mtu)
        if audio_data ~= nil and audio_data ~= '' then
            send_data(string.char(AUDIO_DATA_NON_FINAL_MSG) .. audio_data)
            packets = packets + 1
            break
        end
        frame.sleep(0.01)
    end
    if packets == 0 then
        return 0
    end
    local deadline = frame.time.utc() + MIC_WAKE_PUMP_BUDGET_SEC
    local function pump_one()
        if frame.time.utc() >= deadline then
            return false
        end
        local audio_data = frame.microphone.read(audio_mtu)
        if audio_data == nil then
            return false
        end
        if audio_data ~= '' then
            send_data(string.char(AUDIO_DATA_NON_FINAL_MSG) .. audio_data)
            packets = packets + 1
        end
        return true
    end
    for _ = 1, MIC_WAKE_PREKEEPALIVE_BURSTS do
        if packets >= MIC_WAKE_PREKEEPALIVE_MIN_PACKETS and frame.time.utc() >= deadline then
            break
        end
        if not pump_one() then
            frame.sleep(0.01)
        end
    end
    while packets < MIC_WAKE_PREKEEPALIVE_MIN_PACKETS and frame.time.utc() < deadline do
        if not pump_one() then
            frame.sleep(0.01)
        end
    end
    return packets
end

local pending_post_standby_ui = false
local pending_post_standby_disconnected = false
-- Status / speech / ISB / image: wake the OLED for real content.
local function wake_panel_for_content()
    if not IS_HALO then
        return
    end
    if display_in_power_save and display_owner == DISPLAY_OWNER_TTS_AB then
        return
    end
    if display_in_power_save and display_owner == DISPLAY_OWNER_STANDBY then
        return
    end
    if display_in_power_save then
        display_wake(DISPLAY_OWNER_NONE)
    else
        display_owner = DISPLAY_OWNER_NONE
    end
    if ui and ui.invalidate then
        ui:invalidate()
    end
end

-- Conversing cue starts the Halo speaker (control BLE) before SET_LAYOUT
-- (displayLight) can run. Pulse-off uses power_save, so without this the
-- glass stays dark until TTS. Static rainbow + red header; 0x70 animates.
local function ensure_speech_layout()
    if display_owner == DISPLAY_OWNER_TTS_AB or display_owner == DISPLAY_OWNER_STANDBY then
        return
    end
    -- Wake card up (panel already awake, card rendered): keep it. The
    -- listening cue used to swap it for the rainbow within half a second.
    if avatar_card_showing and ui:is("EncounterLayout") then
        return
    end
    -- A live text step (Teleprompter, Live Captions) owns the glass: Noa
    -- speaking through the speaker must not swap its screen for this one.
    if ui:is("TeleprompterLayout") or ui:is("CaptionsLayout") then
        return
    end
    wake_panel_for_content()
    if IS_HALO and display_in_power_save then
        display_wake(DISPLAY_OWNER_NONE)
    end
    if ui:is("SpeechLayout") then
        -- Red dot removed — no recording indicator in any state.
        ui:invalidate()
        if IS_HALO and not display_in_power_save then
            ui:render()
        end
        return
    end
    if IS_HALO then
        if ui.body then
            frame.display.rect(ui.body.x, ui.body.y, ui.body.w, ui.body.h, 0x000000, true)
        end
        if ui.image then
            frame.display.rect(ui.image.x, ui.image.y, ui.image.w, ui.image.h, 0x000000, true)
        end
    end
    if ui:is("TextLayout") then
        if ui.body and ui.body.clear_text then ui.body:clear_text() end
        collectgarbage()
    elseif ui:is("EncounterLayout") then
        if ui.body and ui.body.clear_text then ui.body:clear_text() end
        if ui.image then ui.image:clear_lines() end
        collectgarbage()
    elseif ui:is("ImageLayout") then
        ui.image:clear_lines()
        collectgarbage()
    end
    ui = SpeechLayout:new()
    avatar_card_showing = false
    -- Red dot removed — no recording indicator in any state.
    current_layout_code = 2
    ui:clear()
    ui:invalidate()
    if not (IS_HALO and display_in_power_save) then
        ui:render()
        if not IS_HALO then
            frame.display.show()
        end
    end
    collectgarbage()
end

local function apply_post_standby_ui(connected)
    if connected then
        ui = TextLayout:new()
        current_layout_code = 1
        ui.header:set_disconnected(false)
        -- Dot is phone-owned HUD chrome — do not infer from mic flags.
        state[TSB_MSG] = nil
        state[ISB_MSG] = nil
    else
        ui = PlainTextLayout:new()
        ui.header:set_disconnected(true)
        ui.body:set_text("disconnected")
    end
    local awake = display_wake(DISPLAY_OWNER_NONE)
    local rendered = false
    if awake then
        rendered = render_wake_layout()
    end
    if rendered and awake then
        -- Flutter handshake: completes waitForWakeLayoutReady (main loop, not LC3 hot path).
        print('Wake layout ready')
    elseif not awake then
        print('DISPLAY_WAKE_FAIL')
    end
end

-- Mic gain: 3 on the Halo range (-10..10; was 4, lowered with the speaker
-- drive against self-interruptions). 1 was too quiet (enroll onset
-- under the gate, wake-word misses); 10 split one speaker in memory notes.
-- Dev Tools can change it live via MIC_GAIN_MSG (0x76); both cfg tables below
-- are updated in place so every later microphone.start uses the new value.
local MIC_GAIN_DEFAULT = 3

-- AI / wake-word path: LC3 + firmware AEC (speaker + mic overlap is expected).
-- aec + voice band-pass: matches SDK duplex barge defaults (echo cancel +
-- speech-band emphasis). Mini-app PCM capture keeps AEC/voice off.
local MIC_WAKE_CFG = {
    encoder = 'lc3',
    sample_rate = 16000,
    duration = 1000,
    bitrate = 32000,
    gain = MIC_GAIN_DEFAULT,
    aec = true,
    voice = true,
}

-- Mini-app WAV capture: raw PCM. No AEC / voice-mode by default — mini-apps
-- usually do not play speaker audio while recording (nothing to cancel).
local MIC_PCM_REC_CFG = {
    sample_rate = 16000,
    bit_depth = 16,
    gain = MIC_GAIN_DEFAULT,
}

local PREWAKE_READ_BYTES = 16
local PREWAKE_READ_TIMEOUT_SEC = 2.0
local PREWAKE_READ_POLL_SEC = 0.001

local function poll_first_mic_chunk_after_start(t0)
    local deadline = t0 + PREWAKE_READ_TIMEOUT_SEC
    while frame.time.utc() < deadline do
        local chunk = frame.microphone.read(PREWAKE_READ_BYTES)
        if chunk ~= nil and chunk ~= '' then
            return chunk
        end
        frame.sleep(PREWAKE_READ_POLL_SEC)
    end
    return nil
end


-- Firmware AEC for AI listening/TTS barge-in only (Halo speaker echo).
-- Mini-app recording leaves AEC off unless a future start{} opts in.
local function enable_firmware_aec()
    pcall(frame.microphone.aec, true)
    -- Voice-band post-filter (live toggle if start{} voice ignored on older FW).
    pcall(frame.microphone.voice, true)
end

local function start_mic_after_wake()
    local retry_until = frame.time.utc() + 0.25
    local attempt = 0
    while frame.time.utc() < retry_until do
        attempt = attempt + 1
        local ok, err = pcall(frame.microphone.start, MIC_WAKE_CFG)
        if ok then
            enable_firmware_aec()
        end
        if ok then
            return true, attempt
        end
        if is_interrupt(err) then
            error(err, 0)
        end
        frame.sleep(0.01)
    end
    return false, attempt
end

-- TEMP: IMU tap events disabled — standby/wake uses button + AAD only.
-- local function handle_tap()
--     send_data(string.char(TAP_EVENT_FLAG))
-- end

local function handle_click()
    print("CLICK")
    send_data(string.char(CLICK_EVENT_FLAG)..'\x01')
end

local function handle_long_click()
    print("LONG CLICK")
    send_data(string.char(CLICK_EVENT_FLAG)..'\x03')
end

-- Register button callbacks at init so script reset does not depend on the
-- phone re-sending TAP_SUBS (0x10). IMU tap is disabled for now (button + AAD wake).
local function configure_button_callbacks(label)
    if not IS_HALO then
        return false
    end
    local ok, err = pcall(function()
        -- frame.imu.tap_callback(handle_tap)
        frame.button.single(handle_click)
        frame.button.long(handle_long_click)
    end)
    if ok then
        return true
    end
    return false
end

local parsers = {}
parsers[DATA_MSG] = code.parse_code
parsers[CAPTURE_MSG] = camera.parse_capture_settings
parsers[SPEECH_WAVE_MSG] = code.parse_code
parsers[TSB_MSG] = text_sprite_block.parse_text_sprite_block
parsers[CLEAR_TSB_MSG] = code.parse_code
parsers[ISB_MSG] = image_sprite_block.parse_image_sprite_block
parsers[CLEAR_ISB_MSG] = code.parse_code
parsers[AVATAR_CACHE_MSG] = image_sprite_block.parse_image_sprite_block
local function parse_utf8_text(raw)
    if raw == nil then
        return { text = '' }
    end
    return { text = raw }
end
parsers[SHOW_AVATAR_MSG] = parse_utf8_text
parsers[XP_BURST_MSG] = parse_utf8_text
parsers[IMU_READ_MSG] = code.parse_code
parsers[HALO_TEXT_MSG.SCRIPT] = function(raw)
    if raw == nil or #raw < 2 then
        return { font = 16, rows = 4, text = '' }
    end
    return { font = string.byte(raw, 1), rows = string.byte(raw, 2), text = string.sub(raw, 3) }
end
parsers[HALO_TEXT_MSG.CAPTIONS] = function(raw)
    if raw == nil or #raw < 7 then
        return { font = 0 }
    end
    local s = {
        font = string.byte(raw, 1), x = string.byte(raw, 2), y = string.byte(raw, 3),
        w = string.byte(raw, 4), h = string.byte(raw, 5), lh = string.byte(raw, 6),
        lines = {},
    }
    local i = 8
    for _ = 1, string.byte(raw, 7) do
        if i + 1 > #raw then
            break
        end
        local kind, len = string.byte(raw, i), string.byte(raw, i + 1)
        s.lines[#s.lines + 1] = { kind, string.sub(raw, i + 2, i + 1 + len) }
        i = i + 2 + len
    end
    return s
end
parsers[HALO_TEXT_MSG.CURSOR] = function(raw)
    if raw == nil or #raw < 2 then
        return { index = 0 }
    end
    return { index = string.byte(raw, 1) * 256 + string.byte(raw, 2) }
end
parsers[SET_LAYOUT_MSG] = code.parse_code
parsers[STANDBY_MSG] = code.parse_code
local function parse_hud_chrome(raw)
    if raw == nil or #raw < 1 then
        return { capturing_dot = false, text = '' }
    end
    local capturing = (string.byte(raw, 1) == 1)
    local text = ''
    if #raw > 1 then
        text = string.sub(raw, 2)
    end
    return { capturing_dot = capturing, text = text }
end
parsers[LIGHT_STATUS_MSG] = parse_hud_chrome
parsers[DISPLAY_POWER_SAVE_MSG] = code.parse_code
parsers[SPEAKER_GAIN_MSG] = code.parse_code
parsers[MIC_GAIN_MSG] = code.parse_code
parsers[AEC_TUNE_MSG] = code.parse_code
parsers[SPEAKER_BUDGET_MSG] = code.parse_code
parsers[HUD_FONT_MSG] = code.parse_code

local function send_data(data)
    local try_until = frame.time.utc() + 2
    while frame.time.utc() < try_until do
        local ok, err = pcall(frame.bluetooth.send, data)
        if ok then
            return
        end
        if is_interrupt(err) then
            error(err, 0)
        end
    end
end

-- True when power_save(false) returns at once and the wake finishes in the
-- background (frame.camera.is_awake() reports when); earlier firmware blocks
-- in power_save(false) for the whole wake.
local function camera_wakes_async()
    return frame.camera.is_awake ~= nil
end

-- Camera back to sleep; on background-wake firmware this also cancels a
-- wake in progress without waiting for it.
local function camera_sleep()
    pcall(frame.camera.power_save, true)
end

local function is_battery_charging()
    if not frame.battery_charging then
        return false
    end
    local ok, charging = pcall(frame.battery_charging)
    if not ok then
        return false
    end
    return charging == true
end

local function send_batt_report()
    local level = 0
    local ok, v = pcall(frame.battery_level)
    if ok and type(v) == 'number' then
        level = math.floor(v)
        if level < 0 then
            level = 0
        end
        if level > 100 then
            level = 100
        end
    end
    local charging = 0
    if is_battery_charging() then
        charging = 1
    end
    send_data(string.char(BATTERY_STATUS_MSG, level, charging))
    last_batt_update = frame.time.utc()
    return last_batt_update
end

local function send_halo_batt_if_elapsed(last, interval)
    local t = frame.time.utc()
    if (last == 0) or ((t - last) > interval) then
        return send_batt_report()
    end
    return last
end

local function run_auto_exp(prev, interval)
    local t = frame.time.utc()
    if ((prev == 0) or ((t - prev) > interval)) then
        camera.run_auto_exposure()
        num_exposures = num_exposures + 1
        return t
    else
        return prev
    end
end

-- Phone -> Halo items that arrived during the charging hold (other than
-- version probes). The main loop runs them after the hold ends, as before.
local charging_hold_deferred_items = {}

-- Asks the phone for a 15 ms connection interval so images and other data
-- reach Halo about twice as fast as at the 30 ms default. Not 7.5 ms: Apple
-- refuses it outright and the refused request slows transfers down; 15 ms is
-- granted on both iOS and Android. Firmware before the bulk-transfer change
-- has no connection_interval(): nothing to do then.
local function request_fast_link()
    if frame.bluetooth.connection_interval then
        pcall(frame.bluetooth.connection_interval, 15)
    end
end

-- This Halo's EUI-64 (16 hex), so the phone can tell the backend which Halo
-- connected. Empty where the firmware has no frame.get_eui().
local function halo_eui()
    local ok, eui = pcall(frame.get_eui)
    if ok and type(eui) == "string" then
        return eui
    end
    return ""
end

-- 0x16 / 0x17 version replies (phone probe on connect / script check).
local function send_version_reply(code_byte)
    if code_byte == CHECK_FW_VERSION_FLAG then
        request_fast_link()
        send_data(string.char(CHECK_FW_VERSION_FLAG) .. "f_v:" .. frame.FIRMWARE_VERSION .. "|a_v:" .. app_version.VERSION .. "|p_v:" .. PKG_VERSION .. "|eui:" .. halo_eui())
    elseif code_byte == CHECK_SCRIPT_VERSION_FLAG then
        send_data(string.char(CHECK_SCRIPT_VERSION_FLAG) .. "A_" .. app_version.VERSION .. "|P_" .. PKG_VERSION)
    end
end

-- Charging hold stays in frame.standby, so the main loop never answers the
-- phone's connect probe. Answer version probes here. Returns true on the
-- connect probe (0x16): the caller leaves the hold so setup never needs a
-- button tap; the phone puts Halo back to sleep once it is set up.
local function answer_probes_in_charging_hold()
    local items = data.process_raw_items()
    local connect_probe = false
    for i = 1, #items do
        local raw = items[i][2]
        local code_byte = nil
        if items[i][1] == DATA_MSG and raw ~= nil and #raw >= 1 then
            code_byte = string.byte(raw, 1)
        end
        if code_byte == CHECK_FW_VERSION_FLAG or code_byte == CHECK_SCRIPT_VERSION_FLAG then
            local ok, err = pcall(send_version_reply, code_byte)
            if not ok and is_interrupt(err) then
                error(err, 0)
            end
            if code_byte == CHECK_FW_VERSION_FLAG then
                connect_probe = true
            end
        else
            charging_hold_deferred_items[#charging_hold_deferred_items + 1] = items[i]
        end
    end
    return connect_probe
end

local function enter_standby(listen_on_wake)
    -- Disarm AAD before mic stop — DMIC teardown can spuriously fire the T5838 callback.
    disarm_aad()

    -- Stop microphone, drain buffer, signal end-of-stream to phone
    if listening or recording then
        pcall(frame.microphone.stop)
        while frame.microphone.read(200) ~= nil do end
        if not listen_on_wake then
            pcall(send_data, string.char(AUDIO_DATA_FINAL_MSG))
        end
    end
    listening = false
    recording = false

    -- Stop speaker
    if IS_HALO and halo_speaker_started then
        pcall(frame.speaker.stop)
        halo_speaker_started = false
    end

    -- Clear and power save display on Halo
    display_sleep(DISPLAY_OWNER_STANDBY)

    -- Reset photo state
    photo_status = 'idle'
    capture_settings = nil
    camera_sleep()

    -- Phone 0x42 while plugged: take charging-hold immediately so we do not
    -- print 'Entering standby', arm listen-on-wake, then upgrade 15s later.
    if IS_HALO and is_battery_charging() then
        charging_hold = true
        listen_on_wake = false
        send_batt_report()
    end

    -- Flutter handshake: confirms device entered sleep (not on the wake hot path).
    if charging_hold then
        print('Entering charging standby')
    else
        print('Entering standby')
    end
    state[TSB_MSG] = nil
    state[ISB_MSG] = nil

    local function finish_standby_wake(source)
        disarm_aad()
        configure_button_callbacks('post-wake')
        if frame.bluetooth.is_connected() then
            if listen_on_wake then
                -- Binary keepalive before LC3 pump (phone arms VAS via 0xFE).
                send_keepalive(source)
                local t_mic_start = frame.time.utc()
                local mic_ok = start_mic_after_wake()
                if mic_ok then
                    listening = true
                    -- Capturing dot is phone-owned HUD chrome, not mic-on.
                    local prewake_chunk = poll_first_mic_chunk_after_start(t_mic_start)
                    if prewake_chunk ~= nil and prewake_chunk ~= '' then
                        send_data(string.char(AUDIO_DATA_NON_FINAL_MSG) .. prewake_chunk)
                    end
                    pump_mic_lc3_after_warmup()
                end
            else
                send_keepalive(source)
            end
            -- Display runs next main-loop tick.
            pending_post_standby_ui = true
            pending_post_standby_disconnected = false
        else
            pending_post_standby_ui = true
            pending_post_standby_disconnected = true
        end
    end

    if IS_HALO then
        while true do
            local standby_at = frame.time.utc()
            disarm_aad()
            if not charging_hold then
                frame.sleep(AAD_DISARM_SETTLE_SEC)
                configure_aad_for_standby('pre-sleep')
                frame.sleep(AAD_ARM_SETTLE_SEC)
            end
            local ok, err = pcall(frame.standby, STANDBY_HEARTBEAT_SEC)
            if not ok then
                disarm_aad()
                -- A break (Ctrl+C) during standby must reach the REPL.
                if is_interrupt(err) then
                    error(err, 0)
                end
                print('Standby error: ' .. tostring(err))
                return
            end

            local source = frame.wakeup_source and frame.wakeup_source() or 'unknown'
            -- Raw firmware source for every real wake (not the 15 s heartbeat),
            -- so a false "button" wake shows what Halo actually reported. Not
            -- the "Wakeup source:" prefix: the phone acts on that for AAD.
            if source ~= 'timeout' then
                print('Standby wake raw source: ' .. tostring(source))
            end
            local plugged = is_battery_charging()

            if charging_hold then
                if is_aad_wakeup_source(source) or is_tap_or_imu_wakeup_source(source) then
                    disarm_aad()
                    frame.sleep(AAD_DISARM_SETTLE_SEC)
                elseif source == 'timeout' then
                    if plugged then
                        send_keepalive('timeout')
                        send_batt_report()
                        frame.sleep(AAD_DISARM_SETTLE_SEC)
                    else
                        -- Unplugged: tell the phone (0x0C charging=0) and stay
                        -- asleep until a button press. Do not finish_standby_wake
                        -- — that would light the display/mic without a tap.
                        send_keepalive('timeout')
                        send_batt_report()
                        frame.sleep(AAD_DISARM_SETTLE_SEC)
                    end
                elseif is_button_wakeup_source(source) then
                    charging_auto_sleep_armed = false
                    charging_hold = false
                    finish_standby_wake(source)
                    break
                else
                    -- BLE / photo / unknown must not exit charging-hold.
                    -- Unknown was previously mapped to 0xFE button and woke
                    -- the phone every heartbeat.
                    send_keepalive('timeout')
                    frame.sleep(AAD_DISARM_SETTLE_SEC)
                    -- Settle lets the BLE receive callback queue the write;
                    -- reply to a connect probe, then wake for phone setup.
                    if answer_probes_in_charging_hold() then
                        charging_hold = false
                        finish_standby_wake('ble')
                        break
                    end
                end
            elseif is_aad_wakeup_source(source) then
                local elapsed = frame.time.utc() - standby_at
                if is_spurious_aad_wake(elapsed) then
                    disarm_aad()
                    frame.sleep(AAD_DISARM_SETTLE_SEC)
                else
                    finish_standby_wake(source)
                    break
                end
            elseif source == 'timeout' then
                if plugged then
                    -- Already in voice-idle standby: take charging-hold
                    -- and tell the phone (print was 'Entering standby' at
                    -- loop start, so LiveKit would otherwise stay up).
                    if not charging_hold then
                        charging_hold = true
                        print('Entering charging standby')
                    end
                    disarm_aad()
                    send_keepalive('timeout')
                    send_batt_report()
                    frame.sleep(AAD_DISARM_SETTLE_SEC)
                elseif frame.bluetooth.is_connected() and not listen_on_wake then
                    -- Phone connected but not in coordinated listen-on-wake standby:
                    -- full wake so probes/setup can proceed without a button tap.
                    finish_standby_wake('ble')
                    break
                else
                    -- Disconnected, or phone sent listen-on-wake standby: stay in the
                    -- sleep loop until AAD/button (avoid 15s auto-wake ping-pong).
                    send_keepalive('timeout')
                    last_batt_update = send_halo_batt_if_elapsed(last_batt_update, BATT_REPORT_INTERVAL_SEC)
                    frame.sleep(AAD_DISARM_SETTLE_SEC)
                end
            elseif is_tap_or_imu_wakeup_source(source) then
                disarm_aad()
                frame.sleep(AAD_DISARM_SETTLE_SEC)
            else
                finish_standby_wake(source)
                break
            end
        end
    else
        local ok, err = pcall(frame.sleep)
        if not ok and is_interrupt(err) then
            error(err, 0)
        end
    end
end

-- Rising-edge charger detect (2 consecutive samples ~2s apart). Only with no
-- phone connected: while connected the phone owns charging sleep (0x42 after
-- setup), so connect/setup never needs a button tap on the charger.
local function maybe_enter_charging_standby()
    if not IS_HALO then
        return
    end
    if photo_status ~= 'idle' then
        return
    end
    local t = frame.time.utc()
    if last_charge_poll ~= 0 and (t - last_charge_poll) < CHARGE_POLL_INTERVAL_SEC then
        return
    end
    last_charge_poll = t
    local charging = is_battery_charging()
    if charging ~= last_charging then
        send_batt_report()
    end
    if charging then
        if last_charging then
            charging_confirm_count = charging_confirm_count + 1
        else
            charging_confirm_count = 1
        end
        last_charging = true
        if charging_auto_sleep_armed and charging_confirm_count >= 2
            and not frame.bluetooth.is_connected() then
            charging_hold = true
            enter_standby(false)
        end
    else
        charging_confirm_count = 0
        last_charging = false
        charging_hold = false
        charging_auto_sleep_armed = true
    end
end

-- Dispatch table for DATA_MSG code_byte values.
-- Closures reference module-level upvalues (listening, recording, ui, etc.) by reference,
-- so they always see current state at call time.
local data_handlers = {
    [TAP_SUBS_FLAG] = function()
        -- Phone may still send 0x10 — arm buttons only (IMU tap disabled).
        configure_button_callbacks('phone')
    end,
    [STOP_TAP_FLAG] = function()
        -- frame.imu.tap_callback(nil)
        if IS_HALO then
            frame.button.single(nil)
            frame.button.long(nil)
        end
    end,

    [START_LISTENING_FLAG] = function()
        listening = true
        print("Starting microphone (AI/WW), LC3 16kHz/32kbps, MTU: " .. frame.bluetooth.max_length())
        if not recording then
            -- LC3 encoding: 40B frames vs 508B PCM packets — 8× less BLE bandwidth.
            local mic_ok = pcall(frame.microphone.start, MIC_WAKE_CFG)
            if mic_ok then
                enable_firmware_aec()
            end
            -- Capturing dot is phone-owned HUD chrome (0x71), not mic-on.
        end
    end,
    [STOP_LISTENING_FLAG] = function()
        print("Stopping microphone (AI)")
        listening = false
        if not recording then
            pcall(frame.microphone.stop)
            -- Drain any stale PCM frames accumulated since the last read.
            -- microphone.stop() is synchronous, so once the hardware buffer is
            -- emptied, microphone.read() will return nil immediately.
            -- The app-level ACK is sent only after this handler completes.
            -- This mirrors the cleanup logic used during disconnect.
            while frame.microphone.read(200) ~= nil do end
        end
    end,
    [START_RECORDING_FLAG] = function()
        recording = true
        print("Starting microphone (Miniapp), MTU: " .. frame.bluetooth.max_length())
        if listening then
            -- Miniapp needs raw PCM for WAV recording, but mic is currently in
            -- LC3 mode (listening). Restart in PCM so the WAV file gets valid data.
            -- No firmware AEC here: mini-app capture is not concurrent with
            -- Halo speaker TTS (nothing to cancel; keep voice-mode off too).
            print("[MIC] Switching from LC3 (AI) to PCM (recording) while listening")
            pcall(frame.microphone.stop)
            pcall(frame.microphone.start, MIC_PCM_REC_CFG)
        else
            pcall(frame.microphone.start, MIC_PCM_REC_CFG)
        end
    end,
    [STOP_RECORDING_FLAG] = function()
        print("Stopping microphone (Miniapp)")
        recording = false
        if listening then
            -- Recording is done; switch back to LC3 + firmware AEC for AI/WW.
            print("[MIC] Switching from PCM (recording) back to LC3 (AI) while listening")
            pcall(frame.microphone.stop)
            if pcall(frame.microphone.start, MIC_WAKE_CFG) then
                enable_firmware_aec()
            end
        else
            pcall(frame.microphone.stop)
        end
    end,
    [START_PLAYBACK_FLAG] = function()
        if IS_HALO then
            -- One startPlayback per reply: report the window since the last
            -- one so the app can match device counts to frames it sent.
            -- frame.speaker.stats needs FW >= 0.8.16; older FW skips it.
            if frame.speaker.stats then
                local ok_s, st = pcall(frame.speaker.stats, true)
                if ok_s and st then
                    print('SPKSTATS ble=' .. tostring(st.ble_bytes)
                        .. ' rej=' .. tostring(st.ble_rejected_bytes)
                        .. ' dec=' .. tostring(st.frames_decoded)
                        .. ' plc=' .. tostring(st.frames_plc)
                        .. ' mut=' .. tostring(st.frames_muted)
                        .. ' play=' .. tostring(st.blocks_played)
                        .. ' drop=' .. tostring(st.frames_dropped_stop)
                        .. ' wf=' .. tostring(st.frames_write_failed)
                        .. ' mis=' .. tostring(st.bytes_misaligned))
                end
            end
            print("starting Halo speaker playback")
            halo_speaker_started = true
            -- gain/budget: FW >= 0.8.9 per-stream loudness (ticket recipe with
            -- app-side PCM conditioning). pcall keeps older FW soft-fail safe.
            pcall(frame.speaker.start, {encoder="lc3", sample_rate=16000, channels=1, duration=1000, bitrate=32000, volume=halo_speaker_volume, gain=halo_speaker_gain, budget=halo_speaker_budget})
            -- Cue/TTS startPlayback is control-class and is not dropped when
            -- Audio TX owns GATT. Wake OLED + static conversing rainbow here.
            ensure_speech_layout()
        end
    end,
    [STOP_PLAYBACK_FLAG] = function()
        if IS_HALO then
            print("Stopping Halo speaker playback")
            halo_speaker_started = false
            pcall(frame.speaker.stop)
        end
    end,
    [CHECK_FW_VERSION_FLAG] = function()
        send_version_reply(CHECK_FW_VERSION_FLAG)
        -- Phone probes 0x16 on every connect; push a fresh battery level on
        -- the next main-loop tick instead of waiting out the 120s interval.
        last_batt_update = 0
    end,
    [CHECK_SCRIPT_VERSION_FLAG] = function()
        send_version_reply(CHECK_SCRIPT_VERSION_FLAG)
    end,
    [HOLD_RESPONSE_FLAG] = function()
        print("HOLD FOR RESPONSE")
        -- Do nothing, just keep awake
    end,

    [GET_PAN_FLAG] = function()
        local x, y = frame.display.get_pan()
        -- Fall back to tracked values on Halo where get_pan() may return 0,0
        if x == 0 and y == 0 then
            x = _pan_x_current
            y = _pan_y_current
        end
        print("get_pan:"..x..","..y)
    end,
}

local handlers = {}

handlers[DATA_MSG] = function(parsed_data)
    local code_byte = parsed_data.value
    -- Speaker volume is a range (0x80-0xE4), not a single key; handle before dispatch
    if IS_HALO and code_byte >= HALO_SPEAKER_VOLUME_BASE_FLAG and code_byte <= HALO_SPEAKER_VOLUME_MAX_FLAG then
        halo_speaker_volume = code_byte - HALO_SPEAKER_VOLUME_BASE_FLAG
        if halo_speaker_started then
            pcall(frame.speaker.start, {encoder="lc3", sample_rate=16000, channels=1, duration=1000, bitrate=32000, volume=halo_speaker_volume, gain=halo_speaker_gain, budget=halo_speaker_budget})
        end
    elseif code_byte >= PAN_X_BASE_FLAG and code_byte <= PAN_X_BASE_FLAG + 20 then
        _pending_pan_x = (code_byte - PAN_X_BASE_FLAG) * 5 - 50
    elseif code_byte >= PAN_Y_BASE_FLAG and code_byte <= PAN_Y_BASE_FLAG + 20 then
        local py = (code_byte - PAN_Y_BASE_FLAG) * 5 - 50
        frame.display.set_pan(_pending_pan_x, py)
        _pan_x_current = _pending_pan_x
        _pan_y_current = py
        print("pan:".._pending_pan_x..","..py)
        ui:invalidate()
    else
        local h = data_handlers[code_byte]
        if h then
            h()
        else
            print("Warning: Unknown DATA_MSG code: " .. tostring(code_byte))
        end
    end
end

handlers[CAPTURE_MSG] = function(parsed_data)
    print("CAPTURE REQUEST")
    wake_panel_for_content()
    num_exposures = 0
    if photo_status ~= 'idle' then
        print("Previous photo still in progress, ignoring new capture request")
    else
        photo_status = 'capturing'
        capture_settings = parsed_data
    end
end

local function apply_hud_chrome(parsed_data)
    local t = parsed_data.text or ''
    -- No red dot in any state; always show real content.
    wake_panel_for_content()
    if ui.header and ui.header.set_recording then
        ui.header:set_recording(false)
    end
    -- Sync battery ring breathing with "Capturing for memory" text.
    local is_capturing_text = (t ~= '' and string.sub(t, 1, 20) == "Capturing for memory")
    if ui.bg and ui.bg.set_breathing then
        ui.bg:set_breathing(is_capturing_text)
    end
    local target = ui.status or (ui.body and ui.body.set_text and ui.body)
    if target then
        if t == '' then
            target:clear_text()
        else
            target:set_text(t)
        end
        ui:invalidate()
    end
end

-- Replaces `ui` with the layout for `layout_code` (1..4, 6). Wipes the outgoing
-- body/status/image first. Returns true when the layout changed.
local function switch_layout(layout_code)
    avatar_card_showing = false
    wake_panel_for_content()
    if IS_HALO and display_in_power_save then
        display_wake(DISPLAY_OWNER_NONE)
    end

    -- Wipe the outgoing body/status/image from the Halo framebuffer BEFORE replacing
    -- `ui`. Without this paint, previous HUD/speech rects can remain visible.
    if IS_HALO then
        if ui.body then
            frame.display.rect(ui.body.x, ui.body.y, ui.body.w, ui.body.h, 0x000000, true)
        end
        if ui.status then
            frame.display.rect(ui.status.x, ui.status.y, ui.status.w, ui.status.h, 0x000000, true)
        end
        if ui.image then
            frame.display.rect(ui.image.x, ui.image.y, ui.image.w, ui.image.h, 0x000000, true)
        end
    end

    if ui:is("TextLayout") then
        if ui.body and ui.body.clear_text then ui.body:clear_text() end
        collectgarbage()
    elseif ui:is("SpeechLayout") then
        if ui.status and ui.status.clear_text then ui.status:clear_text() end
        collectgarbage()
    elseif ui:is("EncounterLayout") then
        if ui.body and ui.body.clear_text then ui.body:clear_text() end
        if ui.image then ui.image:clear_lines() end
        collectgarbage()
    elseif ui:is("ImageLayout") then
        ui.image:clear_lines()
        collectgarbage()
    end

    if layout_code == 1 then
        ui = TextLayout:new()
    elseif layout_code == 2 then
        ui = SpeechLayout:new()
    elseif layout_code == 3 then
        ui = EncounterLayout:new()
    elseif layout_code == 4 then
        ui = ImageLayout:new()
    elseif layout_code == 6 then
        -- Full-screen picture, no battery ring (Noa / mini-app pictures).
        ui = ImageLayout:new(true)
    elseif layout_code == 7 then
        ui = TeleprompterLayout:new()
    elseif layout_code == 8 then
        -- Required here, not as a chunk local: main.lua is at 200 locals.
        ui = require("captions_layout.min"):new()
    else
        print("Warning: Received unknown layout code: " .. tostring(layout_code) .. ". Ignoring.")
        return false
    end

    current_layout_code = layout_code
    ui:clear()
    ui:invalidate()
    -- Paint SpeechLayout in this tick so conversing is never a blank frame.
    if layout_code == 2 and not (IS_HALO and display_in_power_save) then
        ui:render()
        if not IS_HALO then
            frame.display.show()
        end
    end
    collectgarbage()
    return true
end

handlers[SET_LAYOUT_MSG] = function(parsed_data)
    local layout_code = parsed_data.value
    -- Stale opcode 5 is TextLayout (HUD chrome).
    if layout_code == 5 then
        layout_code = 1
    end
    if layout_code == current_layout_code then return end
    switch_layout(layout_code)
end

-- Cached avatar sprite strips (AVATAR_CACHE_MSG). Kept across layout switches:
-- `clear_lines` nils the table it is given, so SHOW_AVATAR hands the view a copy.
local avatar_cache = nil

handlers[AVATAR_CACHE_MSG] = function(parsed_data)
    if parsed_data == nil then
        return
    end
    local isb = parsed_data
    if isb.current_sprite_index > 0 and isb.active_sprites == isb.total_sprites then
        avatar_cache = { sprites = isb.sprites, line_height = isb.sprite_line_height }
        -- Detach so the next header starts a fresh block without niling the cache.
        state[AVATAR_CACHE_MSG] = nil
        collectgarbage()
        print("AVC:ok")
    end
end

handlers[SHOW_AVATAR_MSG] = function(parsed_data)
    if avatar_cache == nil then
        print("AVC:none")
        return
    end
    if current_layout_code ~= 3 then
        if not switch_layout(3) then
            return
        end
    else
        wake_panel_for_content()
        if ui.image then ui.image:clear_lines() end
        if ui.body and ui.body.clear_text then ui.body:clear_text() end
    end
    local lines = {}
    for i, strip in pairs(avatar_cache.sprites) do
        lines[i] = strip
    end
    ui.image:set_lines(lines, avatar_cache.line_height)
    local t = (parsed_data and parsed_data.text) or ''
    t = string.gsub(t, '^%s+', '')
    t = string.gsub(t, '%s+$', '')
    if t ~= '' and ui.body and ui.body.set_text then
        ui.body:set_text(t)
    end
    if ui.bg and ui.bg.invalidate then
        ui.bg:invalidate()
    end
    ui:invalidate()
    -- Paint in this tick: the card must be on glass before the listening cue.
    if not (IS_HALO and display_in_power_save) then
        ui:render()
        if not IS_HALO then
            frame.display.show()
        end
    end
    avatar_card_showing = true
    print("AVC:shown")
end

-- "+XP" coin (view/xp_coin.lua): drawn over the current layout by the loop.
handlers[XP_BURST_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local t = (parsed_data and parsed_data.text) or ''
    wake_panel_for_content()
    if display_in_power_save then
        display_wake(DISPLAY_OWNER_NONE)
    end
    XpCoin.start(t)
end

-- Teleprompter: the text once, then only word numbers, so a highlight
-- move is a 2-byte packet and repaints just the words that changed.
handlers[HALO_TEXT_MSG.SCRIPT] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local text = (parsed_data and parsed_data.text) or ''
    if not string.find(text, '%S') then
        if ui:is("TeleprompterLayout") then
            switch_layout(1)
        end
        print("TELEPROMPTER:0")
        return
    end
    if not ui:is("TeleprompterLayout") then
        switch_layout(7)
    end
    local count = ui.body:set_script(text, parsed_data.font, parsed_data.rows)
    print("TELEPROMPTER:" .. tostring(count))
end

-- Live Captions / Translator: the whole visible screen in one message.
handlers[HALO_TEXT_MSG.CAPTIONS] = function(screen)
    if not IS_HALO then
        return
    end
    if screen.font == 0 then
        if ui:is("CaptionsLayout") then
            switch_layout(1)
        end
        return
    end
    if not ui:is("CaptionsLayout") then
        switch_layout(8)
    end
    ui.body:set_screen(screen)
end

handlers[HALO_TEXT_MSG.CURSOR] = function(parsed_data)
    if ui:is("TeleprompterLayout") then
        ui.body:set_cursor(parsed_data.index or 0)
    end
end

-- Motion Sensor mini-app step: the phone asks for one reading here because
-- its REPL string is never read while this script runs.
handlers[IMU_READ_MSG] = function(parsed_data)
    local action = (parsed_data and parsed_data.value) or 0
    local ok, reading = pcall(function()
        if action == 1 then
            local r = frame.imu.raw()
            local a, c = r.accelerometer, r.compass
            -- Whole milli-units: one print must stay one BLE notification.
            return string.format(
                '{"accelerometer":{"x":%.0f,"y":%.0f,"z":%.0f},"compass":{"x":%.0f,"y":%.0f,"z":%.0f}}',
                a.x, a.y, a.z, c.x, c.y, c.z)
        end
        local d = frame.imu.direction()
        return string.format('{"pitch":%.2f,"roll":%.2f,"heading":%.2f}',
            d.pitch, d.roll, d.heading)
    end)
    if ok then
        print('IMU:' .. reading)
    else
        print('IMU:error ' .. tostring(reading))
    end
end

handlers[SPEECH_WAVE_MSG] = function(parsed_data)
    -- The wake avatar card can land after the phone's SET_LAYOUT(speech),
    -- which then did nothing: the phone wants speech, so the card gives way.
    -- A real encounter (no card) still ignores the wave.
    if avatar_card_showing and ui:is("EncounterLayout")
        and display_owner ~= DISPLAY_OWNER_TTS_AB
        and display_owner ~= DISPLAY_OWNER_STANDBY then
        switch_layout(2)
    end
    if ui:is("SpeechLayout") then
        local mode = parsed_data.value or 0
        if ui.body and ui.body.set_mode then
            ui.body:set_mode(mode)
        elseif ui.body and ui.body.speech_wave then
            ui.body.speech_wave:set_mode(mode)
        end
        ui.body:invalidate()
        ui:invalidate()
    else
        print("Warning: Received SPEECH_WAVE_MSG but current layout is " .. tostring(ui.type) .. " not SpeechLayout. Ignoring.")
    end
end


handlers[LIGHT_STATUS_MSG] = function(parsed_data)
    -- TTS A/B / standby: do not wake the panel from HUD.
    if IS_HALO and display_in_power_save then
        if display_owner == DISPLAY_OWNER_TTS_AB or display_owner == DISPLAY_OWNER_STANDBY then
            return
        end
    end
    apply_hud_chrome(parsed_data)
end

handlers[DISPLAY_POWER_SAVE_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    if parsed_data.value == 1 then
        display_sleep(DISPLAY_OWNER_TTS_AB)
        print("Display power_save ON (TTS A/B)")
    else
        display_wake(DISPLAY_OWNER_NONE)
        print("Display power_save OFF (TTS A/B)")
    end
end

handlers[HUD_FONT_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local n = parsed_data.value
    if n == nil then
        return
    end
    PlainTextView.set_hud_font_size(n)
    if ui and ui.body and ui.body.invalidate then
        ui.body:invalidate()
        ui:invalidate()
    end
    print("HUD font=" .. tostring(PlainTextView.get_hud_font_size()))
end

handlers[SPEAKER_GAIN_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local g = parsed_data.value
    if g == nil then
        return
    end
    if g < 0 then g = 0 end
    if g > 12 then g = 12 end
    halo_speaker_gain = g
    print("Speaker gain=" .. tostring(halo_speaker_gain) .. " (TTS A/B)")
    if halo_speaker_started then
        pcall(frame.speaker.start, {encoder="lc3", sample_rate=16000, channels=1, duration=1000, bitrate=32000, volume=halo_speaker_volume, gain=halo_speaker_gain, budget=halo_speaker_budget})
    end
end

handlers[SPEAKER_BUDGET_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local b = parsed_data.value
    if b == nil then
        return
    end
    -- Firmware accepts budget 10-100 (percent); outside that start() errors.
    if b < 10 then b = 10 end
    if b > 100 then b = 100 end
    halo_speaker_budget = b
    print("Speaker budget=" .. tostring(halo_speaker_budget) .. "mA (TTS A/B)")
    if halo_speaker_started then
        pcall(frame.speaker.start, {encoder="lc3", sample_rate=16000, channels=1, duration=1000, bitrate=32000, volume=halo_speaker_volume, gain=halo_speaker_gain, budget=halo_speaker_budget})
    end
end

-- Firmware AEC tune. From 0.8.19 the firmware scales every gate threshold by
-- the mic gain itself and its defaults are tuned for gain 3–4, so what ships
-- is plain firmware defaults.
local AEC_TUNE_DEFAULTS = 0
local AEC_TUNE_0817 = 1
local AEC_TUNE_HALO04 = 2

-- 0.8.17 gate / suppressor / ceiling and its 160 ms mid-reply re-arm
-- (PROTOCOL.md `aec_tune`). From 0.8.19 the gate values are gain-1 referenced,
-- so this is the 0.8.17 value set, not an exact 0.8.17 replay.
local AEC_TUNE_0817_VALUES = {
    gate_kappa = 0.15, gate_absfloor = 0.5, gate_hang_ms = 1000,
    sup_beta = 1.5, sup_floor = 0.1, gate_band_hz = 0, cap_split_hz = 0,
    cap_hi_split_hz = 0, rearm_ms = 160,
}

-- Developer's Halo 04 sitting (10-07) with gate_kappa raised to 0.40. Tuned
-- to that unit only (a strongly coupled Halo 28 opens on echo with it): Dev
-- Tools test preset, never a default.
local AEC_TUNE_HALO04_VALUES = {
    cap_hi_gcap = 0.051, cap_hi_split_hz = 1000, gate_kappa = 0.40,
    steady_gcap = 0.1, sup_floor = 0.1,
}

local function apply_aec_tune(preset)
    if not IS_HALO or frame.microphone.aec_tune == nil then
        print("AEC tune unsupported (FW " .. tostring(frame.FIRMWARE_VERSION) .. ")")
        return
    end
    local ok, t = pcall(frame.microphone.aec_tune, 'defaults')
    local label = "defaults"
    if ok and preset == AEC_TUNE_0817 then
        label = "0.8.17"
        ok, t = pcall(frame.microphone.aec_tune, AEC_TUNE_0817_VALUES)
    elseif ok and preset == AEC_TUNE_HALO04 then
        label = "halo04-kappa0.40"
        ok, t = pcall(frame.microphone.aec_tune, AEC_TUNE_HALO04_VALUES)
    end
    if not ok then
        print("AEC tune failed: " .. tostring(t))
        return
    end
    print("AEC tune=" .. label
        .. " gain=" .. tostring(MIC_WAKE_CFG.gain)
        .. " gate_kappa=" .. tostring(t.gate_kappa)
        .. " gate_absfloor=" .. tostring(t.gate_absfloor)
        .. " gate_edge_abs=" .. tostring(t.gate_edge_abs)
        .. " rearm_ms=" .. tostring(t.rearm_ms))
end

handlers[AEC_TUNE_MSG] = function(parsed_data)
    apply_aec_tune(parsed_data.value)
end

handlers[MIC_GAIN_MSG] = function(parsed_data)
    if not IS_HALO then
        return
    end
    local v = parsed_data.value
    if v == nil then
        return
    end
    local g = v - 10
    if g < -10 then g = -10 end
    if g > 10 then g = 10 end
    MIC_WAKE_CFG.gain = g
    MIC_PCM_REC_CFG.gain = g
    print("Mic gain=" .. tostring(g) .. " (dev test)")
    -- Apply now on the AI/WW path. Mini-app PCM recording is left alone so a
    -- WAV capture is not cut mid-file; it picks the gain up on its next start.
    if listening and not recording then
        pcall(frame.microphone.stop)
        while frame.microphone.read(200) ~= nil do end
        if pcall(frame.microphone.start, MIC_WAKE_CFG) then
            enable_firmware_aec()
        end
    end
end

handlers[CLEAR_TSB_MSG] = function(parsed_data)
    -- Halo HUD is firmware chrome (0x71), not TSB. Keep CLEAR for Frame leftovers.
    if ui:is("EncounterLayout") or ui:is("TextLayout") then
        if IS_HALO and ui.body then
            frame.display.rect(ui.body.x, ui.body.y, ui.body.w, ui.body.h, 0x000000, true)
        end
        if ui.body and ui.body.clear_text then
            ui.body:clear_text()
        elseif ui.body and ui.body.clear_lines then
            ui.body:clear_lines()
        end
        ui:invalidate()
    end
    state[TSB_MSG] = nil
    collectgarbage()
end

handlers[TSB_MSG] = function(parsed_data)
    -- Halo HUD/encounter names are firmware Dogica (0x71). Ignore leftover TSB.
    if IS_HALO then
        return
    end
    if parsed_data ~= nil and (ui:is("EncounterLayout") or ui:is("TextLayout")) then
        local tsb = parsed_data
        if #tsb.sprites > 0 and ui.body and ui.body.set_lines then
            ui.body:set_lines(tsb.sprites, tsb.line_height)
            ui:invalidate()
        end
    end
end

handlers[CLEAR_ISB_MSG] = function(parsed_data)
    -- Report partial-strip missed delivery before clearing (1 TX only on failure)
    local prev = state[ISB_MSG]
    if prev ~= nil and prev.active_sprites ~= nil and prev.total_sprites ~= nil then
        if prev.active_sprites < prev.total_sprites then
            print("ISB:miss " .. tostring(prev.active_sprites) .. "/" .. tostring(prev.total_sprites))
        end
    end
    if ui:is("EncounterLayout") or ui:is("ImageLayout") then
        ui.image:clear_lines()
        -- Image rect overwrites the battery ring on both Encounter and Image layouts.
        -- Force BgView redraw so we never leave a black center with a stale ring.
        -- The full-screen picture layout has no ring.
        if ui.bg then
            ui.bg.last_active_segments = -1
            ui.bg:invalidate()
        end
        ui:invalidate()
    end
    state[ISB_MSG] = nil
    collectgarbage()
end

handlers[ISB_MSG] = function(parsed_data)
    wake_panel_for_content()
    if IS_HALO and display_in_power_save then
        display_wake(DISPLAY_OWNER_NONE)
    end
    if parsed_data ~= nil and (ui:is("EncounterLayout") or ui:is("ImageLayout")) then
        local isb = parsed_data
        -- Use active_sprites (not #sprites): sparse tables fool the # operator.
        -- Render once when all strips arrive; intermediate ui:invalidate() calls
        -- would trigger display.show() (200–500ms) and starve the BLE queue.
        if isb.current_sprite_index > 0 and isb.active_sprites == isb.total_sprites then
            ui.image:set_lines(isb.sprites, isb.sprite_line_height)
            -- Image blit can cover ring pixels; force a full BgView redraw after.
            if ui.bg and ui.bg.invalidate then
                ui.bg:invalidate()
            end
            ui:invalidate()
            print("ISB:ok")
        end
    else
        print("Warning: Received ISB_MSG but current layout is not EncounterLayout or ImageLayout. Ignoring.")
        -- Drop partial accumulator so a later imageLayout send starts clean.
        state[ISB_MSG] = nil
    end
end

handlers[STANDBY_MSG] = function(parsed)
    print('Standby message received from phone')
    local listen_on_wake = parsed ~= nil and parsed.value == 1
    enter_standby(listen_on_wake)
end

-- Track hardware faults so the phone app knows what's broken
local hw_faults = {}

if IS_HALO then
    -- Display init (wrapped in pcall)
    local ok, err = pcall(frame.display.power_save, false)
    if not ok then
        table.insert(hw_faults, "Display")
        print("HW_FAULT:Display:" .. tostring(err))
    else
        display_in_power_save = false
    end
    pcall(frame.display.brightness, 50)
    pcall(frame.display.clear)

    configure_button_callbacks('init')

    -- The tune is device-global until reboot: always start from the shipped
    -- set, so a dev A/B from an earlier session never outlives it.
    if frame.microphone.aec_tune ~= nil then
        apply_aec_tune(AEC_TUNE_DEFAULTS)
    end

    -- Camera hardware check (wrapped in pcall)
    ok, err = pcall(frame.camera.power_save, false)
    if not ok then
        table.insert(hw_faults, "Camera")
        print("HW_FAULT:Camera:" .. tostring(err))
    end
    pcall(frame.camera.power_save, true)
else
    frame.display.text("\u{F000D}", 100, 100)
    frame.display.show()
end
collectgarbage("collect")
if #hw_faults > 0 then
    print("App started|FAULTS:" .. table.concat(hw_faults, ","))
else
    print("App started")
end
frame.sleep(0.001) -- TODO remove: yield for a moment to allow print to transmit

local last_msg_time = frame.time.utc()

-- Mic packet size: LC3 (listening, not recording) → whole 40B frames so the
-- phone decoder stays frame-aligned after a standby-wake rejoin; raw PCM
-- (recording) → an even byte count for 16-bit samples.
local function mic_packet_bytes()
    if listening and not recording then
        return lc3_aligned_mtu()
    end
    return ble_packet_payload() // 2 * 2
end

-- Sends one mic packet if one is ready. Leaves end-of-stream (read() → nil)
-- to the mic section of the main loop, which reads again and handles it.
local function send_ready_mic_packet()
    local audio_data = frame.microphone.read(mic_packet_bytes())
    if audio_data ~= nil and audio_data ~= '' then
        send_data(string.char(AUDIO_DATA_NON_FINAL_MSG) .. audio_data)
    end
end

-- Time per main-loop pass spent sending photo packets; the rest of the loop
-- (UI, battery, messages) runs between slices.
local PHOTO_SEND_SLICE_SEC = 0.03

-- Capture with capture_settings; the camera must be awake (or, before the
-- background wake, capture() itself waits for the wake to finish).
local function start_capture()
    local settings = capture_settings
    capture_settings = nil
    local ok, err = pcall(function()
        if not IS_FRAME then
            -- Halo
            local pipeline = {}
            frame.camera.mpix.op.debayer_2x2(pipeline)
            frame.camera.mpix.op.correct_black_level(pipeline)
            frame.camera.mpix.op.correct_white_balance(pipeline)
            frame.camera.mpix.op.jpeg_encode(pipeline)
            frame.camera.mpix.set_pipeline(pipeline)
        end
        frame.camera.capture{resolution=settings.resolution, quality=settings.quality}
    end)
    if not ok then
        if is_interrupt(err) then
            error(err)
        end
        -- FW 0.8.32: a new resolution while a capture is still in flight
        -- (one that timed out above) raises. Drop this photo like a failed
        -- wake (the phone's request times out) instead of the loop error
        -- showing on the display.
        print('Camera capture failed: ' .. tostring(err))
        camera_sleep()
        photo_status = 'idle'
        return
    end
    photo_status = 'processing'
    photo_capture_started_at = frame.time.utc()
end

while true do
    local loop_ok, loop_err = pcall(function()
        if pending_post_standby_ui then
            pending_post_standby_ui = false
            apply_post_standby_ui(not pending_post_standby_disconnected)
            -- Report battery immediately after standby wake.
            last_batt_update = 0
        end

        local items = data.process_raw_items()
        if #charging_hold_deferred_items > 0 then
            for i = 1, #items do
                charging_hold_deferred_items[#charging_hold_deferred_items + 1] = items[i]
            end
            items = charging_hold_deferred_items
            charging_hold_deferred_items = {}
        end
        if #items > 0 then
            sleep_started = false
            disconnected = false
            for i = 1, #items do
                local flag = items[i][1]
                local raw = items[i][2]
                if parsers[flag] then
                    local parsed
                    -- accumulating types: use previous state
                    if flag == TSB_MSG or flag == ISB_MSG or flag == AVATAR_CACHE_MSG then
                        parsed = parsers[flag](raw, state[flag])
                        state[flag] = parsed
                    else
                        parsed = parsers[flag](raw)
                    end

                    if handlers[flag] then
                        local ok, err = pcall(handlers[flag], parsed)
                        if not ok then
                            -- A break during a long handler (standby loop)
                            -- must reach the main loop, not be printed.
                            if is_interrupt(err) then
                                error(err, 0)
                            end
                            print(err)
                        end
                    else
                        print("Warning: No handler for flag: " .. tostring(flag))
                    end
                else
                    print("Warning: No parser for flag: " .. tostring(flag))
                end
            end
            last_msg_time = frame.time.utc()
        end

        -- sleep/wake handling
        if frame.bluetooth.is_connected() == false and not disconnected then
            -- the first time we notice we are disconnected
            disconnected = true
            disconnected_time = frame.time.utc()
            pcall(frame.microphone.stop)
            -- drain the remaining audio data
            while frame.microphone.read(200) ~= nil do end

            -- reset state
            photo_status = 'idle'
            camera_sleep()
            listening = false
            recording = false
            state[TSB_MSG] = nil
            state[ISB_MSG] = nil
            collectgarbage()
            -- wake the display in case we just woke up from standby
            display_wake(DISPLAY_OWNER_NONE)
            pcall(frame.display.clear)
            ui = PlainTextLayout:new()
            ui.header:set_disconnected(false)
            ui.body:set_text("disconnected")
            ui:invalidate()
        elseif disconnected then
            -- we are marked as disconnected, check if we are reconnected or should go back to sleep
            if frame.bluetooth.is_connected() then
                -- Reconnected before standby — restore session layout; phone
                -- will push the correct display content via BLE.
                disconnected = false
                state[TSB_MSG] = nil
                state[ISB_MSG] = nil
                ui = TextLayout:new()
                current_layout_code = 1
                ui.header:set_disconnected(false)
                pcall(frame.display.clear)
                ui:invalidate()
            elseif (frame.time.utc() - disconnected_time) > 10 then
                enter_standby(false)
                -- Allow disconnection handler to re-evaluate BT state on next iteration:
                -- if still disconnected it re-shows the message and restarts the timer;
                -- if reconnected, normal operation resumes.
                disconnected = false
                if frame.bluetooth.is_connected() then
                    pcall(frame.display.power_save, false)
                    state[TSB_MSG] = nil
                    state[ISB_MSG] = nil
                    ui = TextLayout:new()
                    current_layout_code = 1
                    ui.header:set_disconnected(false)
                    pcall(frame.display.clear)
                    ui:invalidate()
                end
            end
        end
        if photo_status ~= 'idle' then
            if photo_status == 'capturing' then
                print("CAPTURE")

                -- From FW 0.8.20 a failed sensor resume raises instead of
                -- reporting the camera active. Drop this photo (the phone's
                -- request times out) rather than loop on LOOP_ERROR; the next
                -- request retries the resume.
                local cam_ok, cam_err = pcall(frame.camera.power_save, false)
                if not cam_ok then
                    if is_interrupt(cam_err) then
                        error(cam_err)
                    end
                    print('Camera resume failed: ' .. tostring(cam_err))
                    photo_status = 'idle'
                    capture_settings = nil
                    return
                end
                if camera_wakes_async() then
                    photo_status = 'waking'
                    photo_wake_started_at = frame.time.utc()
                else
                    start_capture()
                end

            elseif photo_status == 'waking' then
                -- is_awake() raises if the wake failed
                local wake_ok, awake = pcall(frame.camera.is_awake)
                if wake_ok and awake then
                    start_capture()
                elseif not wake_ok or (frame.time.utc() - photo_wake_started_at) > PHOTO_WAKE_TIMEOUT_SEC then
                    if not wake_ok and is_interrupt(awake) then
                        error(awake)
                    end
                    print('Camera wake failed: ' .. tostring(awake))
                    camera_sleep()
                    photo_status = 'idle'
                    capture_settings = nil
                end

            elseif photo_status == 'processing' then
                if frame.camera.image_ready() then
                    frame.camera.power_save(true)
                    photo_status = 'sending'
                elseif (frame.time.utc() - photo_capture_started_at) > PHOTO_PROCESSING_TIMEOUT_SEC then
                    print('Photo capture timed out, resetting camera')
                    pcall(frame.camera.power_save, true)
                    photo_status = 'idle'
                end

            elseif photo_status == 'sending' then
                -- Send photo packets for one time slice, first sending any
                -- mic audio that is ready before each one, so a photo never
                -- holds up the mic stream (they share the data characteristic)
                local image_bytes = ble_packet_payload()
                local slice_end = frame.time.utc() + PHOTO_SEND_SLICE_SEC
                repeat
                    if listening or recording then
                        send_ready_mic_packet()
                    end
                    local image_data = frame.camera.read(image_bytes)
                    if image_data == nil then
                        send_data('\x08')
                        photo_status = 'idle'
                        break
                    elseif image_data ~= '' then
                        send_data('\x07' .. image_data)
                    end
                until frame.time.utc() >= slice_end
            end
        end

        if listening or recording then
            -- we want to read and send audio a bit more frequently than
            -- the audio bitrate to catch up if we fall behind.
            -- We also send the audio end flag when the microphone is stopped
            -- and the buffer is drained
            local audio_data = nil
            local audio_mtu = mic_packet_bytes()

            for i = 1, AUDIO_BURST_MAX do
                audio_data = frame.microphone.read(audio_mtu)

                if audio_data == nil then
                    send_data(string.char(AUDIO_DATA_FINAL_MSG))
                    if listening then
                        print("STOPPED LISTENING (AI)")
                        listening = false
                    end
                    if recording then
                         print("STOPPED RECORDING (Miniapp)")
                         recording = false
                    end
                    break
                elseif audio_data ~= '' then
                    send_data(string.char(AUDIO_DATA_NON_FINAL_MSG) .. audio_data)
                end
            end

            -- 8kHz/8 bit is 8000b/s, i.e. 8000/MTU packets per second
            -- but we send up to 10 packets and sleep for (MTU/6k) between packets
            -- but while photo packets are sending we don't pause here (while
            -- the camera captures and encodes we do, leaving it the CPU)
            if photo_status ~= 'sending' then
                frame.sleep(DELAY_PER_PACKET)
            end
        end

        ui:update()
        if ui.is_dirty then
            if IS_HALO and display_in_power_save then
                if display_owner ~= DISPLAY_OWNER_TTS_AB and display_owner ~= DISPLAY_OWNER_STANDBY then
                    display_wake(DISPLAY_OWNER_NONE)
                end
            end
            if not (IS_HALO and display_in_power_save) then
                ui:render()
                if not IS_HALO then
                    frame.display.show()
                end
            end
        end
        -- After the layout paint so the coin stays on top.
        XpCoin.tick(ui, IS_HALO and display_in_power_save)

        -- Yield while listening so mic + UI redraw do not spin the main loop.
        if listening and photo_status ~= 'sending' then
            frame.sleep(0.005)
        end

        last_batt_update = send_halo_batt_if_elapsed(last_batt_update, BATT_REPORT_INTERVAL_SEC)
        maybe_enter_charging_standby()

        if not listening and not recording then
            if photo_status == 'idle' then
                -- protected call because right at startup the peripherals might not be inited and ready to sleep
                frame.sleep(0.1)
            elseif photo_status ~= 'sending' then
                -- capturing/encoding: poll for the image without holding the CPU
                frame.sleep(0.005)
            end
        end

        if IS_FRAME then
            last_auto_exp = run_auto_exp(last_auto_exp, 0.1)
        end
        -- A full collection every pass is slow with this app's heap; while a
        -- photo is sending, collect incrementally so the slices stay frequent
        if photo_status == 'sending' then
            collectgarbage("step")
        else
            collectgarbage("collect")
        end
    end)

    if not loop_ok then
        -- If it's a CTRL+C then break out of the main loop
        if is_interrupt(loop_err) then
            print('CTRL+C signal - exiting: ' .. tostring(loop_err))
            -- Callbacks survive a break on FW 0.8.12 (only Ctrl+D clears
            -- them): leave the REPL with mic, speaker, AAD, buttons and the
            -- BLE callback off. No frame.sleep — the REPL must answer fast.
            pcall(frame.microphone.stop)
            if IS_HALO then
                pcall(frame.speaker.stop)
                halo_speaker_started = false
                pcall(disarm_aad)
                pcall(frame.button.single, nil)
                pcall(frame.button.long, nil)
            end
            pcall(frame.bluetooth.receive_callback, nil)
            pcall(frame.display.clear)
            pcall(frame.display.show)
            break
        end

        -- Otherwise report loop error to phone but don't exit
        print("LOOP_ERROR:" .. tostring(loop_err))
        -- Try to show error on the device display (wrapped in pcall so it can't crash us)
        pcall(function()
            local err_text = tostring(loop_err):sub(1, 80)
            if IS_HALO then
                frame.display.clear()
                frame.display.text(err_text, 10, 100, 0xFF0000)
                frame.display.show()
            else
                frame.display.text(err_text, 10, 100)
                frame.display.show()
            end
        end)
        frame.sleep(2)  -- Show error for 2 seconds before retrying
        -- frame.display.clear() leaves the framebuffer black; without invalidating
        -- the UI tree only BgView (battery ring) dirties on the next tick — stuck
        -- battery-only black until Flutter hardRecover arrives.
        pcall(function()
            if ui ~= nil then
                ui:invalidate()
            end
        end)
    end
end

