-- AI Villagers: MEMORY (kept in the villager's save). Three small stores, all bounded:
--   events  a diary of what happened to it ("day 3: a spider bit you"), the last C.MEMORY_EVENTS;
--   places  where it saw useful things in numbers ("berry bushes"), by kind: the newest sighting of each, C.MEMORY_PLACES;
--   notes   what its AI chose to remember (the remember function), C.MEMORY_NOTES; goals: its own short list.
local C = require "aivillagers/config"
local M = {}

function M.new() return {events = {}, places = {}, notes = {}, goals = {}, feel = {}, seen = {}} end

-- the world's time in days (kept across saves, unlike GetTime)
local function wtime() return (TheWorld.state.cycles or 0) + (TheWorld.state.time or 0) end

-- WHERE PEOPLE ARE is only what it saw or heard (the user, 2026-11-16: villagers must not know where each other are
-- when far apart): the last place it saw each person within its sensed range, or heard them speak, and when
function M.sawPerson(inst, name, x, z)
    local mem = inst.aiv.mem
    mem.seen[name] = {x = x, z = z, t = wtime()}
end

-- {x, z, min (minutes ago)} or nil
function M.lastSeen(inst, name)
    local s = inst.aiv.mem.seen[name]
    if not s then return nil end
    return {x = s.x, z = s.z, min = math.max(0, math.floor((wtime() - s.t) * 8 + 0.5))}
end

function M.fix(mem)
    mem = type(mem) == "table" and mem or {}
    for _, k in ipairs({"events", "places", "notes", "goals", "feel", "seen"}) do
        if type(mem[k]) ~= "table" then mem[k] = {} end
    end
    return mem
end

function M.add(inst, text)
    local mem = inst.aiv.mem
    local day = (TheWorld and TheWorld.state.cycles or 0) + 1
    mem.events[#mem.events + 1] = ("day %d: %s"):format(day, text)
    while #mem.events > C.MEMORY_EVENTS do table.remove(mem.events, 1) end
end

function M.recent(inst, n)
    local ev, out = inst.aiv.mem.events, {}
    for i = math.max(1, #ev - n + 1), #ev do out[#out + 1] = ev[i] .. "." end
    return out
end

-- worth remembering where they are: things to pick, chop and mine (two or more together), flint and rocks lying about
local KEEP = {["to pick"] = true, ["tree: chop"] = true, ["rock: mine"] = true, ["on the ground"] = true}
local LOOSE = {flint = true, rocks = true, ["gold nugget"] = true}
function M.see(inst, groups, x, z)
    local mem = inst.aiv.mem
    for _, g in ipairs(groups) do
        if KEEP[g.note or ""] and (g.n >= 2 or g.note == "rock: mine" or LOOSE[g.name:lower()])
            and (g.note ~= "on the ground" or LOOSE[g.name:lower()]) then
            local found
            for _, p in ipairs(mem.places) do if p.name == g.name then found = p break end end
            if not found then
                found = {name = g.name}
                mem.places[#mem.places + 1] = found
            end
            -- (where the nearest of them is, roughly: from the direction and distance it was seen at)
            found.x, found.z, found.n = g.x or x, g.z or z, g.n
            found.t = GetTime()
        end
    end
    while #mem.places > C.MEMORY_PLACES do table.remove(mem.places, 1) end
end

-- the remembered places that are not in view now, nearest first
function M.places(inst, x, z)
    local S = require "aivillagers/sense"
    local out = {}
    for _, p in ipairs(inst.aiv.mem.places) do
        local dx, dz = p.x - x, p.z - z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > C.FOCUS.calm.radius then out[#out + 1] = {name = p.name, d = d, dir = S.dir(dx, dz), x = p.x, z = p.z} end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    return out
end

function M.place(inst, term)
    term = tostring(term or ""):lower()
    local x, _, z = inst.Transform:GetWorldPosition()
    local best, bd
    for _, p in ipairs(inst.aiv.mem.places) do
        local n = p.name:lower()
        if n:find(term, 1, true) or term:find(n, 1, true) then
            local d = (p.x - x) ^ 2 + (p.z - z) ^ 2
            if not bd or d < bd then best, bd = p, d end
        end
    end
    return best
end

function M.note(inst, text)
    local n = inst.aiv.mem.notes
    n[#n + 1] = tostring(text):sub(1, 120)
    while #n > C.MEMORY_NOTES do table.remove(n, 1) end
end

function M.setGoals(inst, list)
    local g = {}
    for _, s in ipairs(list) do
        if type(s) == "string" and s ~= "" and #g < 5 then g[#g + 1] = s:sub(1, 90) end
    end
    inst.aiv.mem.goals = g
end

return M
