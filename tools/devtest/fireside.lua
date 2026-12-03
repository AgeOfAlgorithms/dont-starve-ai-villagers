-- Dev only: by the fire and within earshot (the user, 2026-11-19).
--   1. what runs out says when: food, a torch, a fire, a picked bush (the state's text)
--   2. go_to a fire by its NAME stops where it stays cool, as go_to fire does; with a second fire beside it, further
--   3. flee from a thing that is no threat: a step back to the distance given (T.away)
--   4. hot and idle 1 m from the fire: the reflex steps back to the same cool line, once
--   5. who is told at once: named; "anyone"; a yell with no name; a yell with a name (only the named)
-- SCENE_SRC=fireside sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, wi, we, X, Z, fire, fire2
local n = 0
local function call(who, name, args)
    n = n + 1
    local r = Mind.onCall(who, {id = "f" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 200))
end
local function last(who) return G.tostring(who.aiv.news[#who.aiv.news]):sub(1, 230) end
local function dist(a, b) return G.math.sqrt(a:GetDistanceSqToInst(b)) end
local function heatHere()
    local x, _, z = w.Transform:GetWorldPosition()
    return G.math.floor(T.heatAt(w, x, z) + 0.5)
end
local function where(tag)
    out(tag, ("Wilson %.1f m from the fire, %d degrees, heat there %d, task %s"):format(dist(w, fire),
        G.math.floor(w.components.temperature:GetCurrent() + 0.5), heatHere(), G.tostring(w.aiv.task and w.aiv.task.label)))
end
local function said(from, text, mode)
    local x, _, z = from.Transform:GetWorldPosition()
    for _, o in G.ipairs({w, wi, we}) do o.aiv.news = {} o.aiv.urgent = nil o.aiv.chatT = nil end
    G.TheWorld:PushEvent("proxcomms_said", {agent = from.aiv.id, text = text, x = x, z = z, range = 14 * 4, reach = 20 * 4, mode = mode})
    local t = {}
    for _, o in G.ipairs({w, wi, we}) do
        if o ~= from then t[#t + 1] = ("%s: %s%s"):format(o.aiv.name, G.tostring(o.aiv.news[#o.aiv.news]):sub(1, 60), o.aiv.urgent and " [AT ONCE]" or " [later]") end
    end
    out("SAID", ("(%s) %q ->"):format(mode, text), G.table.concat(t, " | "))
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
    local function person(id, dx, dz)
        local v = G.SpawnPrefab("aivillager"); v.Transform:SetPosition(X + dx, 0, Z + dz); v:SetPerson(id)
        v.components.health:SetMinHealth(1)
        return v
    end
    w, wi, we = person("wilson", 0, 0), person("willow", 6, 8), person("wendy", -6, 8)
    w.components.inventory:GiveItem(G.SpawnPrefab("meat"))
    w.components.inventory:GiveItem(G.SpawnPrefab("torch"))
    w.components.inventory:GiveItem(G.SpawnPrefab("grass_umbrella"))
    fire = G.SpawnPrefab("campfire"); fire.Transform:SetPosition(X + 14, 0, Z)
    local bush = G.SpawnPrefab("berrybush"); bush.Transform:SetPosition(X - 5, 0, Z - 3)
    bush.components.pickable:Pick(w)
    local shroom = G.SpawnPrefab("blue_mushroom"); shroom.Transform:SetPosition(X - 4, 0, Z + 3)
    out("staged: Wilson (meat, torch, umbrella), Willow and Wendy 10 m off; a campfire 14 m E; a picked berry bush; a blue mushroom")
end)
later(8, function()
    local st = S.state(w)
    out("PACK", (st:match("Pack: [^%c]-%.%s") or "(no pack line)"):sub(1, 330))
    out("THINGS", ((st:match("Things around you.*") or "(no list)"):gsub("%s+You can craft.*", ""):gsub("%s+Your last actions.*", "")):sub(1, 520))
    out("FUNCTIONS", #Mind.functions(), "persona max", Mind.personaMax(), "api", G.tostring(Mind.api() and Mind.api().version))
    out("CAMP", (st:match("Camp: [^%c]-%.%s") or "(no camp line)"):sub(1, 200))
    -- a pin beside the fire: go_to by a name of its own, not the word "fire"
    w.Transform:SetPosition(X + 13, 0, Z)
    call(w, "pin_place", {name = "first campfire", note = "our fire"})
    w.Transform:SetPosition(X, 0, Z)
    call(w, "go_to", {place = "first campfire", why = "to warm up"})
end)
later(15, function() where("AT THE FIRE BY NAME") out("TOLD", last(w))
    fire2 = G.SpawnPrefab("campfire"); fire2.Transform:SetPosition(X + 15.5, 0, Z + 1)
    fire.components.fueled:SetPercent(1) fire2.components.fueled:SetPercent(1)
    w.Transform:SetPosition(X, 0, Z)
end)
later(17, function() call(w, "go_to", {place = "first campfire", why = "to cook"}) end)
later(24, function() where("TWO FIRES FULL") out("TOLD", last(w)) out("HEAT WHERE HE STANDS", heatHere(), "cool is under", T.COOL)
    call(w, "step_back", {from = "campfire", distance = 9, why = "too warm here"})
end)
later(29, function() where("AFTER STEP_BACK 9 m") out("TOLD", last(w))
    -- hot, idle, 1 m from the fire: the reflex
    local fx, _, fz = fire.Transform:GetWorldPosition()
    w.Transform:SetPosition(fx - 1.2, 0, fz)
    w.components.temperature:SetTemperature(64)
    w.aiv.news = {}
    where("PUT 1 m FROM THE FIRE, HOT")
end)
later(31, function() where("2 s LATER") end)
later(35, function() where("6 s LATER") out("TOLD", last(w)) out("HEAT WHERE HE STANDS", heatHere()) end)
later(39, function() where("10 s LATER (no way back in)")
    w.Transform:SetPosition(X, 0, Z)
    said(wi, "Wilson, have you any flint?", "s")
    said(wi, "Does anyone have flint?", "s")
    said(wi, "I am off to chop wood.", "s")
    said(wi, "Spiders at the camp!", "y")
    said(wi, "Wendy, come to the fire!", "y")
    out("DONE")
end)
