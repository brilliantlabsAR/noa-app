-- base_layout.lua
local View = require("view.min")
local BgView = require("bg_view.min")

local BaseLayout = setmetatable({}, {__index = View})
BaseLayout.__index = BaseLayout
BaseLayout.type = "BaseLayout"

function BaseLayout:new(x, y, w, h)
    local obj = View.new(self, x or 0, y or 0, w or 256, h or 256)
    obj.children = {} -- Maintains the render and update order
    obj:add_child("bg", BgView:new(x or 0, y or 0, w or 256, h or 256))
    return obj
end

-- e.g.: `if ui and ui:is(EncounterLayout) then`
function BaseLayout:is(className)
    return self.type == className
end

-- Helper method to register a view to the layout
function BaseLayout:add_child(name, view_obj)
    self[name] = view_obj
    table.insert(self.children, name)
end

-- invalidating a layout invalidates itself and all its children
function BaseLayout:invalidate()
    self.is_dirty = true

    for _, name in ipairs(self.children) do
        self[name]:invalidate()
    end
end

function BaseLayout:update(dt)
    for _, name in ipairs(self.children) do
        local child = self[name]
        if child and child.update then
            child:update(dt)
            if child.is_dirty then
                self.is_dirty = true
            end
        end
    end
end

function BaseLayout:render()
    if not self.is_dirty then return end

    -- Battery ring last so capturing pulse / speech / photos never hide it.
    local force = frame.HARDWARE_VERSION == 'Frame'
    for _, name in ipairs(self.children) do
        if name ~= "bg" then
            local child = self[name]
            if child and (force or child.is_dirty) then
                child:render()
                child.is_dirty = false
            end
        end
    end
    if self.bg and (force or self.bg.is_dirty) then
        self.bg:render()
        self.bg.is_dirty = false
    end

    self.is_dirty = false
end

return BaseLayout