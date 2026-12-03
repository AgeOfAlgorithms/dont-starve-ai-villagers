-- Dev only: FOOD THAT COMES BACK (the user, 2026-11-20: "starvation comes from them not establishing a sustainable
-- food harvesting practices ... at least one of the characters, if not all, should be willing to establish it as a
-- high priority", "they should be told to plan ahead for food (full hunger) for at least 2 days into the future").
-- A camp with a fire pit; Wendy 14 m from it with a shovel; two berry bushes, a grass tuft, a sapling and a rabbit
-- hole 10 to 16 m off. She digs them up, plants them at the camp, fertilizes them. Printed: every call and its
-- answer, the pack and food lines, where each plant ended up (how far from the fire, barren or not), the book's
-- chapter, and who of a village of four is told the food is theirs.
-- SCENE_SRC=farm sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local R = G.require "aivillagers/recipes"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, fire
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "f" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, G.tostring(args and (args.what or args.item) or ""), "->", G.tostring(r):sub(1, 400))
end
local seen = 0
local function watch()
    if not (w and w:IsValid()) then return end
    while seen < #w.aiv.news do
        seen = seen + 1
        out("  NEWS", G.tostring(w.aiv.news[seen]):sub(1, 330))
    end
end
local function lines(tag)
    local st = S.state(w)
    out(tag, "PACK", (st:match("Pack: [^%c]*") or "(none)"):sub(1, 400))
    out(tag, "FOOD", (st:match("Food: [^%c]*") or "(none)"):sub(1, 400))
end
local function plants(tag)
    local t = {}
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 40, nil, {"INLIMBO"})) do
        local pk = e.components.pickable
        if pk and (e.prefab:find("berrybush", 1, true) or e.prefab == "grass" or e.prefab == "sapling") then
            t[#t + 1] = ("%s %.1f m from the fire, %s%s"):format(e.prefab, G.math.sqrt(e:GetDistanceSqToInst(fire)),
                pk:IsBarren() and "BARREN" or (pk:CanBePicked() and "to pick" or "growing"), pk.transplanted and ", moved" or "")
        end
    end
    out(tag, #t, "plants:", G.table.concat(t, "; "))
end
local function things(tag)
    local st = S.state(w)
    out(tag, ((st:match("Things around you.*") or "(no list)"):gsub("%s+You can craft.*", ""):gsub("%s+Your last actions.*", "")):sub(1, 700))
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
    fire = G.SpawnPrefab("firepit"); fire.Transform:SetPosition(X, 0, Z)
    fire.components.fueled:SetPercent(0.8)
    Village.setCamp(X, Z)
    -- (a village of four, none of them a provider by nature but Wendy)
    for i, p in G.ipairs({"wilson", "willow", "wolfgang", "wendy"}) do
        local v = G.SpawnPrefab("aivillager"); v.Transform:SetPosition(X + 14, 0, Z + (i - 1) * 3); v:SetPerson(p)
        v.components.health:SetMinHealth(1)
        v.aiv.mem.knowsCamp = true
        if p == "wendy" then w = v end
    end
    for i, d in G.ipairs({{"berrybush", 24, 2}, {"berrybush", 26, -3}, {"grass", 22, -6}, {"sapling", 28, 5}, {"rabbithole", 30, 0}}) do
        G.SpawnPrefab(d[1]).Transform:SetPosition(X + d[2], 0, Z + d[3])
    end
    for _, id in G.ipairs({"berries", "berries", "berries", "berries", "meat"}) do w.components.inventory:GiveItem(G.SpawnPrefab(id)) end
    G.TheWorld:DoPeriodicTask(0.25, watch)
    out("staged")
    local names = {}
    for _, f in G.ipairs(Mind.functions()) do names[#names + 1] = f.name end
    out("FUNCTIONS", #names, G.table.concat(names, " "):match("dig") and "dig is among them" or "NO dig (the brain takes too few functions)")
    for _, v in G.ipairs(Village.list()) do
        local p = Mind.persona(v)
        out("PERSONA", v.aiv.name, #p, "bytes;", p:find("The village's food is yours", 1, true) and "THE FOOD IS THEIRS" or "-",
            p:find("Never break character", 1, true) and "whole" or "CUT")
    end
    out("RULE", (Mind.RULES:match("%- FOOD%.[^\n]*") or "(none)"))
    local ch = Mind.CALLS.read_book(w, {chapter = "farming"})
    out("BOOK", #G.tostring(ch), G.tostring(ch))
    out("BOOK2", G.tostring(Mind.CALLS.read_book(w, {chapter = "farming", page = 2})))
end)
later(7, function()
    lines("START")
    call("dig", {what = "Berry Bush", why = "no shovel yet"})
    call("plant", {why = "nothing to plant"})
    call("fertilize", {why = "no fertilizer"})
    w.components.inventory:GiveItem(G.SpawnPrefab("shovel"))
    call("dig", {what = "Rabbit Hole", why = "not a plant"})
    call("dig", {what = "Berry Bush", amount = 2, why = "for the camp"})
end)
later(27, function() lines("DUG 2") call("dig", {what = "Grass Tuft", why = "for the camp"}) end)
later(36, function() call("dig", {what = "Sapling", why = "for the camp"}) end)
later(45, function() lines("DUG 4") call("plant", {why = "at the camp"}) end)
later(75, function()
    plants("PLANTED") things("THINGS") lines("AFTER")
    for _ = 1, 4 do w.components.inventory:GiveItem(G.SpawnPrefab("spoiled_food")) end
    lines("ROT")
    call("fertilize", {why = "the bushes are barren"})
end)
later(100, function()
    plants("FERTILIZED") things("THINGS2") lines("END")
    out("DONE")
end)
