-- Dev only: the AI Villagers in a real world, through Proximity Comms' dev harness (tools/devtest/run.sh here). One
-- villager (Woodie) on staged ground - twigs, flint, trees, a berry bush - with the scripted model
-- (tools/devtest/fake_llm.py): it should gather, craft an axe, chop, build the camp's fire; then a spider comes
-- (its focus narrows, it fights); then the AI "goes away" (it stands still, the reason over its head). Logged as
-- [PCTEST] lines; screenshots on the way.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"

local w
local function put(prefab, dx, dz, n)
    local x, _, z = w.Transform:GetWorldPosition()
    local e = G.SpawnPrefab(prefab)
    e.Transform:SetPosition(x + dx, 0, z + dz)
    if n and e.components.stackable then e.components.stackable:SetStackSize(n) end
    return e
end

local function report(tag)
    if not (w and w:IsValid()) then out(tag, "the villager is gone") return end
    local v = w.aiv
    local inv = {}
    for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end
    local held = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
    out(tag, "focus", v.focus, "doing", G.tostring(T.doing(w)), "sg", w.sg.currentstate.name, "hp",
        G.math.floor(w.components.health:GetPercent() * 100), "hunger", G.math.floor(w.components.aivneeds:HungerPercent() * 100),
        "hand", G.tostring(held and held.prefab), "pack", G.table.concat(inv, ","), "tag", (w.aivtag:value():gsub("\n", " / ")),
        "requests", Mind.requests, "camp", G.tostring(Village.camp()))
end

-- (what it is asked and what it calls: logged)
local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text)) return ev0(id, text) end
local call0 = Mind.onCall
Mind.onCall = function(inst, call)
    local r = call0(inst, call)
    local args = {}
    for k, v in G.pairs(call.args or {}) do args[#args + 1] = G.tostring(k) .. "=" .. G.tostring(G.type(v) == "table" and G.table.concat(v, "|") or v) end
    out("CALL", inst.aiv.name, call.name, G.table.concat(args, " "), "->", G.tostring(r))
    return r
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)

later(4.5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    local names = {}
    for _, v in G.ipairs(Village.list()) do names[#names + 1] = v.aiv.name end
    out("villagers: at the start", #names, G.table.concat(names, ","), "problem", G.tostring(Mind.problem()))
    out("SHOT start")
end)

later(6, function()
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    local x, z = D.ahead(0, 4)
    -- (clear ground: nothing of the world's in the way of the staged things)
    for _, e in G.ipairs(G.TheSim:FindEntities(x, 0, z, 30, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager")
    w.Transform:SetPosition(x, 0, z)
    w:SetPerson("woodie")
    put("twigs", 3, 1, 2); put("flint", -3, 2, 1); put("cutgrass", 2, -3, 3)
    put("evergreen", 7, 3); put("evergreen", 8, -2); put("evergreen", -7, -4)
    put("berrybush", -5, 5)
    put("berries", 1, 3, 3)
    w.components.aivneeds.hunger = 140
    G.TheCamera:SetTarget(w)
    out("staged: Woodie with twigs, flint, grass, trees, berries around")
    report("t0")
end)

later(9, function() out("STATE", S.state(w)) out("PERSONA", #Mind.persona(w), "bytes") end)
for i, t in G.ipairs({12, 20, 28, 36, 46, 56, 66, 76}) do
    later(t, function() report("run" .. i) end)
end
later(14, function() out("SHOT gather") end)
later(30, function() out("SHOT work1") end)
later(50, function() out("SHOT work2") end)
later(70, function() out("SHOT work3") end)
later(77, function() out("STATE calm", S.state(w)) end)

-- a spider comes: the focus narrows, it is asked "fight or flee", it fights
local spider
later(78, function()
    local x, _, z = w.Transform:GetWorldPosition()
    spider = G.SpawnPrefab("spider")
    spider.Transform:SetPosition(x + 5, 0, z + 1)
    spider.components.combat:SetTarget(w)
    out("a spider is set on it")
end)
later(81, function() report("spider+3") out("STATE danger", S.state(w)) out("SHOT fight") end)
later(86, function() report("spider+8") end)
later(92, function()
    report("spider+14")
    out("spider", (spider:IsValid() and not spider.components.health:IsDead()) and "alive" or "dead")
    if spider:IsValid() then spider:Remove() end
end)
later(100, function() report("after the fight") out("STATE after", S.state(w)) end)

-- the player talks to it
later(101, function()
    local x, _, z = w.Transform:GetWorldPosition()
    G.ThePlayer.Physics:Teleport(x + 4, 0, z + 2)
end)
later(102, function() CL.say("Woodie, follow me please", "s") end)
later(108, function() report("asked to follow") out("leader", G.tostring(w.components.follower:GetLeader())) out("SHOT follow") end)

-- the AI goes away: frozen, the reason over its head; and comes back
local status0
later(110, function()
    status0 = G.ProxComms.status
    G.ProxComms.status = function() return "off" end
end)
later(113, function() report("no AI") out("SHOT frozen") end)
later(114, function() G.ProxComms.status = function() return "budget" end end)
later(117, function() report("budget") end)
later(118, function() G.ProxComms.status = status0 end)
later(126, function()
    report("AI back")
    G.TheCamera:SetTarget(G.ThePlayer)
    out("DONE")
end)
