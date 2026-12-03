-- Dev only: THE ANSWERS THAT NAMED THE WRONG THING (five end to end runs, 2026-11-20): "attack Tallbird" answered with
-- the Tallbird Nest, "kite Frog" with Frog Legs, "gather flint" with "Gold Vein Boulder is rock", "eat Roasted
-- Birchnut" with the raw one, "equip Pumpkin Lantern", "cook Twiggy Tree Cone", "go_to Boulder with rocks and flint",
-- "craft pickaxe" without flint, the call "goto" - and, by night, go_to a place in the dark. Each call and its answer
-- is printed; then five logs fed to a fire and four things eaten in a row (every third one failed before).
-- SCENE_SRC=answers sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, fire
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "a" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, G.tostring(args and (args.what or args.target or args.food or args.item or args.place) or ""), "->", G.tostring(r):sub(1, 330))
end
local function give(id, k)
    for _ = 1, k do w.components.inventory:GiveItem(G.SpawnPrefab(id)) end
end
local function has(id) return (select(2, w.components.inventory:Has(id, 1))) end
local seen = 0
local function watch()
    if not (w and w:IsValid()) then return end
    while seen < #w.aiv.news do
        seen = seen + 1
        out("  NEWS", G.tostring(w.aiv.news[seen]):sub(1, 200))
    end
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
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 70, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("willow")
    w.components.health:SetMinHealth(1)
    G.SpawnPrefab("rock2").Transform:SetPosition(X + 18, 0, Z)
    G.SpawnPrefab("rock1").Transform:SetPosition(X - 50, 0, Z)
    G.SpawnPrefab("froglegs").Transform:SetPosition(X, 0, Z + 6)
    G.SpawnPrefab("cutgrass").Transform:SetPosition(X + 4, 0, Z - 8)
    fire = G.SpawnPrefab("campfire"); fire.Transform:SetPosition(X, 0, Z - 14)
    fire.components.fueled:SetPercent(0.2)
    give("acorn", 2); give("twiggy_nut", 1); give("pumpkin_lantern", 1); give("twigs", 2); give("log", 5); give("berries", 4)
    w.components.hunger:SetPercent(0.2)
    G.TheWorld:DoPeriodicTask(0.25, watch)
    out("staged")
end)
later(7, function()
    call("gather", {what = "flint", why = "t"})
    call("attack", {target = "Frog", why = "t"})
    call("kite", {target = "Frog", why = "t"})
    call("eat", {food = "Roasted Birchnut", why = "t"})
    call("cook", {food = "Twiggy Tree Cone", why = "t"})
    call("equip", {item = "Pumpkin Lantern", why = "t"})
    call("craft", {item = "pickaxe", why = "t"})
    call("craft", {item = "torch", why = "t"})
    call("craft", {item = "spear", why = "t"})
    call("goto", {place = "Boulder with rocks and flint about 18 m N of here", why = "t"})
end)
later(9, function() call("stop", {why = "t"}) call("fuel_fire", {amount = 5, why = "five logs"}) end)
later(24, function()
    out("FED: logs left", has("log"), "fire at", ("%d%%"):format(fire.components.fueled:GetPercent() * 100))
    call("eat", {food = "Berries", why = "four in a row"})
end)
later(36, function()
    out("ATE: berries left", has("berries"), "hunger", ("%d%%"):format(w.components.hunger:GetPercent() * 100))
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 0, dusk = 0, night = 16})
end)
later(39, function() call("go_to", {place = "Gold Vein Boulder", why = "by night, no light"}) end)
later(41, function() call("go_to", {place = "fire", why = "back"}) end)
-- (a torch taken in hand twice: both that did it in the sixth run stood in the dark seconds later, one with no torch)
local function hand(tag)
    local h = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
    out("HAND", tag, G.tostring(h and h.prefab), "burning", G.tostring(h and h.components.burnable and h.components.burnable:IsBurning()),
        "torches", has("torch"), "lit", G.tostring(w.components.aivneeds:OwnLight()))
end
later(44, function() give("torch", 1) call("equip", {item = "Torch", why = "one"}) hand("after the first") end)
later(46, function() call("equip", {item = "Torch", why = "two"}) hand("after the second") end)
later(49, function() hand("3 s on") end)
later(50, function()
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    out("DONE")
end)
