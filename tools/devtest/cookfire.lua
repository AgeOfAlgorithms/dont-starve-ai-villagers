-- Dev only: COOKING AT A FIRE THAT BURNS (five end to end runs, 2026-11-20: 47 times "there is no burning fire near
-- to cook on" against 45 cooks that worked - and in 35 of the 47 the same message said a fire burnt a few metres
-- off). As in the run it was first seen in: Wolfgang builds a campfire and cooks 3 carrots on it, Willow walks up and
-- cooks berries on it meanwhile; then both again at the same fire, and again when it has burnt low. Traced: every
-- change of the state, the action, and whether the task has dropped the fire (skip) or marked it no-way.
-- What is wanted: every raw thing cooked, and no "no burning fire".
-- SCENE_SRC=cookfire sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local X, Z
local who = {}
local n = 0
local function call(w, name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "c" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", w.aiv.name, name, "->", G.tostring(r):sub(1, 110))
end
local function fireOf(w)
    local x, _, z = w.Transform:GetWorldPosition()
    local best, bd
    for _, e in G.ipairs(G.TheSim:FindEntities(x, 0, z, 40, {"campfire"})) do
        local d = w:GetDistanceSqToInst(e)
        if not bd or d < bd then best, bd = e, d end
    end
    return best
end
local was = {}
local bad = 0
local function watch()
    for _, w in G.ipairs(who) do
        if w:IsValid() then
            local task = w.aiv.task
            local fire = fireOf(w)
            local ba = w:GetBufferedAction()
            local key = ("%s|%s|%s|%s|%s|%s"):format(G.tostring(task and task.label), G.tostring(w.sg.currentstate.name), G.tostring(ba and ba.action and ba.action.id),
                G.tostring(task and fire and task.skip and task.skip[fire]), G.tostring(fire and S.noWay(w, fire)), G.tostring(task and task.fails))
            if key ~= was[w] then
                was[w] = key
                local x, _, z = w.Transform:GetWorldPosition()
                out("  T", w.aiv.name, ("%s sg %s action %s dist %s reach %s skip %s noway %s fails %s n %s spot %d fuel %s"):format(G.tostring(task and task.label),
                    G.tostring(w.sg.currentstate.name), G.tostring(ba and ba.action and ba.action.id),
                    fire and ("%.1f"):format(G.math.sqrt(w:GetDistanceSqToInst(fire))) or "-", fire and ("%.1f"):format(T.fireNear(w, fire)) or "-",
                    G.tostring(task and fire and task.skip and task.skip[fire]), G.tostring(fire and S.noWay(w, fire)), G.tostring(task and task.fails),
                    G.tostring(task and task.n), G.math.floor(T.heatAt(w, x, z) + 0.5),
                    fire and fire.components.fueled and ("%d%%"):format(fire.components.fueled:GetPercent() * 100) or "-"))
            end
            local last = w.aiv.news[#w.aiv.news]
            if last ~= was[w.aiv.name] then
                was[w.aiv.name] = last
                out("  NEWS", w.aiv.name, G.tostring(last):sub(1, 150))
                if G.tostring(last):find("no burning fire", 1, true) or G.tostring(last):find("kept failing", 1, true) then bad = bad + 1 end
            end
        end
    end
end
local function give(w, id, k)
    for _ = 1, k do w.components.inventory:GiveItem(G.SpawnPrefab(id)) end
end
local function raw(w)
    local c = 0
    for _, it in G.pairs(w.components.inventory.itemslots) do
        if it.components.cookable then c = c + (it.components.stackable and it.components.stackable:StackSize() or 1) end
    end
    return c
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    for i, p in G.ipairs({"wolfgang", "willow"}) do
        local w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X + (i - 1) * 12, 0, Z); w:SetPerson(p)
        w.components.health:SetMinHealth(1)
        who[i] = w
    end
    give(who[1], "cutgrass", 3); give(who[1], "log", 4); give(who[1], "carrot", 4)
    give(who[2], "berries", 3); give(who[2], "log", 2)
    G.TheWorld:DoPeriodicTask(0.2, watch)
    out("staged: Wolfgang with the makings of a campfire and 4 carrots; Willow 12 m off with 3 berries")
end)
later(7, function() call(who[1], "craft", {item = "campfire", why = "fire"}) end)
later(13, function() call(who[1], "cook", {food = "Carrot", amount = 3, why = "cook"}) call(who[1], "gather", {what = "Flint", amount = 2, why = "queued"}) end)
later(15, function() call(who[2], "cook", {food = "Berries", why = "cook"}) end)
later(36, function()
    out("ROUND 1 raw left: Wolfgang", raw(who[1]), "Willow", raw(who[2]))
    give(who[1], "carrot", 3); give(who[2], "berries", 3)
    call(who[1], "cook", {food = "Carrot", why = "again"}) call(who[2], "cook", {why = "again"})
end)
later(60, function()
    out("ROUND 2 raw left: Wolfgang", raw(who[1]), "Willow", raw(who[2]))
    local fire = fireOf(who[1])
    if fire then fire.components.fueled:SetPercent(0.15) end
    give(who[1], "carrot", 3); give(who[2], "berries", 3)
    call(who[1], "cook", {food = "Carrot", why = "low fire"}) call(who[2], "cook", {why = "low fire"})
end)
later(84, function()
    out("ROUND 3 raw left: Wolfgang", raw(who[1]), "Willow", raw(who[2]))
    -- by night, a torch in hand
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 0, dusk = 0, night = 16})
    local fire = fireOf(who[1])
    if fire then fire.components.fueled:SetPercent(0.9) end
    give(who[1], "carrot", 3); give(who[2], "berries", 3)
    call(who[1], "cook", {food = "Carrot", why = "night"}) call(who[2], "cook", {why = "night"})
end)
later(110, function()
    out("ROUND 4 raw left: Wolfgang", raw(who[1]), "Willow", raw(who[2]))
    out("RESULT", ("bad answers %d, raw left %d and %d"):format(bad, raw(who[1]), raw(who[2])))
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    out("DONE")
end)
