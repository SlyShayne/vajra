-- The battle screen: in a battle on a floor of Tartarus, pages in the camp menu's design
-- (gungnir/notes/p3p-menu-design.md) under its gold header, whose arrows cycle them:
-- - ANALYSIS: the Shadows being fought as a list, and the one picked as the Persona page shows a Persona: its
--   arcana card, name, level and HP, and its affinities once Mitsuru has analysed its kind.
-- - PERSONA: the protagonist's Persona, as the camp menu's Persona page has it, or on the turn of a member the
--   player directs, theirs.
-- - PARTY: the party, HP and SP, and the others' tactics, which can be changed from here.
-- - RESULTS: once the battle is won, in place of the others to its end: the EXP each of the party and the
--   protagonist's Persona gets, and who levels up.
-- Read from the game's memory (gungnir/notes/p3p-ULUS10512-memory.md, Battles).
local M = {}
local home = pack.require("scripts/home")
local tartarus = pack.require("scripts/tartarus")

-- The group being fought: the "field event" task's data holds it at +GROUP. Tasks are a name and, 0x38 after
-- it, a pointer to their data; they're looked for in TASKS once a battle, by name.
local TASKS, TASKS_SIZE, TASK_NAME, GROUP = 0x08F80000, 0x40000, "field event\0", 0x3C
-- A group: u16 1, u16 how many are left, u32 its first enemy; the enemies ENEMY apart, +2 the enemy's id (0
-- once beaten), +6 level, +8 HP, +0xA SP.
local ENEMY, ENEMY_SLOTS = 0x3C, 5
-- By id: stats ENEMY_STAT apart at [ENEMY_STATS] (+2 arcana, +4 max HP), affinities 34 apart at
-- [ENEMY_AFFINITIES] (the Personas' layout), names 19 apart, and a bit each once analysed.
local ENEMY_STATS, ENEMY_STAT, ENEMY_AFFINITIES = 0x08C40CEC, 0x3E, 0x08C40CE8
local ENEMY_NAMES, ANALYSED = 0x08C52C40, 0x08E688E0
-- Whose turn it is: [BATTLE] + ACTOR points at the acting unit (0 between turns), whose UNIT_RECORD is the
-- member's record for one of the party. Found by stepping a battle's turns (notes, Battles).
local BATTLE, ACTOR, UNIT_RECORD = 0x08C40D08, 0x19C8, 0xA58
local DIRECT = 4         -- the Direct Commands tactic: the player picks this member's actions
local PAGES = 3
-- RESULTS, the page shown from the battle's win to its end: the game makes the "battle_result" task as the last
-- enemy falls (with the party's victory poses), before Shuffle Time and its own RESULT screen, which is when it
-- adds the EXP. Its data: +0xC the EXP won, +0x18 the battle's row in [BATTLE_KINDS] (28 bytes, +0 flags), +0x2C
-- what the EXP is divided by (3 with three Shadows and three of the party), +0x44 the enemies' level.
local RESULT_NAME, KINDS, KIND = "battle_result\0", 0x08C40C58, 28
local LEVEL_SCALE = 0x08C40C64    -- [..]: 21 floats, by the enemies' level less the member's, -10 to 10
local RESULT_EVERY = 16
local RESULTS = 3
-- Her Orpheus's picture: data/camp/persona/pst_0AE.tmx, the one the protagonist select shows.
local HER_ORPHEUS = 0xAE
local LETTERS = { "A", "B", "C", "D", "E" }

local page = 0
-- The last turn of the page, for the header's slide: the page left (-1 before any), the arrow's step and a count.
local prev, dir, turns = -1, 1, 0
-- The same for each member's tactic, by their place in the party: the name left, the step and a count.
local tacPrev, tacDir, tacTurns = {}, {}, {}
-- PERSONA: the stock slot being looked at (nil: the one in use), and its last swipe for the art's slide (the
-- picture left, the step and a count).
local view, viewPrev, viewDir, viewTurns = nil, 0, 1, 0
-- Whose Persona PERSONA shows: 1 the protagonist's, or the character number of a member the player is directing
-- on their turn (nil until the page shows), and the picture shown last, for the slide when that changes.
local shown, shownArt = nil, 0
local sel = nil         -- the enemy picked on ANALYSIS, by its slot in the group
local task = nil        -- the "field event" task's name, once found
local members = {}
-- RESULTS, taken once as the battle is won (the game hasn't added the EXP yet), and when to look for it next.
local results, resultAt = nil, 0
local before = 0        -- the page it took over from, to open the next battle on

local function ram(a)
    return a >= 0x08800000 and a < 0x0A000000
end

local function findTask()
    local area = mem.read(TASKS, TASKS_SIZE)
    local from = 1
    while true do
        local i = string.find(area, TASK_NAME, from, true)
        if not i then return nil end
        local at = TASKS + i - 1
        local data = mem.u32(at + 0x38)
        if ram(data) and ram(mem.u32(data + GROUP)) then return at end
        from = i + 1
    end
end

-- The group's enemies still standing: slot, id, level, HP, SP.
local function group()
    if not task or mem.read(task, #TASK_NAME) ~= TASK_NAME then task = findTask() end
    if not task then return {} end
    local g = mem.u32(mem.u32(task + 0x38) + GROUP)
    if not ram(g) or mem.u16(g) ~= 1 then return {} end
    local first = mem.u32(g + 4)
    if not ram(first) then return {} end
    local out = {}
    for k = 0, ENEMY_SLOTS - 1 do
        local e = first + ENEMY * k
        local id = mem.u16(e + 2)
        if id > 0 and id < 0x200 then
            out[#out + 1] = { slot = k, id = id, lv = mem.u16(e + 6), hp = mem.u16(e + 8) }
        end
    end
    return out
end

local function mark(flags)
    if flags & 0x08 ~= 0 then return "Wk" end
    if flags & 0x04 ~= 0 then return "Dr" end
    if flags & 0x02 ~= 0 then return "Rpl" end
    if flags & 0x01 ~= 0 then return "Nul" end
    if flags & 0x10 ~= 0 then return "Str" end
    return ""
end

local function analysis(publish)
    local foes = group()
    publish("b_n", #foes)
    local picked
    for i, f in ipairs(foes) do
        if f.slot == sel then picked = i end
    end
    if not picked and foes[1] then
        picked, sel = 1, foes[1].slot
    end
    local stats, affinities = mem.u32(ENEMY_STATS), mem.u32(ENEMY_AFFINITIES)
    for i = 1, ENEMY_SLOTS do
        local f = foes[i]
        if f then
            local maxHp = ram(stats) and mem.u16(stats + ENEMY_STAT * f.id + 4) or 0
            f.hpf = maxHp > 0 and math.min(1, f.hp / maxHp) or 0
            publish("b_e" .. (i - 1), home.cstring(ENEMY_NAMES + 19 * f.id, 19))
            publish("b_tag" .. (i - 1), LETTERS[f.slot + 1])
            publish("b_hpf" .. (i - 1), f.hpf)
        end
    end
    publish("b_pick", picked and picked - 1 or -1)
    local f = picked and foes[picked]
    if not f then return end
    local known = (mem.u8(ANALYSED + (f.id >> 3)) >> (f.id & 7)) & 1 == 1
    local arcana = ram(stats) and mem.u8(stats + ENEMY_STAT * f.id + 2) or 0
    publish("b_name", home.cstring(ENEMY_NAMES + 19 * f.id, 19))
    publish("b_name_s", home.fitScale(home.cstring(ENEMY_NAMES + 19 * f.id, 19), 54, 470))
    publish("b_lv", f.lv)
    publish("b_arc", home.ARCANA[arcana] or "")
    publish("b_card", (arcana >= 1 and arcana <= 24) and arcana or 0)
    publish("b_hpf", f.hpf)
    publish("b_hppc", math.floor(f.hpf * 100 + 0.5))
    publish("b_known", known and 1 or 0)
    for k, el in ipairs(tartarus.SHOWN_ELEMENTS) do
        local m = "?"
        if known and ram(affinities) then m = mark(mem.u16(affinities + 34 * f.id + 2 * el) >> 8) end
        publish("b_a" .. (k - 1), m)
    end
end

local function party(publish, female)
    members = tartarus.party()
    publish("b_pn", #members)
    for i = 0, 3 do
        local m = members[i + 1]
        if m then
            local base = home.BASE_HP_SP + 4 * (11 * m.lv + m.ch)
            local maxHp, maxSp = mem.u16(base), mem.u16(base + 2)
            publish("b_face" .. i, (m.ch == 1 and female) and 99 or m.ch)
            publish("b_pname" .. i, m.name)
            publish("b_plv" .. i, m.lv)
            publish("b_hp" .. i, m.hp)
            publish("b_sp" .. i, m.sp)
            publish("b_mhp" .. i, maxHp)
            publish("b_msp" .. i, maxSp)
            publish("b_phpf" .. i, maxHp > 0 and math.min(1, m.hp / maxHp) or 0)
            publish("b_pspf" .. i, maxSp > 0 and math.min(1, m.sp / maxSp) or 0)
            publish("b_tac_on" .. i, m.tactic and 1 or 0)
            publish("b_tac" .. i, m.tactic and (tartarus.TACTICS[m.tactic] or "") or "")
            publish("b_tprev" .. i, tacPrev[i] or "")
            publish("b_tdir" .. i, tacDir[i] or 1)
            publish("b_tturn" .. i, tacTurns[i] or 0)
        end
    end
end

-- The protagonist's Personas: the stock's filled slots in order (and .at[slot] for those), and the one in use.
local function stock()
    local slots = { at = {} }
    for s = 0, home.STOCK_SLOTS - 1 do
        local p = home.STOCK + home.PERSONA * s
        if mem.u16(p) ~= 0 and mem.u16(p + 2) > 0 then
            slots[#slots + 1] = s
            slots.at[s] = #slots
        end
    end
    return slots, math.min(mem.u16(home.EQUIPPED), home.STOCK_SLOTS - 1)
end

-- A Persona's picture: hers is her own Orpheus.
local function art(id, female)
    return (female and id == 1) and HER_ORPHEUS or id
end

-- Whose Persona to show, from whose turn it is: a member on Direct Commands on theirs, the protagonist on his or
-- an AI-run member's, and whoever was shown while no member acts (an enemy's turn, or between turns).
local function whose(members, was)
    local b = mem.u32(BATTLE)
    local unit = ram(b) and mem.u32(b + ACTOR) or 0
    if not ram(unit) then return was or 1 end
    local rec = mem.u32(unit + UNIT_RECORD)
    if rec == home.HERO then return 1 end
    for i = 2, #members do
        if members[i].rec == rec then return members[i].tactic == DIRECT and members[i].ch or 1 end
    end
    return was or 1
end

local function f32(x)
    return (string.unpack("<f", string.pack("<f", x)))
end

local function s32(a)
    return (string.unpack("<i4", mem.read(a, 4)))
end

-- The won battle's data, once the game has made its "battle_result" task.
local function resultData()
    local area = mem.read(TASKS, TASKS_SIZE)
    local i = string.find(area, RESULT_NAME, 1, true)
    if not i then return nil end
    local data = mem.u32(TASKS + i - 1 + 0x38)
    return ram(data) and data or nil
end

-- The EXP a member at level lv gets, as the game works it out (0x08A55FA0): the battle's EXP divided, and unless
-- the battle's kind says otherwise, scaled by how far the enemies' level is above theirs; at least 1, at most
-- 65535.
local function expFor(data, lv)
    local total = s32(data + 0xC)
    if total <= 0 then return 0 end
    local per = f32(1 / f32(s32(data + 0x2C)))
    local kinds = mem.u32(KINDS)
    local flags = ram(kinds) and mem.u32(kinds + KIND * mem.u32(data + 0x18)) or 0x80
    local x
    if flags & 0x80 ~= 0 then
        x = f32(per * total)
    else
        local d = s32(data + 0x44) - lv
        local at = d >= 10 and 20 or (d < -9 and 0 or d + 10)
        local scales = mem.u32(LEVEL_SCALE)
        local scale = ram(scales) and string.unpack("<f", mem.read(scales + 4 * at, 4)) or 1
        x = f32(per * f32(scale * total))
    end
    x = math.max(math.floor(x), 1)
    return math.min(x, 0xFFFF)
end

-- Level, EXP and how far into the level, before and after gaining EXP; at(L) is the EXP level L starts at.
local function growth(lv, exp, gain, at)
    local function into(l, e)
        local from, to = at(l), at(l + 1)
        if l >= 99 or not from or not to or to <= from then return 1 end
        return math.max(0, math.min(1, (e - from) / (to - from)))
    end
    local after, newLv = exp + gain, lv
    while newLv < 99 and at(newLv + 1) and after >= at(newLv + 1) do newLv = newLv + 1 end
    local nextAt = newLv < 99 and at(newLv + 1)
    return { lv = newLv, up = newLv > lv, from = newLv > lv and 0 or into(lv, exp), to = into(newLv, after),
        next = nextAt and math.max(0, nextAt - after) or 0 }
end

-- The party's gains, and the protagonist's Persona's.
local function takeResults(data)
    local out = { members = {} }
    local function levelAt(l) return mem.u32(home.LEVEL_EXP + 4 * l) end
    local list = tartarus.party()
    for i, m in ipairs(list) do
        local exp = m.ch == 1 and mem.u32(home.HERO + 0x44) or m.p.exp
        local gain = expFor(data, m.lv)
        local g = growth(m.lv, exp, gain, levelAt)
        g.gain, g.name = gain, m.name
        out.members[i] = g
        if m.ch == 1 then
            out.gain = gain
            local p = m.p
            local pgain = expFor(data, p.lv)
            local partys = p.id >= 0xC0 and p.id <= 0xDF
            local pg = growth(p.lv, p.exp, pgain, function(l) return not partys and home.personaExp(p.id, l) end)
            pg.gain, pg.name = pgain, home.cstring(home.PERSONA_NAMES + 17 * p.id, 17)
            out.persona = pg
        end
    end
    return out
end

local function showResults(publish)
    -- The EXP won, a digit picture each (r_gd0 the first of r_gn).
    local won = tostring(results.gain or 0)
    publish("r_gn", #won)
    for k = 1, #won do publish("r_gd" .. (k - 1), won:sub(k, k)) end
    publish("r_n", #results.members)
    -- Rows 0-3 the party, 4 the protagonist's Persona.
    for i = 0, 4 do
        local g = i == 4 and results.persona or results.members[i + 1]
        if g then
            publish("r_name" .. i, g.name)
            publish("r_lv" .. i, g.lv)
            publish("r_up" .. i, g.up and 1 or 0)
            publish("r_from" .. i, g.from)
            publish("r_to" .. i, math.max(g.to, 0.001))
            publish("r_next" .. i, g.next)
            publish("r_got" .. i, g.gain)
        end
    end
end

-- True in a battle on a floor of Tartarus.
function M.active()
    return tartarus.active() and mem.u8(tartarus.ON_FLOOR) == 0
end

local EVERY = 4
local nextAt = 0

function M.update(publish, frame)
    if frame < nextAt then return end
    nextAt = frame + EVERY
    local female = (mem.u32(home.FEMALE_FLAGS) >> 7) & 1 == 1
    publish("female", female and 1 or 0)
    -- Won: RESULTS, from the victory poses to the battle's end.
    if not results and frame >= resultAt then
        resultAt = frame + RESULT_EVERY
        local data = resultData()
        if data then
            results = takeResults(data)
            before = page
            prev, dir, turns = page, 1, turns + 1
            page = RESULTS
        end
    end
    publish("b_page", page)
    publish("b_prev", prev)
    publish("b_dir", dir)
    publish("b_turn", turns)
    if page == RESULTS then
        showResults(publish)
    elseif page == 0 then
        analysis(publish)
    elseif page == 1 then
        local members = tartarus.party()
        local who = whose(members, shown)
        -- Back to the protagonist, his own Persona in use again.
        if who ~= shown and who == 1 then view = nil end
        local m, isEquipped = {}, true
        if who == 1 then
            -- The Persona being looked at (the one in use until a swipe), read from the stock: looking changes
            -- nothing in the game.
            local slots, equipped = stock()
            if not view or not slots.at[view] then view = equipped end
            for k, v in pairs(members[1]) do m[k] = v end
            m.p = tartarus.persona(home.STOCK + home.PERSONA * view)
            isEquipped = view == equipped
        else
            for _, member in ipairs(members) do
                if member.ch == who then m = member end
            end
        end
        local pf = art(m.p.id, female and who == 1)
        -- A turn that changes whose Persona shows slides the new one in, as a swipe does.
        if shown and who ~= shown and pf ~= shownArt then
            viewPrev, viewDir, viewTurns = shownArt, 1, viewTurns + 1
        end
        shown, shownArt = who, pf
        tartarus.details(publish, m)
        publish("b_pf", pf)
        publish("b_pfprev", viewPrev)
        publish("b_vdir", viewDir)
        publish("b_vturn", viewTurns)
        publish("b_equipped", isEquipped and 1 or 0)
    else
        tartarus.header(publish)
        party(publish, female)
    end
end

function M.reset()
    task, sel, nextAt = nil, nil, 0
    prev, turns = -1, 0
    tacPrev, tacDir, tacTurns = {}, {}, {}
    view, viewTurns = nil, 0
    shown = nil
    if results then page = before end
    results, resultAt = nil, 0
end

function tap_bt_page(step)
    step = tonumber(step)
    if results then return false end
    prev, dir, turns = page, step, turns + 1
    page = (page + step) % PAGES
    -- PERSONA opens on the Persona in use, its art not sliding.
    view, viewTurns, shown = nil, 0, nil
    nextAt = 0
end

-- A swipe on PERSONA: the next (1) or the previous (-1) Persona in the stock, to look at. Not while a member's
-- shows: they have only the one.
function tap_bt_swipe(step)
    step = tonumber(step)
    if shown and shown ~= 1 then return false end
    local slots, equipped = stock()
    if #slots < 2 then return false end
    local at = slots.at[view or equipped] or 1
    local female = (mem.u32(home.FEMALE_FLAGS) >> 7) & 1 == 1
    viewPrev = art(mem.u16(home.STOCK + home.PERSONA * slots[at] + 2), female)
    view = slots[(at - 1 + step) % #slots + 1]
    viewDir, viewTurns = step, viewTurns + 1
    nextAt = 0
end

function tap_bt_enemy(i)
    i = tonumber(i)
    local foes = group()
    if not foes[i + 1] then return false end
    sel = foes[i + 1].slot
    nextAt = 0
end

-- Steps member i's tactics through the five the game offers, writing them where it keeps them.
function tap_bt_tactic(i, step)
    i, step = tonumber(i), tonumber(step)
    local m = members[i + 1]
    if not m or not m.tactic then return false end
    local t = ((m.tactic + step) % 5 + 5) % 5
    mem.write8(m.rec + tartarus.TACTIC, t)
    tacPrev[i], tacDir[i], tacTurns[i] = tartarus.TACTICS[m.tactic] or "", step, (tacTurns[i] or 0) + 1
    nextAt = 0
end

return M
