-- image_layout.lua
-- A full-screen image layout with no text area.
-- The image is centered in the 256×256 display: x=64, y=64 for a 128×128 image.
-- Used for mini-app images, VS screens, win/lose screens, Genesis embryo, etc.
--
-- `full` (layout code 6): a 127×127 picture drawn 2x over the whole round
-- glass with no battery ring, for Noa and mini-app pictures. 1 px inset keeps the blit
-- inside the panel on every firmware coordinate convention.
local BaseLayout = require("base_layout.min")
local ImageView = require("image_view.min")

local ImageLayout = setmetatable({}, {__index = BaseLayout})
ImageLayout.__index = ImageLayout

function ImageLayout:new(full)
    local obj = BaseLayout:new(0, 0, 256, 256)
    obj.type = "ImageLayout"

    if full then
        -- No battery ring: drop the bg child (render/update skip a nil bg).
        obj.bg = nil
        for i, name in ipairs(obj.children) do
            if name == "bg" then
                table.remove(obj.children, i)
                break
            end
        end
        -- A 127 px picture drawn 2x: full screen at the old picture's bytes.
        local image = ImageView:new(1, 1, 254, 254)
        image.scale = 2
        obj:add_child("image", image)
        return obj
    end

    -- Centered 128×128 image: (256-128)/2 = 64 for both x and y
    obj:add_child("image", ImageView:new(64, 64, 128, 128))

    return obj
end

return ImageLayout
