-- Dev only: THE FIRE DANCE (the user, 2026-11-19, three times: "they're doing the fire back and forth dance AGAIN",
-- "still doing the fire dance. Why can't you fix this bug?"). One villager does everything that is done at a fire -
-- goes to it, feeds it, cooks on it, waits by it, rests by it, stands idle by it - by day and by night, at a small
-- fire and a full one. Counted in each round: how often the reflex made it step back, how near the fire it ever was,
-- and how often it crossed the line into the fire's heat. What is wanted: no step back at all.
-- SCENE_SRC=firedance sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, fire
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "d" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 120))
end
local function dist() return G.math.sqrt(w:GetDistanceSqToInst(fire)) end
local function heatHere()
    local x, _, z = w.Transform:GetWorldPosition()
    return T.heatAt(w, x, z)
end

-- the count of a round
local R
local function round(name)
    if R then
        out("ROUND", R.name, ("steps back %d, in and out of the heat %d times, nearest %.1f m, hottest spot %d, body at most %d - now %.1f m, spot %d, task %s"):format(
            R.steps, R.cross, R.near, R.hot, R.body, dist(), G.math.floor(heatHere() + 0.5), G.tostring(w.aiv.task and w.aiv.task.label)))
    end
    R = name and {name = name, steps = 0, cross = 0, near = 99, hot = 0, body = 0, was = nil, inHeat = false} or nil
end
local function watch()
    if not (R and w and w:IsValid() and fire and fire:IsValid()) then return end
    local label = w.aiv.task and w.aiv.task.label
    if label ~= R.was and label and (label:find("stepping back", 1, true) or label:find("flames", 1, true)) then R.steps = R.steps + 1 end
    if label ~= R.was then
        local ba = w:GetBufferedAction()
        out("  T", ("%s -> %s at %.1f m, spot %d, body %d, sg %s, action %s, hand %s"):format(G.tostring(R.was), G.tostring(label), dist(),
            G.math.floor(heatHere() + 0.5), G.math.floor(w.components.temperature:GetCurrent() + 0.5), G.tostring(w.sg.currentstate.name),
            G.tostring(ba and ba.action and ba.action.id), G.tostring((w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS) or {}).prefab)))
    end
    R.was = label
    local h = heatHere()
    local inHeat = h >= T.WARM
    if inHeat and not R.inHeat then R.cross = R.cross + 1 end
    R.inHeat = inHeat
    R.near, R.hot = G.math.min(R.near, dist()), G.math.max(R.hot, G.math.floor(h + 0.5))
    R.body = G.math.max(R.body, G.math.floor(w.components.temperature:GetCurrent() + 0.5))
end

local function stage(fuel, night)
    G.TheWorld:PushEvent("ms_setclocksegs", night and {day = 0, dusk = 0, night = 16} or {day = 16, dusk = 0, night = 0})
    if fire and fire:IsValid() then fire:Remove() end
    fire = G.SpawnPrefab("campfire"); fire.Transform:SetPosition(X + 14, 0, Z)
    fire.components.fueled:SetPercent(fuel)
    w.Transform:SetPosition(X, 0, Z)
    w.components.temperature:SetTemperature(25)
    local I = w.components.inventory
    for _, id in G.ipairs({"log", "log", "meat", "meat"}) do I:GiveItem(G.SpawnPrefab(id)) end
    if night then
        local torch = G.SpawnPrefab("torch")
        I:GiveItem(torch)
        I:Equip(torch)
    end
end
-- one round: 44 s of everything done at a fire
local function rounds(t0, name, fuel, night)
    later(t0, function() round(name) stage(fuel, night) end)
    later(t0 + 1, function() call("go_to", {place = "fire", why = "to it"}) end)
    later(t0 + 9, function() call("fuel_fire", {why = "feed"}) end)
    later(t0 + 15, function() call("cook", {food = "meat", why = "cook"}) end)
    later(t0 + 23, function() call("wait", {seconds = 6, why = "wait"}) end)
    later(t0 + 30, function() call("rest", {why = "rest"}) end)
    later(t0 + 37, function() call("go_to", {place = "fire", why = "again"}) end)
    -- (and then nothing in hand, to the round's end at t0 + 44)
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wendy")
    w.components.health:SetMinHealth(1)
    G.TheWorld:DoPeriodicTask(0.2, watch)
    out("staged: Wendy 14 m from a campfire; warm from", T.WARM, "cool under", T.COOL)
end)
rounds(7, "night, fire at 100%", 1, true)
rounds(52, "night, fire at 30%", 0.3, true)
rounds(97, "day, fire at 100%", 1, false)
rounds(142, "day, fire at 30%", 0.3, false)
later(187, function()
    round(nil)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    out("DONE")
end)
