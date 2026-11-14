-- The art script's titles and the RESULT screen's words, made from the disc as p3p_battle.py made them:
--
--   bt_title_<word>.png      the battle pages' titles in the camp menu's heavy italic, white: PERSONA is the game's
--                            own, the others spelt from letters cut out of its titles
--   bt_edge_equipped.png     EQUIPPED up the right edge, as the camp menu runs MAIN MENU
--   bt_res_<result|status|star>.png   the RESULT screen's big words and star (data/battle/result/result_s.bin)
--
-- The sprites are tiny (PERSONA is 24 px tall), so the letters are rebuilt CUT_H px tall: blown up, smoothed over
-- about a source pixel and cut back to a hard edge, which turns the pixel steps into curves.

local cri = pack.require("scripts/cri")
local U = pack.require("scripts/art_util")
local menus = pack.require("scripts/art_menus")
local round, clean = U.round, U.clean

local M = {}

local HEIGHT = 86   -- the titles' ink, top to bottom
local SLANT = 0.33  -- the italic: x shift per px of height
local CUT_H = 320   -- letters are cut and cleaned this tall
local TITLES = { analysis = "ANALYSIS", persona = "PERSONA", party = "PARTY", tartarus = "TARTARUS" }
-- The big titles, by sprite index, and the letters they spell.
local WORDS = { [204] = "PERSONA", [9] = "MAIN", [275] = "ITEM", [297] = "SKILL", [317] = "SYSTEM", [302] = "STATUS",
                [406] = "CALENDAR", [520] = "ADVANTAGE!!" }
-- Where each letter is cut from: (title sprite, the letter's place in it, from 0).
local LETTERS = { P = { 204, 0 }, E = { 204, 1 }, R = { 204, 2 }, S = { 204, 3 }, O = { 204, 4 }, N = { 204, 5 },
                  A = { 204, 6 }, M = { 9, 0 }, I = { 9, 2 }, T = { 275, 1 }, K = { 297, 1 }, L = { 297, 3 },
                  U = { 302, 3 }, Y = { 317, 1 }, C = { 406, 0 }, D = { 520, 1 } }
local EDGE_H, EDGE_GAP = 200, 0.7
local RESULT_WORDS = { result = { 1, 100 }, status = { 2, 60 }, star = { 26, 40 } }

-- ---- Pillow's steps -------------------------------------------------------------------------------------------

local function blank(w, h)
    return image.new(w, h)
end

local function unshear(im, k)
    local w, h = im:size()
    return im:transform(w, h, { 1, -k, k * h, 0, 1, 0 }, "bicubic")
end

local function shear(im, k)
    local w, h = im:size()
    return im:transform(w + round(k * h), h, { 1, k, -k * h, 0, 1, 0 }, "bicubic")
end

-- A Pillow box crop (x0, y0, x1, y1).
local function crop(im, x0, y0, x1, y1)
    return im:crop(x0, y0, x1 - x0, y1 - y0)
end

-- The alpha as a table, 0-based by y * w + x.
local function alphas(im)
    local w, h = im:size()
    local s = im:rgba()
    local a = {}
    local byte = string.byte
    for i = 0, w * h - 1 do a[i] = byte(s, i * 4 + 4) end
    return a, w, h
end

-- Each column's count of pixels with alpha over 80, 0-based.
local INKY = U.lut(function(v) return v > 80 and 1 or 0 end)
local function ink(im)
    local w, h = im:size()
    local sums = im:copy():map("a", INKY):sums("a", 0, 0, w, h, "columns")
    local cols = {}
    for x = 0, w - 1 do cols[x] = sums[x + 1] end
    return cols
end

-- An upright word cut into n letters at its emptiest columns, no two cuts closer than a fifth of its height.
local function split(im, n)
    local cols = ink(im)
    local w, h = im:size()
    local xs = {}
    for x = 2, w - 3 do xs[#xs + 1] = x end
    table.sort(xs, function(a, b)
        if cols[a] ~= cols[b] then return cols[a] < cols[b] end
        local da, db = math.abs(a - w / 2), math.abs(b - w / 2)
        if da ~= db then return da < db end
        return a < b
    end)
    local cuts = {}
    for _, x in ipairs(xs) do
        if #cuts == n - 1 then break end
        local far = true
        for _, c in ipairs(cuts) do
            if not (math.abs(x - c) > h * 0.2) then far = false break end
        end
        if far and h * 0.15 < x and x < w - h * 0.15 then cuts[#cuts + 1] = x end
    end
    table.sort(cuts)
    local edges = { 0 }
    for _, c in ipairs(cuts) do edges[#edges + 1] = c end
    edges[#edges + 1] = w
    local segs = {}
    for i = 1, n do segs[i] = { edges[i], edges[i + 1] } end
    return segs
end

-- A letter's typical stroke width over its height: the median run of ink along its rows.
local function stem(g)
    local a, w, h = alphas(g)
    local runs = {}
    for y = h // 5, h - h // 5 - 1, math.max(1, h // 40) do
        local n = 0
        for x = 0, w - 1 do
            if a[y * w + x] > 127 then
                n = n + 1
            elseif n > 0 then
                runs[#runs + 1] = n
                n = 0
            end
        end
        if n > 0 then runs[#runs + 1] = n end
    end
    if #runs == 0 then return 0 end
    table.sort(runs)
    return runs[#runs // 2 + 1] / h
end

-- Pixels of alpha [on] (255) and not (0), as an image to mask with.
local function mask_image(w, h, on)
    local OFF, ON = string.char(255, 255, 255, 0), string.char(255, 255, 255, 255)
    local rows = {}
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do row[x + 1] = on(y * w + x) and ON or OFF end
        rows[y + 1] = table.concat(row)
    end
    return image.from_rgba(w, h, table.concat(rows))
end

-- [g] with only its big pieces of ink: a corner of a neighbouring letter cut with it is dropped. Its pieces are
-- labelled as ImageDraw.floodfill labels them (4-connected, in reading order, at most 253).
local function solid(g)
    local a, w, h = alphas(g)
    local label = {}
    for i = 0, w * h - 1 do label[i] = a[i] > 40 and 1 or 0 end
    local counts = {}
    local next_label = 2
    for start = 0, w * h - 1 do
        if label[start] == 1 and next_label < 255 then
            local l = next_label
            label[start] = l
            local queue, head, count = { start }, 1, 1
            while head <= #queue do
                local i = queue[head]
                head = head + 1
                local x = i % w
                local function visit(j)
                    if label[j] == 1 then
                        label[j] = l
                        count = count + 1
                        queue[#queue + 1] = j
                    end
                end
                if x + 1 < w then visit(i + 1) end
                if x > 0 then visit(i - 1) end
                if i + w < w * h then visit(i + w) end
                if i >= w then visit(i - w) end
            end
            counts[l] = count
            next_label = next_label + 1
        end
    end
    local big = 0
    for l = 2, next_label - 1 do big = math.max(big, counts[l]) end
    local keep = mask_image(w, h, function(i)
        local l = label[i]
        return l >= 2 and l < 255 and counts[l] >= big * 0.15
    end)
    -- Smooth edges kept: the letter's own alpha, cut to the pieces kept (grown a pixel to keep their fringe).
    return g:copy():multiply("a", keep:filter("max", 5))
end

-- ---- the letters ----------------------------------------------------------------------------------------------

local lib, gap
-- The letters, upright, white, CUT_H tall from the cap's top to the baseline, and the gap PERSONA has.
local function letters()
    if lib then return lib, gap end
    local words = {}
    for _, at in pairs(LETTERS) do
        local i = at[1]
        if not words[i] then
            local im = U.trimmed(menus.cut(i))
            local w, h = im:size()
            local z = CUT_H / h
            -- Blown up before un-slanting, so the shear doesn't smear the few source pixels.
            local big = im:resize(round(w * z), CUT_H, "bicubic")
            local up = clean(unshear(big, SLANT), 0.45 * z)
            words[i] = { up, split(up, #WORDS[i]) }
        end
    end
    lib = {}
    for ch, at in pairs(LETTERS) do
        local up, segs = words[at[1]][1], words[at[1]][2]
        local seg = segs[at[2] + 1]
        local g = crop(up, seg[1], 0, seg[2], CUT_H)
        local cols = {}
        local counts = ink(g)
        for x = 0, g:width() - 1 do
            if counts[x] > CUT_H // 25 then cols[#cols + 1] = x end  -- drops slivers of the neighbours
        end
        g = crop(g, cols[1], 0, cols[#cols] + 1, CUT_H)
        local _, y0, _, y1 = U.bbox(g)
        local gw = g:size()
        lib[ch] = U.fit_height(crop(solid(g), 0, y0, gw, y1), CUT_H)
    end
    -- Letters from other titles are a little heavier or lighter: bring each to PERSONA's weight.
    local persona = {}
    for c in ("PERSONA"):gmatch(".") do persona[#persona + 1] = stem(lib[c]) end
    table.sort(persona)
    local want = persona[4]
    for ch, g in pairs(lib) do
        local s = stem(g)
        if s ~= 0 and math.abs(s - want) > 0.01 then
            local r = CUT_H / 40
            local edge = math.min(0.85, math.max(0.15, 0.5 + (s - want) * CUT_H / (2 * r) * 0.5))
            lib[ch] = clean(g, r, edge)
        end
    end
    local up, segs = words[204][1], words[204][2]
    local boxes = {}
    for k, seg in ipairs(segs) do
        local bx0, _, bx1 = U.bbox(crop(up, seg[1], 0, seg[2], CUT_H))
        boxes[k] = { seg[1] + bx0, seg[1] + bx1 }
    end
    local gaps = {}
    for k = 1, #boxes - 1 do gaps[k] = boxes[k + 1][1] - boxes[k][2] end
    table.sort(gaps)
    gap = gaps[#gaps // 2 + 1]
    lib.Q = M.q_from_o(lib.O)
    return lib, gap
end

-- No title has a Q: it's PERSONA's O with a tail through its bottom right, a stroke as heavy as the O's. The tail is
-- ImageDraw's wide line, drawn 4x and brought down.
function M.q_from_o(o)
    local w, h = o:size()
    local width = round(stem(o) * h * 4)
    local x0, y0 = math.floor(w * 4 * 0.66), math.floor(h * 4 * 0.76)
    local x1, y1 = w * 4, h * 4
    local dx, dy = x1 - x0, y1 - y0
    local function up(f) return f >= 0 and math.floor(f + 0.5) or -math.floor(math.abs(f) + 0.5) end
    local function down(f) return f >= 0 and math.ceil(f - 0.5) or -math.ceil(math.abs(f) - 0.5) end
    local hyp = math.sqrt(dx * dx + dy * dy)
    local small = (width - 1) / 2.0
    local rmax, rmin = up(small) / hyp, down(small) / hyp
    local dxmin, dxmax, dymin, dymax = down(rmin * dy), down(rmax * dy), down(rmin * dx), down(rmax * dx)
    local big = image.new(w * 4, h * 4)
    big:fill_polygon({ x0 - dxmin, y0 + dymax, x1 - dxmin, y1 + dymax, x1 + dxmax, y1 - dymin, x0 + dxmax, y0 - dymin },
        255, 255, 255, 255)
    local tail = big:resize(w, h, "lanczos")
    -- White, with the lighter of the two alphas (ImageChops.lighter).
    local oa, ta = alphas(o), alphas(tail)
    local px = {}
    for i = 0, w * h - 1 do px[i + 1] = string.char(255, 255, 255, math.max(oa[i], ta[i])) end
    return image.from_rgba(w, h, table.concat(px))
end

-- [word] in the titles' letters, slanted, [height] px tall.
local function title(word, height)
    local letters_, gap_ = letters()
    local parts, total = {}, 0
    for c in word:gmatch(".") do
        parts[#parts + 1] = letters_[c]
        total = total + letters_[c]:width()
    end
    local out = blank(total + gap_ * (#parts - 1), CUT_H)
    local x = 0
    for _, p in ipairs(parts) do
        out:paste(p, x, 0)
        x = x + p:width() + gap_
    end
    -- Slanted at the cut's size, then brought down once, so the edges stay clean.
    return U.fit_height(shear(out, SLANT), height or HEIGHT)
end

-- The word the way the camp menu runs MAIN MENU up its right edge: EDGE_H tall, turned to read upwards, with EDGE_GAP
-- of its height after it so it repeats when tiled down the screen.
local function edge_word(word)
    local t = title(word, EDGE_H)
    local out = blank(t:width() + round(EDGE_GAP * EDGE_H), EDGE_H)
    out:paste(t, 0, 0)
    local w, h = out:size()
    return out:transform(h, w, { 0, -1, w, 1, 0, 0 }, "nearest")  -- turned a quarter anticlockwise
end

-- ---- the RESULT screen ----------------------------------------------------------------------------------------

local result
local function result_sprite(i)
    if not result then
        local simple = cri.pac(cri.read("data/battle/result/result_s.bin"))["simple_s.bin"]
        local pics, rects = cri.sprites(simple:sub(simple:find("SPR0", 1, true) - 8))
        result = { pics, rects }
    end
    local r = result[2][i + 1]
    return result[1][r[1]]:crop(r[2], r[3], r[4] + 1 - r[2], r[5] + 1 - r[3])
end

-- A sprite trimmed and brought to [h] px tall: blown up and cleaned to a hard edge as the titles are.
local function bigger(im, h)
    im = U.trimmed(im)
    local w, ih = im:size()
    return U.fit_height(clean(im:resize(w * 8, ih * 8, "bicubic"), 0.45 * 8), h)
end

-- ---- by name --------------------------------------------------------------------------------------------------

function M.provide(name)
    local word = name:match("^bt_title_(%a+)$")
    if word then return TITLES[word] and title(TITLES[word]) end
    if name == "bt_edge_equipped" then return edge_word("EQUIPPED") end
    local res = name:match("^bt_res_(%a+)$")
    if res and RESULT_WORDS[res] then
        local r = RESULT_WORDS[res]
        return bigger(result_sprite(r[1]), r[2])
    end
    return nil
end

return M
