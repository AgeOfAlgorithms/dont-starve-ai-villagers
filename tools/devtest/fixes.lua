-- Dev only: the fixes after the two long runs of 2026-11-19.
--   1. go_to camp with a pin of its own called "camp" and no knowledge of the village's
--   2. who hears one of the camp speak learns where it is
--   3. eat what is no food: refused at once; "nothing" is "anything"
--   4. a fed fire says how long it burns against the night
--   5. the food line: what the pack holds against what a day takes
--   6. the book: fuel in seconds, blows and armour in numbers
-- SCENE_SRC=fixes sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, wo, X, Z
local n = 0
local function call(who, name, args)
    n = n + 1
    local r = Mind.onCall(who, {id = "x" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", who.aiv.name, name, "->", G.tostring(r):sub(1, 330))
end
local function last(who) return G.tostring(who.aiv.news[#who.aiv.news]):sub(1, 260) end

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
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 60, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    wo = G.SpawnPrefab("aivillager"); wo.Transform:SetPosition(X + 50, 0, Z); wo:SetPerson("wolfgang")
    for _, id in G.ipairs({"cutgrass", "cutgrass", "cutgrass", "log", "log", "log", "log", "log"}) do w.components.inventory:GiveItem(G.SpawnPrefab(id)) end
    for _, id in G.ipairs({"pinecone", "berries", "berries", "berries", "carrot", "smallmeat", "log", "log"}) do wo.components.inventory:GiveItem(G.SpawnPrefab(id)) end
    out("staged: Wilson with wood and grass; Wolfgang 50 m E with a pine cone, 3 berries, a carrot, a morsel, 2 logs")
end)
later(8, function()
    call(w, "craft", {item = "campfire", why = "the camp"})
    call(wo, "pin_place", {name = "camp", note = "Wolfgang's own fire will be here"})
    wo.Transform:SetPosition(X + 80, 0, Z)
end)
later(13, function()
    out("CAMP", G.tostring(Village.camp()), "Wilson knows", G.tostring(w.aiv.mem.knowsCamp), "Wolfgang knows", G.tostring(wo.aiv.mem.knowsCamp))
    call(wo, "go_to", {place = "camp", why = "back to my pin"})
end)
later(19, function()
    local x = wo.Transform:GetWorldPosition()
    out("WOLFGANG is", G.math.floor(x - X + 0.5), "m E of Wilson's start (his pin was at 50); told:", last(wo))
    call(wo, "eat", {food = "Pine Cone", why = "hungry"})
    call(wo, "eat", {food = "nothing", why = "hungry"})
    local st = S.state(wo)
    out("FOOD LINE", (st:match("Food: [^%c]-minute%.") or "(no food line)"))
end)
later(25, function()
    out("ATE:", last(wo))
    call(w, "fuel_fire", {why = "test"})
    call(w, "read_book", {chapter = "light and fire"})
    call(w, "read_book", {chapter = "fighting"})
    -- Wilson speaks 20 m from Wolfgang: Wolfgang hears one who knows the camp
    local x, _, z = wo.Transform:GetWorldPosition()
    w.Transform:SetPosition(x - 20, 0, z)
end)
later(28, function()
    out("FED:", last(w))
    local x, _, z = w.Transform:GetWorldPosition()
    G.TheWorld:PushEvent("proxcomms_said", {agent = w.aiv.id, text = "I am chopping wood here.", x = x, z = z, range = 56, reach = 80, mode = "s"})
    out("AFTER WILSON SPOKE: Wolfgang knows the camp", G.tostring(wo.aiv.mem.knowsCamp), "- told:", last(wo))
    call(wo, "go_to", {place = "camp", why = "to the village's camp"})
    out("DONE")
end)
