-- Background view (battery indicator plus circle)
-- -----------------------------------------------
local View = require("view.min")

local BgView = setmetatable({}, {__index = View})
BgView.__index = BgView

-- Configuration
local CX, CY = 128, 128
local OUTER_RADIUS = 127
local INNER_RADIUS = 110
local NUM_SEGMENTS = 64

local outer_points = {}
local inner_points = {}

-- Module-level locals for segment tracking: there is only ever one BgView
-- active at a time, and local access is faster than table lookup in tight loops.
local current_active_segments = -1
local last_active_segments = -1

-- Breathing state — synced with PlainTextView's progressive cycle.
local breathing_active = false
local breathing_t0 = 0
local breathing_last_intensity = -1
local breathing_cycle_count = 0
local breathing_power_is_off = false
local breathing_last_elapsed = -1

-- TODO update to clamp between 1..256 after 0.7.7
local function roundClamp(value)
    local int_val = math.floor(value + 0.5)
    if int_val < 0 then return 0 end
    if int_val > 255 then return 255 end
    return int_val
end

-- 1. Pre-calculate vertices on initialization (read-only geometry, safe to share at module level)
local function initAnnulus()
    local angle_step = (math.pi * 2) / NUM_SEGMENTS
    for i = 0, NUM_SEGMENTS do
        local angle = (i * angle_step) - (math.pi / 2)
        local cos_a = math.cos(angle)
        local sin_a = math.sin(angle)
        
        table.insert(outer_points, { x = roundClamp(CX + cos_a * OUTER_RADIUS), y = roundClamp(CY + sin_a * OUTER_RADIUS) })
        table.insert(inner_points, { x = roundClamp(CX + cos_a * INNER_RADIUS), y = roundClamp(CY + sin_a * INNER_RADIUS) })
    end
end
initAnnulus()

-- Apply breathing intensity (0..1) to a base color.
local function dim_color(base_color, intensity)
    local r = math.floor(((base_color >> 16) & 0xFF) * intensity + 0.5)
    local g = math.floor(((base_color >> 8) & 0xFF) * intensity + 0.5)
    local b = math.floor((base_color & 0xFF) * intensity + 0.5)
    return r * 65536 + g * 256 + b
end

-- 2. Helper function to render a single segment
local function renderSegment(index, is_active, intensity)
    local out1, out2 = outer_points[index], outer_points[index + 1]
    local in1, in2   = inner_points[index], inner_points[index + 1]

    local base = is_active and 0x4444FF or 0x888888
    local color = intensity and dim_color(base, intensity) or base
    frame.display.polygon({in1.x, in1.y, out1.x, out1.y, out2.x, out2.y}, color)
    frame.display.polygon({in1.x, in1.y, out2.x, out2.y, in2.x, in2.y}, color)    
end

-- blue/grey triangles for battery level, only draw changed segments
function BgView:render()
    if frame.HARDWARE_VERSION ~= 'Frame' then
        local intensity = nil
        if breathing_active and breathing_last_intensity >= 0 then
            intensity = breathing_last_intensity
        end

        -- When breathing, always redraw all segments with the current intensity.
        if intensity then
            for i = 1, NUM_SEGMENTS do
                renderSegment(i, i <= current_active_segments, intensity)
            end
            last_active_segments = current_active_segments
        -- Case A: First time drawing, draw everything
        elseif last_active_segments == -1 then
            for i = 1, NUM_SEGMENTS do
                renderSegment(i, i <= current_active_segments)
            end
        -- Case B: Battery increased (e.g., charging), draw the newly lit segments
        elseif current_active_segments > last_active_segments then
            for i = last_active_segments + 1, current_active_segments do
                renderSegment(i, true)
            end
        -- Case C: Battery decreased, draw the newly darkened segments
        elseif current_active_segments < last_active_segments then
            for i = current_active_segments + 1, last_active_segments do
                renderSegment(i, false)
            end
        end
        -- (If current == last, do nothing at all - but should not be called)

        last_active_segments = current_active_segments
    end
    self.is_dirty = false
end

function BgView:update(dt)
    -- only Halo can draw the filled triangles
    if frame.HARDWARE_VERSION ~= 'Frame' then
        current_active_segments = math.ceil((frame.battery_level() / 100) * NUM_SEGMENTS)

        -- TODO smooth this out so we don't flap between two battery levels when hovering around a threshold
        -- It's already okay because we're in segment space not battery % space
        if current_active_segments ~= last_active_segments then
            self.is_dirty = true
        end

        -- Breathing: progressive cycle synced with PlainTextView (1s fade in, 1s hold, 1s fade out, progressive OFF 1→12s).
        if breathing_active then
            local now = frame.time.utc()
            local cycle_off_duration = math.min(1.0 + breathing_cycle_count, 12.0)
            local cycle_total = 3.0 + cycle_off_duration
            local elapsed = (now - breathing_t0) % cycle_total

            local intensity
            if elapsed < 1.0 then
                -- Fade in
                intensity = elapsed / 1.0
                if breathing_power_is_off then
                    breathing_power_is_off = false
                end
            elseif elapsed < 2.0 then
                -- Hold
                intensity = 1.0
            elseif elapsed < 3.0 then
                -- Fade out
                intensity = 1.0 - (elapsed - 2.0) / 1.0
            else
                -- Off (display will be power_save controlled by PlainTextView)
                intensity = 0.0
                if not breathing_power_is_off then
                    breathing_power_is_off = true
                end
                -- Detect cycle boundary: only increment once per cycle start
                if breathing_last_elapsed >= 0 and breathing_last_elapsed > elapsed then
                    breathing_cycle_count = breathing_cycle_count + 1
                end
            end

            breathing_last_elapsed = elapsed

            -- Quantize to avoid per-tick repaints.
            local step = math.floor(intensity * 18)
            local quantized = step / 18.0
            if quantized ~= breathing_last_intensity then
                breathing_last_intensity = quantized
                self.is_dirty = true
            end
        end
    end
end

function BgView:set_breathing(on)
    if on then
        breathing_active = true
        breathing_t0 = frame.time.utc()
        breathing_last_intensity = -1
        breathing_cycle_count = 0
        breathing_power_is_off = false
        breathing_last_elapsed = -1
        self.is_dirty = true
    else
        breathing_active = false
        breathing_last_intensity = -1
        breathing_cycle_count = 0
        breathing_power_is_off = false
        breathing_last_elapsed = -1
        pcall(frame.display.power_save, false)
        self.is_dirty = true
    end
end

function BgView:invalidate()
    self.is_dirty = true
    current_active_segments = -1
    last_active_segments = -1
end

return BgView