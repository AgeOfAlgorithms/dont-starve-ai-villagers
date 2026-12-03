-- AI Villagers: survivors who live by their own choices - DST's characters as villagers, each a Proximity Comms agent
-- played by the language model of an admin's Koetama (scripts/aivillagers/mind.lua).
local G = GLOBAL

PrefabFiles = {"aivillager"}

local cfg = require "aivillagers/config"
local function opt(name)
    local v = GetModConfigData(name)
    if v ~= nil then cfg[name] = v end
end
for _, k in ipairs({"count", "pace", "chatter", "tags", "respawn_days", "kit", "hears", "rounds"}) do opt(k) end

G.STRINGS.NAMES.AIVILLAGER = "Villager"
G.STRINGS.CHARACTERS.GENERIC.DESCRIBE.AIVILLAGER = "Another survivor. They seem to have a mind of their own."

local function world(inst)
    if inst.ismastersim then inst:AddComponent("aivillagerspawner") end
end
AddPrefabPostInit("forest", world)
AddPrefabPostInit("cave", world)

-- (clients) a villager's build: the character it is (the build is not networked by the engine for a mod's entity)
AddPrefabPostInit("aivillager", function(inst)
    if G.TheWorld.ismastersim then return end
    local function set()
        local b = inst.aivbuild:value()
        if b ~= "" then inst.AnimState:SetBuild(b) end
    end
    inst:ListenForEvent("aivbuilddirty", set)
    inst:DoTaskInTime(0, set)
end)
