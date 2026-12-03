-- Dev only: THINGS LYING BY A FIRE (the user, 2026-11-19, a picture of Wolfgang "gathering seeds" beside a campfire:
-- "wolfgang is stuck. it just goes back and forth between fire and picking up seed" - a minute of it in the server's
-- log, one gather call). A campfire at 80% fuel, seeds 1.5, 2.5 and 3.5 m from it, a villager 10 m off told to gather
-- seeds. Traced: every change of task, how far from the fire, and what the seeds are doing (burning, smouldering).
-- What is wanted: the seeds in the pack, or a plain answer why not - and no walking to and fro.
-- SCENE_SRC=fireseeds sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, fire
local seeds = {}
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "s" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 160))
end
local function dist() return G.math.sqrt(w:GetDistanceSqToInst(fire)) end
local function seedState()
    local t = {}
    for i, s in G.ipairs(seeds) do
        local b = s:IsValid() and s.components.burnable
        t[i] = (not s:IsValid() and "gone") or (s.components.inventoryitem:IsHeld() and "held")
            or (b and b:IsBurning() and "BURNING") or (b and b:IsSmoldering() and "smouldering") or "lying"
    end
    return G.table.concat(t, ",")
end
local was, steps, turns, lastD, dir = nil, 0, 0, nil, 0
local function watch()
    if not (w and w:IsValid() and fire and fire:IsValid()) then return end
    local label = w.aiv.task and w.aiv.task.label
    local d = dist()
    -- (a turn: it was nearing the fire and now goes from it, or the other way, by more than half a metre)
    if lastD then
        local nd = (d < lastD - 0.5 and -1) or (d > lastD + 0.5 and 1) or 0
        if nd ~= 0 then
            if dir ~= 0 and nd ~= dir then turns = turns + 1 end
            dir, lastD = nd, d
        end
    else lastD = d end
    if label ~= was then
        if label and (label:find("stepping back", 1, true) or label:find("flames", 1, true)) then steps = steps + 1 end
        local ba = w:GetBufferedAction()
        local x, _, z = w.Transform:GetWorldPosition()
        out("  T", ("%s -> %s at %.1f m from the fire, spot %d, body %d, sg %s, action %s, seeds %s, held %d"):format(G.tostring(was), G.tostring(label), d,
            G.math.floor(T.heatAt(w, x, z) + 0.5), G.math.floor(w.components.temperature:GetCurrent() + 0.5), G.tostring(w.sg.currentstate.name),
            G.tostring(ba and ba.action and ba.action.id), seedState(), select(2, w.components.inventory:Has("seeds", 1))))
    end
    was = label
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
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wolfgang")
    w.components.health:SetMinHealth(1)
    fire = G.SpawnPrefab("campfire"); fire.Transform:SetPosition(X + 10, 0, Z)
    fire.components.fueled:SetPercent(0.8)
    for i, off in G.ipairs({1.5, 2.5, 3.5}) do
        seeds[i] = G.SpawnPrefab("seeds")
        seeds[i].Transform:SetPosition(X + 10 + off * 0.7, 0, Z + off * 0.7)
    end
    G.TheWorld:DoPeriodicTask(0.2, watch)
    out("staged: Wolfgang 10 m from a campfire at 80%; seeds 1.5, 2.5 and 3.5 m from it")
end)
later(9, function() out("SEEDS after 4 s by the fire:", seedState()) call("gather", {what = "Seeds", why = "food"}) end)
later(40, function() out("SEEDS at 31 s:", seedState(), "held", select(2, w.components.inventory:Has("seeds", 1)), "task", G.tostring(w.aiv.task and w.aiv.task.label)) end)
later(70, function()
    out("RESULT", ("steps back %d, turns to and fro %d, seeds in the pack %d, seeds %s, task %s, told: %s"):format(steps, turns,
        select(2, w.components.inventory:Has("seeds", 1)), seedState(), G.tostring(w.aiv.task and w.aiv.task.label), G.tostring(w.aiv.news[#w.aiv.news]):sub(1, 200)))
    out("DONE")
end)
