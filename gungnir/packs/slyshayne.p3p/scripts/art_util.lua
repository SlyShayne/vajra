-- What the art script's recipes share: the steps of gungnir/tools' Pillow code, done with the image library so
-- they come out the same.

local U = {}

-- Python's round(): halves to even.
function U.round(x)
    local f = math.floor(x)
    local d = x - f
    if d > 0.5 or (d == 0.5 and f % 2 == 1) then return f + 1 end
    return f
end
local round = U.round

function U.smoothstep(t)
    t = math.max(0.0, math.min(1.0, t))
    return t * t * (3 - 2 * t)
end

-- A table for image:map, each value v becoming f(v).
function U.lut(f)
    local t = {}
    for v = 0, 255 do t[v + 1] = f(v) end
    return t
end

-- Alpha under [t] cleared: the game's pictures' backgrounds aren't quite 0.
local cleaners = {}
function U.cleaned(im, t)
    t = t or 12
    cleaners[t] = cleaners[t] or U.lut(function(v) return v >= t and v or 0 end)
    return im:map("a", cleaners[t])
end

-- Pillow's getbbox (of the alpha), as x0, y0, x1, y1 with x1 and y1 past the edge; nil for none.
function U.bbox(im)
    local x, y, w, h = im:bbox()
    if not x then return nil end
    return x, y, x + w, y + h
end

-- Cropped to its ink; nil when there's none.
function U.trimmed(im)
    local x0, y0, x1, y1 = U.bbox(im)
    if not x0 then return nil end
    return im:crop(x0, y0, x1 - x0, y1 - y0)
end

-- The centre x of a mask's ink in the band x0..x1, y..y + h.
function U.centre(mask, x0, x1, y, h)
    local cols = mask:sums("a", x0, y, x1 - x0, h, "columns")
    local total, moment = 0, 0
    for i, c in ipairs(cols) do
        total = total + c
        moment = moment + (i - 1) * c
    end
    return x0 + moment / (total == 0 and 1 or total)
end

-- A w x h white picture, each pixel's alpha f(x, y) (0 to 255).
function U.mask(w, h, f)
    local rows = {}
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do row[x + 1] = string.char(255, 255, 255, f(x, y)) end
        rows[y + 1] = table.concat(row)
    end
    return image.from_rgba(w, h, table.concat(rows))
end

-- White in [im]'s shape: Image.new("RGBA", size, "white") with its alpha put in. [rgb] for another colour.
function U.solid(im, rgb)
    local w, h = im:size()
    rgb = rgb or { 255, 255, 255 }
    return image.new(w, h, rgb[1], rgb[2], rgb[3], 255):multiply("a", im)
end

-- White with a hard smooth edge: the alpha blurred and cut again steeply at [edge] (p3p_battle.py, clean).
function U.clean(im, blur, edge)
    local t = (edge or 0.5) * 255
    local steep = U.lut(function(v)
        if v < t - 24 then return 0 end
        if v > t + 24 then return 255 end
        return round((v - t + 24) * 255 / 48)
    end)
    return U.solid(im:blur(blur):map("a", steep))
end

-- Into a w x h box, keeping its shape, at the bottom middle (p3p_home.py, fit).
function U.fit_box(im, w, h)
    local iw, ih = im:size()
    local s = math.min(w / iw, h / ih)
    local sw, sh = math.max(1, round(iw * s)), math.max(1, round(ih * s))
    local out = image.new(w, h)
    out:paste(im:resize(sw, sh, "lanczos"), (w - sw) // 2, h - sh)
    return out
end

-- Scaled to [h] tall (p3p_battle.py, fit).
function U.fit_height(im, h)
    local iw, ih = im:size()
    return im:resize(math.max(1, round(iw * h / ih)), h, "lanczos")
end

-- Set square, centred across, at the bottom ("bottom") or the top ("top").
function U.square(im, where)
    local w, h = im:size()
    local side = math.max(w, h)
    local sq = image.new(side, side)
    sq:paste(im, (side - w) // 2, where == "top" and 0 or side - h)
    return sq
end

-- The battle pages' layer: it adds LIGHT[g] times its strength, (x * GROW[1] + y * GROW[2] - GROW[3]) / 150 at
-- (x, y) on the screen, to what it covers (p3p_battle.py, lit). Him 0, her 1.
U.LIGHT = { { 49, 23, 560 }, { 0xFF, 0x00, 0x96 } }
U.GROW = { 0.0375 * 1920 / 1240, 0.0875, 72 }

-- [im] with protagonist g's light added, drawn at [at] = { x, y, w, h }; in the flat colour [flat] if given.
function U.lit(g, im, at, flat)
    local w, h = im:size()
    local s = im:rgba()
    local light, grow = U.LIGHT[g + 1], U.GROW
    local kx = {}
    for x = 0, w - 1 do kx[x] = (at[1] + (x + 0.5) * at[3] / w) * grow[1] end
    local rows = {}
    local byte, char, max, min = string.byte, string.char, math.max, math.min
    for y = 0, h - 1 do
        local ky = (at[2] + (y + 0.5) * at[4] / h) * grow[2] - grow[3]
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

return U
