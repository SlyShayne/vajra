-- The Tartarus screen: on a floor of Tartarus, the block and floor, the floor's map as far as it's been walked
-- (with the party's arrow), and the party down the right. Tapping a member opens their panel over the map: their
-- Persona with its affinities, stats and skills, and their tactics, which can be changed from here. Read from
-- the game's memory (gungnir/notes/p3p-ULUS10512-memory.md); its text from the game's own tables.
local M = {}
local home = pack.require("scripts/home")

-- The floor: [[FLOOR_PTR] + 0x38] + 4 is its number (0 outside Tartarus, 1 the entrance), and its name, as the
-- game writes it at the top of the screen ("Thebel 2F"), is 26 bytes apart from FLOOR_NAMES (0x0882AC64).
local FLOOR_PTR, FLOOR_NAMES = 0x08E7DC5C, 0x08BBA9EC
-- The map: 16x16 cells, a byte each (1 walked), by y * 16 + x (set at 0x088CC164).
local EXPLORED = 0x08C3DC9C
-- The floor's cells as they are, 16 bytes each in the same order: +2 the room, +7 and +8 its width and height in
-- cells, and +1 is 1 on a room's top-left cell only. The game marks only a 2x2 room's top-left cell walked, so the
-- map fills in its other three.
local CELLS = 0x08C3C70C
-- +11 of a cell: its ways through, low nibble 1 north, 2 west, 4 south, 8 east (a 2x2 room's own cells included;
-- the high nibble has only those out of the room).
local PASSAGES = 11
-- 1 on the floor (camp menu open or not), 0 in a battle, whose leader matrix is the battle's.
local ON_FLOOR = 0x08C3DD9C
-- The floor's Shadows: records SHADOW apart, each pointing at itself at +0x150, with its think task at +0x154 and
-- its mover task at +0x158 (the tasks' data at +0x38), and where it was placed at +0x140 (x, z at +0x148). Where
-- it is now is 0x470 before its mover's data, which is true of the first four of 2F's five; the fifth's object
-- lies elsewhere, and for a Shadow like that the map uses where it was placed. A Shadow beaten keeps its record
-- but has no tasks (in a battle none has; the map holds still then).
local SHADOWS, SHADOW, SHADOW_SLOTS = 0x08E6B6D8, 0x740, 16
-- How near the leader a Shadow has to be, in cells, for the game's minimap to show it, seen cell or not: on 2F
-- it showed them 1.4 to 2.37 cells off and never 2.62 or more, so 2000 units.
local RADAR = 2.5
local DOT, GLOW_SIZE, GLOW_FRAMES, FIZZLE_FRAMES = 28, 64, 50, 24
-- What a Shadow is doing: +2 of its think task's data, 4 wandering, 3 coming at the party (the game puts its "!"
-- over it then; the think loop at 0x088E8680 runs 0x088E7140 for it), 5 going back where it was.
local MODE, CHARGING = 2, 3
local ALERT_W, ALERT_H, ALERT_FRAMES = 15, 35, 10
-- The floor's chests: records OBJECT apart, +0 1 while it's there, +4 1 once opened, +8 what it holds (0x2BFD a
-- chest, 0x2BFC a gold one; cleared as it's opened), x at +0x14C and z at +0x154. +0xC is its model.
local OBJECTS, OBJECT, OBJECT_SLOTS = 0x08E77294, 0x164, 16
-- The stairs up are a room: the 2x2 room whose cells have STAIRS_ROOM at +2 (2F's and 3F's, against the game's
-- minimap, which draws the step glyph in the room's middle).
local ROOM, STAIRS_ROOM = 2, 8
-- A teleporter is a record of the same shape on its own, with 5, 1 and its model 0x4400 at +4: 2F has one, ahead
-- of the Shadows, and 3F none. Where it lies may move, so it's looked for in TELEPORTER_AREA once a floor.
local TELEPORTER_AREA, TELEPORTER_KEY = 0x08E60000, "\5\0\0\0\1\0\0\0\0\68\0\0"
-- The minimap's markers, drawn as the game draws them (3x their pixels, as the art is).
local MARKS = { chest = { 24, 27 }, teleporter = { 24, 24 }, stairs = { 36, 36 } }
-- The party's leader on the floor: a matrix whose +0x30 and +0x38 are the way they face (x, z) and +0x40 and
-- +0x48 where they are (x, z), 800 a cell, cell c centred on c * 800. x is east, z south, as the game's map has them.
local LEADER = 0x08E79F70
local CELL_UNITS = 800
-- The party: the members after the protagonist, by character number (0 an empty slot); each one's record
-- (0x118 bytes from character 2): HP +8, SP +0xA, tactics +0x10, condition +0x48, Persona +0x88 (the stock's
-- layout: +2 id, +4 level, +8 EXP, +0xC the 8 skills, +0x1C St Ma En Ag Lu). Their level is their Persona's.
local SLOTS, SLOT_COUNT = 0x08E6875C, 3
local RECORDS, RECORD = 0x08E68BB8, 0x118
local TACTIC = 0x10
local TACTICS = { [0] = "Act Freely", "Full Assault", "Conserve SP", "Heal/Support", "Direct Commands" }
local NAMES = { [2] = "Yukari", [3] = "Aigis", [4] = "Mitsuru", [5] = "Junpei", [6] = "Fuuka", [7] = "Akihiko",
    [8] = "Ken", [9] = "Shinjiro", [10] = "Koromaru" }
-- Skill names, 19 bytes apart by id. Affinities: 17 u16 a Persona (34 bytes) in the table at [AFFINITIES],
-- elements Sl St Pi Fi Ic El Wi, Almighty, Li Da, ... (read at 0x08810E58). The high byte holds the flags:
-- weak 0x08 and strong 0x10 (Orpheus and Apsaras against the game's Persona screen); null, repel and drain are
-- the decoder's other flags (0x08A305F4 masks 0x27), taken as 0x01, 0x02 and 0x04, which no Persona seen so far
-- has had to check them.
local SKILL_NAMES = 0x08C4FDF0
local AFFINITIES = 0x08C40CD8
local SHOWN_ELEMENTS = { 0, 1, 2, 3, 4, 5, 6, 8, 9 }

-- The map panel's cells (the floor's 14x14 inside its wall), in the panel's own pixels.
local MAP_W, MAP_H, CELL = 696, 776, 46
local MAP_X, MAP_Y = (MAP_W - 14 * CELL) / 2, (MAP_H - 14 * CELL) / 2
local COLOURS = {
    [0] = { cell = "#8EC4FA" },
    [1] = { cell = "#FBC2D7" },
}

-- The art script makes them from the disc, so they may not be there yet: asked again now and then until they are.
local METRICS, metricsTries = nil, 0
local function metrics()
    if not METRICS and metricsTries % 60 == 0 then
        local ok, m = pcall(pack.require, "assets/game/font_home_metrics")
        if ok then METRICS = m end
    end
    metricsTries = metricsTries + 1
    return METRICS
end

local frame = 0
local sel = nil         -- the member whose panel is open (0 the protagonist), or none
local members = {}
local lastGrid, lastFemale = nil, nil
local seen = {}         -- the cells walked or seen, by y * 16 + x, 2x2 rooms filled in

local function ram(a)
    return a >= 0x08800000 and a < 0x0A000000
end

local function f32(a)
    return (string.unpack("<f", mem.read(a, 4)))
end

local function floorNumber()
    local p = mem.u32(FLOOR_PTR)
    if not ram(p) then return 0 end
    local q = mem.u32(p + 0x38)
    if not ram(q) then return 0 end
    return mem.u32(q + 4)
end

local function textWidth(text, size)
    local m = metrics()
    if not m then return #text * size * 0.4 end
    local w = 0
    for k = 1, #text do w = w + (m[text:byte(k)] or 20) end
    return w * size / 52
end

-- True on a floor of Tartarus above the entrance.
function M.active()
    local n = floorNumber()
    return n >= 2 and n < 300
end

local function header(publish)
    local n = floorNumber()
    local name = home.cstring(FLOOR_NAMES + 26 * n, 26)
    local block, floor = name:match("^(.-)%s+(%S+)$")
    block = (block or name):upper()
    publish("t_block", block)
    publish("t_floor", floor or "")
    publish("t_floor_x", 28 + math.floor(textWidth(block, 104) * 1.25) + 24)
    -- The floor's number as digits, for the big ones the strip over the map draws.
    local digits = (floor or ""):match("%d+") or ""
    publish("t_fn", #digits)
    for k = 1, 3 do
        publish("t_fd" .. (k - 1), tonumber(digits:sub(k, k)) or 0)
    end
end

-- The walked cells as one filled path, and their walls: every side with no way through, so a way on into cells
-- not yet seen shows as a gap, as on the game's map.
local function map(publish, female)
    local grid = mem.read(EXPLORED, 256)
    if grid == lastGrid and female == lastFemale then return end
    lastGrid, lastFemale = grid, female
    local cells = mem.read(CELLS, 256 * 16)
    seen = {}
    for i = 0, 255 do
        if grid:byte(i + 1) == 1 then
            seen[i] = true
            if cells:byte(i * 16 + 2) == 1 and cells:byte(i * 16 + 8) == 2 and cells:byte(i * 16 + 9) == 2 then
                for _, d in ipairs({ 1, 16, 17 }) do
                    if i + d < 256 then seen[i + d] = true end
                end
            end
        end
    end
    local fill, edge = {}, {}
    local function walked(x, y)
        return x >= 0 and x < 16 and y >= 0 and y < 16 and seen[y * 16 + x] == true
    end
    for y = 1, 14 do
        for x = 1, 14 do
            if walked(x, y) then
                local px, py = MAP_X + (x - 1) * CELL, MAP_Y + (y - 1) * CELL
                fill[#fill + 1] = string.format("M%d %dh%dv%dh%dz", px, py, CELL, CELL, -CELL)
                local open = cells:byte((y * 16 + x) * 16 + PASSAGES + 1) & 0x0F
                if open & 1 == 0 then edge[#edge + 1] = string.format("M%d %dh%d", px, py, CELL) end
                if open & 4 == 0 then edge[#edge + 1] = string.format("M%d %dh%d", px, py + CELL, CELL) end
                if open & 2 == 0 then edge[#edge + 1] = string.format("M%d %dv%d", px, py, CELL) end
                if open & 8 == 0 then edge[#edge + 1] = string.format("M%d %dv%d", px + CELL, py, CELL) end
            end
        end
    end
    local colour = COLOURS[female and 1 or 0].cell
    local shapes = {}
    if #fill > 0 then
        shapes[1] = { kind = "path", d = table.concat(fill), fill = colour, opacity = 0.35 }
        shapes[2] = { kind = "path", d = table.concat(edge), color = colour, width = 3, cap = "square" }
    end
    publish("t_map", json.encode(shapes))
end

local function leader(publish)
    local m = mem.u32(LEADER)
    if not ram(m) then
        publish("t_here", 0)
        return
    end
    -- In a battle the arrow stays where the party was.
    if mem.u8(ON_FLOOR) == 0 then return end
    local x, z = f32(m + 0x40) / CELL_UNITS, f32(m + 0x48) / CELL_UNITS
    local fx, fz = f32(m + 0x30), f32(m + 0x38)
    publish("t_here", 1)
    publish("t_px", MAP_X + (x - 0.5) * CELL)
    publish("t_py", MAP_Y + (z - 0.5) * CELL)
    publish("t_ang", math.deg(math.atan(fz, fx)))
end

-- On the map, and in a cell already walked or seen (cell c is centred on c).
local function onMap(x, z)
    if not (x > 0.5 and x < 15.5 and z > 0.5 and z < 15.5) then return false end
    return seen[math.floor(z + 0.5) * 16 + math.floor(x + 0.5)] == true
end

-- The Shadows the game's minimap would show, as crimson dots: still about and within RADAR of the leader. Each
-- glows as it comes into sight. In a battle they stay where they were.
local shownAt = {}      -- by slot, the frame a Shadow came into sight
local lostAt, lastAt = {}, {}   -- by slot, the frame it went from sight, and where its dot was
local animating = false -- a glow or a fizzle is playing: draw the Shadows every frame
local alertAt = {}      -- by slot, the frame it started coming at the party
local function shadows(publish)
    if mem.u8(ON_FLOOR) == 0 then return end
    local m = mem.u32(LEADER)
    if not ram(m) then return end
    local lx, lz = f32(m + 0x40) / CELL_UNITS, f32(m + 0x48) / CELL_UNITS
    local glows, dots, alerts, any = {}, {}, {}, false
    animating = false
    for k = 0, SHADOW_SLOTS - 1 do
        local r = SHADOWS + k * SHADOW
        local alive = mem.u32(r + 0x154) ~= 0
        any = any or alive
        local shown = false
        if mem.u32(r + 0x150) == r and alive then
            local x, z
            local mover = mem.u32(r + 0x158)
            local data = ram(mover) and mem.u32(mover + 0x38) or 0
            if ram(data) then
                x, z = f32(data - 0x470) / CELL_UNITS, f32(data - 0x468) / CELL_UNITS
            end
            if not (x and x > 0.5 and x < 15.5 and z > 0.5 and z < 15.5) then
                x, z = f32(r + 0x140) / CELL_UNITS, f32(r + 0x148) / CELL_UNITS
            end
            if x > 0.5 and x < 15.5 and z > 0.5 and z < 15.5 and (x - lx) ^ 2 + (z - lz) ^ 2 <= RADAR * RADAR then
                shown = true
                local cx, cy = MAP_X + (x - 0.5) * CELL, MAP_Y + (z - 0.5) * CELL
                if not shownAt[k] then shownAt[k] = frame end
                lostAt[k], lastAt[k] = nil, { cx, cy }
                local t = (frame - shownAt[k]) / GLOW_FRAMES
                if t < 1 then
                    -- A flash: growing out fast, then fading as it keeps growing a little.
                    animating = true
                    local s = GLOW_SIZE * (t < 0.3 and 0.4 + 2 * t or 1)
                    local fade = t < 0.3 and 1 or (1 - (t - 0.3) / 0.7) ^ 2
                    glows[#glows + 1] = { kind = "image", src = "assets/shadow_glow.png", at = { cx - s / 2, cy - s / 2 },
                        size = { s, s }, opacity = fade }
                end
                dots[#dots + 1] = { kind = "image", src = "assets/shadow_dot.png", at = { cx - DOT / 2, cy - DOT / 2 },
                    size = { DOT, DOT } }
                -- Coming at the party: the game's "!" over it, springing up and settling.
                local think = mem.u32(r + 0x154)
                local data = ram(think) and mem.u32(think + 0x38) or 0
                if ram(data) and mem.u8(data + MODE) == CHARGING then
                    if not alertAt[k] then alertAt[k] = frame end
                    local t = math.min((frame - alertAt[k]) / ALERT_FRAMES, 1)
                    if t < 1 then animating = true end
                    local s = t < 0.6 and t / 0.6 * 1.25 or 1.25 - 0.25 * (t - 0.6) / 0.4
                    local w, h = ALERT_W * s, ALERT_H * s
                    alerts[#alerts + 1] = { kind = "image", src = "assets/game/shadow_alert.png",
                        at = { cx - w / 2, cy - DOT / 2 - h + 4 }, size = { w, h } }
                else
                    alertAt[k] = nil
                end
            end
        end
        if not shown and lastAt[k] then
            -- Gone from sight: where it was last, the dot fizzles (flickering) as it shrinks away.
            lostAt[k] = lostAt[k] or frame
            local t = (frame - lostAt[k]) / FIZZLE_FRAMES
            if t < 1 then
                animating = true
                local cx, cy = lastAt[k][1], lastAt[k][2]
                local s = DOT * (1 - t) ^ 0.7
                local flicker = (frame // 3) % 2 == 0 and 1 or 0.45
                dots[#dots + 1] = { kind = "image", src = "assets/shadow_dot.png", at = { cx - s / 2, cy - s / 2 },
                    size = { s, s }, opacity = (1 - t) * flicker }
            else
                lostAt[k], lastAt[k] = nil, nil
            end
        end
        if not shown then shownAt[k], alertAt[k] = nil, nil end
    end
    -- Just back from a battle the field's tasks may not be made yet: keep what was there.
    if not any then return end
    for _, d in ipairs(dots) do glows[#glows + 1] = d end
    for _, a in ipairs(alerts) do glows[#glows + 1] = a end
    publish("t_shadows", json.encode(glows))
end

-- The floor's teleporter record, if it has one (false: looked and there's none), and when it was looked for.
local teleporter, teleporterFloor, teleporterAt = nil, nil, -math.huge

local function findTeleporter()
    local area = mem.read(TELEPORTER_AREA, OBJECTS - TELEPORTER_AREA)
    local from = 1
    while true do
        local i = string.find(area, TELEPORTER_KEY, from, true)
        if not i then return false end
        local r = TELEPORTER_AREA + i - 1 - 4
        if (r & 3) == 0 then
            local x, z = f32(r + 0x14C) / CELL_UNITS, f32(r + 0x154) / CELL_UNITS
            if x > 0.5 and x < 15.5 and z > 0.5 and z < 15.5 then return r end
        end
        from = i + 1
    end
end

-- The chests not yet opened, the stairs and the teleporter, in the cells seen, with the minimap's markers.
local function marks(publish)
    if mem.u8(ON_FLOOR) == 0 then return end
    local out = {}
    local function mark(name, x, z)
        if onMap(x, z) then
            local w, h = MARKS[name][1], MARKS[name][2]
            local cx, cy = MAP_X + (x - 0.5) * CELL, MAP_Y + (z - 0.5) * CELL
            out[#out + 1] = { kind = "image", src = "assets/game/map_" .. name .. ".png", at = { cx - w / 2, cy - h / 2 },
                size = { w, h } }
        end
    end
    -- A floor without one is looked at again now and then, in case its objects weren't made yet.
    local fl = floorNumber()
    if fl ~= teleporterFloor or (teleporter == false and frame - teleporterAt > 120) then
        teleporter, teleporterFloor, teleporterAt = findTeleporter(), fl, frame
    end
    local function at(r)
        return f32(r + 0x14C) / CELL_UNITS, f32(r + 0x154) / CELL_UNITS
    end
    if teleporter and mem.u32(teleporter + 0xC) == 0x4400 then mark("teleporter", at(teleporter)) end
    local cells = mem.read(CELLS, 256 * 16)
    for i = 0, 255 do
        if cells:byte(i * 16 + 2) == 1 and cells:byte(i * 16 + ROOM + 1) == STAIRS_ROOM then
            mark("stairs", i % 16 + 0.5, i // 16 + 0.5)
        end
    end
    for k = 0, OBJECT_SLOTS - 1 do
        local r = OBJECTS + k * OBJECT
        if mem.u32(r) == 1 and mem.u32(r + 4) == 0 and mem.u32(r + 8) ~= 0 then
            mark("chest", at(r))
        end
    end
    publish("t_marks", json.encode(out))
end

local function persona(p)
    local id = mem.u16(p + 2)
    local skills = {}
    for k = 0, 7 do skills[k] = mem.u16(p + 0xC + 2 * k) end
    local stats = {}
    for k = 0, 4 do stats[k] = mem.u8(p + 0x1C + k) end
    return { id = id, lv = mem.u16(p + 4), exp = mem.u32(p + 8), skills = skills, stats = stats }
end

-- The protagonist and the members with them: name, level, HP and SP with their maxima, condition, Persona and
-- (for the others) tactics.
local function party()
    local out = {}
    local hero = home.HERO
    local slot = math.min(mem.u16(home.EQUIPPED), 11)
    local hp = persona(home.STOCK + home.PERSONA * slot)
    out[1] = { ch = 1, name = home.gameName(home.FIRST_NAME), lv = mem.u16(hero + 6), hp = mem.u16(hero + 8),
        sp = mem.u16(hero + 0xA), cond = mem.u16(hero + 0x48), p = hp }
    for k = 0, SLOT_COUNT - 1 do
        local ch = mem.u16(SLOTS + 2 * k)
        if ch >= 2 and ch <= 10 then
            local rec = RECORDS + RECORD * (ch - 2)
            local p = persona(rec + 0x88)
            out[#out + 1] = { ch = ch, name = NAMES[ch], lv = p.lv, hp = mem.u16(rec + 8), sp = mem.u16(rec + 0xA),
                cond = mem.u16(rec + 0x48), p = p, rec = rec, tactic = mem.u8(rec + TACTIC) }
        end
    end
    return out
end

local function affinity(id, element)
    local t = mem.u32(AFFINITIES)
    if not ram(t) then return "" end
    local flags = mem.u16(t + 34 * id + 2 * element) >> 8
    if flags & 0x08 ~= 0 then return "Wk" end
    if flags & 0x04 ~= 0 then return "Dr" end
    if flags & 0x02 ~= 0 then return "Rpl" end
    if flags & 0x01 ~= 0 then return "Nul" end
    if flags & 0x10 ~= 0 then return "Str" end
    return ""
end

local function details(publish, m)
    local p = m.p
    publish("t_d_name", m.name)
    publish("t_d_lv", m.lv)
    local pname = home.cstring(home.PERSONA_NAMES + 17 * p.id, 17)
    publish("t_d_pid", p.id)
    publish("t_d_pname", pname)
    publish("t_d_pname_s", home.fitScale(pname, 54, 300))
    publish("t_d_plv", p.lv)
    publish("t_d_arc", home.ARCANA[mem.u8(home.PERSONA_ARCANA + 14 * p.id)] or "")
    for k, e in ipairs(SHOWN_ELEMENTS) do
        publish("t_d_a" .. (k - 1), affinity(p.id, e))
    end
    for k = 0, 4 do
        publish("t_d_s" .. k, p.stats[k])
        publish("t_d_sf" .. k, math.min(1, p.stats[k] / 99))
    end
    -- The protagonist's Persona gains EXP as Personas do; the others' with their level, as he does.
    local need
    if m.ch == 1 then
        need = (p.id < 0xC0 or p.id > 0xDF) and p.lv < 99 and home.personaExp(p.id, p.lv + 1)
    else
        need = p.lv < 99 and mem.u32(home.LEVEL_EXP + 4 * (p.lv + 1))
    end
    publish("t_d_next", need and math.max(0, need - p.exp) or 0)
    for k = 0, 7 do
        local s = p.skills[k]
        publish("t_d_sk" .. k, (s > 0 and s < 0x200) and home.cstring(SKILL_NAMES + 19 * s, 19) or "")
    end
    publish("t_d_tac_on", m.tactic and 1 or 0)
    publish("t_d_tac", m.tactic and (TACTICS[m.tactic] or "") or "")
end

local EVERY = 4
local nextAt = 0

function M.update(publish, f)
    frame = f
    if frame < nextAt then
        if animating then shadows(publish) end
        return
    end
    nextAt = frame + EVERY
    local female = (mem.u32(home.FEMALE_FLAGS) >> 7) & 1 == 1
    publish("female", female and 1 or 0)
    header(publish)
    map(publish, female)
    marks(publish)
    shadows(publish)
    leader(publish)
    members = party()
    publish("t_n", #members)
    for i = 0, 3 do
        local m = members[i + 1]
        if m then
            local base = home.BASE_HP_SP + 4 * (11 * m.lv + m.ch)
            local maxHp, maxSp = mem.u16(base), mem.u16(base + 2)
            local cond = home.MOODS[m.cond] and m.cond or 0
            publish("t_face" .. i, (m.ch == 1 and female) and 99 or m.ch)
            publish("t_hp" .. i, m.hp)
            publish("t_sp" .. i, m.sp)
            publish("t_hpf" .. i, maxHp > 0 and math.min(1, m.hp / maxHp) or 0)
            publish("t_spf" .. i, maxSp > 0 and math.min(1, m.sp / maxSp) or 0)
            publish("t_cond" .. i, cond)
            publish("t_mood" .. i, home.MOODS[cond])
            publish("t_pid" .. i, m.p.id)
        end
    end
    if sel and not members[sel + 1] then sel = nil end
    publish("t_sel", sel or -1)
    if sel then details(publish, members[sel + 1]) end
end

function M.reset()
    lastGrid, nextAt = nil, 0
    shownAt, lostAt, lastAt, alertAt = {}, {}, {}, {}
    teleporter, teleporterFloor = nil, nil
end

function tap_member(i)
    i = tonumber(i)
    if not members[i + 1] then return false end
    sel = (sel ~= i) and i or nil
    nextAt = 0
end

function tap_member_close()
    sel = nil
    nextAt = 0
end

-- Steps the open member's tactics through the five the game offers in battle, writing them where it keeps them.
function tap_tactic(step)
    local m = sel and members[sel + 1]
    if not m or not m.tactic then return false end
    local t = ((m.tactic + tonumber(step)) % 5 + 5) % 5
    mem.write8(m.rec + TACTIC, t)
    nextAt = 0
end

-- For the battle screen (scripts/battle.lua), which shows the same party and Persona.
M.party, M.details, M.header, M.TACTIC, M.TACTICS, M.SHOWN_ELEMENTS = party, details, header, TACTIC, TACTICS, SHOWN_ELEMENTS
M.persona = persona
M.ON_FLOOR, M.NAMES = ON_FLOOR, NAMES

return M
