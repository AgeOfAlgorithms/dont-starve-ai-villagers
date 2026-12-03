-- Dev only: TRAPS ON RABBIT HOLES (three end to end runs, 2026-11-20: most traps were set in the open, and a trap so
-- set could be neither taken up - "set and has caught nothing yet" - nor set again - "you carry no trap"). Willow with
-- a trap and no rabbit hole near: set_trap, set_trap at=here; a hole appears: set_trap with an empty pack moves the
-- trap onto it. Also: gather Sapling beside an Evergreen Sapling, gather Grass beside a bare tuft with a grown one
-- 55 m off, and the book's chapter 'trapping'. Every call and its answer is printed.
-- SCENE_SRC=trapping sh tools/devtest/run.sh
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
    out("CALL", name, G.tostring(args and (args.what or args.at or args.chapter) or ""), "->", G.tostring(r):sub(1, 520))
end
local seen = 0
local function watch()
    if not (w and w:IsValid()) then return end
    while seen < #w.aiv.news do
        seen = seen + 1
        out("  NEWS", G.tostring(w.aiv.news[seen]):sub(1, 330))
    end
end
local function traps(tag)
    local t = {}
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 60, nil, {"INLIMBO"})) do
        if e.components.trap then
            t[#t + 1] = ("trap %.1f m from the hole, set %s, on a hole %s"):format(hole and G.math.sqrt(e:GetDistanceSqToInst(hole)) or -1,
                G.tostring(e.components.trap.isset), G.tostring(S.onRabbitHole(e)))
        end
    end
    local st = S.state(w)
    out(tag, #t, G.table.concat(t, "; "), "| in pack", (G.select(2, w.components.inventory:Has("trap", 1))))
    for l in st:gmatch("[^\n]+") do
        local _ = l
    end
    for _, k in G.ipairs({"Trap", "Evergreen Sapling"}) do
        local i = st:find(k .. " %d") or st:find(k, 1, true)
        out(tag, "STATE", k, i and (st:sub(G.math.max(1, i - 10), i + 170):gsub("%s+", " ")) or "(not in the state)")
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
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 80, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("willow")
    w.components.health:SetMinHealth(1)
    w.components.inventory:GiveItem(G.SpawnPrefab("trap"))
    G.SpawnPrefab("pinecone_sapling").Transform:SetPosition(X + 6, 0, Z + 4)
    local bare = G.SpawnPrefab("grass"); bare.Transform:SetPosition(X - 6, 0, Z + 3)
    bare.components.pickable:MakeEmpty()
    G.SpawnPrefab("grass").Transform:SetPosition(X - 55, 0, Z)
    G.TheWorld:DoPeriodicTask(0.25, watch)
    out("staged; RULES", #Mind.RULES, "bytes")
    out("RULE", (Mind.RULES:match("%- Words alone[^\n]*") or "(none)"))
    out("RULE", (Mind.RULES:match("%- FOOD%.[^\n]*") or "(none)"))
    call("read_book", {chapter = "trapping"})
    out("BOOK2", G.tostring(Mind.CALLS.read_book(w, {chapter = "trapping", page = 2})))
    out("FARMING", G.tostring(Mind.CALLS.read_book(w, {chapter = "farming"})):sub(1, 520))
end)
later(7, function()
    call("gather", {what = "Sapling", why = "twigs"})
    call("gather", {what = "Grass", why = "the tuft here is bare"})
end)
later(18, function()
    call("stop", {why = "t"})
    call("set_trap", {why = "no hole in sight"})
    call("set_trap", {at = "here", why = "in the open all the same"})
end)
later(24, function()
    traps("OPEN")
    call("gather", {what = "Trap", why = "to move it"})
    call("set_trap", {why = "no trap in the pack, no hole"})
    hole = G.SpawnPrefab("rabbithole"); hole.Transform:SetPosition(X + 14, 0, Z - 5)
end)
later(27, function() call("set_trap", {why = "no trap in the pack, a hole in sight"}) end)
later(48, function()
    traps("MOVED")
    call("gather", {what = "Trap", why = "to see"})
    call("set_trap", {why = "nothing left to set"})
    out("DONE")
end)
