-- Dev only: a change of status is told when it happens (the user, 2026-11-18: "status changes like freezing, wet,
-- sunburn"): wet / soaked / dry again, cold / freezing / warm again, hot / overheating, sanity low, badly hurt - and
-- the wetness in the state. SCENE_SRC=status sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w
local function news(tag)
    local v = w.aiv
    out(tag, "urgent", G.tostring(v.urgent), "news:", G.table.concat(v.news, " | "))
    v.news, v.urgent = {}, false
end
local function you()
    local st = S.state(w)
    out("STATE", (st:match("You: [^%c]-%.%s") or st:sub(1, 200)))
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
    local X, Z = D.ahead(0, 6)
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    w.components.health:SetMinHealth(1)
    out("staged: Wilson; moisture component", G.tostring(w.components.moisture ~= nil))
end)
later(8, function() news("at rest") you() end)
later(9, function() w.components.moisture:SetMoistureLevel(45) end)
later(11.5, function() news("wetness 45") you() end)
later(12, function() w.components.moisture:SetMoistureLevel(85) end)
later(14.5, function() news("wetness 85") you() end)
later(15, function() w.components.moisture:SetMoistureLevel(0) end)
later(17.5, function() news("wetness 0") you() end)
later(18, function() w.components.temperature:SetTemperature(6) end)
later(20.5, function() news("6 degrees") end)
later(21, function() w.components.temperature:SetTemperature(-5) end)
later(23.5, function() news("-5 degrees") you() end)
later(24, function() w.components.temperature:SetTemperature(30) end)
later(26.5, function() news("30 degrees") end)
later(27, function() w.components.temperature:SetTemperature(64) end)
later(29.5, function() news("64 degrees") end)
later(30, function() w.components.temperature:SetTemperature(75) end)
later(32.5, function() news("75 degrees") you() end)
later(33, function() w.components.temperature:SetTemperature(30) w.components.health:SetPercent(1) end)
later(35.5, function() news("30 degrees again") end)
later(36, function() w.components.sanity:SetPercent(0.25) end)
later(38.5, function() news("sanity 25%") end)
later(39, function() w.components.sanity:SetPercent(0.9) w.components.health:SetPercent(0.2) end)
later(41.5, function() news("sanity 90%, health 20%") end)
later(42, function()
    local def
    local P = Mind.api()
    local was = P.agent
    P.agent = function(id, d) def = d return was(id, d) end
    Mind.define(w)
    P.agent = was
    out("max_rounds", G.tostring(def and def.max_rounds))
end)
later(45, function() out("DONE") end)
