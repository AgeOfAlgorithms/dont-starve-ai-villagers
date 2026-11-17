-- Dev only: two villagers working together (SCENE_SRC=coop sh tools/devtest/run.sh). Woodie has twigs and no flint,
-- Willow has flint, none lies about: Woodie should go to Willow and ask (talk_to, then his line with her name), Willow
-- should hear it and hand one over (give), Woodie should make his axe and chop. Then a spider goes for Willow: Woodie
-- is told and helps. The scripted model plays both (tools/devtest/fake_llm.py). [PCTEST] lines, screenshots.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"

local woodie, willow
local function give(inst, prefab, n)
    for _ = 1, n do inst.components.inventory:GiveItem(G.SpawnPrefab(prefab)) end
end
local function report(tag)
    for _, w in G.ipairs({woodie, willow}) do
        if w and w:IsValid() then
            local inv = {}
            for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end
            local held = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
            out(tag, w.aiv.name, "focus", w.aiv.focus, "doing", G.tostring(T.doing(w)), "sg", w.sg.currentstate.name, "hp",
                G.math.floor(w.components.health:GetPercent() * 100), "hand", G.tostring(held and held.prefab), "pack",
                G.table.concat(inv, ","), "requests", Mind.requests)
        end
    end
    if woodie and willow and woodie:IsValid() and willow:IsValid() then
        out(tag, "apart", G.math.floor(G.math.sqrt(woodie:GetDistanceSqToInst(willow))))
    end
end

local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text)) return ev0(id, text) end
local call0 = Mind.onCall
Mind.onCall = function(inst, call)
    local r = call0(inst, call)
    local args = {}
    for k, v in G.pairs(call.args or {}) do args[#args + 1] = G.tostring(k) .. "=" .. G.tostring(v) end
    out("CALL", inst.aiv.name, call.name, G.table.concat(args, " "), "->", G.tostring(r))
    return r
end
G.TheWorld:ListenForEvent("proxcomms_said", function(_, d)
    if d.agent then out("SAID", G.tostring(d.agent), G.tostring(d.mode), G.tostring(d.text)) end
end)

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
    local x, z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(x, 0, z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    woodie = G.SpawnPrefab("aivillager"); woodie.Transform:SetPosition(x - 9, 0, z); woodie:SetPerson("woodie")
    willow = G.SpawnPrefab("aivillager"); willow.Transform:SetPosition(x + 9, 0, z); willow:SetPerson("willow")
    for _, w in G.ipairs({woodie, willow}) do w.components.aivneeds.hunger = 145 end
    give(woodie, "twigs", 2)
    give(willow, "flint", 3); give(willow, "twigs", 1)
    for _, p in G.ipairs({{-14, 4}, {-13, -5}, {-6, 7}}) do
        local tr = G.SpawnPrefab("evergreen"); tr.Transform:SetPosition(x + p[1], 0, z + p[2])
    end
    for _, p in G.ipairs({{12, 5}, {14, -3}, {6, -6}}) do
        local g = G.SpawnPrefab("grass"); g.Transform:SetPosition(x + p[1], 0, z + p[2])
    end
    G.ThePlayer.Physics:Teleport(x, 0, z + 9)
    out("staged: Woodie (twigs, no flint) and Willow (flint) 18 apart; trees by him, grass by her")
    report("t0")
end)
later(8, function() out("STATE Woodie", S.state(woodie)) end)
for i, t in G.ipairs({12, 18, 24, 30, 38, 46, 56, 66}) do later(t, function() report("run" .. i) end) end
later(16, function() out("SHOT talk1") end)
later(22, function() out("SHOT talk2") end)
later(28, function() out("SHOT give") end)
later(50, function() out("SHOT after") end)

-- a spider goes for Willow: Woodie is told
local spider
later(68, function()
    local x, _, z = willow.Transform:GetWorldPosition()
    spider = G.SpawnPrefab("spider")
    spider.Transform:SetPosition(x + 4, 0, z + 1)
    spider.components.combat:SetTarget(willow)
    out("a spider is set on Willow")
end)
later(73, function() report("spider+5") out("STATE Woodie", S.state(woodie)) out("SHOT help") end)
later(80, function() report("spider+12") end)
later(90, function()
    report("spider+22")
    out("spider", (spider:IsValid() and not spider.components.health:IsDead()) and "alive" or "dead",
        "woodie's target", G.tostring(woodie.components.combat.target))
    if spider:IsValid() then spider:Remove() end
end)
later(98, function() report("end") out("DONE") end)
