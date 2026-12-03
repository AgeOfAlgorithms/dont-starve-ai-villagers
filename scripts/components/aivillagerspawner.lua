-- AI Villagers (the world's master): who lives here, the camp, the village's clock (mind.tick once a second), and
-- the dead coming back through the portal after some days.
local C = require "aivillagers/config"
local People = require "aivillagers/people"
local Village = require "aivillagers/village"

local Spawner = Class(function(self, inst)
    self.inst = inst
    self.camp = nil               -- {x, z}: where the first fire place was built
    self.deaths = {}              -- person id -> the day they died
    self.remains = {}             -- person id -> {x, z, mem}: where they lie and what they knew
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
    for id in pairs(self.remains) do self:Remains(id) end      -- (after a load: the remains are theirs again)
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

-- A VILLAGER DIED: the day, the spot, what it knew (from the prefab's death, whoever spawned it)
function Spawner:OnDied(inst)
    local id = inst.personid
    if not id then return end
    local x, _, z = inst.Transform:GetWorldPosition()
    self.deaths[id] = TheWorld.state.cycles
    self.remains[id] = {x = x, z = z, mem = inst.aiv and inst.aiv.mem or nil}
end

-- the skeleton it left is ITS remains: named, and known as such (after a load too: the nearest skeleton to the spot,
-- or a new one when it is gone)
function Spawner:Mark(sk, id)
    local p = People.byId[id]
    if not (sk and p) then return end
    sk.aivremains = id
    if not sk.components.named then sk:AddComponent("named") end
    sk.components.named:SetName(p.name .. "'s remains")
end
function Spawner:Remains(id)
    local r = self.remains[id]
    if not r then return nil end
    for _, e in ipairs(TheSim:FindEntities(r.x, 0, r.z, 3, nil, {"INLIMBO"})) do
        if e.aivremains == id and e:IsValid() then return e end
    end
    local sk
    for _, e in ipairs(TheSim:FindEntities(r.x, 0, r.z, 3, nil, {"INLIMBO"})) do
        if e.prefab == "skeleton" and not e.aivremains then sk = e break end
    end
    if not sk then
        sk = SpawnPrefab("skeleton")
        if sk then sk.Transform:SetPosition(r.x, 0, r.z) end
    end
    self:Mark(sk, id)
    return sk
end

-- BACK FROM THE DEAD by a telltale heart given to the remains: there, with half its health, an empty pack, all it knew
function Spawner:Revive(id, by)
    local r = self.remains[id]
    if not r or living()[id] then return nil end
    local sk = self:Remains(id)
    local days = TheWorld.state.cycles - (self.deaths[id] or TheWorld.state.cycles)
    local inst = SpawnPrefab("aivillager")
    inst.Transform:SetPosition(r.x, 0, r.z)
    inst:SetPerson(id, r.mem)
    inst.components.health:SetPercent(0.5)
    self.deaths[id], self.remains[id] = nil, nil
    if sk and sk:IsValid() then sk:Remove() end
    local fx = SpawnPrefab("collapse_small")
    if fx then fx.Transform:SetPosition(r.x, 0, r.z) end
    local Mind = require "aivillagers/mind"
    local who = by and by.aiv and by.aiv.name or "Someone"
    Mind.told(inst, ("You were dead for %d day%s. %s brought you back with a telltale heart, where you fell. You have half your health and an empty pack: what you carried lies here if nobody took it"):format(
        days, days == 1 and "" or "s", who), true)
    Mind.tellAll(("%s is alive again: %s brought them back with a telltale heart."):format(inst.aiv.name, who), inst)
    print(("[AI Villagers] %s was brought back by %s after %d days"):format(inst.aiv.name, who, days))
    return inst
end

function Spawner:OnSave() return {camp = self.camp, deaths = self.deaths, remains = self.remains} end
function Spawner:OnLoad(data)
    if data then
        self.camp = data.camp
        self.deaths = data.deaths or {}
        self.remains = data.remains or {}
    end
end

return Spawner
