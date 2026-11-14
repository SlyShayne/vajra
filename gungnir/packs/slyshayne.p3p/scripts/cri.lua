-- The game's archive and pictures, for the art script: PSP_GAME/USRDIR/umd0.cpk (a CRI CPK of the game's data files)
-- and the TMX0 pictures in it. As gungnir/tools/p3p_home.py and p3p_font.py read them.

local M = {}

local CPK = "PSP_GAME/USRDIR/umd0.cpk"

-- A CRI @UTF table at [base] (1-based) in [d]: its rows, each a table of column name to value. Numbers are big
-- endian; strings are in the table's string pool; data (type 0xB) is { offset, size } from the table's data.
local function utf_rows(d, base)
    local b = base + 8
    local rows_off, str_off, data_off, _, ncols, rowlen, nrows = string.unpack(">I4I4I4I4I2I2I4", d, b)
    local strs = b + str_off
    local function str(p)
        local at = strs + string.unpack(">I4", d, p)
        return d:sub(at, d:find("\0", at, true) - 1)
    end
    local ints = { [0] = ">B", ">b", ">I2", ">i2", ">I4", ">i4", ">I8", ">i8" }
    local function value(p, ty)
        if ty <= 7 then
            return string.unpack(ints[ty], d, p)
        elseif ty == 8 then
            return string.unpack(">f", d, p)
        elseif ty == 0xA then
            return str(p), p + 4
        elseif ty == 0xB then
            local o, n = string.unpack(">I4I4", d, p)
            return { b + data_off + o, n }, p + 8
        end
        error("cpk: a column of type " .. ty)
    end
    local p = b + 24
    local cols = {}
    for _ = 1, ncols do
        local flag = d:byte(p)
        p = p + 1
        local name
        if flag & 0xF0 ~= 0 then
            name = str(p)
            p = p + 4
        end
        local const
        if flag >> 4 == 3 then
            const, p = value(p, flag & 15)
        end
        cols[#cols + 1] = { name, flag >> 4, flag & 15, const }
    end
    local rows = {}
    for r = 0, nrows - 1 do
        local q = b + rows_off + r * rowlen
        local row = {}
        for _, c in ipairs(cols) do
            if c[2] == 5 then
                row[c[1]], q = value(q, c[3])
            else
                row[c[1]] = c[4]
            end
        end
        rows[#rows + 1] = row
    end
    return rows
end

local index

-- The archive's files by name ("data/camp/persona/pst_001.tmx"): { offset, size } in the archive. Read once.
local function cpk_index()
    if index then return index end
    assert(disc.size(CPK), "no " .. CPK .. " on this disc")
    local h = utf_rows(disc.read(CPK, 0, 0x800), 0x11)[1]
    local toc, content = h.TocOffset, h.ContentOffset
    local rows = utf_rows(disc.read(CPK, toc, h.TocSize), 0x11)
    local base = (content and content > 0) and math.min(toc, content) or toc
    index = {}
    for _, r in ipairs(rows) do
        local name = (r.DirName and r.DirName ~= "") and (r.DirName .. "/" .. r.FileName) or r.FileName
        index[name] = { base + r.FileOffset, r.FileSize }
    end
    return index
end

-- A file from the archive, unpacked; nil when it hasn't got one by that name.
function M.read(name)
    local e = cpk_index()[name]
    if not e then return nil end
    local data = disc.read(CPK, e[1], e[2])
    if data:sub(1, 8) == "CRILAYLA" then data = codec.crilayla(data) end
    return data
end

-- Alpha 0 to 0x80 to 0 to 255.
local ALPHA = {}
for v = 0, 255 do ALPHA[v + 1] = math.min(255, v * 2) end

-- A TMX0 picture as an image: 8 bit (its palette in the PS2's swizzled order), 4 bit, or 32 bit.
function M.tmx(d)
    local w, h = string.unpack("<I2I2", d, 0x13)
    local fmt = d:byte(0x17)
    local pos = 0x40
    if fmt == 0 then
        return image.from_rgba(w, h, d:sub(pos + 1, pos + w * h * 4)):map("a", ALPHA)
    end
    local n = ({ [0x13] = 256, [0x14] = 16 })[fmt]
    if not n then error("tmx: format " .. fmt) end
    local pal = {}
    for i = 0, n - 1 do
        local j = i
        if n == 256 and (i & 0x18 == 0x08 or i & 0x18 == 0x10) then j = i ~ 0x18 end
        local r, g, b, a = d:byte(pos + 4 * j + 1, pos + 4 * j + 4)
        pal[i + 1] = string.char(r, g, b, ALPHA[a + 1])
    end
    return image.from_indexed(w, h, n == 256 and 8 or 4, d, table.concat(pal), pos + 4 * n)
end

return M
