-- Dev only: UNTIL EVERYONE IS DEAD (the user, 2026-11-21: "don't stop the test until everyone dies"). survive.lua
-- with no end of its own: END and DONE are printed 10 s after the last villager died (or at LAST_SECOND, a safety
-- stop); reports every 30 s as before, a full STATE of each every 4 minutes.
-- SCENE=untildead RUN_SECONDS=<safety stop> sh tools/devtest/liverun.sh <out>
-- (made from:) THE LONG RUN (the user, 2026-11-19: "let them survive for as long as possible (remove reviving them
-- automatically, but they can use in-game methods to revive), and note any bugs, blockers, weird behaviours, and tech
-- tree progressions"). Made from live.lua by tools/devtest (the same reports), with: the world's own clock, nobody
-- coming back by itself, 16.5 minutes (the harness's session with RUN_SECONDS=1080), a DAY line at every dawn, a
-- MADE line for every thing made for the first time, a DIED line with what killed.
-- SCENE=survive RUN_SECONDS=1080 MINUTES=20 sh tools/devtest/liverun.sh <out>
-- Dev only: three villagers with the REAL model, in the world as it is (SCENE_SRC=live LLM=real sh tools/devtest/run.sh).
-- Woodie, Willow and Ms. Wickerbottom by the portal with nothing; a day of 4.5 min, dusk 1.5, night 2. Nothing
-- is staged or checked: this run is for reading what they choose and say. [PCTEST] ASK / CALL / SAID lines, a report
-- every 30 s, a screenshot a minute.
local G, out, later = ...
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"

local who = {}
-- (none of the mod's own villagers before the scene's: they asked the model for two minutes of loading - 80 requests
--  of live run 1's 136)
G.require("aivillagers/config").count = 0
G.require("aivillagers/config").respawn_days = 0
local Memory = G.require "aivillagers/memory"
local function goalsOf(w)
    local t = {}
    for i, g in G.ipairs(w.aiv.mem.goals) do t[i] = Memory.goalText(g) end
    return G.table.concat(t, " | ")
end
local function report(tag)
    for _, w in G.ipairs(who) do
        if w:IsValid() and not w.components.health:IsDead() then
            local inv = {}
            for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end
            local held = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
            out(tag, w.aiv.name, "focus", w.aiv.focus, "doing", G.tostring(T.doing(w)), "hp",
                G.math.floor(w.components.health:GetPercent() * 100), "hunger", G.math.floor(w.components.aivneeds:HungerPercent() * 100),
                "dark", G.tostring(w.components.aivneeds:InDark()), "hand", G.tostring(held and held.prefab), "pack",
                G.table.concat(inv, ","), "goals", goalsOf(w))
        else
            out(tag, "one is dead or gone")
        end
    end
    out(tag, "tokens in", Mind.tokens.input, "cached", Mind.tokens.cached, "out", Mind.tokens.output, "counted replies", Mind.tokens.replies,
        "finals", G.tostring(G.ProxComms.finals and G.ProxComms.finals()), "api", G.tostring(G.ProxComms.version))
    out(tag, "requests", Mind.requests, "camp", G.tostring(Village.camp()), "status", G.tostring(G.ProxComms.status()))
end
local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text):sub(1, 260)) return ev0(id, text) end
local call0 = Mind.onCall
local lastCall
Mind.onCall = function(inst, call)
    lastCall = G.GetTime()
    local r = call0(inst, call)
    local args = {}
    for k, v in G.pairs(call.args or {}) do
        local val = v
        if G.type(v) == "table" then
            local t = {}
            for i, x in G.ipairs(v) do t[i] = G.type(x) == "table" and Memory.goalText({text = x.goal or x.text, steps = x.steps or {}}) or G.tostring(x) end
            val = G.table.concat(t, " | ")
        end
        if k ~= "why" then args[#args + 1] = G.tostring(k) .. "=" .. G.tostring(val) end
    end
    if (call.args or {}).why then args[#args + 1] = "why=" .. G.tostring(call.args.why) end
    out("CALL", inst.aiv.name, call.name, G.table.concat(args, " "), "->", G.tostring(r))
    return r
end
G.TheWorld:ListenForEvent("proxcomms_said", function(_, d)
    if d.agent then out("SAID", G.tostring(d.agent), G.tostring(d.mode), G.tostring(d.text)) end
end)

later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    -- (nearer the game's own autumn day than the first runs' 3-minute day and 4-minute night, which starved them
    --  of daylight: 4.5 minutes of day, 1.5 of dusk, 2 of night)
    out("CLOCK", "the world's own: season", G.tostring(G.TheWorld.state.season), "day", G.tostring(G.TheWorld.state.cycles + 1))
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    local p = G.TheSim:FindFirstEntityWithTag("multiplayer_portal")
    local pos = p and p:GetPosition() or G.ThePlayer:GetPosition()
    for i, id in G.ipairs({"wilson", "willow", "wendy", "wolfgang"}) do
        local w = G.SpawnPrefab("aivillager")
        w.Transform:SetPosition(pos.x + 6 + i * 3, 0, pos.z + 6)
        w:SetPerson(id)
        who[i] = w
        -- (the camera never stays on someone who dies: followcamera crashes on a removed target - seen 2026-11-16)
        w:ListenForEvent("death", function() G.TheCamera:SetTarget(G.ThePlayer) end)
    end
    -- (the test's player far off: nobody to talk at, and the villagers out of the engine's light, as when the
    --  user is elsewhere on the map - the furthest walkable spot within 320 m)
    local far
    for r = 320, 120, -20 do
        for a = 0, 6.2, 0.25 do
            local fx, fz = pos.x + G.math.cos(a) * r, pos.z + G.math.sin(a) * r
            if not far and G.TheWorld.Map:IsPassableAtPoint(fx, 0, fz) then far = {fx, fz, r} end
        end
    end
    if far then G.ThePlayer.Physics:Teleport(far[1], 0, far[2]) else G.ThePlayer.Physics:Teleport(pos.x + 10, 0, pos.z + 14) end
    out("the player stands", far and far[3] or 17, "m from the portal")
    G.TheCamera:SetTarget(who[1])
    out("live: Wilson, Willow, Wendy, Wolfgang by the portal, nothing in their packs")
end)
later(12, function() out("STATE", who[3].aiv.name, (S.state(who[3]):gsub("%c", " "))) end)
local LAST_SECOND = 6 * 3600
for i = 1, LAST_SECOND / 30 do
    later(5 + i * 30, function()
        report("t" .. (i * 30))
        if i % 20 == 0 then
            local w = who[(i / 2) % 4 + 1]
            if w:IsValid() and not w.components.health:IsDead() then G.TheCamera:SetTarget(w) end
            out("SHOT live" .. (i * 30))
        end
        if i % 8 == 0 then for _, w in G.ipairs(who) do if w:IsValid() and not w.components.health:IsDead() then out("STATE", w.aiv.name, (S.state(w):gsub("%c", " "))) end end end
    end)
end
-- THE FIRST 45 SECONDS OF NIGHT, a line a villager every 2 s: what is in the hand, whether it burns, light or dark
local nightT
G.TheWorld:WatchWorldState("isnight", function(_, on)
    if not on or nightT then return end
    nightT = 0
    for k = 0, 22 do
        G.TheWorld:DoTaskInTime(k * 2, function()
            for _, w in G.ipairs(who) do
                if w:IsValid() and not w.components.health:IsDead() then
                    local held = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
                    out("NIGHT+" .. (k * 2), w.aiv.name, "hand", G.tostring(held and held.prefab), "burning",
                        G.tostring(held and held.components.burnable and held.components.burnable:IsBurning()), "fires", G.tostring(held and held.fires and #held.fires),
                        "inlight", G.tostring(w.components.aivneeds:Lit()), "engine", G.tostring(w:IsInLight()), "hp", G.math.floor(w.components.health:GetPercent() * 100), "task", G.tostring(w.aiv.task and w.aiv.task.label),
                        "sg", w.sg.currentstate.name, "rain", G.tostring(G.TheWorld.state.israining), "wet", G.math.floor(w.components.moisture:GetMoisture()))
                end
            end
        end)
    end
end)
-- HOW MUCH OF THEIR TIME THEY HAD SOMETHING IN HAND: a sample every 2 s while alive (a task, a fight, a flight, a
-- walk behind someone count as busy)
local busy, alive = {}, {}
for k = 1, LAST_SECOND / 2 do
    later(8 + k * 2, function()
        for _, w in G.ipairs(who) do
            if w:IsValid() and not w.components.health:IsDead() then
                local n = w.aiv.name
                alive[n] = (alive[n] or 0) + 1
                if T.doing(w) ~= nil then busy[n] = (busy[n] or 0) + 1 end
            end
        end
    end)
end
local ended
local function finish(why)
    if ended then return end
    ended = true
    for n, a in G.pairs(alive) do out("BUSY", n, G.math.floor((busy[n] or 0) / a * 100 + 0.5), "percent of", a * 2, "seconds alive") end
    G.TheCamera:SetTarget(G.ThePlayer)
    local t = {}
    for _, w in G.ipairs(Village.list()) do t[#t + 1] = w.aiv.name end
    out("END", why, "after", G.math.floor(G.GetTime()), "s; day", G.TheWorld.state.cycles + 1, "phase", G.tostring(G.TheWorld.state.phase), "alive:", #t, G.table.concat(t, ", "))
    out("DONE")
end
later(60, function()
    G.TheWorld:DoPeriodicTask(5, function()
        if ended then return end
        local n = 0
        for _, w in G.ipairs(who) do if w:IsValid() and not w.components.health:IsDead() then n = n + 1 end end
        if n == 0 then G.TheWorld:DoTaskInTime(10, function() finish("everyone is dead") end) return end
        -- (the model gone silent: the first such run stood still for two and a half hours, its token limit used up)
        local status = G.tostring(G.ProxComms.status())
        if status == "budget" then finish("STOPPED EARLY: the token limit was reached (status budget), " .. n .. " still alive") return end
        if lastCall and G.GetTime() - lastCall > 240 then finish("STOPPED EARLY: no call from the model for 4 minutes (status " .. status .. "), " .. n .. " still alive") end
    end)
end)
later(LAST_SECOND - 30, function() finish("the safety stop") end)
-- every dawn: who lives, with what
G.TheWorld:WatchWorldState("cycles", function()
    local t = {}
    for _, w in G.ipairs(Village.list()) do
        t[#t + 1] = ("%s hp %d%% hunger %d%% sanity %d%%"):format(w.aiv.name, G.math.floor(w.components.health:GetPercent() * 100),
            G.math.floor(w.components.aivneeds:HungerPercent() * 100), G.math.floor(w.components.aivneeds:SanityPercent() * 100))
    end
    out("DAY", G.TheWorld.state.cycles + 1, "alive:", #t, G.table.concat(t, "; "))
end)
-- the tech tree: every kind of thing made, the first time (a structure put up or a thing in a pack)
local made = {}
local task0 = Mind.taskEnded
Mind.taskEnded = function(inst, task, text, failed)
    if task and task.kind == "craft" and not failed and task.recipe and not made[task.recipe[1]] then
        made[task.recipe[1]] = true
        out("MADE", task.recipe[1], "by", inst.aiv.name, "day", G.TheWorld.state.cycles + 1, "at", G.math.floor(G.GetTime()))
    end
    return task0(inst, task, text, failed)
end
local death0 = Mind.onDeath
Mind.onDeath = function(inst, data)
    out("DIED", G.tostring(inst.aiv and inst.aiv.name), "day", G.TheWorld.state.cycles + 1, "phase", G.tostring(G.TheWorld.state.phase),
        "cause", G.tostring(data and data.cause), "by", G.tostring(data and data.afflicter and data.afflicter.prefab),
        "doing", G.tostring(inst.aiv and inst.aiv.task and inst.aiv.task.label), "lit", G.tostring(inst.components.aivneeds:Lit()),
        "hunger", G.math.floor(inst.components.aivneeds:HungerPercent() * 100))
    return death0(inst, data)
end

-- THE WATCH ON MOVEMENT (2026-11-20, for the five runs after the fire dance and the shore loop): every time a villager
-- is stepped back from heat or flames (HEATSTEP), and every villager that turns to and fro - 6 turns or more in 20 s
-- of nearing and leaving the spot it is making for, or the nearest fire with no task (TOANDFRO), with what it is doing.
later(12, function()
    local st = {}
    local function watchAll()
        for _, w in G.ipairs(Village.list()) do
            local s = st[w] or {turns = {}, steps = 0}
            st[w] = s
            local label = w.aiv.task and w.aiv.task.label
            local x, _, z = w.Transform:GetWorldPosition()
            if label ~= s.was and label and (label:find("stepping back", 1, true) or label:find("flames", 1, true)) then
                s.steps = s.steps + 1
                out("HEATSTEP", w.aiv.name, s.steps, "after", G.tostring(s.was), "spot", G.math.floor(T.heatAt(w, x, z) + 0.5), "body",
                    G.math.floor(w.components.temperature:GetCurrent() + 0.5), "phase", G.tostring(G.TheWorld.state.phase))
            end
            s.was = label
            -- to and fro: against where it is going (its target, its walk's end) - else the nearest fire
            local tg = w.aiv.task and (w.aiv.task.target or w.aiv.task.ent)
            local px, pz
            if tg and tg:IsValid() and tg.Transform then px, _, pz = tg.Transform:GetWorldPosition()
            elseif w.aiv.task and w.aiv.task.walk then px, pz = w.aiv.task.walk.x, w.aiv.task.walk.z end
            if px then
                local d = G.math.sqrt((px - x) ^ 2 + (pz - z) ^ 2)
                local ref = tg or ("%d,%d"):format(G.math.floor(px), G.math.floor(pz))             -- (a spot walked to has no thing: the spot itself)
                if s.ref ~= ref or not s.lastD then s.ref, s.lastD, s.dir = ref, d, 0 end
                local nd = (d < s.lastD - 0.7 and -1) or (d > s.lastD + 0.7 and 1) or 0
                if nd ~= 0 then
                    if s.dir ~= 0 and nd ~= s.dir then s.turns[#s.turns + 1] = G.GetTime() end
                    s.dir, s.lastD = nd, d
                end
                while s.turns[1] and G.GetTime() - s.turns[1] > 20 do G.table.remove(s.turns, 1) end
                if #s.turns >= 6 and G.GetTime() - (s.saidT or -100) > 30 then
                    s.saidT = G.GetTime()
                    out("TOANDFRO", w.aiv.name, "doing", G.tostring(label), "target", G.tostring(tg and tg.prefab), ("%.1f m off"):format(d),
                        "turns in 20 s", #s.turns, "sg", G.tostring(w.sg.currentstate.name))
                end
            end
        end
    end
    -- (a watch must never end a run: its own mistakes are said once and the run goes on)
    local failed
    G.TheWorld:DoPeriodicTask(0.25, function()
        local ok, err = G.pcall(watchAll)
        if not ok and not failed then failed = true out("WATCH ERROR", G.tostring(err)) end
    end)
end)
