-- Dev only: kite and follow (the user, 2026-11-17). A: Wolfgang-less fair fight - Wilson with a spear ATTACKS a spider;
-- B: the same, KITING; the blows each takes are counted. C: follow a pig that is led away - the distance kept.
-- SCENE_SRC=kite sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, foe
local n, taken, dealt = 0, 0, 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 70))
end
local function stage(prefab)
    if foe and foe:IsValid() then foe:Remove() end
    w.components.health:SetPercent(1)
    w.Transform:SetPosition(X, 0, Z)
    foe = G.SpawnPrefab(prefab); foe.Transform:SetPosition(X + 8, 0, Z)
    foe.components.combat:SetTarget(w)
    if foe.components.sleeper then foe.components.sleeper:WakeUp() end
    taken, dealt = 0, 0
    foe:ListenForEvent("attacked", function() dealt = dealt + 1 end)
end
local function probe(tag)
    local d = foe and foe:IsValid() and G.math.sqrt(w:GetDistanceSqToInst(foe)) or -1
    out(tag, "doing", G.tostring(G.require("aivillagers/tasks").doing(w)), "sg", w.sg.currentstate.name, "dist", G.string.format("%.1f", d),
        "hp", G.math.floor(w.components.health.currenthealth), "blows taken", taken, "dealt", dealt,
        "foe", foe and foe:IsValid() and not foe.components.health:IsDead() and G.math.floor(foe.components.health.currenthealth) or "dead")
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
    X, Z = D.ahead(0, 10)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    local spear = G.SpawnPrefab("spear")
    w.components.inventory:Equip(spear)
    w.components.health:SetMinHealth(1)                         -- (he outlives the count)
    w:ListenForEvent("attacked", function() taken = taken + 1 end)
    out("staged: Wilson with a spear")
end)
-- A: attack / B: kite, 24 s each, against things that outlast him: the blows taken and dealt
local t = 8
for _, prefab in G.ipairs({"tallbird", "pigman", "spider_warrior"}) do
    for _, how in G.ipairs({"attack", "kite"}) do
        local t0 = t
        later(t0, function() stage(prefab) call(how, {target = foe.name}) end)
        for i = 1, 4 do later(t0 + i * 6 - 0.2, function() probe(how .. " " .. prefab .. " +" .. i * 6) end) end
        t = t + 25
    end
end
local T0 = t
-- C: follow a creature that walks away
later(T0, function()
    if foe and foe:IsValid() then foe:Remove() end
    w.components.health:SetPercent(1)
    foe = G.SpawnPrefab("beefalo"); foe.Transform:SetPosition(X + 6, 0, Z)
    call("stop")
    call("follow", {who = "Beefalo"})
end)
later(T0 + 2, function() foe.components.locomotor:GoToPoint(G.Vector3(X + 45, 0, Z + 20)) foe.brain:Stop() end)
for i = 1, 6 do later(T0 + 2 + i * 3, function() probe("C follow +" .. i * 3) end) end
later(T0 + 22, function() out("DONE") end)
