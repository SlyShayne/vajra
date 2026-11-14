-- The art script's fonts: the game's message font as bitmap font sheets, as gungnir/tools made them.
--
--   font_msg_<white|him|her>.png/.json    conversations and choices (p3p_font.py)
--   font_home_<colour>.png/.json          the home screen, in its colours (p3p_home.py)
--   font_home_metrics.lua                 each letter's advance, for shrinking text to fit (p3p_home.py)
--   bt_font_<role><0|1>.png/.json         the battle pages' text, his and hers (p3p_battle.py)
--   cfg_label_N.png, cfg_help_N.png       the Config screen's row names and help lines (p3p_assets.py)
--
-- All are one sheet of the game's font/font0.fnt (in data/init.bin), tinted. The font file: a u16 glyph count at
-- 0x0e, a u32 at 0x60 giving the size of the (ink left, ink right) table after it, then (after padding) a
-- Huffman-coded blob of 32x32 4-bit glyphs, 512 bytes each: eight u32s (header size, tree bytes, -, -, block size,
-- block count + 1, index bytes, -), the tree as u16 triples (id, left, right) with leaves (id, 0, byte) for ids up
-- to the leaf count, a u32 bit offset per glyph, then the bits, least significant first, from the root (the last
-- node), 0 going left.

local cri = pack.require("scripts/cri")
local U = pack.require("scripts/art_util")
local round = U.round

local M = {}

local SCALE = 2
local GLYPH_SCALE = 0.82 * SCALE
local GAP = 1.4 * SCALE
local LINE = 13 * SCALE
local COLUMNS = 16
local FIRST, LAST = 0x20, 0x7E
-- The alpha the game gives each of a glyph's 16 levels.
local FONT_ALPHA = { 0, 24, 46, 66, 88, 106, 126, 142, 158, 174, 188, 202, 214, 230, 246, 255 }

local function hex(s)
    return { tonumber(s:sub(2, 3), 16), tonumber(s:sub(4, 5), 16), tonumber(s:sub(6, 7), 16) }
end

local COLOURS = {
    msg = { white = { 255, 255, 255 }, him = { 0x10, 0x58, 0xCD }, her = { 0xEC, 0x44, 0x7F } },
    home = { ink0 = { 0x0B, 0x24, 0x40 }, ink1 = { 0x5C, 0x0B, 0x24 }, acc0 = { 0x1E, 0x6F, 0xD8 },
             acc1 = { 0xD0, 0x30, 0x6A }, gold = { 0xF5, 0xB6, 0x30 }, white = { 0xFF, 0xFF, 0xFF },
             red = { 0xB0, 0x10, 0x2A }, blue = { 0x12, 0x36, 0xC8 } },
}
-- The battle pages' (p3p_battle.py FONTS), his then hers.
local BATTLE = { ink = { "#003A5C", "#6B010A" }, soft = { "#2A6CA8", "#A23A52" }, label = { "#5398DB", "#B45F72" },
                 gold = { "#FFC348", "#FFDE00" } }

-- ---- the font file --------------------------------------------------------------------------------------------

local function u16(d, at) return (string.unpack("<I2", d, at + 1)) end
local function u32(d, at) return (string.unpack("<I4", d, at + 1)) end

-- Glyph [n]'s 512 bytes, two pixels each (low nibble first).
local function decoder(d)
    local tableSize = u32(d, 0x60)
    local blob = 0x64 + tableSize
    while d:byte(blob + 1) == 0 do blob = blob + 1 end
    local hsize, treeBytes = u32(d, blob), u32(d, blob + 4)
    local block, blocks, indexBytes = u32(d, blob + 16), u32(d, blob + 20), u32(d, blob + 24)
    local tree = blob + hsize
    local count = treeBytes // 6
    local left, right = {}, {}
    for k = 0, count - 1 do
        left[k], right[k] = u16(d, tree + 6 * k + 2), u16(d, tree + 6 * k + 4)
    end
    local root, leaves = count - 1, right[0]
    local index = tree + treeBytes
    local bits = index + indexBytes + 1  -- 1-based, for string.byte
    local byte = string.byte
    return function(n)
        local pos = u32(d, index + 4 * n)
        local out = {}
        for i = 1, block do
            local node = root
            while node > leaves do
                local bit = (byte(d, bits + (pos >> 3)) >> (pos & 7)) & 1
                pos = pos + 1
                node = bit == 1 and right[node] or left[node]
            end
            out[i] = right[node]
        end
        return string.char(table.unpack(out))
    end, blocks
end

-- ---- the sheet ------------------------------------------------------------------------------------------------

-- Glyph [n] of the font (character 0x20 + n) as the game draws it: 32x32, white, its 16 levels through FONT_ALPHA.
local glyph_image
local function glyph_at(n)
    if not glyph_image then
        local glyph = decoder(cri.pac(cri.read("data/init.bin"))["font/font0.fnt"])
        local palette = {}
        for i = 1, 16 do palette[i] = string.char(255, 255, 255, FONT_ALPHA[i]) end
        palette = table.concat(palette)
        local cache = {}
        glyph_image = function(k)
            cache[k] = cache[k] or image.from_indexed(32, 32, 4, glyph(k), palette)
            return cache[k]
        end
    end
    return glyph_image(n)
end

local built
-- The white sheet and the font's description (as p3p_font.py's build), made once.
local function sheet()
    if built then return built end
    local cell = round(32 * GLYPH_SCALE)
    local count = LAST - FIRST + 1
    local rows = (count + COLUMNS - 1) // COLUMNS
    local im = image.new(COLUMNS * cell, rows * cell, 255, 255, 255, 0)
    local chars, advances, glyphs = {}, {}, {}
    for i = 0, count - 1 do
        local ch = string.char(FIRST + i)
        chars[#chars + 1] = ch
        local alpha
        if ch == " " then
            alpha = image.new(32, 32)  -- the game's space is a faint dot, not drawn
        else
            alpha = glyph_at(i)
        end
        local x, _, w = alpha:bbox()
        local l, r = 13, 19  -- the space's ink
        if x then l, r = x, x + w end
        -- Shifted so its ink starts at the cell's left edge: the pen moves by the ink's width plus GAP.
        local shifted = image.new(64, 32)
        shifted:paste(alpha, -l, 0, "copy")
        local tile = shifted:resize(round(64 * GLYPH_SCALE), cell, "bilinear"):crop(0, 0, cell, cell)
        im:paste(tile, i % COLUMNS * cell, i // COLUMNS * cell, "copy")
        local advance = round((r - l) * GLYPH_SCALE + GAP)
        advances[#advances + 1] = advance
        local ix, iy, iw, ih = tile:bbox()
        if ix then glyphs[ch] = { advance = advance, ink = { ix, iy, ix + iw - 1, iy + ih - 1 } } end
    end
    built = { image = U.solid(im), cell = cell, chars = table.concat(chars), advances = advances, glyphs = glyphs }
    return built
end

-- ---- JSON -----------------------------------------------------------------------------------------------------

local function str(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        if c == '"' or c == "\\" then return "\\" .. c end
        return string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function list(t)
    local out = {}
    for i, v in ipairs(t) do out[i] = tostring(v) end
    return "[" .. table.concat(out, ", ") .. "]"
end

local function describe(path)
    local s = sheet()
    local glyphs, keys = {}, {}
    for ch in pairs(s.glyphs) do keys[#keys + 1] = ch end
    table.sort(keys)
    for _, ch in ipairs(keys) do
        local g = s.glyphs[ch]
        glyphs[#glyphs + 1] = string.format('  %s: {"advance": %d, "ink": %s}', str(ch), g.advance, list(g.ink))
    end
    return table.concat({
        "{",
        ' "sheet": ' .. str(path) .. ",",
        ' "cell": ' .. list({ s.cell, s.cell }) .. ",",
        ' "columns": ' .. COLUMNS .. ",",
        ' "chars": ' .. str(s.chars) .. ",",
        ' "advances": ' .. list(s.advances) .. ",",
        ' "glyphs": {\n' .. table.concat(glyphs, ",\n") .. "\n },",
        ' "line_h": ' .. LINE .. ",",
        ' "missing": "?"',
        "}",
    }, "\n") .. "\n"
end

-- ---- Config's text (p3p_assets.py, config) --------------------------------------------------------------------

-- Config draws its text a letter at a time from the same font, at 0.82 of the second screen's 4x.
local CFG_SCALE = 0.82 * 4
local CFG_GAP = 1.4 * 4
local CFG_LINE = 13 * 4
local CFG_PAD = 16  -- the first letter's ink starts this far into the picture
local CFG_ROWS = { "Voices", "Auto Text", "Cursor Memory", "Tactics Memory", "Invert Rotation", "Data Install", "Confirm" }
local CFG_HELP = {
    { "Turn event voices", "ON/OFF" },
    { "Auto advance text", "during voiced events" },
    { "Remember the cursor position", "during battle" },
    { "Remember Tactics settings", "after battles" },
    { "Invert the rotation", "of the battle command menu" },
    { "Turn Data Install", "ON/OFF" },
    { "Confirm the settings", "and return to the game" },
}

-- Lines as the game lays them out: each letter's ink follows the last one's, CFG_GAP apart.
local function cfg_text(lines)
    local cell = round(32 * CFG_SCALE)
    local placed, width = {}, 0
    for row, line in ipairs(lines) do
        local pen = CFG_PAD + 0.0
        for k = 1, #line do
            local ch = line:byte(k)
            local g = glyph_at(ch - FIRST)
            local x0, _, w = g:bbox()
            -- The space the game draws is a narrower dot than the font's: its ink spans 13 to 19.
            local left, right = 13, 19
            if x0 and ch ~= 32 then left, right = x0, x0 + w end
            local x = pen - left * CFG_SCALE
            if ch ~= 32 then placed[#placed + 1] = { g, round(x), (row - 1) * CFG_LINE } end
            pen = x + right * CFG_SCALE + CFG_GAP
        end
        width = math.max(width, math.floor(pen) + CFG_PAD)
    end
    local out = image.new(width, cell + CFG_LINE * (#lines - 1))
    for _, p in ipairs(placed) do out:paste(p[1]:resize(cell, cell, "bilinear"), p[2], p[3]) end
    return out
end

-- ---- by name --------------------------------------------------------------------------------------------------

-- The colour of font [name] (font_msg_white, bt_font_ink0, ...), or nil for none of these.
local function colour(name)
    local set, c = name:match("^font_(%a+)_(%w+)$")
    if set and COLOURS[set] then return COLOURS[set][c] end
    local role, g = name:match("^bt_font_(%a+)([01])$")
    if role and BATTLE[role] then return hex(BATTLE[role][tonumber(g) + 1]) end
    return nil
end

-- [name] is a path's file name less assets/game/, [ext] its extension.
function M.provide(name, ext)
    if name == "font_home_metrics" and ext == "lua" then
        local s = sheet()
        local pairs_ = {}
        for i = 1, #s.chars do pairs_[i] = string.format("[%d] = %d", s.chars:byte(i), s.advances[i]) end
        return "-- The home screen font's advances by character code, in pixels at size 52 (art_fonts.lua).\n"
            .. "return { " .. table.concat(pairs_, ", ") .. " }\n"
    end
    local row = name:match("^cfg_label_(%d)$")
    if row and ext == "png" then return CFG_ROWS[tonumber(row) + 1] and cfg_text({ CFG_ROWS[tonumber(row) + 1] }) end
    row = name:match("^cfg_help_(%d)$")
    if row and ext == "png" then return CFG_HELP[tonumber(row) + 1] and cfg_text(CFG_HELP[tonumber(row) + 1]) end
    local rgb = colour(name)
    if not rgb then return nil end
    if ext == "json" then return describe("assets/game/" .. name .. ".png") end
    if ext == "png" then return U.solid(sheet().image, rgb) end
    return nil
end

return M
