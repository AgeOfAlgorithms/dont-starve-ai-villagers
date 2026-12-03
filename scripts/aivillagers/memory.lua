-- AI Villagers: MEMORY (kept in the villager's save). Three small stores, all bounded:
--   events  a diary of what happened to it ("day 3: a spider bit you"), the last C.MEMORY_EVENTS;
--   places  where it saw useful things in numbers ("berry bushes"), by kind: the newest sighting of each, C.MEMORY_PLACES;
--   notes   what its AI chose to remember (the remember function), C.MEMORY_NOTES; goals: its own short list.
local C = require "aivillagers/config"
local M = {}

function M.new() return {events = {}, places = {}, pins = {}, notes = {}, goals = {}, feel = {}, seen = {}, actions = {}} end

-- ITS LAST ACTIONS (mem.actions, newest first, three kept: the one in hand and the two before): what, why (its own
-- words), and how it went - "going", "interrupted", or the outcome's text. Returns the new entry
function M.acted(inst, what, why, going)
    local list = inst.aiv.mem.actions
    for _, a in ipairs(list) do if a.state == "going" then a.state = "interrupted: you started something else" end end
    local e = {what = tostring(what):sub(1, 80), why = (tostring(why or ""):gsub("%s+", " "):sub(1, 140)),
        day = (TheWorld and TheWorld.state.cycles or 0) + 1, state = going and "going" or "done"}
    table.insert(list, 1, e)
    while #list > 3 do table.remove(list) end
    return e
end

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
    for _, k in ipairs({"events", "places", "pins", "notes", "goals", "feel", "seen", "actions"}) do
        if type(mem[k]) ~= "table" then mem[k] = {} end
    end
    mem.places = {}                                             -- (what older saves noted by themselves: dropped)
    -- (what was going when the world was saved did not go on)
    for _, a in ipairs(mem.actions) do if a.state == "going" then a.state = "interrupted" end end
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

-- (there is no memory of where resources were seen any more: the user, 2026-11-18, "why don't you just let them mark
--  it by themselves?" - a place a villager knows is one it pinned)

-- PINS: places it marked itself, each with its own words about it (the user, 2026-11-17: "1 pin could be home,
-- another pin could be dangerous area keep out, another one could be beefalo herd ... Let them write down what to
-- remember about the location"). A pin of the same name replaces the old one; the oldest goes when there are too many.
function M.pin(inst, name, note, x, z)
    local pins = inst.aiv.mem.pins
    name = tostring(name):gsub("[|;%c]", ","):sub(1, 40)
    note = tostring(note or ""):gsub("[|;%c]", ","):sub(1, 140)
    for i, p in ipairs(pins) do if p.name:lower() == name:lower() then table.remove(pins, i) break end end
    pins[#pins + 1] = {name = name, note = note, x = x, z = z, day = (TheWorld.state.cycles or 0) + 1}
    local dropped
    while #pins > C.MEMORY_PINS do dropped = table.remove(pins, 1).name end
    return dropped
end

function M.unpin(inst, name)
    local pins = inst.aiv.mem.pins
    name = tostring(name or ""):lower()
    for i, p in ipairs(pins) do
        if p.name:lower() == name then table.remove(pins, i) return true end
    end
    for i, p in ipairs(pins) do
        if name ~= "" and p.name:lower():find(name, 1, true) then table.remove(pins, i) return true end
    end
    return false
end

-- all of them, nearest first
function M.pins(inst, x, z)
    local S = require "aivillagers/sense"
    local out = {}
    for _, p in ipairs(inst.aiv.mem.pins) do
        local dx, dz = p.x - x, p.z - z
        out[#out + 1] = {name = p.name, note = p.note, d = math.sqrt(dx * dx + dz * dz), dir = S.dir(dx, dz), x = p.x, z = p.z}
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    return out
end

function M.place(inst, term)
    term = tostring(term or ""):lower()
    local x, _, z = inst.Transform:GetWorldPosition()
    for _, p in ipairs(inst.aiv.mem.pins) do                    -- (its own pins first, by name)
        local n = p.name:lower()
        if n == term or n:find(term, 1, true) or term:find(n, 1, true) then return p end
    end
end

-- THE JOURNAL (mem.notes; the user, 2026-11-17: "a personal memory notebook (journal) to record things so they
-- remember it forever as long as it is written there. They can obviously delete entries"). Nothing in it is ever
-- dropped by itself: full, an entry must be erased before another is written. Entries go by their number.
function M.note(inst, text)
    local n = inst.aiv.mem.notes
    if #n >= C.MEMORY_NOTES then return false end
    n[#n + 1] = ("day %d: %s"):format((TheWorld and TheWorld.state.cycles or 0) + 1, (tostring(text):gsub("%s+", " "):sub(1, 140)))
    return #n
end

-- erase entry number k (or the first whose text holds the words); the entry's text, or nil
function M.eraseNote(inst, k)
    local n = inst.aiv.mem.notes
    local i = tonumber(k)
    if not i and type(k) == "string" and k ~= "" then
        for j, e in ipairs(n) do if e:lower():find(k:lower(), 1, true) then i = j break end end
    end
    i = i and math.floor(i)
    if not i or not n[i] then return nil end
    return table.remove(n, i)
end

-- the whole journal as one text, numbered
function M.journal(inst)
    local n, t = inst.aiv.mem.notes, {}
    for i, e in ipairs(n) do t[i] = ("%d. %s;"):format(i, e) end
    return #t > 0 and table.concat(t, " ") or nil
end

-- a step as it is kept: its text, with "✓ " before it when it is done (the user, 2026-11-21: "sub goals should not
-- be removed when done, they should get a check mark when done so that agent knows that it's been completed").
-- What a model writes for done: a mark before or after the step, or {step = ..., done = true}
M.DONE = "✓ "
local MARKS = {"✓", "✔", "☑", "✅", "[x]", "[X]", "(done)", "(Done)", "(DONE)", "done:", "Done:", "DONE:"}
local function stepOf(st)
    local done = false
    if type(st) == "table" then
        done = st.done == true or st.done == "true" or st.checked == true
        st = st.step or st.text or st.name or st[1]
    end
    if type(st) ~= "string" then return nil end
    local s = st:gsub("^%s+", ""):gsub("%s+$", "")
    local again = true
    while again do
        again = false
        for _, m in ipairs(MARKS) do
            if s:sub(1, #m) == m then s, done, again = s:sub(#m + 1):gsub("^[%s:%-]+", ""), true, true end
            if #s >= #m and s:sub(-#m) == m then s, done, again = s:sub(1, -#m - 1):gsub("[%s:%-]+$", ""), true, true end
        end
    end
    if s == "" then return nil end
    return (done and M.DONE or "") .. s:sub(1, 80)
end
function M.stepDone(st) return type(st) == "string" and st:sub(1, #M.DONE) == M.DONE end
-- the first step of a goal that is not done yet, or nil
function M.nextStep(g)
    for _, st in ipairs(type(g) == "table" and g.steps or {}) do
        if not M.stepDone(st) then return st end
    end
end

-- up to 5 goals, each a line or a line with up to 5 steps (its subgoals)
function M.setGoals(inst, list)
    local g = {}
    for _, s in ipairs(list) do
        if #g >= 5 then break end
        if type(s) == "string" and s ~= "" then g[#g + 1] = s:sub(1, 90)
        elseif type(s) == "table" then
            local text = s.goal or s.text or s.name or s[1]
            local steps = {}
            for _, st in ipairs(type(s.steps) == "table" and s.steps or (type(s.subgoals) == "table" and s.subgoals or {})) do
                local one = #steps < 5 and stepOf(st)
                if one then steps[#steps + 1] = one end
            end
            if type(text) == "string" and text ~= "" then
                g[#g + 1] = #steps > 0 and {text = text:sub(1, 90), steps = steps} or text:sub(1, 90)
            end
        end
    end
    inst.aiv.mem.goals = g
end

-- a goal as one line: "Build a fire pit (steps: 1. twelve rocks; 2. two logs)"
function M.goalText(g)
    if type(g) ~= "table" then return tostring(g) end
    local t = {}
    for i, st in ipairs(g.steps or {}) do t[i] = ("%d. %s"):format(i, st) end
    return tostring(g.text) .. (#t > 0 and (" (steps: " .. table.concat(t, "; ") .. ")") or "")
end

return M
