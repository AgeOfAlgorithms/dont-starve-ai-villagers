-- Dev only: the book's look-ups, the crock pot and the drying rack (the user, 2026-11-17).
-- SCENE_SRC=kitchen sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"
local w, X, Z, pot, rack
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "k" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 1100))
end
local function pack()
    local t = {}
    for k = 1, w.components.inventory.maxslots do
        local it = w.components.inventory.itemslots[k]
        if it then t[#t + 1] = it.prefab .. " x" .. (it.components.stackable and it.components.stackable:StackSize() or 1) end
    end
    return G.table.concat(t, ", ")
end
local function around() return (S.state(w):match("Around you.-%f[%z]") or S.state(w)):sub(1, 330) end
later(2.4, function() D.CL = CL local px, pz = D.ahead(-6, -30) G.ThePlayer.Physics:Teleport(px, 0, pz) end)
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
    pot = G.SpawnPrefab("cookpot"); pot.Transform:SetPosition(X + 6, 0, Z)
    rack = G.SpawnPrefab("meatrack"); rack.Transform:SetPosition(X - 6, 0, Z)
    for _, p in G.ipairs({"meat", "meat", "berries", "berries", "berries", "carrot", "twigs", "smallmeat"}) do
        w.components.inventory:GiveItem(G.SpawnPrefab(p))
    end
    out("staged: Wilson, a crock pot, a drying rack; pack:", pack())
end)
later(8, function()
    call("read_book", {best = "damage"})
    call("read_book", {best = "armour"})
    call("read_book", {best = "uses"})
    call("read_book", {best = "warmth"})
    call("read_book", {best = "sanity"})
    call("read_book", {ingredient = "twigs"})
    call("read_book", {ingredient = "twigs", page = 2})
    call("read_book", {ingredient = "gold nugget"})
    call("read_book", {chapter = "cooking"})
    call("read_book", {chapter = "cooking", page = 2})
    call("read_book", {chapter = "science"})
    out("AROUND", around())
end)
later(9, function()
    call("journal", {write = "Flint lies north of the portal"})
    call("journal", {write = "Willow owes me two logs"})
    call("journal", {})
    call("journal", {erase = "1"})
    call("journal", {})
    call("journal", {erase = "7"})
    out("STATE journal", (S.state(w):match("Your journal[^%c]-%.%s?") or "?"))
end)
later(10, function() call("cook", {using = "crock pot", ingredients = {"meat", "berries", "berries"}}) end)
later(10.5, function() call("cook", {using = "crock pot", ingredients = {"meat", "berries", "berries", "rocks"}}) end)
later(11, function() call("cook", {using = "crock pot", ingredients = {"meat", "berries", "berries", "carrot"}}) end)
later(17, function() out("after the pot: news", G.tostring(w.aiv.news[#w.aiv.news]), "| pack:", pack()) out("AROUND", around()) end)
later(18, function() call("cook", {using = "drying rack", food = "meat"}) end)
later(26, function() out("after the rack: news", G.tostring(w.aiv.news[#w.aiv.news]), "| pack:", pack()) out("AROUND", around()) end)
later(27, function()
    -- (time runs on for the pot and the rack)
    G.pcall(function() pot.components.stewer:LongUpdate(120) end)
    out("rack long update", G.pcall(function() rack.components.dryingrack:LongUpdate(3 * G.TUNING.TOTAL_DAY_TIME) end))
end)
later(28, function() out("AROUND", around()) call("gather", {what = "crock pot"}) end)
later(36, function() out("after taking the dish: news", G.tostring(w.aiv.news[#w.aiv.news]), "| pack:", pack()) call("gather", {what = "drying rack"}) end)
later(44, function() out("after taking the jerky: news", G.tostring(w.aiv.news[#w.aiv.news]), "| pack:", pack()) out("AROUND", around()) out("DONE") end)
