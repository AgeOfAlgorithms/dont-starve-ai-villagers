-- Dev only: night and a fight (SCENE_SRC=night sh tools/devtest/run.sh). Woodie has what a campfire takes, Wolfgang
-- has nothing. Dusk, then night: Woodie should light the camp's fire, both should be in its light and rest. Then two
-- spiders go for a badly hurt Woodie: he should flee, Wolfgang (told) should fight. Then Woodie dies: the village
-- hears of it, a skeleton and his things are left. Then Wolfgang is put out in the dark: Charlie strikes, he should
-- run back to the fire. The scripted model plays both (tools/devtest/fake_llm.py).
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"

local woodie, wolf
local function report(tag)
    for _, w in G.ipairs({woodie, wolf}) do
        if w and w:IsValid() then
            local inv = {}
            for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end
            local camp = Village.camp()
            out(tag, w.aiv.name, "focus", w.aiv.focus, "doing", G.tostring(T.doing(w)), "sg", w.sg.currentstate.name, "hp",
                G.math.floor(w.components.health:GetPercent() * 100), "dark", G.tostring(w.components.aivneeds:InDark()),
                "fromcamp", camp and G.math.floor(G.math.sqrt(w:GetDistanceSqToPoint(camp.x, 0, camp.z))) or "-",
                "pack", G.table.concat(inv, ","), "requests", Mind.requests)
        else
            out(tag, "one is gone")
        end
    end
end
local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text):sub(1, 230)) return ev0(id, text) end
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

local X, Z
later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 2, dusk = 2, night = 12})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.pickable or e.components.workable or e.components.inventoryitem or e.components.combat) then e:Remove() end
    end
    woodie = G.SpawnPrefab("aivillager"); woodie.Transform:SetPosition(X - 5, 0, Z); woodie:SetPerson("woodie")
    wolf = G.SpawnPrefab("aivillager"); wolf.Transform:SetPosition(X + 7, 0, Z); wolf:SetPerson("wolfgang")
    for _, w in G.ipairs({woodie, wolf}) do w.components.aivneeds.hunger = 145 end
    for _ = 1, 6 do woodie.components.inventory:GiveItem(G.SpawnPrefab("log")) end
    for _ = 1, 3 do woodie.components.inventory:GiveItem(G.SpawnPrefab("cutgrass")) end
    woodie.components.inventory:GiveItem(G.SpawnPrefab("axe"))
    wolf.components.inventory:GiveItem(G.SpawnPrefab("axe"))
    G.ThePlayer.Physics:Teleport(X, 0, Z + 8)
    out("staged: Woodie (logs, grass, an axe) and Wolfgang (an axe)")
end)
later(9, function() G.TheWorld:PushEvent("ms_setphase", "dusk") out("dusk") end)
later(14, function() report("dusk+5") out("SHOT dusk") end)
later(24, function() report("dusk+15") G.TheWorld:PushEvent("ms_setphase", "night") out("night") end)
later(32, function() report("night+8") out("STATE Wolfgang", S.state(wolf)) end)
later(42, function() report("night+18") out("SHOT night") end)
later(52, function() report("night+28") end)

-- the fight: Woodie badly hurt, two spiders on him
local sp = {}
later(54, function()
    woodie.components.health:SetPercent(0.3)
    local x, _, z = woodie.Transform:GetWorldPosition()
    for i = 1, 2 do
        sp[i] = G.SpawnPrefab("spider")
        sp[i].Transform:SetPosition(x - 4, 0, z + (i * 2 - 3) * 1.5)
        sp[i].components.combat:SetTarget(woodie)
    end
    out("two spiders are set on Woodie (health 30%)")
end)
later(58, function() report("fight+4") out("STATE Woodie", S.state(woodie)) out("SHOT fight") end)
later(64, function() report("fight+10") out("STATE Wolfgang", S.state(wolf)) end)
later(74, function()
    report("fight+20")
    local alive = 0
    for i = 1, 2 do if sp[i]:IsValid() and not sp[i].components.health:IsDead() then alive = alive + 1 end end
    out("spiders alive", alive)
    for i = 1, 2 do if sp[i]:IsValid() then sp[i]:Remove() end end
end)

-- a death
later(80, function()
    if woodie:IsValid() and not woodie.components.health:IsDead() then
        woodie.components.health:SetInvincible(false)
        woodie.components.health:Kill()
        out("Woodie is killed")
    end
end)
later(86, function()
    local x, _, z = wolf.Transform:GetWorldPosition()
    out("after the death: villagers", #Village.list(), "woodie valid", G.tostring(woodie:IsValid()),
        "skeletons", #G.TheSim:FindEntities(x, 0, z, 60, nil, nil, {"skeleton"}) + (G.c_countprefabs and 0 or 0))
    local n = 0
    for _, e in G.pairs(G.Ents) do if e.prefab == "skeleton" then n = n + 1 end end
    out("skeleton prefabs", n)
    report("death+6")
end)

-- out in the dark
later(92, function()
    T.stop(wolf)
    local x, _, z = wolf.Transform:GetWorldPosition()
    wolf.Transform:SetPosition(x + 34, 0, z)
    out("Wolfgang is put 34 units out in the dark")
end)
later(96, function() report("dark+4") end)
later(104, function() report("dark+12") out("STATE Wolfgang", S.state(wolf)) out("SHOT dark") end)
later(116, function() report("dark+24") end)
later(124, function() report("end") out("DONE") end)
