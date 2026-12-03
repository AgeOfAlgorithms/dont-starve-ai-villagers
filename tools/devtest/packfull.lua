-- Dev only: a full pack, the suggestion that goes with it, and a worn backpack that holds things (2026-11-19: the
-- user, "when their inventory is full, they should get a suggestion to make a chest or backpack").
--   1. full pack: the Pack line and gather's refusal say it, with a backpack and a chest to consider
--   2. a backpack worn: not full any more; what is gathered goes into it, is listed, can be eaten
--   3. pack and backpack full: only the chest is left to consider; with a chest near, nothing
-- SCENE_SRC=packfull sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z
local n = 0
local function call(who, name, args)
    n = n + 1
    local r = Mind.onCall(who, {id = "p" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", who.aiv.name, name, "->", G.tostring(r):sub(1, 330))
end
local function last(who) return G.tostring(who.aiv.news[#who.aiv.news]):sub(1, 330) end
local function pack() return (S.state(w):match("Pack: [^\n]*") or "(no pack line)"):sub(1, 700) end
local function fill()
    local I = w.components.inventory
    for _ = 1, 40 do
        if S.packFull(w) then return end
        I:GiveItem(G.SpawnPrefab("pickaxe"))
    end
end
local function ground(id, k)
    for i = 1, k do G.SpawnPrefab(id).Transform:SetPosition(X + 2 + i * 0.6, 0, Z + 2) end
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
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 60, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    fill()
    ground("berries", 3)
    out("staged: Wilson, slots", w.components.inventory.maxslots, "full", G.tostring(S.packFull(w)))
end)
later(8, function()
    out("1 FULL", pack())
    call(w, "gather", {what = "berries", amount = 3})
end)
later(12, function()
    out("1 GATHER told:", last(w))
    -- a backpack: one pickaxe out, the backpack in and worn, the pickaxe back
    local I = w.components.inventory
    local one = I.itemslots[1]
    I:RemoveItem(one, true)
    I:GiveItem(G.SpawnPrefab("backpack"))
    call(w, "equip", {item = "backpack"})
    I:GiveItem(one)
    out("2 WORN", "overflow", G.tostring(I:GetOverflowContainer() ~= nil), "pack slots full", G.tostring(I:IsFull()), "full", G.tostring(S.packFull(w)))
    out("2 PACK", pack())
    call(w, "gather", {what = "berries", amount = 3})
end)
later(18, function()
    local over = w.components.inventory:GetOverflowContainer()
    local inBag = 0
    if over then for k = 1, over.numslots do if over.slots[k] then inBag = inBag + 1 end end end
    out("2 GATHER told:", last(w), "- things in the backpack:", inBag)
    out("2 PACK", pack())
    w.components.hunger:SetPercent(0.3)
    call(w, "eat", {food = "berries"})
end)
later(24, function()
    out("2 ATE told:", last(w), "hunger", G.math.floor(w.components.hunger:GetPercent() * 100))
    fill()
    out("3 BOTH FULL", G.tostring(S.packFull(w)), pack())
    G.SpawnPrefab("treasurechest").Transform:SetPosition(X + 4, 0, Z - 3)
    out("3 WITH A CHEST", pack():sub(-160))
    out("DONE")
end)
