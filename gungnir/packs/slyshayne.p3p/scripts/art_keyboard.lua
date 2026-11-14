-- The art script's name keyboard (kb_*.png), drawn as p3p_keyboard.py drew it: the game's sprites, placed as in
-- scripts/kb_layout.lua (taken from a frame of the game), from the keyboard's textures on the player's disc. Those
-- are pictures of ent01.spr in data/dict/name.bin, read here by where they start in it.

local cri = pack.require("scripts/cri")
local U = pack.require("scripts/art_util")
local layout = pack.require("scripts/kb_layout")

local M = {}

local SCALE = 4
local TEXTURES = { frame = 3233084, font = 3239452, icons = 3341132, ball = 3237324, glow = 3339004 }

local name_bin, textures = nil, {}
local function texture(key)
    if not textures[key] then
        name_bin = name_bin or cri.read("data/dict/name.bin")
        textures[key] = cri.tmx(name_bin, TEXTURES[key])
    end
    return textures[key]
end

-- Python's round: halves to even.
local function round(x)
    local f = math.floor(x)
    local d = x - f
    if d > 0.5 or (d == 0.5 and f % 2 == 1) then f = f + 1 end
    return math.floor(f)
end

local tints = {}
-- A channel scaled by [c] / 255, rounded.
local function tint(c)
    if not tints[c] then
        local m = c / 255
        tints[c] = U.lut(function(p) return round(p * m) end)
    end
    return tints[c]
end

-- One sprite onto [img], whose top left is PSP pixel (ox, oy): filtered as the game's upscaled screen is.
local function draw(img, s, ox, oy)
    local key, u0, v0, u1, v1, x0, y0, x1, y1, col = table.unpack(s)
    local w, h = round((x1 - x0) * SCALE), round((y1 - y0) * SCALE)
    if w <= 0 or h <= 0 then return end
    local cu, cv = math.min(u0, u1), math.min(v0, v1)
    local crop = texture(key):crop(cu, cv, math.max(math.abs(u1 - u0), 1), math.max(math.abs(v1 - v0), 1))
    if u1 < u0 then crop = crop:flip("x") end
    if v1 < v0 then crop = crop:flip("y") end
    crop = crop:resize(w, h, "bilinear")
    local channels = { "r", "g", "b", "a" }
    for k = 1, 4 do
        local c = (col >> (8 * (k - 1))) & 0xFF
        if c < 255 then crop:map(channels[k], tint(c)) end
    end
    img:paste(crop, round((x0 - ox) * SCALE), round((y0 - oy) * SCALE))
end

local function picture(entry)
    local x, y, w, h = table.unpack(entry.box)
    local img = image.new(w * SCALE, h * SCALE)
    for _, s in ipairs(entry.sprites) do draw(img, s, x, y) end
    return img
end

-- The misty blue of the game's name screen, darker at the top.
local function background()
    local top, bottom = { 0x4F, 0x56, 0x66 }, { 0x7A, 0x8A, 0xA3 }
    local img = image.new(1, 270)
    for y = 0, 269 do
        local t = y / 269
        local c = {}
        for k = 1, 3 do c[k] = round(top[k] + (bottom[k] - top[k]) * t) end
        img:set(0, y, c[1], c[2], c[3], 255)
    end
    return img
end

-- [name] is a png's file name less assets/game/.
function M.provide(name)
    if layout[name] then return picture(layout[name]) end
    if name == "kb_tcur" then
        -- The name's text cursor: a corner of the icons' texture, drawn black.
        local corner = texture("icons"):crop(0, 0, 16, 5)
        return image.new(16, 5, 0, 0, 0, 255):multiply("a", corner):resize(16 * SCALE, 5 * SCALE, "bilinear")
    end
    if name == "kb_glow" then return texture("glow"):crop(1, 1, 30, 30):resize(44 * SCALE, 44 * SCALE, "bilinear") end
    if name == "kb_bg" then return background() end
    return nil
end

return M
