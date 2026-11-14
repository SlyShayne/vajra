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

-- The archive's names, for a search.
function M.names()
    return pairs(cpk_index())
end

-- A TMX0 picture as an image: 8 bit (its palette in the PS2's swizzled order), 4 bit, or 32 bit. [at] is where
-- in [d] it starts (0-based, default 0).
function M.tmx(d, at)
    at = at or 0
    local w, h = string.unpack("<I2I2", d, at + 0x13)
    local fmt = d:byte(at + 0x17)
    local pos = at + 0x40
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

-- Every TMX0 picture in [d] (a sprite file), in order.
function M.pictures(d)
    local out = {}
    local at = d:find("TMX0", 1, true)
    while at do
        out[#out + 1] = M.tmx(d, at - 1 - 8)
        at = d:find("TMX0", at + 1, true)
    end
    return out
end

-- The game's .bin and .pac archives (data/init_free.bin and the like): a 252-byte name, its size, its data,
-- padded to 64 bytes. A table of name to its data.
function M.pac(data)
    local at, out = 0, {}
    while at + 256 <= #data do
        local name = data:sub(at + 1, at + 252):match("^[^\0]*")
        local size = string.unpack("<I4", data, at + 253)
        if name == "" or name:find("[\128-\255]") or at + 256 + size > #data + 64 then break end
        out[name] = data:sub(at + 257, at + 256 + size)
        at = at + 256 + (size + 63) // 64 * 64
    end
    return out
end

-- An entry of a bundle (a sprite archive such as btlpanel.bin or init/camp.bin): its 32-byte name, its size at
-- +32, its data at +44. The first entry by that name; nil for none.
function M.bundle(data, name)
    local from = 1
    while true do
        local p = data:find(name .. "\0", from, true)
        if not p then return nil end
        local before = p > 1 and data:sub(p - 1, p - 1) or ""
        if not before:match("[%w_]") and p - 1 + 48 <= #data then
            local size = string.unpack("<I4", data, p + 32)
            if size > 0 and size <= #data - (p - 1) - 44 then
                return data:sub(p + 44, p + 43 + size)
            end
        end
        from = p + 1
    end
end

-- An SPR0 sprite file's pictures and its sprites, each { picture (1-based), x1, y1, x2, y2 }. [s] starts 8 bytes
-- before the magic: u16 flags, u16 id, u32 0, SPR0, u32 header size, u32 file size, u16 pictures, u16 sprites,
-- u32 picture table, u32 sprite table; each table holds (u32 0, u32 offset). A sprite is 128 bytes, its picture
-- at +0x14 and x1, y1, x2, y2 at +0x54.
function M.sprites(s)
    assert(s:sub(9, 12) == "SPR0", "not an SPR0 file")
    local tc, sc, to, so = string.unpack("<I2I2I4I4", s, 0x15)
    local pics, out = {}, {}
    for k = 0, tc - 1 do
        pics[k + 1] = M.tmx(s, string.unpack("<I4", s, to + 8 * k + 5))
    end
    for k = 0, sc - 1 do
        local o = string.unpack("<I4", s, so + 8 * k + 5)
        local t = string.unpack("<I4", s, o + 0x15)
        local x1, y1, x2, y2 = string.unpack("<I4I4I4I4", s, o + 0x55)
        out[k + 1] = { t + 1, x1, y1, x2, y2 }
    end
    return pics, out
end

return M
