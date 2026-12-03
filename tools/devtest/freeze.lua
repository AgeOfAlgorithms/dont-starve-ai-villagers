-- Dev only: the "gathering sapling, standing still" freeze (the user's world, 2026-11-17: "stuck: Willow gathering
-- sapling, action PICK on nil ... pushed again", for minutes). The cause: a task interrupted WHILE WALKING to its
-- target left that action in the locomotor (T.halt in tasks.lua has the story). Here: A, a new task while walking to
-- the old one's target; B, someone speaks to it while it walks. SCENE_SRC=freeze sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 60))
end
local function count(prefab) local has, k = w.components.inventory:Has(prefab, 1) return k or 0 end
local function probe(tag)
    local x, _, z = w.Transform:GetWorldPosition()
    local task = w.aiv.task
    local ba, lba = w.bufferedaction, w.components.locomotor.bufferedaction
    out(tag, "pos", G.string.format("%.1f,%.1f", x - X, z - Z), "sg", w.sg.currentstate.name, "ba", G.tostring(ba and ba.action.id),
        "loco ba", G.tostring(lba and lba.action.id), "dest", G.tostring(w.components.locomotor.dest ~= nil),
        "task", G.tostring(task and task.label), "fails", G.tostring(task and task.fails), "twigs", count("twigs"), "grass", count("cutgrass"))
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
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("willow")
    for i = 1, 4 do
        G.SpawnPrefab("grass").Transform:SetPosition(X - 22, 0, Z - 4 + i * 2)
        G.SpawnPrefab("sapling").Transform:SetPosition(X + 22, 0, Z - 4 + i * 2)
    end
    out("staged: Willow, grass 22 units west, saplings 22 units east")
end)
-- A: a new task while it walks to the old one's target
later(9, function() call("gather", {what = "Grass", amount = 2}) end)
later(10.5, function() probe("A walking to grass") call("gather", {what = "Sapling", amount = 2}) end)
for i = 1, 12 do later(10.5 + i, function() probe("A+" .. i) end) end
-- B: spoken to while it walks
later(24, function() call("gather", {what = "Sapling", amount = 1}) end)
later(25.5, function() probe("B walking to sapling") Mind.listen(w, G.ThePlayer) end)
for i = 1, 9 do later(25.5 + i * 2, function() probe("B+" .. i * 2) end) end
-- C: what the old code did mid-walk (the villager's own action cleared, the locomotor stopped): the stale state itself,
-- which T.step now starts over from
later(45, function() call("gather", {what = "Sapling", amount = 1}) end)
later(46.5, function()
    probe("C walking to sapling")
    w:ClearBufferedAction()
    w.components.locomotor:Stop()
    probe("C old stop (stale: loco ba with no dest)")
end)
for i = 1, 8 do later(46.5 + i, function() probe("C+" .. i) end) end
later(56, function() out("RESULT twigs", count("twigs"), "grass", count("cutgrass"), "(want 4 twigs)") out("DONE") end)
