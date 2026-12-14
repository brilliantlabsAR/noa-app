-- plain_text_layout.lua
local BaseLayout = require("base_layout.min")
local HeaderView = require("header_view.min")
local PlainTextView = require("plain_text_view.min")

local PlainTextLayout = setmetatable({}, {__index = BaseLayout})
PlainTextLayout.__index = PlainTextLayout

function PlainTextLayout:new()
    local obj = BaseLayout:new(0, 0, 256, 256)
    obj.type = "PlainTextLayout"
    obj:add_child("header", HeaderView:new(120, 30, 256-2*120, 20))
    obj:add_child("body", PlainTextView:new(37, 67, 182, 120))
    return obj
end

return PlainTextLayout
