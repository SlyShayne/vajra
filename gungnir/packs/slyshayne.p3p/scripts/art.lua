-- The pack's art script (the manifest's "art"): the pictures of the game it shows, made from the player's own disc
-- when a page first wants one. Each recipe is the one in gungnir/tools that made the picture for the repository's
-- copy of the pack, which can't ship them.
--
--   pf_<id>.png       the Persona's whole picture, set square, feet on the bottom (p3p_battle.py)
--   pf_<id>_<g>.png   that, lit as the battle pages' layer lights it where the manifest draws it, him 0, her 1
--   pf_<id>_c<g>.png  its flat light copy, lit the same way
--   ps_<id>.png       its head for the home screen's Persona panel (p3p_home.py, headshot)
--   pc_<id>.png       its head and shoulders for the Tartarus screen's party cards (p3p_tartarus.py, card_head)
--
-- The rest are scripts/art_menus.lua's (the menus' and screens' pictures), scripts/art_titles.lua's (the battle
-- pages' titles and the RESULT screen's words), scripts/art_screens.lua's (the title's, Config's and the home
-- screen's pieces and the clock's numerals), scripts/art_keyboard.lua's (the name keyboard) and scripts/art_fonts.lua's
-- (the fonts).

local cri = pack.require("scripts/cri")

local U = pack.require("scripts/art_util")
local menus = pack.require("scripts/art_menus")
local fonts = pack.require("scripts/art_fonts")
local titles = pack.require("scripts/art_titles")
local screens = pack.require("scripts/art_screens")
local keyboard = pack.require("scripts/art_keyboard")
local round, smoothstep, bbox, centre, mask, lit = U.round, U.smoothstep, U.bbox, U.centre, U.mask, U.lit
local lut = U.lut

local CLEAN = lut(function(v) return v >= 12 and v or 0 end)  -- the background isn't quite 0
local SOLID = lut(function(v) return v > 40 and 255 or 0 end)

-- A Persona's picture, data/camp/persona/pst_<id in hex>.tmx, its faint background cleared; nil for none. The
-- last few are kept, as one Persona's pictures are wanted together.
local pictures, order = {}, {}
local function persona(id)
    if pictures[id] then return pictures[id] end
    local data = cri.read(string.format("data/camp/persona/pst_%03X.tmx", id))
    if not data then return nil end
    local im = cri.tmx(data):map("a", CLEAN)
    pictures[id] = im
    order[#order + 1] = id
    if #order > 4 then pictures[table.remove(order, 1)] = nil end
    return im
end

-- Its figure, with thin parts such as staffs, horns and strings worn away: a mask in its alpha.
local function body(im)
    return im:copy():map("a", SOLID):filter("min", 11)
end

-- ---- pf: the battle pages ----------------------------------------------------------------------------------

-- Where the manifest draws the Persona and its flat light copy (p3p_battle.py).
local ART_AT, ART_COPY_AT = { 440, 140, 1000, 1000 }, { 400, 170, 1000, 1000 }
local ART_COPY = { { 0x4F, 0xA3, 0xFD }, { 0xFF, 0x9B, 0xC8 } }

local function square(id)
    local im = persona(id)
    if not im then return nil end
    local x0, y0, x1, y1 = bbox(im)
    if not x0 then return nil end
    return U.square(im:crop(x0, y0, x1 - x0, y1 - y0), "bottom")
end

-- ---- ps: the home screen's Persona panel ---------------------------------------------------------------------

local HEADSHOT_W, HEADSHOT_H = 220, 164
local HEADSHOT_FADE = 0.55
local PANEL_RADIUS = 12

local headshot_mask  -- its fade and its corners, applied in turn as the Python does
local function headshot_alpha()
    if headshot_mask then return headshot_mask end
    local span = HEADSHOT_W * HEADSHOT_FADE
    local fade = mask(HEADSHOT_W, HEADSHOT_H, function(x)
        if x >= math.floor(span) then return 255 end
        local t = x / span
        return round(255 * t * t * (3 - 2 * t))
    end)
    local k = 4
    local corners = image.new(HEADSHOT_W * k, HEADSHOT_H * k)
    corners:fill_rounded_rect(-PANEL_RADIUS * 8, 0, HEADSHOT_W * k - 1, HEADSHOT_H * k - 1, PANEL_RADIUS * k, 255, 255, 255, 255)
    corners = corners:resize(HEADSHOT_W, HEADSHOT_H, "lanczos")
    headshot_mask = { fade, corners }
    return headshot_mask
end

local function headshot(id)
    local im = persona(id)
    if not im then return nil end
    local a = body(im)
    local x0, y0, x1, y1 = bbox(a)
    if not x0 then x0, y0, x1, y1 = bbox(im) end
    if not x0 then return nil end
    local side = math.max(40, math.min(x1 - x0, round((y1 - y0) * 0.4)))
    local cx = centre(a, x0, x1, y0, side)
    local width = round(side * HEADSHOT_W / HEADSHOT_H)
    local left = round(cx - width * 0.6)
    local top = y0 - round(side * 0.06)
    local pic = im:crop(left, top, width, side):resize(HEADSHOT_W, HEADSHOT_H, "lanczos")
    local fade, corners = table.unpack(headshot_alpha())
    return pic:multiply("a", fade):multiply("a", corners)
end

-- ---- pc: the Tartarus screen's party cards --------------------------------------------------------------------

local CARD_W, CARD_H, CARD_RADIUS = 472, 212, 12
local SPLIT = { 320, 117 }        -- x where the card's light half starts, at its top and at its bottom
local PBOX = { 190, 0, 282, 146 } -- the Persona's box in the card: x, y, w, h
local BUST_SHARE, BUST_MIN, BUST_WHOLE = 0.36, 84, 1.1
-- Where the head is not what bust_window finds: the cut's centre x, top and height in the 256 px picture.
local CROP = {
    [2] = { 150, 20, 100 }, [3] = { 148, 50, 84 }, [9] = { 150, 5, 110 }, [15] = { 142, 65, 70 }, [18] = { 155, 15, 90 },
    [27] = { 185, 75, 84 }, [29] = { 150, 0, 125 }, [31] = { 149, 30, 90 }, [32] = { 115, 15, 95 }, [33] = { 120, 45, 75 },
    [34] = { 170, 90, 80 }, [39] = { 118, 25, 75 }, [40] = { 150, 35, 65 }, [46] = { 145, 35, 100 }, [47] = { 127, 25, 70 },
    [50] = { 140, 20, 75 }, [54] = { 150, 5, 80 }, [55] = { 143, 22, 70 }, [56] = { 134, 25, 80 }, [61] = { 140, 25, 70 },
    [66] = { 140, 15, 80 }, [74] = { 135, 20, 85 }, [81] = { 143, 25, 80 }, [86] = { 165, 75, 70 }, [89] = { 145, 10, 65 },
    [90] = { 108, 35, 85 }, [92] = { 105, 70, 70 }, [94] = { 169, 35, 70 }, [95] = { 140, 25, 70 }, [96] = { 137, 22, 120 },
    [97] = { 150, 25, 80 }, [98] = { 165, 40, 80 }, [99] = { 128, 62, 95 }, [100] = { 127, 15, 75 }, [101] = { 120, 75, 85 },
    [103] = { 150, 45, 65 }, [104] = { 136, 45, 85 }, [105] = { 150, 20, 85 }, [108] = { 145, 65, 75 }, [110] = { 145, 45, 95 },
    [111] = { 145, 60, 95 }, [112] = { 148, 30, 75 }, [114] = { 150, 10, 85 }, [115] = { 140, 85, 80 }, [116] = { 153, 5, 90 },
    [118] = { 141, 8, 80 }, [120] = { 121, 40, 75 }, [121] = { 140, 60, 85 }, [125] = { 148, 15, 75 }, [126] = { 125, 30, 75 },
    [130] = { 140, 50, 70 }, [133] = { 150, 60, 75 }, [134] = { 125, 40, 70 }, [135] = { 145, 70, 70 }, [136] = { 140, 90, 70 },
    [138] = { 147, 35, 75 }, [140] = { 140, 25, 75 }, [141] = { 160, 45, 95 }, [143] = { 148, 30, 70 }, [144] = { 150, 100, 70 },
    [145] = { 144, 22, 90 }, [150] = { 130, 62, 75 }, [151] = { 150, 50, 70 }, [156] = { 145, 35, 70 }, [158] = { 160, 48, 70 },
    [160] = { 125, 105, 65 }, [161] = { 150, 20, 75 }, [162] = { 115, 40, 75 }, [163] = { 134, 12, 80 }, [165] = { 145, 70, 65 },
    [166] = { 150, 5, 85 }, [167] = { 85, 55, 85 }, [192] = { 147, 30, 100 }, [193] = { 143, 60, 85 }, [194] = { 142, 30, 80 },
    [195] = { 140, 40, 80 }, [197] = { 150, 5, 80 }, [198] = { 158, 15, 85 }, [199] = { 150, 10, 85 }, [200] = { 143, 18, 85 },
    [201] = { 151, 12, 85 }, [203] = { 160, 30, 85 },
}

-- The figure's head and shoulders, or all of a small figure: centre x, top, height.
local function bust_window(a)
    local x0, y0, x1, y1 = bbox(a)
    local fh = y1 - y0
    local sh = round(math.min(fh * BUST_WHOLE, math.max(fh * BUST_SHARE, BUST_MIN)))
    local top = y0 - round(sh * 0.06)
    local cx = centre(a, x0, x1, y0, round(sh * 0.6))
    if sh >= fh * BUST_WHOLE then cx = (x0 + x1) / 2 end
    return cx, top, sh
end

local card_mask  -- its fade and the card's light half, applied in turn
local function card_alpha()
    if card_mask then return card_mask end
    local _, _, w, h = table.unpack(PBOX)
    local fade = mask(w, h, function(x, y)
        return round(255 * smoothstep(x / (w * 0.5)) * smoothstep((h - 1 - y) / (h * 0.4)))
    end)
    -- The card's light half and its corners, at 4x for smooth edges.
    local k = 4
    local light = image.new(CARD_W * k, CARD_H * k)
    light:fill_polygon({ SPLIT[1] * k, 0, CARD_W * k, 0, CARD_W * k, CARD_H * k, SPLIT[2] * k, CARD_H * k }, 255, 255, 255, 255)
    local corners = image.new(CARD_W * k, CARD_H * k)
    corners:fill_rounded_rect(0, 0, CARD_W * k - 1, CARD_H * k - 1, CARD_RADIUS * k, 255, 255, 255, 255)
    light:multiply("a", corners)
    light = light:resize(CARD_W, CARD_H, "lanczos"):crop(PBOX[1], PBOX[2], w, h)
    card_mask = { fade, light }
    return card_mask
end

local function card_head(id)
    local im = persona(id)
    if not im then return nil end
    local a = body(im)
    if not a:bbox() then return nil end
    local _, _, w, h = table.unpack(PBOX)
    local cx, top, sh
    if CROP[id] then cx, top, sh = table.unpack(CROP[id]) else cx, top, sh = bust_window(a) end
    local sw = round(sh * w / h)
    local left = round(cx - sw * 0.62)
    local pic = im:crop(left, top, sw, sh):resize(w, h, "lanczos")
    local fade, light = table.unpack(card_alpha())
    return pic:multiply("a", fade):multiply("a", light)
end

-- ---- the pictures by name -------------------------------------------------------------------------------------

function provide(path)
    local name, ext = path:match("^assets/game/(.+)%.(%a+)$")
    if not name then return nil end
    if ext ~= "png" or name:find("font") then return fonts.provide(name, ext) or titles.provide(name, ext) end
    local id, g = name:match("^pf_(%d+)_c([01])$")
    if id then
        local sq = square(tonumber(id))
        return sq and lit(tonumber(g), sq, ART_COPY_AT, ART_COPY[tonumber(g) + 1])
    end
    id, g = name:match("^pf_(%d+)_([01])$")
    if id then
        local sq = square(tonumber(id))
        return sq and lit(tonumber(g), sq, ART_AT)
    end
    id = name:match("^pf_(%d+)$")
    if id then return square(tonumber(id)) end
    id = name:match("^ps_(%d+)$")
    if id then return headshot(tonumber(id)) end
    id = name:match("^pc_(%d+)$")
    if id then return card_head(tonumber(id)) end
    if name:find("^kb_") then return keyboard.provide(name) end
    return menus.provide(name) or screens.provide(name) or titles.provide(name, ext) or fonts.provide(name, ext)
end
