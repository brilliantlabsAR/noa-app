-- Footer: Speech animation
-- ------------------------
local View = require("view.min")
local SpeechWave = require("speech_wave.min")

local SpeechWaveView = setmetatable({}, {__index = View})
SpeechWaveView.__index = SpeechWaveView
function SpeechWaveView:new(x, y, w, h)
    local obj = View.new(self, x, y, w, h)
    obj.speech_wave = SpeechWave:new(w, h)
    return obj
end

function SpeechWaveView:set_mode(mode)
    self.speech_wave:set_mode(mode)
    self:invalidate()
end

function SpeechWaveView:update(dt)
    if frame.HARDWARE_VERSION ~= 'Frame' then
        local bars = self.speech_wave:update(dt)
        local sw = self.speech_wave
        if sw.speaking then
            -- Always dirty while speaking: bars animate every tick
            self:invalidate()
        elseif not sw.frozen then
            -- Decay in progress (should be rare — stop() snaps + freezes).
            for _, b in ipairs(bars) do
                if b > sw.min_h + 0.001 then
                    self:invalidate()
                    break
                end
            end
        end
    end
end

function SpeechWaveView:render()
    if frame.HARDWARE_VERSION ~= 'Frame' then
        self:clear()
        self.speech_wave:draw(self.x, self.y)
        self.is_dirty = false
    end
end

return SpeechWaveView