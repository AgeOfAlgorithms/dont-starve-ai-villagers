-- Dev only: a probe for "gathering carrot, standing still" (the user saw it in live run 6, at night, a torch in hand,
-- right after a go_to). SCENE_SRC=carrot sh tools/devtest/run.sh. No model decides (pace quiet): the scene calls.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 60))
end
local function probe(tag)
    local x, _, z = w.Transform:GetWorldPosition()
    local task = w.aiv.task
    local ba = w.bufferedaction
    local lba = w.components.locomotor.bufferedaction
    out(tag, "pos", G.string.format("%.1f,%.1f", x - X, z - Z), "sg", w.sg.currentstate.name, "moving", G.tostring(w.sg:HasStateTag("moving")),
        "wants", G.tostring(w.components.locomotor:WantsToMoveForward()), "ba", G.tostring(ba and ba.action.id), "loco ba", G.tostring(lba and lba.action.id),
        "task", G.tostring(task and task.kind), "n", G.tostring(task and task.n), "fails", G.tostring(task and task.fails),
        "target", G.tostring(task and task.target and task.target.prefab), "hold", G.tostring(w.aiv.holdUntil), "focus", w.aiv.focus,
        "carrots", G.tostring(w.components.inventory:Has("carrot", 1) and G.select(2, w.components.inventory:Has("carrot", 1))))
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 1, dusk = 1, night = 14})
    G.TheWorld:PushEvent("ms_setphase", "night")
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wickerbottom")
    local torch = G.SpawnPrefab("torch")
    w.components.inventory:GiveItem(torch)
    w.components.inventory:Equip(torch)
    for i, p in G.ipairs({{-9, 1}, {-10, -2}, {-8, 3}, {9, 2}, {10, -1}}) do
        local c = G.SpawnPrefab("carrot_planted"); c.Transform:SetPosition(X + p[1], 0, Z + p[2])
    end
    out("staged: Wickerbottom at night, a torch in hand, carrots 9 units west and east")
end)
-- A: from standing
later(9, function() call("gather", {what = "Carrot", amount = 2}) end)
for i = 1, 9 do later(9 + i, function() probe("A+" .. i) end) end
-- B: right after a go_to (walking when the call comes), as in the run
later(20, function() call("explore", {direction = "E"}) end)
later(22, function() probe("B walking") call("gather", {what = "Carrot", amount = 3}) end)
for i = 1, 14 do later(22 + i, function() probe("B+" .. i) end) end
later(38, function() out("DONE") end)
