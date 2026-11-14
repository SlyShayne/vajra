-- The art script's pictures of the title, Config and home screens, from the textures the game draws them with,
-- as gungnir/tools made them from a texture dump:
--
--   art_male.png, art_female.png, moon.png, creature.png    the title's pictures (p3p_assets.py)
--   text_*.png, pill_left.png, pill_right.png               the title's words and its menu's caps (p3p_assets.py)
--   cfg_<piece>.png                                         Config's pieces, at 4x (p3p_assets.py, config)
--   mood_N.png, kanji_N.png                                 the moods' icons, the social stats' kanji (p3p_home.py)
--   clock_numeral_N.png                                     the Dark Hour clock's numerals (p3p_clock.py)
--
-- The title's are the first picture of a sprite file in data/title/title.bin; the menus' are pictures of
-- c_main_01.spr in init/camp.bin (data/init_free.bin), the numerals the one picture of Dark25.spr after it.

local cri = pack.require("scripts/cri")
local U = pack.require("scripts/art_util")
local lut = U.lut

local M = {}

local SCALE = 4  -- the second screen's pixels per PSP pixel

local cache = {}
local function once(key, make)
    if cache[key] == nil then cache[key] = make() end
    return cache[key]
end

local function title_picture(spr)
    return once("title/" .. spr, function()
        local title = once("title", function() return cri.pac(cri.read("data/title/title.bin")) end)
        return cri.pictures(title[spr])[1]
    end)
end

local function camp()
    return once("camp", function() return cri.pac(cri.read("data/init_free.bin"))["init/camp.bin"] end)
end

-- Picture [n] (0-based) of c_main_01.spr.
local function menu_picture(n)
    return once("menu", function() return cri.pictures(cri.bundle(camp(), "c_main_01.spr")) end)[n + 1]
end

-- Dark25.spr's size runs past the end of camp.bin, so it's read from its magic on.
local function numerals()
    return once("numerals", function()
        local c = camp()
        local at = c:find("Dark25.spr\0", 1, true)
        return cri.tmx(c, c:find("TMX0", at, true) - 1 - 8)
    end)
end

-- ---- the title ----------------------------------------------------------------------------------------------

local WHOLE = { art_female = "title_chara99.spr", art_male = "title_chara01.spr", moon = "moon.spr",
                creature = "tartaros.spr" }
-- (u, v, w, h) in the title's text atlas, menu.spr's picture.
local PIECES = {
    text_pab = { 3, 3, 151, 9 }, text_new = { 161, 3, 82, 8 }, text_load = { 161, 16, 90, 8 },
    text_config = { 178, 29, 59, 9 }, text_install = { 4, 53, 95, 9 }, text_copyright = { 4, 37, 126, 12 },
    pill_left = { 242, 29, 10, 12 },
}

-- The game adds the moon's light (at about 0.82) rather than covering what's behind; packs blend normally, so its
-- brightness goes into its alpha, which looks the same over the dark background.
local function moon()
    local im = title_picture("moon.spr")
    local w, h = im:size()
    local src, out = im:rgba(), {}
    for i = 1, w * h do
        local r, g, b, a = src:byte(4 * i - 3, 4 * i)
        local m = math.max(r, g, b, 1)
        out[i] = string.char(r * 255 // m, g * 255 // m, b * 255 // m, U.round(a * 0.82 * m / 255))
    end
    return image.from_rgba(w, h, table.concat(out))
end

-- ---- Config -------------------------------------------------------------------------------------------------

-- (picture of c_main_01.spr, u, v, w, h), drawn at 4x with smooth scaling.
local CONFIG = {
    cfg_title = { 11, 2, 46, 144, 20 },
    cfg_on = { 7, 45, 115, 17, 7 }, cfg_off = { 7, 102, 115, 24, 7 }, cfg_none = { 7, 65, 115, 34, 7 },
    cfg_ok = { 7, 2, 102, 17, 7 },
    cfg_arrow = { 0, 246, 60, 8, 7 },
    cfg_dpad = { 4, 212, 24, 19, 17 }, cfg_switch = { 4, 154, 23, 43, 15 }, cfg_x = { 4, 24, 3, 16, 16 },
    cfg_okword = { 4, 87, 3, 21, 17 }, cfg_o = { 4, 3, 3, 16, 16 }, cfg_back = { 4, 63, 23, 30, 15 },
}

-- ---- the home screen ----------------------------------------------------------------------------------------

-- Pieces (u0, v0, u1, v1) of the menus' pictures, placed in PSP pixels as the game draws them, in their colour.
local DISC = { { 1, 148, 23, 169 }, { 0x4D, 0x6B, 0x89, 255 } }
local FACES = {  -- condition: face (the game draws them 1 px into the 22x21 disc)
    [0] = { { 41, 129, 60, 147 }, { 0x99, 0xF3, 0xFF, 255 } },   -- Good
    [2] = { { 1, 129, 20, 147 }, { 0xF3, 0xFF, 0xA3, 255 } },    -- Great
    [3] = { { 21, 129, 40, 147 }, { 0x99, 0xF3, 0xFF, 255 } },   -- Tired
    [5] = { { 61, 129, 80, 147 }, { 0xFF, 0xA3, 0xCF, 255 } },   -- Sick
}
local KANJI_SCALE = 3  -- a little smaller than the screen's 4x
local KANJI_A, KANJI_B = 7, 8  -- the pictures holding them
local KANJI = {  -- Academics, Charm, Courage: two characters each, the second fainter, as on the STATUS screen
    [0] = { { KANJI_A, { 62, 1, 95, 29 }, 0, 0, 0xE5 }, { KANJI_A, { 96, 1, 127, 28 }, 30, 1, 0x99 } },
    [1] = { { KANJI_B, { 190, 47, 223, 75 }, 0, 0, 0xE5 }, { KANJI_A, { 96, 1, 127, 28 }, 30, 0, 0x99 } },
    [2] = { { KANJI_A, { 61, 30, 92, 57 }, 0, 0, 0xE5 }, { KANJI_A, { 93, 30, 126, 57 }, 29, 0, 0x99 } },
}

-- A piece of [im] in a colour, its alpha scaled by the colour's.
local function piece(im, uv, colour)
    local a = colour[4]
    local p = im:crop(uv[1], uv[2], uv[3] - uv[1], uv[4] - uv[2])
    if a < 255 then p:map("a", lut(function(v) return v * a // 255 end)) end
    return U.solid(p, colour)
end

local function mood(cond)
    local face = FACES[cond]
    if not face then return nil end
    local atlas = menu_picture(0)
    local icon = image.new(22, 21)
    icon:paste(piece(atlas, DISC[1], DISC[2]), 0, 0)
    icon:paste(piece(atlas, face[1], face[2]), 1, 2)
    return icon:resize(22 * SCALE, 21 * SCALE, "bilinear")
end

local function kanji(k)
    local parts = KANJI[k]
    if not parts then return nil end
    local im = image.new(64, 30, 255, 255, 255, 0)
    for _, p in ipairs(parts) do
        im:paste(piece(menu_picture(p[1]), p[2], { 255, 255, 255, p[5] }), p[3], p[4])
    end
    return im:resize(64 * KANJI_SCALE, 30 * KANJI_SCALE, "bilinear")
end

-- ---- the clock ----------------------------------------------------------------------------------------------

local NUMERAL_TINT = { 0x0B, 0x6D, 0x2B }  -- their vertex colour in the burst

local function numeral(n)
    if n > 11 then return nil end
    local cell = numerals():crop(1 + 32 * (n % 4), 1 + 18 * (n // 4), 31, 17):resize(31 * SCALE, 17 * SCALE, "bilinear")
    return U.solid(cell, NUMERAL_TINT)
end

-- ---- by name ------------------------------------------------------------------------------------------------

-- [name] is a png's file name less assets/game/.
function M.provide(name)
    if WHOLE[name] then return name == "moon" and moon() or title_picture(WHOLE[name]):copy() end
    local p = PIECES[name]
    if p then return title_picture("menu.spr"):crop(table.unpack(p)) end
    if name == "pill_right" then return title_picture("menu.spr"):crop(table.unpack(PIECES.pill_left)):flip("x") end
    p = CONFIG[name]
    if p then
        return menu_picture(p[1]):crop(p[2], p[3], p[4], p[5]):resize(p[4] * SCALE, p[5] * SCALE, "bilinear")
    end
    local n = name:match("^mood_(%d)$")
    if n then return mood(tonumber(n)) end
    n = name:match("^kanji_(%d)$")
    if n then return kanji(tonumber(n)) end
    n = name:match("^clock_numeral_(%d+)$")
    if n then return numeral(tonumber(n)) end
    return nil
end

return M
