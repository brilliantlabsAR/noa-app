-- Header: Notification area
-- -------------------------
local View = require("view.min")

local HeaderView = setmetatable({}, {__index = View})
HeaderView.__index = HeaderView

function HeaderView:set_recording(is_recording)
    self.is_recording = is_recording
    self:invalidate()
end

function HeaderView:set_disconnected(is_disconnected)
    self.is_disconnected = is_disconnected
    self:invalidate()
end

function HeaderView:render()
    if frame.HARDWARE_VERSION ~= 'Frame' then
        -- draw a triangle if disconnected, black otherwise
        local col = self.is_disconnected and 0xEED202 or 0x000000
        local triangle = {self.x+16, self.y+18, self.x+32, self.y+18, self.x+24, self.y+2}
        frame.display.polygon(triangle, col)
    else
        -- on Frame, draw disconnected state if applicable
        if self.is_disconnected then
            frame.display.assign_color('YELLOW', 255, 255, 0)
            -- 16x16 square, 2-colour bitmap, yellow is offset 8
            frame.display.bitmap(self.x+24, self.y+10, 16, 2, 8, string.rep("\xFF", 32))
        end
    end

    self.is_dirty = false
end

return HeaderView