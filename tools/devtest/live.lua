-- Dev only: three villagers with the REAL model, in the world as it is (SCENE_SRC=live LLM=real sh tools/devtest/run.sh).
-- Woodie, Willow and Ms. Wickerbottom by the portal with nothing; a day of 4.5 min, dusk 1.5, night 2. Nothing
-- is staged or checked: this run is for reading what they choose and say. [PCTEST] ASK / CALL / SAID lines, a report
-- every 30 s, a screenshot a minute.
local G, out, later = ...
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"

local who = {}
local function report(tag)
    for _, w in G.ipairs(who) do
        if w:IsValid() and not w.components.health:IsDead() then
            local inv = {}
            for _, it in G.ipairs(S.inventory(w)) do inv[#inv + 1] = it.name .. "x" .. it.n end
            local held = w.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
            out(tag, w.aiv.name, "focus", w.aiv.focus, "doing", G.tostring(T.doing(w)), "hp",
                G.math.floor(w.components.health:GetPercent() * 100), "hunger", G.math.floor(w.components.aivneeds:HungerPercent() * 100),
                "dark", G.tostring(w.components.aivneeds:InDark()), "hand", G.tostring(held and held.prefab), "pack",
                G.table.concat(inv, ","), "goals", G.table.concat(w.aiv.mem.goals, " | "))
        else
            out(tag, "one is dead or gone")
        end
    end
    out(tag, "tokens in", Mind.tokens.input, "cached", Mind.tokens.cached, "out", Mind.tokens.output, "counted replies", Mind.tokens.replies,
        "finals", G.tostring(G.ProxComms.finals and G.ProxComms.finals()), "api", G.tostring(G.ProxComms.version))
    out(tag, "requests", Mind.requests, "camp", G.tostring(Village.camp()), "status", G.tostring(G.ProxComms.status()))
end
local ev0 = G.ProxComms.event
G.ProxComms.event = function(id, text) out("ASK", G.tostring(id), G.tostring(text):sub(1, 260)) return ev0(id, text) end
local call0 = Mind.onCall
Mind.onCall = function(inst, call)
    local r = call0(inst, call)
    local args = {}
    for k, v in G.pairs(call.args or {}) do args[#args + 1] = G.tostring(k) .. "=" .. G.tostring(G.type(v) == "table" and G.table.concat(v, " | ") or v) end
    out("CALL", inst.aiv.name, call.name, G.table.concat(args, " "), "->", G.tostring(r))
    return r
end
G.TheWorld:ListenForEvent("proxcomms_said", function(_, d)
    if d.agent then out("SAID", G.tostring(d.agent), G.tostring(d.mode), G.tostring(d.text)) end
end)

later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    -- (nearer the game's own autumn day than the first runs' 3-minute day and 4-minute night, which starved them
    --  of daylight: 4.5 minutes of day, 1.5 of dusk, 2 of night)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 9, dusk = 3, night = 4})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    local p = G.TheSim:FindFirstEntityWithTag("multiplayer_portal")
    local pos = p and p:GetPosition() or G.ThePlayer:GetPosition()
    for i, id in G.ipairs({"woodie", "willow", "wickerbottom"}) do
        local w = G.SpawnPrefab("aivillager")
        w.Transform:SetPosition(pos.x + 6 + i * 3, 0, pos.z + 6)
        w:SetPerson(id)
        who[i] = w
        -- (the camera never stays on someone who dies: followcamera crashes on a removed target - seen 2026-11-16)
        w:ListenForEvent("death", function() G.TheCamera:SetTarget(G.ThePlayer) end)
    end
    G.ThePlayer.Physics:Teleport(pos.x + 10, 0, pos.z + 14)
    G.TheCamera:SetTarget(who[1])
    out("live: Woodie, Willow, Wickerbottom by the portal, nothing in their packs")
end)
later(12, function() out("STATE", who[3].aiv.name, S.state(who[3])) end)
for i = 1, 17 do
    later(5 + i * 30, function()
        report("t" .. (i * 30))
        if i % 2 == 0 then
            local w = who[(i / 2) % 3 + 1]
            if w:IsValid() and not w.components.health:IsDead() then G.TheCamera:SetTarget(w) end
            out("SHOT live" .. (i * 30))
        end
        if i % 4 == 0 then for _, w in G.ipairs(who) do if w:IsValid() then out("STATE", w.aiv.name, S.state(w)) end end end
    end)
end
later(520, function()
    G.TheCamera:SetTarget(G.ThePlayer)
    out("DONE")
end)
