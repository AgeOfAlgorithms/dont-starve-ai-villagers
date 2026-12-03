-- Dev only: THINGS LYING AT THE SHORE (made from fireseeds.lua when that did not show it: in the user's picture the
-- seeds lie on the last land before the water). The nearest shore to the player is found, seeds are put on the last
-- land 1.3 m from the water's edge, in three spots, and the villager 12 m inland is told to gather them. With a
-- campfire 6 m inland of the seeds, as in the picture.
-- SCENE_SRC=shoreseeds sh tools/devtest/run.sh
-- (the fire scene's header:) THINGS LYING BY A FIRE (the user, 2026-11-19, a picture of Wolfgang "gathering seeds" beside a campfire:
-- "wolfgang is stuck. it just goes back and forth between fire and picking up seed" - a minute of it in the server's
-- log, one gather call). A campfire at 80% fuel, seeds 1.5, 2.5 and 3.5 m from it, a villager 10 m off told to gather
-- seeds. Traced: every change of task, how far from the fire, and what the seeds are doing (burning, smouldering).
-- What is wanted: the seeds in the pack, or a plain answer why not - and no walking to and fro.
-- SCENE_SRC=fireseeds sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, fire
local seeds = {}
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "s" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, "->", G.tostring(r):sub(1, 160))
end
local function dist() return G.math.sqrt(w:GetDistanceSqToInst(fire)) end
local function seedState()
    local t = {}
    for i, s in G.ipairs(seeds) do
        local b = s:IsValid() and s.components.burnable
        t[i] = (not s:IsValid() and "gone") or (s.components.inventoryitem:IsHeld() and "held")
            or (b and b:IsBurning() and "BURNING") or (b and b:IsSmoldering() and "smouldering") or "lying"
    end
    return G.table.concat(t, ",")
end
local was, steps, turns, lastD, dir = nil, 0, 0, nil, 0
local function watch()
    if not (w and w:IsValid() and fire and fire:IsValid()) then return end
    local label = w.aiv.task and w.aiv.task.label
    local d = dist()
    -- (a turn: it was nearing the fire and now goes from it, or the other way, by more than half a metre)
    if lastD then
        local nd = (d < lastD - 0.5 and -1) or (d > lastD + 0.5 and 1) or 0
        if nd ~= 0 then
            if dir ~= 0 and nd ~= dir then turns = turns + 1 end
            dir, lastD = nd, d
        end
    else lastD = d end
    if label ~= was then
        if label and (label:find("stepping back", 1, true) or label:find("flames", 1, true)) then steps = steps + 1 end
        local ba = w:GetBufferedAction()
        local x, _, z = w.Transform:GetWorldPosition()
        out("  T", ("%s -> %s at %.1f m from the fire, spot %d, body %d, sg %s, action %s, seeds %s, held %d"):format(G.tostring(was), G.tostring(label), d,
            G.math.floor(T.heatAt(w, x, z) + 0.5), G.math.floor(w.components.temperature:GetCurrent() + 0.5), G.tostring(w.sg.currentstate.name),
            G.tostring(ba and ba.action and ba.action.id), seedState(), select(2, w.components.inventory:Has("seeds", 1))))
    end
    was = label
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
    local px, _, pz = G.ThePlayer.Transform:GetWorldPosition()
    local Map = G.TheWorld.Map
    local cx, _, cz = Map:GetTileCenterPoint(px, 0, pz)
    local function land(x, z) return Map:IsPassableAtPoint(x, 0, z, false, true) end
    -- the nearest land tile with water beside it and 5 land tiles behind it
    local best
    for i = -70, 70 do
        for j = -70, 70 do
            local x, z = cx + i * 4, cz + j * 4
            if land(x, z) then
                for _, o in G.ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
                    if not land(x + o[1] * 4, z + o[2] * 4) and not land(x + o[1] * 8, z + o[2] * 8) then
                        local inland = true
                        for k = 1, 5 do if not land(x - o[1] * 4 * k, z - o[2] * 4 * k) then inland = false end end
                        local d = i * i + j * j
                        if inland and (not best or d < best.d) then best = {x = x, z = z, ox = o[1], oz = o[2], d = d} end
                    end
                end
            end
        end
    end
    if not best then out("ERROR no shore within 280 m") out("DONE") return end
    X, Z = best.x - best.ox * 12, best.z - best.oz * 12
    G.ThePlayer.Physics:Teleport(X - best.ox * 14, 0, Z - best.oz * 14)
    for _, e in G.ipairs(G.TheSim:FindEntities(best.x, 0, best.z, 30, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wolfgang")
    w.components.health:SetMinHealth(1)
    fire = G.SpawnPrefab("campfire"); fire.Transform:SetPosition(best.x - best.ox * 6, 0, best.z - best.oz * 6)
    fire.components.fueled:SetPercent(0.5)
    -- seeds on the last land: the tile's middle is 2 m from the water; these lie 1.3, 0.7 and 0.3 m from it
    for i, toEdge in G.ipairs({0.7, 1.3, 1.7}) do
        local sx, sz = best.x + best.ox * toEdge + best.oz * (i - 2) * 3, best.z + best.oz * toEdge + best.ox * (i - 2) * 3
        seeds[i] = G.SpawnPrefab("seeds")
        seeds[i].Transform:SetPosition(sx, 0, sz)
        local wx, _, wz = w.Transform:GetWorldPosition()
        out("seed", i, "land there", G.tostring(land(sx, sz)), "clear line from Wolfgang", G.tostring(G.require("aivillagers/sense").clearLine(w, wx, wz, sx, sz)))
    end
    -- (A JAGGED COAST, made by hand: the game's "is the line clear" says no for any line that ends at a seed - as it
    --  does where the line clips a corner of water - though the ground all the way is land)
    local Sense = G.require("aivillagers/sense")
    local clear0 = Sense.clearLine
    Sense.clearLine = function(inst, ax, az, bx, bz)
        for _, sd in G.ipairs(seeds) do
            if sd:IsValid() and not sd.components.inventoryitem:IsHeld() then
                local sx, _, sz = sd.Transform:GetWorldPosition()
                if (sx - bx) ^ 2 + (sz - bz) ^ 2 < 1 then return false end
            end
        end
        return clear0(inst, ax, az, bx, bz)
    end
    G.TheWorld:DoPeriodicTask(0.2, watch)
    out("staged: Wolfgang 12 m inland of the shore, a campfire 6 m inland; seeds 1.3, 0.7 and 0.3 m from the water")
end)
later(9, function() out("SEEDS:", seedState()) call("gather", {what = "Seeds", why = "food"}) end)
later(40, function() out("SEEDS at 31 s:", seedState(), "held", select(2, w.components.inventory:Has("seeds", 1)), "task", G.tostring(w.aiv.task and w.aiv.task.label)) end)
later(70, function()
    out("RESULT", ("steps back %d, turns to and fro %d, seeds in the pack %d, seeds %s, task %s, told: %s"):format(steps, turns,
        select(2, w.components.inventory:Has("seeds", 1)), seedState(), G.tostring(w.aiv.task and w.aiv.task.label), G.tostring(w.aiv.news[#w.aiv.news]):sub(1, 200)))
    out("DONE")
end)
