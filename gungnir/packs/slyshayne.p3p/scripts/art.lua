-- The pack's art script (the manifest's "art"): the pictures of the game it shows, made from the player's own disc
-- when a page first wants one. Each recipe is the one in gungnir/tools that made the picture for the repository's
-- copy of the pack, which can't ship them.
--
--   pf_<id>.png       the Persona's whole picture, set square, feet on the bottom (p3p_battle.py)
--   pf_<id>_<g>.png   that, lit as the battle pages' layer lights it where the manifest draws it, him 0, her 1
--   pf_<id>_c<g>.png  its flat light copy, lit the same way
--   ps_<id>.png       its head for the home screen's Persona panel (p3p_home.py, headshot)
--   pc_<id>.png       its head and shoulders for the Tartarus screen's party cards (p3p_tartarus.py, card_head)

local cri = pack.require("scripts/cri")

-- Python's round(): halves to even.
local function round(x)
    local f = math.floor(x)
    local d = x - f
    if d > 0.5 or (d == 0.5 and f % 2 == 1) then return f + 1 end
    return f
end

local function smoothstep(t)
    t = math.max(0.0, math.min(1.0, t))
    return t * t * (3 - 2 * t)
end

local function lut(f)
    local t = {}
    for v = 0, 255 do t[v + 1] = f(v) end
    return t
end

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

-- Pillow's getbbox, as x0, y0, x1, y1 with x1 and y1 past the edge.
local function bbox(im)
    local x, y, w, h = im:bbox()
    if not x then return nil end
    return x, y, x + w, y + h
end

-- The centre x of a mask's ink in the band x0..x1, y..y + h.
local function centre(mask, x0, x1, y, h)
    local cols = mask:sums("a", x0, y, x1 - x0, h, "columns")
    local total, moment = 0, 0
    for i, c in ipairs(cols) do
        total = total + c
        moment = moment + (i - 1) * c
    end
    return x0 + moment / (total == 0 and 1 or total)
end

-- A w x h alpha mask, each pixel f(x, y) (0 to 255).
local function mask(w, h, f)
    local rows = {}
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do row[x + 1] = string.char(255, 255, 255, f(x, y)) end
        rows[y + 1] = table.concat(row)
    end
    return image.from_rgba(w, h, table.concat(rows))
end

-- ---- pf: the battle pages ----------------------------------------------------------------------------------

-- The menu's layer over the art adds LIGHT[g] times its strength, (x * GROW[1] + y * GROW[2] - GROW[3]) / 150 at
-- (x, y) on the screen; ART_AT and ART_COPY_AT are where the manifest draws the Persona and its copy.
local LIGHT = { { 49, 23, 560 }, { 0xFF, 0x00, 0x96 } }
local GROW = { 0.0375 * 1920 / 1240, 0.0875, 72 }
local ART_AT, ART_COPY_AT = { 440, 140, 1000, 1000 }, { 400, 170, 1000, 1000 }
local ART_COPY = { { 0x4F, 0xA3, 0xFD }, { 0xFF, 0x9B, 0xC8 } }

local function square(id)
    local im = persona(id)
    if not im then return nil end
    local x0, y0, x1, y1 = bbox(im)
    if not x0 then return nil end
    im = im:crop(x0, y0, x1 - x0, y1 - y0)
    local w, h = im:size()
    local side = math.max(w, h)
    local sq = image.new(side, side)
    sq:paste(im, (side - w) // 2, side - h)
    return sq
end

-- The picture with protagonist g's light added, drawn at [at]; in the flat colour [flat] if given.
local function lit(g, im, at, flat)
    local w, h = im:size()
    local s = im:rgba()
    local light = LIGHT[g + 1]
    local kx = {}
    for x = 0, w - 1 do kx[x] = (at[1] + (x + 0.5) * at[3] / w) * GROW[1] end
    local rows = {}
    local byte, char, max, min = string.byte, string.char, math.max, math.min
    for y = 0, h - 1 do
        local ky = (at[2] + (y + 0.5) * at[4] / h) * GROW[2] - GROW[3]
        local row = {}
        local i = y * w * 4 + 1
        for x = 0, w - 1 do
            local r, gr, b, a = byte(s, i, i + 3)
            if flat then r, gr, b = flat[1], flat[2], flat[3] end
            local k = max(0, kx[x] + ky) / 150
            row[x + 1] = char(min(255, round(r + k * light[1])), min(255, round(gr + k * light[2])),
                min(255, round(b + k * light[3])), a)
            i = i + 4
        end
        rows[y + 1] = table.concat(row)
    end
    return image.from_rgba(w, h, table.concat(rows))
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
    local name = path:match("^assets/game/(.+)%.png$")
    if not name then return nil end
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
    return nil
end
