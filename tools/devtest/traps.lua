-- Dev only: traps (the user, 2026-11-18: "add traps"): craft one, set it on a rabbit hole with bait, a rabbit walks
-- in, the catch is taken and is meat, the trap is set again. Also: what the villager is told of its last actions.
-- SCENE_SRC=traps sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, hole
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 170))
end
local function news(tag) out(tag, "news:", G.tostring(w.aiv.news[#w.aiv.news])) end
local function pack()
    local t = {}
    for k = 1, w.components.inventory.maxslots do
        local it = w.components.inventory.itemslots[k]
        if it then t[#t + 1] = it.prefab .. (it.components.stackable and (" x" .. it.components.stackable:StackSize()) or "") end
    end
    return G.table.concat(t, ", ")
end
local function things(tag)
    local st = S.state(w)
    out(tag, ((st:match("Things around you.*") or "(no list)"):gsub("%s+You can craft.*", ""):gsub("%s+Your last actions.*", "")):sub(1, 500))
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
    w.components.health:SetMinHealth(1)
    for _ = 1, 6 do w.components.inventory:GiveItem(G.SpawnPrefab("cutgrass")) end
    for _ = 1, 2 do w.components.inventory:GiveItem(G.SpawnPrefab("twigs")) end
    w.components.inventory:GiveItem(G.SpawnPrefab("carrot"))
    hole = G.SpawnPrefab("rabbithole"); hole.Transform:SetPosition(X + 12, 0, Z)
    out("staged: Wilson with 6 cut grass, 2 twigs, a carrot; a rabbit hole 12 m off")
end)
later(8, function() things("BEFORE") call("set_trap", {why = "meat"}) call("craft", {item = "trap", why = "to catch a rabbit for meat"}) end)
later(13, function() news("crafted") call("set_trap", {bait = "carrot", why = "the rabbit hole east is the surest place"}) end)
later(21, function() news("set") things("TRAP SET") call("gather", {what = "trap", why = "to see if it caught anything"}) end)
later(24, function() news("gather a set trap")
    -- a rabbit walks in
    local trap = G.TheSim:FindEntities(X + 12, 0, Z, 4, nil, {"INLIMBO"})
    for _, e in G.ipairs(trap) do if e.components.trap then
        local r = G.SpawnPrefab("rabbit"); r.Transform:SetPosition(e.Transform:GetWorldPosition())
    end end
end)
later(28, function() things("TRAP SPRUNG") call("gather", {what = "trap", why = "the trap has sprung"}) end)
later(34, function() news("took the catch") out("PACK", pack()) things("AFTER")
    local st = S.state(w)
    out("ACTIONS", ((st:match("Your last actions[^%c]*") or "(no actions line)"):gsub("%s+Lately.*", "")):sub(1, 700))
    call("set_goals", {goals = {{goal = "Meat every day", steps = {"a second trap", "a drying rack"}}, "Find rocks"}})
    st = S.state(w)
    out("GOALS", (st:match("Your goals: [^%c]-%.%s") or st:match("Your goals.*") or "(no goals line)"):sub(1, 300))
    out("PANEL", (Mind.mindText(w):gsub("%c", " / ")):sub(1, 260))
    out("DONE") end)
