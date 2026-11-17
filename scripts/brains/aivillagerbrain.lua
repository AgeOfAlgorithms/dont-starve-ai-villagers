-- AI Villagers: the brain. Nothing here decides: it carries out what the villager's AI chose (aivillagers/mind.lua) -
-- stand still (no AI), flee, fight, the task in hand (aivillagers/tasks.lua), follow, or wait near home.
require "behaviours/follow"
require "behaviours/wander"
require "behaviours/runaway"
require "behaviours/chaseandattack"
require "behaviours/standstill"
local T = require "aivillagers/tasks"
local Village = require "aivillagers/village"

-- the task in hand: T.step issues the next action (four times a second); running while there is a task
local TaskNode = Class(BehaviourNode, function(self, inst)
    BehaviourNode._ctor(self, "Task")
    self.inst = inst
end)
function TaskNode:Visit()
    local v = self.inst.aiv
    if not (v and v.task) then
        self.status = FAILED
        return
    end
    local ok, err = pcall(T.step, self.inst)
    if not ok then
        print("[AI Villagers] task: " .. tostring(err))
        v.task = nil
        self.status = FAILED
        return
    end
    self.status = v.task and RUNNING or SUCCESS
    self:Sleep(0.25)
end

local VillagerBrain = Class(Brain, function(self, inst) Brain._ctor(self, inst) end)

function VillagerBrain:OnStart()
    local inst = self.inst
    local function v() return inst.aiv end
    local function fleeFrom() local a = v() return a and a.flee and a.flee.from:IsValid() and a.flee.from or nil end
    local function leader() return inst.components.follower:GetLeader() end
    -- (at night with nothing to do they keep to the fire's light, not to the camp's wide round - seen in game: an idle
    --  villager wandered out of a low fire's light again and again)
    local fireAt, fireT
    local function nightFire()
        if TheWorld.state.isday then return nil end
        if not fireT or GetTime() - fireT > 2 then
            fireT = GetTime()
            local f = T.firePlace(inst, {skip = {}}, true)
            fireAt = f and f:GetPosition() or nil
        end
        return fireAt
    end
    local root = PriorityNode({
        WhileNode(function() return v() == nil or v().frozen ~= nil end, "frozen", StandStill(inst)),
        WhileNode(function() return fleeFrom() ~= nil end, "flee",
            RunAway(inst, {getfn = fleeFrom}, 12, 18)),
        WhileNode(function() return inst.components.combat.target ~= nil end, "fight",
            ChaseAndAttack(inst, 25, 45)),
        -- (someone said its name: it stops and listens for a moment, then goes on)
        WhileNode(function() return v().holdUntil ~= nil and GetTime() < v().holdUntil end, "listen", StandStill(inst)),
        TaskNode(inst),
        Follow(inst, leader, 2, 3.5, 7, true),
        WhileNode(function() return not inst.sg:HasStateTag("resting") and nightFire() ~= nil end, "by the fire",
            Wander(inst, nightFire, 2.5, {minwalktime = 0.5, randwalktime = 1, minwaittime = 5, randwaittime = 8})),
        WhileNode(function() return not inst.sg:HasStateTag("resting") end, "idle",
            -- (around the camp for those who know it; with no camp, or not knowing it, where they are - not back to
            --  the portal: seen in game, an idle villager drifted 20 units from its work toward the portal)
            Wander(inst, function()
                if v() and v().mem.knowsCamp then return Village.camp() end
                return nil
            end, 10, {minwalktime = 1, randwalktime = 2, minwaittime = 4, randwaittime = 6})),
    }, 0.25)
    self.bt = BT(inst, root)
end

return VillagerBrain
