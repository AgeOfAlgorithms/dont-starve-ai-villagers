-- AI Villagers (the world's master): who lives here, the camp, the village's clock (mind.tick once a second), and
-- the dead coming back through the portal after some days.
local C = require "aivillagers/config"
local People = require "aivillagers/people"
local Village = require "aivillagers/village"

local Spawner = Class(function(self, inst)
    self.inst = inst
    self.camp = nil               -- {x, z}: where the first fire place was built
    self.deaths = {}              -- person id -> the day they died
    self.started = false
    inst:DoTaskInTime(3, function() self:Start() end)
    inst:DoPeriodicTask(1, function()
        local ok, err = pcall(require("aivillagers/mind").tick)
        if not ok then print("[AI Villagers] " .. tostring(err)) end
    end, 4)
    inst:WatchWorldState("cycles", function() self:Respawn() end)
    inst:ListenForEvent("proxcomms_said", function(_, data)
        local ok, err = pcall(require("aivillagers/mind").onSaid, data)
        if not ok then print("[AI Villagers] " .. tostring(err)) end
    end)
end)

local function living()
    local ids = {}
    for _, v in ipairs(Village.list()) do
        if not v.components.health:IsDead() then ids[v.aiv.person.id] = v end
    end
    return ids
end

function Spawner:SpawnOne(id)
    local p = TheSim:FindFirstEntityWithTag("multiplayer_portal")
    local pos = p and p:GetPosition() or Vector3(0, 0, 0)
    local off = FindWalkableOffset(pos, math.random() * 2 * PI, 5 + math.random() * 4, 12, true, false)
    if off then pos = pos + off end
    local inst = SpawnPrefab("aivillager")
    inst.Transform:SetPosition(pos:Get())
    inst:SetPerson(id)
    if C.kit then
        for _, item in ipairs({"axe", "torch", "berries", "berries", "berries", "berries"}) do
            local it = SpawnPrefab(item)
            if it then inst.components.inventory:GiveItem(it) end
        end
    end
    inst:ListenForEvent("death", function() self.deaths[id] = TheWorld.state.cycles end)
    return inst
end

function Spawner:Start()
    if self.started then return end
    self.started = true
    local have = living()
    for _, v in pairs(have) do
        v:ListenForEvent("death", function() self.deaths[v.aiv.person.id] = TheWorld.state.cycles end)
    end
    local n = 0
    for _ in pairs(have) do n = n + 1 end
    for _, p in ipairs(People.list) do
        if n >= C.count then break end
        if not have[p.id] and not self.deaths[p.id] then
            self:SpawnOne(p.id)
            n = n + 1
        end
    end
end

function Spawner:Respawn()
    if C.respawn_days <= 0 then return end
    local today = TheWorld.state.cycles
    for id, day in pairs(self.deaths) do
        if today - day >= C.respawn_days then
            self.deaths[id] = nil
            if not living()[id] then
                local v = self:SpawnOne(id)
                require("aivillagers/mind").told(v, "You died some days ago and came back through the portal with nothing", false)
            end
        end
    end
end

function Spawner:OnSave() return {camp = self.camp, deaths = self.deaths} end
function Spawner:OnLoad(data)
    if data then
        self.camp = data.camp
        self.deaths = data.deaths or {}
    end
end

return Spawner
