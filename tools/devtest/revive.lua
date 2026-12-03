-- Dev only: back from the dead by the game's own way (the user, 2026-11-19: "remove reviving them automatically, but
-- they can use in-game methods to revive"). Wendy makes a telltale heart (3 cut grass + 1 spider gland + 40 of her
-- health), Wilson dies, she sees his remains for what they are, gives them the heart, he stands up with what he knew.
-- SCENE_SRC=revive sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, we, X, Z
local n = 0
local function call(who, name, args)
    n = n + 1
    local r = Mind.onCall(who, {id = "r" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", who.aiv.name, name, "->", G.tostring(r):sub(1, 230))
end
local function names()
    local t = {}
    for _, v in G.ipairs(Village.list()) do
        t[#t + 1] = ("%s hp %d"):format(v.aiv.name, G.math.floor(v.components.health.currenthealth))
    end
    return G.table.concat(t, ", ")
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
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    we = G.SpawnPrefab("aivillager"); we.Transform:SetPosition(X + 8, 0, Z); we:SetPerson("wendy")
    for _ = 1, 3 do we.components.inventory:GiveItem(G.SpawnPrefab("cutgrass")) end
    we.components.inventory:GiveItem(G.SpawnPrefab("spidergland"))
    w.components.inventory:GiveItem(G.SpawnPrefab("axe"))
    call(w, "journal", {write = "Gold is in the boulders north of the portal"})
    out("staged:", names(), "- respawn_days", G.require("aivillagers/config").respawn_days)
end)
later(8, function()
    call(we, "read_book", {chapter = "the dead"})
end)
later(11, function() call(we, "craft", {item = "telltale heart", why = "in case one of us dies"}) end)
later(16, function() out("AFTER CRAFT", names(), "news:", G.tostring(we.aiv.news[#we.aiv.news]):sub(1, 160))
    w.components.health:Kill()
end)
later(21, function()
    out("AFTER DEATH", names())
    local st = S.state(we)
    out("THINGS", ((st:match("Things around you.*") or "(no list)"):gsub("%s+You can craft.*", ""):gsub("%s+Your last actions.*", "")):sub(1, 420))
    call(we, "go_to", {place = "Wilson", why = "to see him"})
    call(we, "give", {to = "Wilson", item = "axe", why = "test"})
    call(we, "give", {to = "Wilson", item = "telltale heart", why = "to bring him back"})
end)
later(29, function()
    out("AFTER THE HEART", names(), "Wendy's news:", G.tostring(we.aiv.news[#we.aiv.news]):sub(1, 200))
    for _, v in G.ipairs(Village.list()) do
        if v.aiv.name == "Wilson" then
            out("WILSON told:", G.tostring(v.aiv.news[#v.aiv.news]):sub(1, 260))
            out("WILSON journal:", G.tostring(v.aiv.mem.notes and v.aiv.mem.notes[1]))
        end
    end
    local sk = 0
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 40)) do if e.prefab == "skeleton" then sk = sk + 1 end end
    out("skeletons left:", sk)
    out("DONE")
end)
