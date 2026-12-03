-- Dev only: THE WAY ROUND WATER, in the game (the user, 2026-12-03: "can you confirm that pathing around water works
-- now? ... are they able to recognize when water blocks their path? This is the ultimate goal." and "what failed often
-- in the past is when there's an item across the water, the villagers keep running into the water and getting stuck
-- there"). Around the player, pairs of spots on land are looked for with 12 m of water or more on the straight line
-- between them and a way round on foot (S.walkDist) at least 1.4 times the line; up to three are taken, as unlike one
-- another as there are (the shortest way round, the longest, one far from both). On each, Wolfgang stands on one spot
-- and is given six orders one after another, each from the same start, the goal on the other spot:
--   gather (seeds lie there), go_to (Wendy stands there), chop (a tree there), follow (Wendy), explore (the direction
--   of the other spot), attack (a rabbit that stays).
-- Then, when a spot with NO way on foot was found: gather, go_to, follow and attack there, and following Wendy who is
-- then put across - what it is told, and that it does not stand at the shore.
-- Printed for tools/devtest/waterplot.py: the ground round each pair (MAP), where Wolfgang is every half second (P),
-- and each trial's outcome (TRIAL): done or not, seconds, metres walked, looks in which it stood on water, and
-- "stalled": seconds it had a way to go (over 6 m) and moved less than 1 m in 3 s. A frame of the game is saved
-- during each gather.
-- SCENE_SRC=roundwater RUN_SECONDS=1000 sh tools/devtest/run.sh <out>      (through the turn broker, --minutes 19)
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"
G.ProxComms.event = function() end              -- (no request to a model: every order is the scene's)

local SLOT = 45                                 -- (seconds a trial may take)
local w, helper
local Map = G.TheWorld.Map
local function land(x, z) return Map:IsPassableAtPoint(x, 0, z, false, true) end
local n = 0
local function call(name, args)
    n = n + 1
    args = args or {}
    args.why = args.why or "trial"
    local r = Mind.onCall(w, {id = "r" .. n, name = name, args = args, from = {}, lines = {"scene" .. n}})
    return G.tostring(r)
end
local function has(id) return (G.select(2, w.components.inventory:Has(id, 1))) end
local function distTo(x, z)
    local wx, _, wz = w.Transform:GetWorldPosition()
    return G.math.sqrt((wx - x) ^ 2 + (wz - z) ^ 2)
end
local props = {}
local function prop(prefab, x, z)
    local e = G.SpawnPrefab(prefab)
    e.Transform:SetPosition(x, 0, z)
    props[#props + 1] = e
    return e
end
local function clearProps()
    for _, e in G.ipairs(props) do if e:IsValid() then e:Remove() end end
    props = {}
end
-- (nothing of the world's own near the start: the nearest tree, seed or rabbit is the one across the water)
local function sweep(x, z)
    for _, e in G.ipairs(G.TheSim:FindEntities(x, 0, z, 60, nil, {"player", "INLIMBO", "multiplayer_portal", "aivillager"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable or e.components.health) then e:Remove() end
    end
end
local function reset(c)
    G.pcall(function() Mind.CALLS.stop(w, {}) end)
    G.pcall(function() w.components.combat:SetTarget(nil) end)
    w.aiv.flood = nil
    w.aiv.focus = "calm"                        -- (the fight of the trial before is over: no "you are in danger")
    w.Physics:Teleport(c.ax, 0, c.az)
    for _, id in G.ipairs({"seeds", "log", "pinecone", "goldnugget", "smallmeat", "twigs"}) do
        for _ = 1, 12 do
            local it = w.components.inventory:FindItem(function(i) return i.prefab == id end)
            if not it then break end
            w.components.inventory:RemoveItem(it, true):Remove()
        end
    end
    clearProps()
    helper.Physics:Teleport(c.bx, 0, c.bz)
    G.ThePlayer.Physics:Teleport((c.ax + c.bx) / 2, 0, (c.az + c.bz) / 2)
end

-- the trials: start(c) gives the order (and returns what it was answered), done(c) says whether it is achieved
local TRIALS = {
    {name = "gather", start = function(c) prop("seeds", c.bx + 1.5, c.bz) return call("gather", {what = "Seeds"}) end,
        done = function() return has("seeds") > 0 end},
    {name = "go_to", start = function() return call("go_to", {place = "Wendy"}) end,
        done = function(c) return distTo(c.bx, c.bz) <= 4.5 end},
    {name = "chop", start = function(c)
            local t = prop("evergreen", c.bx + 2, c.bz + 2)
            G.pcall(function() t.components.growable:SetStage(1) end)
            if has("axe") == 0 then w.components.inventory:GiveItem(G.SpawnPrefab("axe")) end
            return call("chop", {trees = 1})
        end,
        done = function() return has("log") > 0 end},
    {name = "follow", start = function() return call("follow", {who = "Wendy"}) end,
        done = function(c) return distTo(c.bx, c.bz) <= 8 end},
    {name = "explore", start = function(c) return call("explore", {direction = S.dir(c.bx - c.ax, c.bz - c.az)}) end,
        done = function() return false end, untilIdle = true},
    {name = "attack", start = function(c)
            local r = prop("rabbit", c.bx - 2, c.bz + 1)
            G.pcall(function() r:StopBrain() end)
            G.pcall(function() r.components.locomotor:Stop() end)
            c.rabbit = r
            return call("attack", {target = "Rabbit"})
        end,
        done = function(c) return not (c.rabbit and c.rabbit:IsValid()) or c.rabbit.components.health:IsDead() end},
}
local NOWAY = {
    {name = "gather", start = function(c) prop("goldnugget", c.bx + 1.5, c.bz) return call("gather", {what = "Gold Nugget"}) end,
        done = function() return has("goldnugget") > 0 end, untilIdle = true},
    {name = "go_to", start = function() return call("go_to", {place = "Wendy"}) end,
        done = function(c) return distTo(c.bx, c.bz) <= 4.5 end, untilIdle = true},
    {name = "follow", start = function() return call("follow", {who = "Wendy"}) end,
        done = function(c) return distTo(c.bx, c.bz) <= 8 end, slot = 20},
    {name = "attack", start = function(c)
            local r = prop("rabbit", c.bx - 2, c.bz + 1)
            G.pcall(function() r:StopBrain() end)
            return call("attack", {target = "Rabbit"})
        end,
        done = function() return false end, slot = 15},
    -- (it follows Wendy on its own side; 3 s later she is across the water)
    {name = "follow_then_cut", start = function(c)
            helper.Physics:Teleport(c.ax + 3, 0, c.az)
            local r = call("follow", {who = "Wendy"})
            G.TheWorld:DoTaskInTime(3, function() helper.Physics:Teleport(c.bx, 0, c.bz) end)
            return r
        end,
        done = function() return false end, slot = 25},
}

local plan, at = {}, 0
local cur                       -- the running trial
local function dumpMap(tag, c)
    local mx, _, mz = Map:GetTileCenterPoint((c.ax + c.bx) / 2, 0, (c.az + c.bz) / 2)
    out("MAP", tag, mx, mz, c.ax, c.az, c.bx, c.bz, ("%.0f %.0f %d"):format(c.straight or 0, c.foot or 0, c.water or 0))
    for j = -30, 30 do
        local row = {}
        for i = -30, 30 do row[#row + 1] = land(mx + i * 4, mz + j * 4) and "#" or "." end
        out("ROW", tag, j, G.table.concat(row))
    end
end
local function begin()
    at = at + 1
    local p = plan[at]
    if not p then out("DONE") return end
    if p.c.ring then
        p.c.ring = nil
        local n = 0
        for di = -3, 3 do
            for dj = -3, 3 do
                if G.math.max(G.math.abs(di), G.math.abs(dj)) >= 2 then
                    local tx, ty = Map:GetTileCoordsAtPoint(p.c.bx + di * 4, 0, p.c.bz + dj * 4)
                    Map:SetTile(tx, ty, G.WORLD_TILES.OCEAN_COASTAL)
                    n = n + 1
                end
            end
        end
        out("ISLET made:", n, "tiles of sea round a spot", ("%.0f m from the start; land there %s, sea beside it %s"):format(
            G.math.sqrt((p.c.bx - p.c.ax) ^ 2 + (p.c.bz - p.c.az) ^ 2), G.tostring(land(p.c.bx, p.c.bz)), G.tostring(not land(p.c.bx + 8, p.c.bz))))
    end
    reset(p.c)
    if p.first then dumpMap(p.tag, p.c) end
    G.TheWorld:DoTaskInTime(1.5, function()
        local wx, _, wz = w.Transform:GetWorldPosition()
        local seen = S.state(w)
        p.news0 = #w.aiv.news                       -- (told: only what it was told in this trial)
        w.aiv.focus, w.aiv.hitT = "calm", nil       -- (the trial before may have been a fight: no "you are in danger")
        local answer = p.t.start(p.c)
        cur = {p = p, t0 = G.GetTime(), walked = 0, wet = 0, looks = 0, stalled = 0, lx = wx, lz = wz, hist = {}, answer = answer, news0 = p.news0}
        out("START", p.tag, p.t.name, "answered:", answer:sub(1, 230))
        if p.first then
            local i = seen:find("Coast:", 1, true)
            out("COAST", p.tag, i and (seen:sub(i, i + 420):gsub("%s+", " ")) or "(no coast in the status)")
        end
        if p.t.name == "gather" then
            G.TheCamera:SetTarget(w)
            G.TheCamera:SetDistance(48)
            G.TheWorld:DoTaskInTime(p.noway and 2 or 4, function() out("SHOT " .. p.tag .. "_gather") end)
        end
    end)
end
local function tick()
    local c = cur
    if not c then return end
    local p = c.p
    local t = G.GetTime() - c.t0
    local x, _, z = w.Transform:GetWorldPosition()
    c.walked = c.walked + G.math.sqrt((x - c.lx) ^ 2 + (z - c.lz) ^ 2)
    c.lx, c.lz = x, z
    c.looks = c.looks + 1
    if not land(x, z) then c.wet = c.wet + 1 end
    out("P", p.tag, p.t.name, ("%.1f %.1f %.1f"):format(t, x, z))
    -- (stalled: a way to go, and less than a metre made in the last 3 s)
    c.hist[#c.hist + 1] = {x = x, z = z}
    local far = distTo(p.c.bx, p.c.bz) > 6
    local busy = w.aiv.task ~= nil or w.components.follower:GetLeader() ~= nil or w.components.combat.target ~= nil
    if #c.hist > 6 and far and busy then
        local h = c.hist[#c.hist - 6]
        if (h.x - x) ^ 2 + (h.z - z) ^ 2 < 1 then c.stalled = c.stalled + 0.5 end
    end
    local ok = p.t.done(p.c)
    local idle = p.t.untilIdle and t > 3 and w.aiv.task == nil
    if ok or idle or t >= (p.t.slot or SLOT) then
        cur = nil
        out("TRIAL", p.tag, p.t.name, ok and "DONE" or (p.noway and "not done (no way)" or (p.t.name == "explore" and "ended" or "NOT DONE")),
            ("%.1f s, walked %.0f m, on water %d of %d looks, stalled %.1f s, %.0f m from the goal, on land %s; told: %s"):format(t, c.walked, c.wet, c.looks,
                c.stalled, distTo(p.c.bx, p.c.bz), G.tostring(land(x, z)), (#w.aiv.news > (c.news0 or 0)) and G.tostring(w.aiv.news[#w.aiv.news]):sub(1, 200) or "nothing"))
        G.TheWorld:DoTaskInTime(1, begin)
    end
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.pcall(function() G.ThePlayer.components.hunger:Pause() end)
    G.ThePlayer:Hide()
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    local px, _, pz = G.ThePlayer.Transform:GetWorldPosition()
    local cx, _, cz = Map:GetTileCenterPoint(px, 0, pz)
    local function solid(x, z) return land(x, z) and land(x + 4, z) and land(x - 4, z) and land(x, z + 4) and land(x, z - 4) end
    local cands = {}
    for i = -70, 70 do
        for j = -70, 70 do
            local x, z = cx + i * 4, cz + j * 4
            if solid(x, z) then
                for _, o in G.ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}}) do
                    for k = 6, 9 do             -- (24 to 36 m, or 34 on a diagonal: kept well within what it sees, 40 m)
                        local bx, bz = x + o[1] * 4 * k, z + o[2] * 4 * k
                        if solid(bx, bz) and (o[1] == 0 or o[2] == 0 or k <= 6) then
                            local water = 0
                            for m = 1, k - 1 do if not land(x + o[1] * 4 * m, z + o[2] * 4 * m) then water = water + 1 end end
                            if water >= 3 then cands[#cands + 1] = {ax = x, az = z, bx = bx, bz = bz, d = i * i + j * j, water = water * 4} end
                        end
                    end
                end
            end
        end
    end
    G.table.sort(cands, function(a, b) return a.d < b.d end)
    w = G.SpawnPrefab("aivillager"); w:SetPerson("wolfgang")
    w.components.health:SetMinHealth(1)
    w.components.hunger:SetPercent(1)
    w.components.hunger:Pause()
    helper = G.SpawnPrefab("aivillager"); helper:SetPerson("wendy")
    helper.components.health:SetMinHealth(1)
    G.pcall(function() helper:StopBrain() end)
    -- (one pair for each stretch of 12 m of shore, the nearest first; up to 700 are asked of the way-finder)
    local tried, seen, nils, near, picks, island = 0, {}, 0, 0, {}, nil
    local mains = {}
    for _, c in G.ipairs(cands) do
        local key = G.math.floor(c.ax / 12) * 4096 + G.math.floor(c.az / 12)
        if not seen[key] then
            seen[key] = true
            tried = tried + 1
            w.Transform:SetPosition(c.ax, 0, c.az)
            w.aiv.flood = nil
            c.straight = G.math.sqrt((c.bx - c.ax) ^ 2 + (c.bz - c.az) ^ 2)
            local d, clear = S.walkDist(w, c.bx, c.bz)
            if d == nil then
                nils = nils + 1
                -- (truly no way, not only none within the way-finder's 120 m: the two spots are on different
                --  land. In the suite of 2026-12-03 the "no way" spot had a way of 245 m round a long channel,
                --  found from one tile further on and walked: right, and not what this part is for. All the land
                --  that can be walked to from this spot is flooded once, over the whole map)
                if not island then
                    local key = function(x, z) return G.math.floor(x / 4 + 0.5) * 8192 + G.math.floor(z / 4 + 0.5) end
                    for _, m in G.ipairs(mains) do if m.set[key(c.ax, c.az)] then c.main, c.tiles = m.set, m.n end end
                    if not c.main then
                        local reached, queue, head = {[key(c.ax, c.az)] = true}, {{c.ax, c.az}}, 1
                        while queue[head] and head < 200000 do
                            local qx, qz = queue[head][1], queue[head][2]
                            head = head + 1
                            for _, o in G.ipairs({{4, 0}, {-4, 0}, {0, 4}, {0, -4}}) do
                                local nx, nz = qx + o[1], qz + o[2]
                                local k = key(nx, nz)
                                if not reached[k] and land(nx, nz) then reached[k] = true queue[#queue + 1] = {nx, nz} end
                            end
                        end
                        c.main, c.tiles = reached, #queue
                        mains[#mains + 1] = {set = reached, n = #queue}
                    end
                    if not c.main[key(c.bx, c.bz)] then island = c end
                end
            elseif not clear and d < c.straight * 1.4 then near = near + 1
            elseif not clear and d <= 115 then c.foot = d; picks[#picks + 1] = c end
            if tried >= 700 then break end
        end
    end
    out("pairs with water between:", #cands, "asked:", tried, "| a way round 1.4 times the line or more:", #picks, "| hardly longer than the line:", near,
        "| no way on foot:", nils)
    -- three as unlike as there are: the shortest way round (by its ratio), the longest, and the one farthest from both
    local chosen = {}
    if #picks > 0 then
        G.table.sort(picks, function(a, b) return a.foot / a.straight < b.foot / b.straight end)
        chosen[1] = picks[1]
        if #picks > 1 then chosen[2] = picks[#picks] end
        local best, bd
        for _, c in G.ipairs(picks) do
            local dmin = 1e9
            for _, o in G.ipairs(chosen) do dmin = G.math.min(dmin, (c.ax - o.ax) ^ 2 + (c.az - o.az) ^ 2) end
            if dmin > 60 * 60 and (not bd or dmin > bd) then best, bd = c, dmin end
        end
        if best then chosen[3] = best end
    end
    for k, c in G.ipairs(chosen) do
        sweep(c.ax, c.az); sweep(c.bx, c.bz)
        for ti, t in G.ipairs(TRIALS) do plan[#plan + 1] = {tag = "pair" .. k, c = c, t = t, first = ti == 1} end
    end
    -- (these worlds are one land: where no other land is near, an islet is MADE - a ring of sea two tiles wide round
    --  a spot of 3 x 3 tiles of land, 28 m or so from a start on open ground. Four suites of 2026-12-03 found none)
    if not island and chosen[1] then
        local a = chosen[1]
        local best
        for i = -12, 12 do
            for j = -12, 12 do
                local x, z = a.ax + i * 4, a.az + j * 4
                local d = G.math.sqrt((i * 4) ^ 2 + (j * 4) ^ 2)
                if d >= 24 and d <= 34 and not best then
                    local open = true
                    for di = -4, 4 do for dj = -4, 4 do if not land(x + di * 4, z + dj * 4) then open = false end end end
                    -- (and open ground all the way from the start: the only water between them is the ring)
                    for m = 1, 10 do if not land(a.ax + (x - a.ax) * m / 10, a.az + (z - a.az) * m / 10) then open = false end end
                    if open then best = {x = x, z = z} end
                end
            end
        end
        if best then
            -- (the sea is put there when its trials begin: the pairs before it are walked on the world as it is)
            island = {ax = a.ax, az = a.az, bx = best.x, bz = best.z, water = 8, tiles = 9, made = true, ring = true}
        end
    end
    if island then
        island.straight = G.math.sqrt((island.bx - island.ax) ^ 2 + (island.bz - island.az) ^ 2)
        sweep(island.ax, island.az); sweep(island.bx, island.bz)
        for ti, t in G.ipairs(NOWAY) do plan[#plan + 1] = {tag = "noway", c = island, t = t, first = ti == 1, noway = true} end
    end
    out("PLAN", #chosen, "pairs with a way round,", island and (island.made and "one spot with no way: an islet made for it" or ("one spot with no way: other land (the start's own land is " .. island.tiles .. " tiles, the far spot not on it)")) or "no other land found near",
        "-", #plan, "trials")
    if #plan == 0 then out("ERROR nothing to try near here") out("DONE") return end
    G.TheWorld:DoPeriodicTask(0.5, tick)
    begin()
end)
