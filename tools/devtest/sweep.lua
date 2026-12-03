-- Dev only: gather "everything" (the user, 2026-11-17: "a function that picks up everything within an area").
-- Things lie and grow within 8 units and beyond 15: only the near ones are taken. SCENE_SRC=sweep sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"
local w, X, Z
local function call(name, args)
    local r = Mind.onCall(w, {id = "s" .. name, name = name, args = args or {}, from = {}, lines = {"scene"}})
    out("CALL", name, "->", G.tostring(r):sub(1, 110))
end
local function pack()
    local t = {}
    for k = 1, w.components.inventory.maxslots do
        local it = w.components.inventory.itemslots[k]
        if it then t[#t + 1] = it.prefab .. " x" .. (it.components.stackable and it.components.stackable:StackSize() or 1) end
    end
    return G.table.concat(t, ", ")
end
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
    local near = {"flint", "flint", "rocks", "twigs", "cutgrass", "log", "goldnugget", "berries", "sapling", "grass", "berrybush"}
    for i, p in G.ipairs(near) do
        local a = i * 0.6
        G.SpawnPrefab(p).Transform:SetPosition(X + G.math.cos(a) * (3 + i % 5), 0, Z + G.math.sin(a) * (3 + i % 5))
    end
    for i, p in G.ipairs({"flint", "log", "sapling"}) do G.SpawnPrefab(p).Transform:SetPosition(X + 16 + i, 0, Z + 14) end
    out("staged: 11 things within 8 units, 3 beyond 20")
end)
later(8, function() call("gather", {what = "everything", within = 9}) end)
for i = 1, 8 do later(8 + i * 4, function()
    out("t+" .. i * 4, "doing", G.tostring(G.require("aivillagers/tasks").doing(w)), "pack:", pack())
end) end
later(42, function()
    local left = 0
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 9, nil, {"INLIMBO", "player", "aivillager"})) do
        if (e.components.inventoryitem and e.components.inventoryitem.canbepickedup) or (e.components.pickable and e.components.pickable:CanBePicked()) then left = left + 1 end
    end
    local far = #G.TheSim:FindEntities(X + 17, 0, Z + 14, 4, {"_inventoryitem"}, {"INLIMBO"})
    out("RESULT left within 9:", left, "far items untouched:", far, "news:", G.tostring(w.aiv.news[#w.aiv.news]))
    local x, _, z = w.Transform:GetWorldPosition()
    G.SpawnPrefab("beefalo").Transform:SetPosition(x + 6, 0, z)
    local sp = G.SpawnPrefab("spider") sp.Transform:SetPosition(x - 7, 0, z) sp.components.health:DoDelta(-40)
    G.TheWorld:PushEvent("proxcomms_said", {player = G.ThePlayer, text = "over here!", x = x + 50, z = z + 50, range = 30, reach = 90})
end)
later(44, function()
    out("STATE", (G.require("aivillagers/sense").state(w):gsub("Pack:.-%. ", "", 1)):sub(1, 1100))
    out("DONE")
end)
