-- The art script's pictures of the game's menus and screens, made from the disc as gungnir/tools made them:
--
--   card_<n>.png, card_s_<n>.png     the Social Link cards, big and small (p3p_home.py)
--   bust_<n>.png                     the Social Links' people (p3p_home.py)
--   port_<c>_<outfit>.png, _b.png    the protagonists' bust-ups and their shut eyes (p3p_home.py)
--   face_<c>.png                     the party's faces from the battle panel, outlined (p3p_tartarus.py)
--   aff_<k>.png, mark_<m>.png        the Persona screen's affinity icons and marks (p3p_tartarus.py)
--   map_<marker>.png                 the minimap's markers (p3p_tartarus.py)
--   shadow_alert.png                 the "!" over a Shadow coming at the party (p3p_tartarus.py)
--   bt_aff_<k>.png, bt_arrow_<l|r>   the battle pages' affinity icons and arrows (p3p_battle.py)
--   bt_hero_<c>[_<g>].png            the protagonists' silhouettes, plain and lit (p3p_battle.py)
--   bt_bg_<g>.png, bt_band_<g>.png   the battle pages' background and band, lit (p3p_battle.py)
--   orpheus_<male|female>_<full|flat|edge|shadow>.png   the protagonist select's Orpheus (p3p_assets.py)

local cri = pack.require("scripts/cri")
local U = pack.require("scripts/art_util")
local round = U.round

local M = {}

-- The game's archives, read once.
local cache = {}
local function once(key, make)
    if cache[key] == nil then cache[key] = make() or false end
    return cache[key] or nil
end

local function init_free()
    return once("init_free", function() return cri.pac(cri.read("data/init_free.bin")) end)
end

-- The camp menu's sprite file, c_main_01.spr in init/camp.bin.
local function camp_spr()
    return once("camp_spr", function() return cri.bundle(init_free()["init/camp.bin"], "c_main_01.spr") end)
end

-- Its pictures and sprites as p3p_battle.py reads them (cut(i) is sprite i, 0-based).
local function camp_sprites()
    return once("camp_sprites", function()
        local camp = init_free()["init/camp.bin"]
        local m = camp:find("c_main_01.spr\0", 1, true)
        local s = camp:find("SPR0", m, true)
        local pics, rects = cri.sprites(camp:sub(s - 8))
        return { pics, rects }
    end)
end

local function cut(i)
    local t = camp_sprites()
    local r = t[2][i + 1]
    return t[1][r[1]]:crop(r[2], r[3], r[4] - r[2], r[5] - r[3])
end

-- Scaled up [k] times, hard edged.
local function scaled(im, k)
    local w, h = im:size()
    return im:resize(w * k, h * k, "nearest")
end

-- A box as Pillow's crop takes it: x0, y0, x1, y1.
local function crop(im, box)
    return im:crop(box[1], box[2], box[3] - box[1], box[4] - box[2])
end

-- ---- the home screen ------------------------------------------------------------------------------------------

local CARD_W, CARD_H, CARD_S_W, CARD_S_H = 176, 220, 56, 72
local PORTRAIT_SCALE = 4

local function card(n, small)
    local data = cri.read(string.format("data/commu/card/c_card%02x.tmx", n - 1))
    if not data then return nil end
    local im = U.trimmed(U.cleaned(cri.tmx(data)))
    if not im then return nil end
    if small then return U.fit_box(im, CARD_S_W, CARD_S_H) end
    return U.fit_box(im, CARD_W, CARD_H)
end

local function bust(n)
    local busts = once("busts", function()
        local t = {}
        for name in cri.names() do
            local hex = name:match("^data/commu/bustup/i_bust(%x+)_a%.tmx$")
            if hex then t[tonumber(hex, 16)] = name end
        end
        return t
    end)
    if not busts[n] then return nil end
    local im = U.trimmed(U.cleaned(cri.tmx(cri.read(busts[n]))))
    return im and U.fit_box(im, CARD_W, CARD_H)
end

-- data/bustup/b<c>_<outfit>.bin: a 256x256 TMX, then a 256x64 one, the top of the face with its eyes shut.
local function portrait(c, outfit, shut)
    local d = cri.read(string.format("data/bustup/b%d_%s.bin", c, outfit))
    if not d then return nil end
    local at = {}
    local p = d:find("TMX0", 1, true)
    while p do
        at[#at + 1] = p - 1 - 8
        p = d:find("TMX0", p + 1, true)
    end
    if #at < 2 then return nil end
    local size = round(256 * PORTRAIT_SCALE)
    if not shut then return U.cleaned(cri.tmx(d, at[1])):resize(size, size, "lanczos") end
    local strip = U.cleaned(cri.tmx(d, at[2])):resize(size, round(64 * PORTRAIT_SCALE), "lanczos")
    -- Feathered at its top and bottom, so its edges don't show as lines across the hair.
    local w, h = strip:size()
    local edge = round(4 * PORTRAIT_SCALE)
    local fade = U.mask(w, h, function(_, y)
        if y < edge then return round(255 * y / edge) end
        if y >= h - edge then return round(255 * (h - 1 - y) / edge) end
        return 255
    end)
    return strip:multiply("a", fade)
end

-- ---- the Tartarus screen --------------------------------------------------------------------------------------

local FACES = { [1] = "01", [99] = "99", [2] = "02", [3] = "03", [4] = "04", [5] = "05", [7] = "07", [8] = "08",
    [9] = "09", [10] = "10" }
local FACE, FACE_PAD = 196, 12
local OUTLINE_W, OUTLINE = 5, { 80, 205, 255 }
local ICON_SCALE = 3
local ICONS = { 0, 1, 2, 3, 4, 5, 6, 8, 9 }
local MARKS = { Dr = { 76, 76, 93, 85 }, Rpl = { 98, 75, 113, 87 }, Wk = { 55, 93, 71, 103 },
    Str = { 77, 93, 92, 103 }, Nul = { 98, 93, 113, 103 } }
local MINIMAP = { chest = { 3, 17, 11, 26 }, teleporter = { 50, 19, 58, 27 }, stairs = { 33, 3, 45, 15 } }
local MINIMAP_SCALE = 3
local ALERT = { 147, 134, 170, 188 }
local OUTLINE_SOLID = U.lut(function(v) return v > 90 and 255 or 0 end)

local function face(c)
    local nn = FACES[c]
    if not nn then return nil end
    local panel = once("btlpanel", function() return cri.read("data/battle/panel/btlpanel.bin") end)
    local spr = cri.bundle(panel, "b_face" .. nn .. ".spr")
    if not spr then return nil end
    local f = U.cleaned(cri.pictures(spr)[1]):resize(FACE, FACE, "lanczos")
    local side = FACE + 2 * FACE_PAD
    local big = image.new(side, side)
    big:paste(f, FACE_PAD, FACE_PAD)
    local grown = big:copy():map("a", OUTLINE_SOLID):filter("max", 2 * OUTLINE_W + 1):blur(1)
    -- The outline's colour in that shape, the face composited over it.
    return U.solid(grown, OUTLINE):paste(big, 0, 0)
end

local function aff(k)
    local i = ICONS[k + 1]
    if not i then return nil end
    local icons = once("camp_pictures", function() return cri.pictures(camp_spr()) end)[1]
    return scaled(icons:crop(1 + 17 * i, 223, 16, 16), ICON_SCALE)
end

local function mark(name)
    local box = MARKS[name]
    if not box then return nil end
    local marks = once("camp_pictures", function() return cri.pictures(camp_spr()) end)[2]
    return scaled(crop(marks, box), ICON_SCALE)
end

local function minimap(name)
    local box = MINIMAP[name]
    if not box then return nil end
    local markers = cri.pictures(init_free()["smap/i_mini_map01.spr"])[2]
    return scaled(crop(markers, box), MINIMAP_SCALE)
end

local function shadow_alert()
    local dungeon = cri.pac(cri.read("data/field/pack/dng_init.pac"))
    return crop(cri.pictures(dungeon["F_HAKEN.EPL"])[1], ALERT)
end

-- ---- the battle pages -----------------------------------------------------------------------------------------

local AFFINITY_SPRITES = { 223, 224, 225, 226, 227, 228, 229, 230, 231 }
local ICON = 40
local ARROW, ARROW_SPRITE = 62, 206
local BG = { { 0x2B, 0x96, 0xFD }, { 0xFF, 0x75, 0x9A } }
local BAND, BAND_H = { { 0x00, 0x3A, 0x5C }, { 0x6B, 0x01, 0x0A } }, 226
local SCREEN_W, SCREEN_H = 1240, 1080
local HERO_AT = { 600, 250, 860, 860 }
local HEROES = { [1] = { "data/init_2.bin", "c_cha01a" }, [99] = { "data/init_2F.bin", "c_cha99a" } }
local HERO_SOLID = U.lut(function(v) return v > 60 and 255 or 0 end)

-- White with a hard smooth edge: the alpha blurred and cut again steeply at [edge] (p3p_battle.py, clean).
local function clean(im, blur, edge)
    local t = (edge or 0.5) * 255
    local steep = U.lut(function(v)
        if v < t - 24 then return 0 end
        if v > t + 24 then return 255 end
        return round((v - t + 24) * 255 / 48)
    end)
    return U.solid(im:blur(blur):map("a", steep))
end

local function bt_aff(k)
    local i = AFFINITY_SPRITES[k + 1]
    if not i then return nil end
    -- Their inner lines are half-transparent pixels, which a hard edge would lose: scaled smoothly instead.
    local icon = U.trimmed(cut(i))
    local w, h = icon:size()
    return U.fit_height(U.solid(icon):resize(w * 8, h * 8, "bicubic"), ICON)
end

local function bt_arrow(side)
    local arrow = U.trimmed(cut(ARROW_SPRITE))
    local w, h = arrow:size()
    local z = 4 * ARROW / h
    local big = clean(arrow:resize(round(w * z), 4 * ARROW, "bicubic"), 0.45 * z)
    arrow = U.fit_height(big, ARROW)
    return side == "r" and arrow:flip("x") or arrow
end

local function bt_hero(c, g)
    local src = HEROES[c]
    if not src then return nil end
    local pic = cri.pac(cri.read(src[1]))["camp/bustup/" .. src[2] .. ".tmx"]
    if not pic then return nil end
    local im = U.cleaned(cri.tmx(pic))
    local flat = U.solid(im:copy():map("a", HERO_SOLID):blur(0.6))
    -- Trimmed and set square, the head at the top and the figure centred, so it can hang from a fixed point.
    local sq = U.square(U.trimmed(flat), "top")
    if g then return U.lit(g, sq, HERO_AT, BAND[g + 1]) end
    return sq
end

local function layer(g, band)
    local h = band and BAND_H or SCREEN_H
    local colour = (band and BAND or BG)[g + 1]
    local plain = image.new(SCREEN_W, h, colour[1], colour[2], colour[3], 255)
    return U.lit(g, plain, { 0, 0, SCREEN_W, h })
end

-- ---- the protagonist select's Orpheus -------------------------------------------------------------------------

local ORPHEUS = { male = 0x001, female = 0x0AE }
local ORPHEUS_HEIGHT, ORPHEUS_EDGE, ORPHEUS_SHADOW = 1080, 6, 60
-- Where each side's colour ends: a line from where the figure touches the top (x) to where it touches the bottom
-- (x), and which side of it the colour is on.
local ORPHEUS_LINES = { male = { 332, 588, "left" }, female = { 356, 291, "right" } }
local LINE_STEP, LINE_INSET = 40, 14
local HALF = U.lut(function(v) return v > 128 and 255 or 0 end)
local FLAT = U.lut(function(v) return v < 24 and 0 or math.min(255, 8 * v) end)
local SHADE = U.lut(function(v) return round(v * 0.42) end)

-- ORPHEUS_LINES' line as points, moved inside the figure wherever it would leave it, and past the top and bottom.
local function colour_line(full, top, bottom)
    local inner = full:copy():map("a", HALF):filter("min", 2 * LINE_INSET + 1)
    local w, h = inner:size()
    local function inside(x, y)
        local _, _, _, a = inner:get(x, y)
        return a > 0
    end
    local ys = {}
    for y = 0, h - 1, LINE_STEP do ys[#ys + 1] = y end
    ys[#ys + 1] = h - 1
    local points = {}
    for _, y in ipairs(ys) do
        local x0 = round(top + (bottom - top) * y / (h - 1))
        local x = x0
        if not inside(math.min(math.max(x0, 0), w - 1), y) then
            for d = 1, 399 do
                if x0 - d >= 0 and x0 - d < w and inside(x0 - d, y) then x = x0 - d break end
                if x0 + d >= 0 and x0 + d < w and inside(x0 + d, y) then x = x0 + d break end
            end
        end
        points[#points + 1] = { x, y }
    end
    points[1][2], points[#points][2] = -2, h + 2
    return points
end

local function orpheus_full(who)
    return once("orpheus_" .. who, function()
        local im = U.trimmed(U.cleaned(cri.tmx(cri.read(string.format("data/camp/persona/pst_%03X.tmx", ORPHEUS[who]))), 8))
        local w, h = im:size()
        return im:resize(round(w * ORPHEUS_HEIGHT / h), ORPHEUS_HEIGHT, "lanczos")
    end)
end

local function orpheus_edge(who)
    local full = orpheus_full(who)
    local w, h = full:size()
    local e = ORPHEUS_EDGE
    local grown = image.new(w + 2 * e, h + 2 * e)
    grown:paste(full, e, e, "copy")
    return U.solid(grown:filter("max", 2 * e + 1):blur(1))
end

local function orpheus(who, kind)
    if not ORPHEUS[who] then return nil end
    local full = orpheus_full(who)
    if kind == "full" then return full end
    if kind == "flat" then return U.solid(full:copy():map("a", FLAT)) end
    if kind == "edge" then return orpheus_edge(who) end
    if kind ~= "shadow" then return nil end
    -- The drop shadow round the outline: about 36% black beside it, gone some 45 px out, not offset, and only
    -- where it falls on white (none on the colour's side of the line).
    local w, h = full:size()
    local s, e = ORPHEUS_SHADOW, ORPHEUS_EDGE
    local spread = image.new(w + 2 * s, h + 2 * s)
    spread:paste(orpheus_edge(who), s - e, s - e, "copy")
    spread = spread:blur(18):map("a", SHADE)
    local top, bottom, side = table.unpack(ORPHEUS_LINES[who])
    local line = colour_line(full, top, bottom)
    local far = side == "left" and -s or w + s
    local poly = { far + s, -s + s }
    for _, p in ipairs(line) do
        poly[#poly + 1] = p[1] + s
        poly[#poly + 1] = p[2] + s
    end
    poly[#poly + 1] = far + s
    poly[#poly + 1] = h + s + s
    local keep = image.new(w + 2 * s, h + 2 * s, 255, 255, 255, 255)
    keep:fill_polygon(poly, 255, 255, 255, 0)
    spread:multiply("a", keep:blur(6))
    return U.solid(spread, { 0, 0, 0 })
end

-- ---- the pictures by name -------------------------------------------------------------------------------------

function M.provide(name)
    local n = name:match("^card_s_(%d+)$")
    if n then return card(tonumber(n), true) end
    n = name:match("^card_(%d+)$")
    if n then return card(tonumber(n)) end
    n = name:match("^bust_(%d+)$")
    if n then return bust(tonumber(n)) end
    local c, outfit = name:match("^port_(%d+)_([%d_]-)_b$")
    if c then return portrait(tonumber(c), outfit, true) end
    c, outfit = name:match("^port_(%d+)_([%d_]+)$")
    if c then return portrait(tonumber(c), outfit) end
    n = name:match("^face_(%d+)$")
    if n then return face(tonumber(n)) end
    n = name:match("^aff_(%d+)$")
    if n then return aff(tonumber(n)) end
    n = name:match("^mark_(%a+)$")
    if n then return mark(n) end
    n = name:match("^map_(%a+)$")
    if n then return minimap(n) end
    if name == "shadow_alert" then return shadow_alert() end
    n = name:match("^bt_aff_(%d+)$")
    if n then return bt_aff(tonumber(n)) end
    n = name:match("^bt_arrow_([lr])$")
    if n then return bt_arrow(n) end
    local g
    c, g = name:match("^bt_hero_(%d+)_([01])$")
    if c then return bt_hero(tonumber(c), tonumber(g)) end
    c = name:match("^bt_hero_(%d+)$")
    if c then return bt_hero(tonumber(c)) end
    g = name:match("^bt_bg_([01])$")
    if g then return layer(tonumber(g), false) end
    g = name:match("^bt_band_([01])$")
    if g then return layer(tonumber(g), true) end
    local who, kind = name:match("^orpheus_(%a+)_(%a+)$")
    if who then return orpheus(who, kind) end
    return nil
end

return M
