-- Dev only: FOOD ACROSS THE WATER, with the REAL model (the user, 2026-12-03: "what failed often in the past is when
-- there's an item across the water, the villagers keep running into the water and getting stuck there"; Ami: "at least
-- one run where villagers choose for themselves with the real model"). Three hungry villagers on one side of water;
-- their side is bare for 45 m; on the other side, in sight (24 to 36 m off in a straight line, 55 to 110 m on foot
-- round the water): berry bushes with berries, carrots, flint, saplings and grass. Nothing is ordered: what they
-- call, what they are answered, where each is every second (P, for tools/devtest/waterplot.py), every stretch of 4 s
-- one stood within 6 m of water with a task in hand and did not move (STALL), and at the end who got across and what
-- they took.
-- SCENE=waterlive RUN_SECONDS=540 MINUTES=12 sh tools/devtest/liverun.sh <out>
local G, out, later = ...
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").count = 0
G.require("aivillagers/config").respawn_days = 0

local who, pick = {}, nil
local Map = G.TheWorld.Map
local function land(x, z) return Map:IsPassableAtPoint(x, 0, z, false, true) end
local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text):sub(1, 200)) return ev0(id, text) end
local call0 = Mind.onCall
Mind.onCall = function(inst, call)
    local r = call0(inst, call)
    local args = {}
    for k, v in G.pairs(call.args or {}) do
        if G.type(v) ~= "table" then args[#args + 1] = G.tostring(k) .. "=" .. G.tostring(v):sub(1, 90) end
    end
    out("CALL", inst.aiv.name, call.name, G.table.concat(args, " "), "->", G.tostring(r):sub(1, 260))
    return r
end
G.TheWorld:ListenForEvent("proxcomms_said", function(_, d)
    if d.agent then out("SAID", G.tostring(d.agent), G.tostring(d.text)) end
end)

local goods = {}                    -- what was put across the water
local track = {}                    -- by villager: hist, nearest it came to the far spot, stalls
local t0
local function nearWater(x, z)
    for a = 0, 7 do
        local ux, uz = G.math.cos(a * G.math.pi / 4), G.math.sin(a * G.math.pi / 4)
        if not land(x + ux * 6, z + uz * 6) or not land(x + ux * 3, z + uz * 3) then return true end
    end
    return false
end
local function tick()
    if not t0 then return end
    local t = G.GetTime() - t0
    for _, w in G.ipairs(who) do
        if w:IsValid() and not w.components.health:IsDead() then
            local x, _, z = w.Transform:GetWorldPosition()
            local k = track[w]
            out("P", "live", w.aiv.name, ("%.0f %.1f %.1f"):format(t, x, z))
            if not land(x, z) then k.wet = k.wet + 1 end
            k.looks = k.looks + 1
            k.best = G.math.min(k.best, G.math.sqrt((x - pick.bx) ^ 2 + (z - pick.bz) ^ 2))
            k.hist[#k.hist + 1] = {x = x, z = z}
            local label = w.aiv.task and w.aiv.task.label
            local moving = label and not (label:find("rest") or label:find("wait") or label:find("cook") or label:find("talk") or label:find("craft"))
            local h = k.hist[#k.hist - 4]
            if h and moving and (h.x - x) ^ 2 + (h.z - z) ^ 2 < 1 and nearWater(x, z) and not w.sg:HasStateTag("working") and not w.sg:HasStateTag("doing") then
                k.stall = k.stall + 1
                if k.stall % 4 == 1 then out("STALL", w.aiv.name, ("%.0f s: at the shore %.0f m from the far spot, doing %s, sg %s"):format(t, k.best, label, w.sg.currentstate.name)) end
            end
        end
    end
end

later(2.4, function()
    local D = G.require "proxcomms/dummies"
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.pcall(function() G.ThePlayer.components.hunger:Pause() end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    local px, _, pz = G.ThePlayer.Transform:GetWorldPosition()
    local cx, _, cz = Map:GetTileCenterPoint(px, 0, pz)
    local function solid(x, z) return land(x, z) and land(x + 4, z) and land(x - 4, z) and land(x, z + 4) and land(x, z - 4) end
    local cands = {}
    for i = -70, 70 do
        for j = -70, 70 do
            local x, z = cx + i * 4, cz + j * 4
            if solid(x, z) then
                for _, o in G.ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
                    for k = 6, 9 do
                        local bx, bz = x + o[1] * 4 * k, z + o[2] * 4 * k
                        if solid(bx, bz) then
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
    local probe = G.SpawnPrefab("aivillager"); probe:SetPerson("wes")
    local tried, seen = 0, {}
    for _, c in G.ipairs(cands) do
        local key = G.math.floor(c.ax / 12) * 4096 + G.math.floor(c.az / 12)
        if not seen[key] and not pick then
            seen[key] = true
            tried = tried + 1
            probe.Transform:SetPosition(c.ax, 0, c.az)
            probe.aiv.flood = nil
            c.straight = G.math.sqrt((c.bx - c.ax) ^ 2 + (c.bz - c.az) ^ 2)
            local d, clear = S.walkDist(probe, c.bx, c.bz)
            if d and not clear and d >= 55 and d <= 110 then c.foot = d; pick = c end
            if tried >= 700 then break end
        end
    end
    probe:Remove()
    if not pick then out("ERROR no spot with food across water and a way round of 55 to 110 m near here") out("DONE") return end
    local c = pick
    for _, at in G.ipairs({{c.ax, c.az}, {c.bx, c.bz}}) do
        for _, e in G.ipairs(G.TheSim:FindEntities(at[1], 0, at[2], 45, nil, {"player", "INLIMBO", "multiplayer_portal", "aivillager"})) do
            if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable or e.components.health) then e:Remove() end
        end
    end
    -- the far side's goods, on land within 9 m of the far spot
    local function put(prefab, k)
        for _ = 1, 40 do
            local x, z = c.bx + (G.math.random() * 2 - 1) * 9, c.bz + (G.math.random() * 2 - 1) * 9
            if land(x, z) and land(x + 2, z) and land(x - 2, z) and land(x, z + 2) and land(x, z - 2)
                and (x - c.bx) ^ 2 + (z - c.bz) ^ 2 <= (c.straight - 6) ^ 2 then
                local e = G.SpawnPrefab(prefab)
                e.Transform:SetPosition(x, 0, z)
                goods[#goods + 1] = {e = e, prefab = prefab, k = k}
                return
            end
        end
    end
    for k = 1, 6 do put("berrybush", k) end
    for k = 1, 4 do put("carrot_planted", k) end
    for k = 1, 4 do put("flint", k) end
    for k = 1, 4 do put("sapling", k) end
    for k = 1, 4 do put("grass", k) end
    -- (the frame of the picture: 61 tiles round the middle, as roundwater.lua prints it)
    local mx, _, mz = Map:GetTileCenterPoint((c.ax + c.bx) / 2, 0, (c.az + c.bz) / 2)
    out("MAP", "live", mx, mz, c.ax, c.az, c.bx, c.bz, ("%.0f %.0f %d"):format(c.straight, c.foot, c.water))
    for j = -30, 30 do
        local row = {}
        for i = -30, 30 do row[#row + 1] = land(mx + i * 4, mz + j * 4) and "#" or "." end
        out("ROW", "live", j, G.table.concat(row))
    end
    for i, id in G.ipairs({"wilson", "willow", "wendy"}) do
        local w = G.SpawnPrefab("aivillager")
        w.Transform:SetPosition(c.ax + (i - 2) * 2.5, 0, c.az)
        w:SetPerson(id)
        w.components.hunger:SetPercent(0.35)
        who[i] = w
        track[w] = {hist = {}, best = 1e9, stall = 0, wet = 0, looks = 0}
        w:ListenForEvent("death", function() G.TheCamera:SetTarget(G.ThePlayer) end)
    end
    -- (the test's player in the middle, unseen: the things across are awake and lit)
    G.ThePlayer.Physics:Teleport((c.ax + c.bx) / 2, 0, (c.az + c.bz) / 2)
    G.ThePlayer:Hide()
    G.TheCamera:SetTarget(who[1])
    G.TheCamera:SetDistance(50)
    out("staged:", ("the far spot %.0f m off in a straight line with %d m of water on it, %.0f m on foot; %d things put there"):format(c.straight, c.water, c.foot, #goods))
    t0 = G.GetTime()
    G.TheWorld:DoPeriodicTask(1, tick)
end)
later(12, function()
    if not pick then return end
    local st = S.state(who[1])
    for _, k in G.ipairs({"Berry Bush", "Carrot", "Flint", "Coast:"}) do
        local i = st:find(k, 1, true)
        out("STATE", who[1].aiv.name, k, i and (st:sub(G.math.max(1, i - 10), i + 240):gsub("%s+", " ")) or "(not in the status)")
    end
end)
for i = 1, 6 do later(5 + i * 60, function() if pick then out("SHOT live" .. (i * 60)) end end) end
later(400, function()
    if not pick then return end
    local left = {}
    for _, g in G.ipairs(goods) do
        local e = g.e
        local gone = not e:IsValid() or (e.components.inventoryitem and e.components.inventoryitem:IsHeld())
            or (e.components.pickable and not e.components.pickable:CanBePicked())
        left[g.prefab] = left[g.prefab] or {0, 0}
        left[g.prefab][1] = left[g.prefab][1] + (gone and 1 or 0)
        left[g.prefab][2] = left[g.prefab][2] + 1
    end
    local t = {}
    for p, v in G.pairs(left) do t[#t + 1] = ("%s %d of %d"):format(p, v[1], v[2]) end
    out("TAKEN from across the water:", G.table.concat(t, ", "))
    for _, w in G.ipairs(who) do
        local k = track[w]
        local inv = {}
        if w:IsValid() then for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end end
        out("TRIAL", "live", w.aiv.name, k.best <= 12 and "DONE" or "NOT DONE",
            ("%d s, nearest to the far spot %.0f m, on water %d of %d looks, stalled at the shore %d s, pack: %s"):format(k.looks, k.best, k.wet, k.looks, k.stall,
                G.table.concat(inv, ",")))
    end
    out("tokens in", Mind.tokens.input, "cached", Mind.tokens.cached, "out", Mind.tokens.output, "requests", Mind.requests)
    G.TheCamera:SetTarget(G.ThePlayer)
    out("DONE")
end)
