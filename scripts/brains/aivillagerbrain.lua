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

-- KITING (mind.lua's kite): while the foe is about to strike - winding up, or its next blow nearly due - and the
-- villager is within its reach, it runs straight away from it; otherwise this node fails and the fight node below
-- goes in and hits. A blow of its own already under way is finished first.
local KITE_LEAD = 0.7           -- s before the foe's next blow is due that it starts to back off
local KITE_MARGIN = 2.5         -- how far beyond the foe's reach it gets
local KiteNode = Class(BehaviourNode, function(self, inst)
    BehaviourNode._ctor(self, "Kite")
    self.inst = inst
end)
local function foeReach(inst, foe)
    local c = foe.components.combat
    local r = (c.hitrange or c.attackrange or 2) + (foe.Physics and foe.Physics:GetRadius() or 0)
        + (inst.Physics and inst.Physics:GetRadius() or 0)
    return r
end
local function foeStrikes(foe)
    local c = foe.components.combat
    if c.target == nil then return false end                    -- (it is not fighting anyone: nothing to dodge)
    if foe.sg and (foe.sg:HasStateTag("attack") or foe.sg:HasStateTag("abouttoattack")) then return true end
    local last, period = c.laststartattacktime, c.min_attack_period or 2
    return last == nil or last + period - GetTime() < KITE_LEAD
end
function KiteNode:Visit()
    local inst = self.inst
    local v = inst.aiv
    local foe = inst.components.combat.target
    if not (v and v.kite and foe and foe:IsValid() and foe.components.combat) then
        self.status = FAILED
        return
    end
    if inst.sg:HasStateTag("busy") then                         -- (its own blow, or being hit: nothing to steer)
        self.status = self.running and RUNNING or FAILED
        return
    end
    local d = math.sqrt(inst:GetDistanceSqToInst(foe))
    local out = foeReach(inst, foe) + KITE_MARGIN
    if foeStrikes(foe) and d < out then
        local away = inst:GetAngleToPoint(foe.Transform:GetWorldPosition()) + 180
        local x, _, z = inst.Transform:GetWorldPosition()
        for _, turn in ipairs({0, 40, -40, 80, -80}) do         -- (not into water or off the world's edge)
            local a = (away + turn) * DEGREES
            if TheWorld.Map:IsPassableAtPoint(x + math.cos(a) * 3, 0, z - math.sin(a) * 3) then away = away + turn break end
        end
        inst:ClearBufferedAction()
        inst.components.locomotor:RunInDirection(away)
        self.running = true
        self.status = RUNNING
        return
    end
    if self.running then
        self.running = nil
        inst.components.locomotor:Stop()
    end
    self.status = FAILED
end

-- ROUND THE WATER, for what the brain itself walks to: a foe, someone followed (the user, 2026-12-03: "are they able
-- to recognize when water blocks their path? This is the ultimate goal"). The game's own walk makes for it in a
-- straight line and, on a long way round, stands at the shore. With water on the line this node walks the way on
-- foot a stretch at a time (T.roundWater, as the tasks do) and the nodes below never start; with no way at all it
-- says so once (onNoWay) - the villager is told, and stops following or fighting. Else it fails: the line is clear.
local RoundNode = Class(BehaviourNode, function(self, inst, target, onNoWay)
    BehaviourNode._ctor(self, "RoundWater")
    self.inst, self.target, self.onNoWay = inst, target, onNoWay
    self.task = {skip = {}}
end)
function RoundNode:Visit()
    local inst = self.inst
    local e = self.target()
    if not (inst.aiv and e and e:IsValid() and e.Transform) or inst.sg:HasStateTag("busy") then
        self.task.route = nil
        self.status = FAILED
        return
    end
    local ex, _, ez = e.Transform:GetWorldPosition()
    -- (back from another node's walk: the stretch is set out anew, not taken as under way)
    if self.task.route and (not self.lastT or GetTime() - self.lastT > 0.6) then self.task.route.wp = nil end
    local ok, round = pcall(T.roundWater, inst, self.task, ex, ez, true)
    if not ok then print("[AI Villagers] round the water: " .. tostring(round)) round = false end
    if round == true then
        self.lastT = GetTime()
        inst.aiv.roundT = self.lastT
        self.status = RUNNING
        self:Sleep(0.25)
        return
    end
    self.task.route = nil
    if round == nil then pcall(self.onNoWay, e) end
    self.status = FAILED
end

local VillagerBrain = Class(Brain, function(self, inst) Brain._ctor(self, inst) end)

function VillagerBrain:OnStart()
    local inst = self.inst
    local function v() return inst.aiv end
    local function fleeFrom() local a = v() return a and a.flee and a.flee.from:IsValid() and a.flee.from or nil end
    local function leader()
        local l = inst.components.follower:GetLeader()
        if l then return l end
        local c = v() and v().chase                             -- (a creature it keeps up with: mind.lua's follow)
        return c and c:IsValid() and c or nil
    end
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
    local nearT, nearIs
    local function fireNear()
        if not nearT or GetTime() - nearT > 2 then
            nearT = GetTime()
            local f = T.firePlace(inst, {skip = {}}, true)
            nearIs = f ~= nil and inst:GetDistanceSqToInst(f) < 144
        end
        return nearIs
    end
    local root = PriorityNode({
        WhileNode(function() return v() == nil or v().frozen ~= nil end, "frozen", StandStill(inst)),
        WhileNode(function() return fleeFrom() ~= nil end, "flee",
            RunAway(inst, {getfn = fleeFrom}, 12, 18)),
        KiteNode(inst),
        RoundNode(inst, function() return inst.components.combat.target end,
            function(e) require("aivillagers/mind").cutOff(inst, e, "fight") end),
        WhileNode(function() return inst.components.combat.target ~= nil end, "fight",
            ChaseAndAttack(inst, 25, 45)),
        -- (someone said its name: it stops and listens for a moment, then goes on)
        WhileNode(function() return v().holdUntil ~= nil and GetTime() < v().holdUntil end, "listen", StandStill(inst)),
        TaskNode(inst),
        RoundNode(inst, leader, function(e) require("aivillagers/mind").cutOff(inst, e, "follow") end),
        Follow(inst, leader, 2, 3.5, 7, true),
        -- THE FIRE DANCE (the user, 2026-11-19, four times: "they keep repeating standing right next to the flames
        -- and then getting out of the way and then back in" ... "still doing the fire dance. Why can't you fix this
        -- bug?"). It was HERE, and three fixes went into the reflex and the tasks instead: with nothing to do at
        -- night this node let them wander within 2.5 m of the fire - into its heat - and the reflex stepped them
        -- back out, every few seconds, all night; by day the idle wander below did the same round the camp, whose
        -- middle is the fire. Found only when the dance was run as a test with every change of task traced
        -- (tools/devtest/firedance.lua: 15 steps back in 44 s at night, each begun with NO task in hand).
        -- Now: with nothing to do they stand where they are - at night always (where a task or the reflexes left
        -- them is in the light and out of the heat), by day when a fire burns within 12 m.
        WhileNode(function() return not inst.sg:HasStateTag("resting") and (nightFire() ~= nil or fireNear()) end, "by the fire",
            StandStill(inst)),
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
