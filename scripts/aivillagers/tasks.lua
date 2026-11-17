-- AI Villagers: TASKS. One function call of a villager's AI starts a task that the game then carries out for
-- minutes without another request ("gather 10 twigs", "chop 3 trees"): the brain's task node calls T.step four times a
-- second, and a step issues the next of DST's own actions (a BufferedAction: walk there, pick, chop, pick up, cook,
-- add fuel, eat - what players do, through the stategraph's action handlers), or walks, or works on the spot.
-- When a task ends (done, nothing left, something in the way) the villager's AI is told and decides again.
local C = require "aivillagers/config"
local S = require "aivillagers/sense"
local R = require "aivillagers/recipes"
local Village = require "aivillagers/village"

local T = {}
T.H = {}                          -- kind -> handler(inst, task)

local function now() return GetTime() end
local function Mind() return require "aivillagers/mind" end

local function singular(s) return (s:gsub("ies$", "y"):gsub("oes$", "o"):gsub("s$", "")) end
local function norm(s)
    return (tostring(s or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("^the ", ""):gsub("^some ", "")
        :gsub("^an? ", ""))
end
T.norm = norm
local ANY = {[""] = true, any = true, anything = true, something = true, food = true, it = true, them = true}

-- does an entity answer to a term: its name, its prefab, what picking it gives ("berries" for a berry bush)
function T.matches(e, term)
    if ANY[term] then return true end
    local want = singular(term)
    local function hit(s)
        if not s or s == "" then return false end
        s = singular(s:lower())
        return s:find(want, 1, true) ~= nil or want:find(s, 1, true) ~= nil
    end
    if hit(S.nameOf(e)) or hit(e.prefab) then return true end
    local pk = e.components.pickable
    if pk and pk.product and (hit(pk.product) or hit(R.itemName(pk.product))) then return true end
    return false
end

local function distSq(inst, e) return inst:GetDistanceSqToInst(e) end

local function reachable(e)
    if e.components.floater and e.components.floater:IsFloating() then return false end
    local x, _, z = e.Transform:GetWorldPosition()
    return TheWorld.Map:IsPassableAtPoint(x, 0, z)
end

local FIND_NOT = {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager", "fire", "burnt"}
-- the nearest entity within r that test(e) takes, never one the task gave up on
function T.find(inst, task, r, test, must, cant)
    local x, y, z = inst.Transform:GetWorldPosition()
    local best, bd
    for _, e in ipairs(TheSim:FindEntities(x, y, z, r, must, cant or FIND_NOT)) do
        if not task.skip[e] and e:IsValid() and reachable(e) and test(e) then
            local d = distSq(inst, e)
            if not bd or d < bd then best, bd = e, d end
        end
    end
    return best
end

-- an item in the pack (or in a hand) that test takes
function T.packItem(inst, test)
    local I = inst.components.inventory
    for k = 1, I.maxslots do
        local it = I.itemslots[k]
        if it and test(it) then return it end
    end
    for _, it in pairs(I.equipslots) do
        if test(it) then return it end
    end
end

function T.packByTerm(inst, term, test)
    term = norm(term)
    return T.packItem(inst, function(it) return (not test or test(it)) and T.matches(it, term) end)
end

-- a tool for a kind of work, in hand (equipped now if it was in the pack)
function T.tool(inst, action)
    local I = inst.components.inventory
    local function can(it) return it.components.tool ~= nil and it.components.tool:CanDoAction(action) end
    local held = I:GetEquippedItem(EQUIPSLOTS.HANDS)
    if held and can(held) then return held end
    local it = T.packItem(inst, can)
    if it then I:Equip(it) return it end
end

-- ------------------------------------------------------------------------------------------------ running a task

function T.start(inst, task)
    local v = inst.aiv
    task.t0, task.n, task.skip = now(), 0, {}
    v.task = task
    inst:ClearBufferedAction()
    inst.components.locomotor:Stop()
    if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
    return task
end

function T.stop(inst)
    local v = inst.aiv
    if v.task then
        v.task = nil
        inst:ClearBufferedAction()
        inst.components.locomotor:Stop()
        if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
    end
end

function T.finish(inst, text, failed)
    local v = inst.aiv
    local task = v.task
    if not task then return end
    v.task = nil
    inst.components.locomotor:Stop()
    if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
    Mind().taskEnded(inst, task, text, failed)
end

-- what it is doing, for the state and the tag over its head
function T.doing(inst)
    local v = inst.aiv
    if not v then return nil end
    if v.frozen then return "standing still" end
    if v.flee then return "fleeing from " .. S.nameOf(v.flee.from) end
    local tg = inst.components.combat.target
    if tg and tg:IsValid() then return "fighting " .. S.nameOf(tg) end
    if v.task then return v.task.label end
    local leader = inst.components.follower:GetLeader()
    if leader then return "following " .. S.nameOf(leader) end
    return nil
end

local function act(inst, task, target, action, invobject, onOk)
    local ba = BufferedAction(inst, target, action, invobject)
    ba:AddSuccessAction(function()
        task.n = task.n + 1
        if onOk then onOk() end
    end)
    ba:AddFailAction(function() if target then task.skip[target] = true end task.fails = (task.fails or 0) + 1 end)
    task.target, task.actT = target, now()
    inst.components.locomotor:PushAction(ba, true)
end

-- walk to a point; true when within `near` of it. Gives the task up when it can't get closer
local function walk(inst, task, pos, near)
    local x, _, z = inst.Transform:GetWorldPosition()
    local d = math.sqrt((pos.x - x) ^ 2 + (pos.z - z) ^ 2)
    if d <= near then
        task.walk = nil
        inst.components.locomotor:Stop()
        return true
    end
    local w = task.walk
    if not w or (w.x - pos.x) ^ 2 + (w.z - pos.z) ^ 2 > 4 then
        w = {x = pos.x, z = pos.z, best = d, bestT = now()}
        task.walk = w
        inst.components.locomotor:GoToPoint(Vector3(pos.x, 0, pos.z), nil, true)
    elseif d < w.best - 1 then
        w.best, w.bestT = d, now()
    elseif now() - w.bestT > 10 then
        task.walk = nil
        T.finish(inst, "you could not get there: something is in the way", true)
        return false
    elseif not inst.sg:HasStateTag("moving") then
        inst.components.locomotor:GoToPoint(Vector3(pos.x, 0, pos.z), nil, true)
    end
    return false
end

-- work on the spot for a moment (the build animation), then fn
local function work(inst, time, fn)
    inst.sg:GoToState("work", {time = time, fn = fn})
end

function T.step(inst)
    local v = inst.aiv
    local task = v.task
    if not task then return end
    if now() - task.t0 > (task.max or C.TASK_MAX) then
        T.finish(inst, "you stopped " .. task.label .. ": it was taking long")
        return
    end
    if inst.sg:HasStateTag("busy") or inst.sg:HasStateTag("prework") then return end
    if v.holdUntil then                                         -- (someone is speaking to it: it listens)
        if now() < v.holdUntil then
            task.t0 = task.t0 + 0.25
            if task.walk then task.walk.bestT = now() end
            return
        end
        v.holdUntil = nil
    end
    local ba = inst:GetBufferedAction()
    if ba then
        -- THE WATCHDOG (the user saw Wickerbottom "gathering carrot", standing still for 40 s, live run 6; not
        -- reproduced in a probe): an action in hand while it neither walks nor works for 3 s is pushed again once,
        -- then given up - and the log says what it was, for the next time
        local t = now()
        if inst.sg:HasStateTag("moving") or inst.sg:HasStateTag("working") then task.stillT = nil
        else
            task.stillT = task.stillT or t
            if t - task.stillT > 3 then
                local tg = task.target
                print(("[AI Villagers] stuck: %s %s, action %s on %s, sg %s, wants to move %s, %s"):format(inst.aiv.name,
                    tostring(task.label), tostring(ba.action and ba.action.id), tostring(tg and tg.prefab), tostring(inst.sg.currentstate.name),
                    tostring(inst.components.locomotor:WantsToMoveForward()), task.repushed and "given up" or "pushed again"))
                task.stillT = nil
                inst:ClearBufferedAction()
                inst.components.locomotor:Stop()
                if task.repushed == tg or not tg then
                    if tg then task.skip[tg] = true end
                    task.fails = (task.fails or 0) + 1
                else
                    task.repushed = tg
                end
                return
            end
        end
        if t - (task.actT or t) > 10 then                   -- (it never got there: that one is given up)
            if task.target then task.skip[task.target] = true end
            inst:ClearBufferedAction()
            inst.components.locomotor:Stop()
        end
        return
    end
    task.stillT = nil
    if (task.fails or 0) >= 6 then
        T.finish(inst, "you gave up " .. task.label .. ": it kept failing", true)
        return
    end
    local h = T.H[task.kind]
    if h then h(inst, task) else T.finish(inst, "nothing to do", true) end
end

-- ------------------------------------------------------------------------------------------------ the tasks

local function packFull(inst, forPrefab)
    local I = inst.components.inventory
    if not I:IsFull() then return false end
    if forPrefab then
        for k = 1, I.maxslots do
            local it = I.itemslots[k]
            if it and it.prefab == forPrefab and it.components.stackable and not it.components.stackable:IsFull() then
                return false
            end
        end
    end
    return true
end

-- gather: pick what grows, pick up what lies there
T.H.gather = function(inst, task)
    if task.n >= task.want then T.finish(inst, ("you gathered %s (%d)"):format(task.term, task.n)) return end
    local target = T.find(inst, task, C.SEARCH, function(e)
        if e.components.pickable then
            return e.components.pickable:CanBePicked() and T.matches(e, task.term)
        end
        local it = e.components.inventoryitem
        return it ~= nil and not it:IsHeld() and it.canbepickedup and T.matches(e, task.term)
            and not packFull(inst, e.prefab)
    end)
    if not target then
        if inst.components.inventory:IsFull() then T.finish(inst, "your pack is full: drop, store, eat or use something", task.n == 0)
        elseif task.n > 0 then T.finish(inst, ("you gathered %s (%d): no more within %d m"):format(task.term, task.n, C.SEARCH))
        else T.finish(inst, ("you see no %s to gather within %d m: go somewhere else (explore, or a place you remember)"):format(task.term, C.SEARCH), true) end
        return
    end
    act(inst, task, target, target.components.pickable and ACTIONS.PICK or ACTIONS.PICKUP)
end

local LOOT = {
    chop = {log = true, pinecone = true, twigs = true, acorn = true, charcoal = true, livinglog = true, palmcone_scale = true},
    mine = {rocks = true, flint = true, nitre = true, goldnugget = true, marble = true, moonrocknugget = true, ice = true,
        redgem = true, bluegem = true},
}
local WORK = {
    chop = {action = "CHOP", tool = "an axe (1 twigs + 1 flint)", verb = "chopped", thing = "tree"},
    mine = {action = "MINE", tool = "a pickaxe (2 twigs + 2 flint)", verb = "mined", thing = "rock"},
}
local function workTask(kind)
    local W = WORK[kind]
    return function(inst, task)
        local action = ACTIONS[W.action]
        -- the one it was working on fell (a tree is a stump now, a rock is gone)
        local tg = task.target
        if tg and task.working and (not tg:IsValid() or not tg.components.workable
            or tg.components.workable:GetWorkAction() ~= action or not tg.components.workable:CanBeWorked()) then
            task.done = (task.done or 0) + 1
            task.working, task.target = false, nil
        end
        -- what fell out of it
        if task.lootAt then
            local loot = T.find(inst, task, 9, function(e)
                local it = e.components.inventoryitem
                return it ~= nil and LOOT[kind][e.prefab] and not it:IsHeld() and it.canbepickedup and not packFull(inst, e.prefab)
                    and e:GetDistanceSqToPoint(task.lootAt.x, 0, task.lootAt.z) < 81
            end)
            if loot then
                task.working = false
                act(inst, task, loot, ACTIONS.PICKUP)
                return
            end
        end
        if (task.done or 0) >= task.want then
            T.finish(inst, ("you %s %d %s%s"):format(W.verb, task.done, W.thing, task.done == 1 and "" or "s"))
            return
        end
        local tool = T.tool(inst, action)
        if not tool then
            T.finish(inst, ("you have no tool for that any more: you need %s"):format(W.tool), (task.done or 0) == 0)
            return
        end
        local target = (tg and tg:IsValid() and task.working and tg) or T.find(inst, task, C.SEARCH, function(e)
            local w = e.components.workable
            return w ~= nil and w:CanBeWorked() and w:GetWorkAction() == action
        end)
        if not target then
            if (task.done or 0) > 0 then T.finish(inst, ("you %s %d: no more %ss within %d m"):format(W.verb, task.done, W.thing, C.SEARCH))
            else T.finish(inst, ("you see no %s within %d m: go somewhere else"):format(W.thing, C.SEARCH), true) end
            return
        end
        local p = target:GetPosition()
        task.lootAt = {x = p.x, z = p.z}
        task.working = true
        act(inst, task, target, action, tool)
    end
end
T.H.chop = workTask("chop")
T.H.mine = workTask("mine")

local function edibleFor(inst, it)
    return it.components.edible ~= nil and inst.components.eater:CanEat(it)
end

-- the food in the pack it would rather eat: the most filling that does no harm
local function bestFood(inst)
    local best, bs
    local I = inst.components.inventory
    for k = 1, I.maxslots do
        local it = I.itemslots[k]
        if it and edibleFor(inst, it) then
            local e = it.components.edible
            local s = (e:GetHunger(inst) or 0) + (e:GetHealth(inst) or 0) * 2 + (e:GetSanity(inst) or 0)
            if (e:GetHealth(inst) or 0) < 0 then s = s - 40 end
            if not bs or s > bs then best, bs = it, s end
        end
    end
    return best
end
T.bestFood = bestFood

T.H.eat = function(inst, task)
    if task.n >= task.want or (task.n > 0 and task.fill and inst.components.aivneeds:HungerPercent() >= task.fill) then
        T.finish(inst, ("you ate: hunger now %d%%, health %d%%"):format(inst.components.aivneeds:HungerPercent() * 100,
            inst.components.health:GetPercent() * 100))
        return
    end
    local any = ANY[task.term]
    local it = (any and bestFood(inst)) or (not any and T.packByTerm(inst, task.term, function(i) return edibleFor(inst, i) end))
    if it then
        task.ate = true
        act(inst, task, nil, ACTIONS.EAT, it)
        return
    end
    if task.picked then task.n = task.want return end        -- (what it picked up was not food after all)
    local ground = T.find(inst, task, C.FOCUS.alert.radius, function(e)
        local ii = e.components.inventoryitem
        return ii ~= nil and not ii:IsHeld() and ii.canbepickedup and edibleFor(inst, e) and T.matches(e, task.term)
    end)
    if ground then
        task.n = task.n - 1                                   -- (picking it up is not eating it)
        act(inst, task, ground, ACTIONS.PICKUP)
        return
    end
    if task.ate then task.n = task.want return end
    T.finish(inst, any and "you have nothing to eat and see no food on the ground: gather some (berries, carrots, seeds), or ask someone"
        or ("you have no %s to eat"):format(task.term), true)
end

-- (a burning fire place has the tag "fire", which every other search leaves out - seen in game: "no burning fire
--  within reach" four steps from the camp's fire)
local FIRE_NOT = {"INLIMBO", "FX", "burnt"}
local function firePlace(inst, task, needBurning)
    return T.find(inst, task, C.SEARCH + 20, function(e)
        if not S.isFirePlace(e) then return false end
        return not needBurning or (S.fireState(e) ~= nil and S.fireState(e) ~= "out")
    end, {"campfire"}, FIRE_NOT)
end
T.firePlace = firePlace

T.H.cook = function(inst, task)
    if task.n >= task.want then T.finish(inst, ("you cooked %d"):format(task.n)) return end
    local it = T.packItem(inst, function(i) return i.components.cookable ~= nil and T.matches(i, task.term) end)
    if not it then
        T.finish(inst, task.n > 0 and ("you cooked %d: nothing more to cook"):format(task.n)
            or "you have nothing raw to cook in your pack", task.n == 0)
        return
    end
    local fire = firePlace(inst, task, true)
    if not fire or not fire.components.cooker then
        T.finish(inst, "there is no burning fire near to cook on: light one (campfire) or add fuel to the fire pit", true)
        return
    end
    act(inst, task, fire, ACTIONS.COOK, it)
end

local FUEL_ORDER = {"log", "pinecone", "twigs", "cutgrass", "charcoal", "boards", "rope", "petals"}
local function fuelItem(inst, fire)
    for _, p in ipairs(FUEL_ORDER) do
        local it = T.packItem(inst, function(i) return i.prefab == p end)
        if it and it.components.fuel and fire.components.fueled:CanAcceptFuelItem(it) then return it end
    end
end

T.H.fuel = function(inst, task)
    local fire = (task.fire and task.fire:IsValid() and task.fire) or firePlace(inst, task, false)
    if not fire then T.finish(inst, "there is no fire place near: build a campfire or a fire pit", true) return end
    task.fire = fire
    local pc = fire.components.fueled:GetPercent()
    if task.n >= task.want or pc >= (task.full or 0.92) then
        T.finish(inst, ("you fed the fire: it is at %d%%"):format(pc * 100))
        return
    end
    local it = fuelItem(inst, fire)
    if not it then
        T.finish(inst, task.n > 0 and ("you fed the fire (now %d%%) and have no more fuel"):format(pc * 100)
            or "you have nothing to burn in your pack: logs, twigs, cut grass or pine cones", task.n == 0)
        return
    end
    act(inst, task, fire, ACTIONS.ADDFUEL, it)
end

-- a free spot for a structure at the camp (or, with no camp, a few steps from here)
local function buildSpot(inst, here)
    local camp = (not here and inst.aiv.mem.knowsCamp) and Village.camp() or nil
    local centre = camp or inst:GetPosition()
    for try = 1, 24 do
        local r = camp and (3 + math.random() * (C.CAMP_RADIUS - 5)) or (2.5 + math.random() * 2)
        local off = FindWalkableOffset(centre, math.random() * 2 * PI, r, 10, true, false)
        if off then
            local pt = centre + off
            local clear = #TheSim:FindEntities(pt.x, 0, pt.z, 3.2, nil, {"INLIMBO", "FX", "DECOR", "NOCLICK"},
                {"structure", "campfire", "tree", "boulder", "plant", "multiplayer_portal"}) == 0
            if clear and TheWorld.Map:IsPassableAtPoint(pt.x, 0, pt.z) then return pt end
        end
    end
end

local EQUIP_AFTER = {axe = true, pickaxe = true, spear = true, torch = false, armorgrass = true, armorwood = true,
    footballhat = true, flowerhat = true, strawhat = true, winterhat = true, earmuffshat = true, backpack = true}

T.H.craft = function(inst, task)
    local r, rec = task.recipe, AllRecipes[task.recipe[2]]
    if task.n >= task.want then
        T.finish(inst, ("you made %s%s"):format(r[1], task.n > 1 and (" x" .. task.n) or ""))
        return
    end
    local miss = R.missing(inst, rec)
    if miss then
        T.finish(inst, ("you can't make %s: you lack %s"):format(r[1], table.concat(miss, ", ")), task.n == 0)
        return
    end
    local need = R.level(rec) or 99
    if need > R.science(inst) then
        local lab = T.find(inst, task, C.SEARCH + 20, function(e)
            local t = e.components.prototyper and e.components.prototyper.trees
            return t ~= nil and (t.SCIENCE or 0) >= need
        end, {"prototyper"})
        if not lab then
            T.finish(inst, ("you can't make %s here: it needs %s near, and there is none"):format(r[1],
                need > 1 and "an Alchemy Engine" or "a Science Machine"), true)
            return
        end
        if not walk(inst, task, lab:GetPosition(), 3.2) then return end
    end
    if r.camp or r.here then
        if not task.spot then
            task.spot = buildSpot(inst, r.here)
            if not task.spot then T.finish(inst, "you found no free ground to build on here", true) return end
        end
        if not walk(inst, task, task.spot, 2.2) then return end
    end
    work(inst, (r.camp or r.here) and 2 or 1, function()
        if R.missing(inst, rec) then return end
        R.pay(inst, rec)
        if r.camp or r.here then
            local prod = SpawnPrefab(rec.product)
            if not prod then return end
            prod.Transform:SetPosition(task.spot.x, 0, task.spot.z)
            prod:PushEvent("onbuilt", {builder = inst, pos = task.spot})
            inst.SoundEmitter:PlaySound("dontstarve/common/place_structure_stone")
            if S.isFirePlace(prod) and not Village.camp() then
                Village.setCamp(task.spot.x, task.spot.z)
                inst.aiv.mem.knowsCamp = true
                -- (those in earshot know of it; the others learn when they see it or meet someone who knows)
                Mind().tellNear(inst, ("%s lit the first fire: the camp is there now."):format(inst.aiv.name), function(o)
                    o.aiv.mem.knowsCamp = true
                end)
            end
            task.spot = nil
        else
            for _ = 1, rec.numtogive or 1 do
                local prod = SpawnPrefab(rec.product)
                if prod then
                    inst.components.inventory:GiveItem(prod, nil, inst:GetPosition())
                    local eq = prod.components.equippable
                    local dark = rec.product == "torch" and inst.components.aivneeds:InDark()    -- (a torch made in the dark is lit)
                    if eq and (dark or (EQUIP_AFTER[rec.product] and not inst.components.inventory:GetEquippedItem(eq.equipslot))) then
                        inst.components.inventory:Equip(prod)
                    end
                end
            end
            inst.SoundEmitter:PlaySound("dontstarve/HUD/collect_newitem")
        end
        task.n = task.n + 1
    end)
end

-- take `amount` of the items a term names out of the pack: a list of item entities (stacks split)
local function takeOut(inst, term, amount)
    local out, left = {}, amount
    local I = inst.components.inventory
    while left > 0 do
        local it = T.packByTerm(inst, term)
        if not it then break end
        local st = it.components.stackable
        if st and st:StackSize() > left then
            out[#out + 1] = st:Get(left)
            left = 0
        else
            left = left - (st and st:StackSize() or 1)
            out[#out + 1] = I:RemoveItem(it, true)
        end
    end
    return out, amount - left
end
T.takeOut = takeOut

T.H.give = function(inst, task)
    local to = task.to
    if not to:IsValid() or (to.components.health and to.components.health:IsDead()) or to:HasTag("playerghost") then
        T.finish(inst, ("%s is not there to take it"):format(task.toName), true)
        return
    end
    if not T.packByTerm(inst, task.term) then
        T.finish(inst, ("you have no %s to give"):format(task.term), true)
        return
    end
    local at = T.whereIs(inst, task)
    if not at then return end
    if not walk(inst, task, at, 2.6) then return end
    inst:ForceFacePoint(to.Transform:GetWorldPosition())
    inst.sg:GoToState("give_act", function()
        local items, n = takeOut(inst, task.term, task.want)
        local name = items[1] and S.nameOf(items[1]) or task.term
        for _, it in ipairs(items) do
            if to.components.inventory then to.components.inventory:GiveItem(it, nil, inst:GetPosition())
            else it.Transform:SetPosition(to.Transform:GetWorldPosition()) end
        end
        if n > 0 then
            if to.aiv then Mind().told(to, ("%s gave you %d %s."):format(inst.aiv.name, n, name), true) end
            T.finish(inst, ("you gave %s %d %s"):format(task.toName, n, name))
        else
            T.finish(inst, "you had nothing of that to give", true)
        end
    end)
end

local function chest(inst, task)
    return T.find(inst, task, C.SEARCH + 20, function(e)
        return e.components.container ~= nil and e:HasTag("chest") and not e.components.container:IsOpen()
    end, {"chest"})
end

T.H.store = function(inst, task)
    local ch = chest(inst, task)
    if not ch then T.finish(inst, "there is no chest near: build one at the camp (3 boards)", true) return end
    if not T.packByTerm(inst, task.term) then T.finish(inst, ("you have no %s to store"):format(task.term), true) return end
    if not walk(inst, task, ch:GetPosition(), 2.4) then return end
    inst.sg:GoToState("give_act", function()
        local items, n = takeOut(inst, task.term, task.want)
        local kept = 0
        for _, it in ipairs(items) do
            if ch.components.container:GiveItem(it) then kept = kept + 1
            else inst.components.inventory:GiveItem(it) end
        end
        T.finish(inst, kept > 0 and ("you stored %d %s in the chest"):format(n, task.term) or "the chest is full", kept == 0)
    end)
end

T.H.take = function(inst, task)
    local ch = T.find(inst, task, C.SEARCH + 20, function(e)
        local c = e.components.container
        if not (c and e:HasTag("chest")) then return false end
        return c:FindItem(function(it) return T.matches(it, task.term) end) ~= nil
    end, {"chest"})
    if not ch then T.finish(inst, ("no chest near has any %s"):format(task.term), true) return end
    if not walk(inst, task, ch:GetPosition(), 2.4) then return end
    inst.sg:GoToState("give_act", function()
        local c, got = ch.components.container, 0
        while got < task.want do
            local it = c:FindItem(function(i) return T.matches(i, task.term) end)
            if not it then break end
            local st = it.components.stackable
            local take = (st and st:StackSize() > task.want - got) and st:Get(task.want - got) or c:RemoveItem(it, true)
            got = got + (take.components.stackable and take.components.stackable:StackSize() or 1)
            inst.components.inventory:GiveItem(take, nil, inst:GetPosition())
        end
        T.finish(inst, ("you took %d %s from the chest"):format(got, task.term), got == 0)
    end)
end

T.H.go = function(inst, task)
    local pos = task.ent and task.ent:IsValid() and task.ent:GetPosition() or task.pos
    if not pos then T.finish(inst, "they are gone", true) return end
    if walk(inst, task, pos, task.near or 3) then T.finish(inst, "you are at " .. task.where) end
end

T.H.rest = function(inst, task)
    local W = TheWorld.state
    if now() >= task.untilT or (task.sawNight and W.isday) then
        T.finish(inst, "you rested" .. (W.isday and ": it is day" or ""))
        return
    end
    if not W.isday then task.sawNight = true end
    if inst.components.aivneeds:HungerPercent() < C.STARVING then T.finish(inst, "hunger woke you", true) return end
    local fire = task.fire
    if fire == nil then
        fire = firePlace(inst, task, true) or false
        task.fire = fire
    end
    if fire and fire:IsValid() and S.fireState(fire) == "out" then
        T.finish(inst, "the fire went out", true)
        return
    end
    -- (by the fire, not in it: at 3.4 units all three overheated and lost a third of their health in a night - live
    --  run 8. They sit 5.5 off, and further when they get hot)
    local tmp = inst.components.aivneeds:Temp()
    if tmp == "hot" or tmp == "overheating" then task.back = 8.5 elseif tmp == "cold" or tmp == "freezing" then task.back = nil end
    local want = task.back or 5.5
    if fire and fire:IsValid() then
        local d = math.sqrt(inst:GetDistanceSqToInst(fire))
        if task.back and d < want - 1 then
            local fx, _, fz = fire.Transform:GetWorldPosition()
            local x, _, z = inst.Transform:GetWorldPosition()
            local dx, dz = x - fx, z - fz
            local l = math.max(0.1, math.sqrt(dx * dx + dz * dz))
            if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
            if not walk(inst, task, {x = fx + dx / l * want, z = fz + dz / l * want}, 1) then return end
        elseif not walk(inst, task, fire:GetPosition(), want) then return end
    end
    if not inst.sg:HasStateTag("resting") then inst.sg:GoToState("rest") end
    if now() - (task.healT or 0) >= 3 then
        task.healT = now()
        if not inst.components.aivneeds:InDark() then
            inst.components.health:DoDelta(1, true, "rest")
            inst.components.aivneeds:DoSanity(1.5)
        end
    end
end

-- where a task's person (task.to) is, as far as this villager knows: where they are while it sees them (its sensed
-- range), else where it last saw them (task.lastPos) - and there, if they are not in sight, the task fails
function T.whereIs(inst, task)
    local to = task.to
    if inst:IsNear(to, C.FOCUS[inst.aiv.focus or "calm"].players) then
        task.lastPos = nil
        return to:GetPosition()
    end
    if task.lastPos then
        local x, _, z = inst.Transform:GetWorldPosition()
        if (task.lastPos.x - x) ^ 2 + (task.lastPos.z - z) ^ 2 > 25 then return Vector3(task.lastPos.x, 0, task.lastPos.z) end
    end
    T.finish(inst, ("%s is not where you last saw them, and you don't know where they are: shout, or look for them"):format(task.toName), true)
    return nil
end

-- signs: write (replace), add (a line more), erase - at the nearest sign it can see
T.H.sign = function(inst, task)
    local sign = task.sign
    if not (sign and sign:IsValid()) then
        sign = T.find(inst, task, C.FOCUS.calm.radius, function(e) return e.components.writeable ~= nil end)
        task.sign = sign
    end
    if not sign then
        T.finish(inst, "you see no sign near to write on: craft a sign first (1 boards, needs a Science Machine near)", true)
        return
    end
    if not walk(inst, task, sign:GetPosition(), 2.4) then return end
    inst:ForceFacePoint(sign.Transform:GetWorldPosition())
    work(inst, 1.5, function()
        local w = sign.components.writeable
        local writeables = require "writeables"
        local max = (writeables.GetLayout(sign.prefab) or {}).maxcharacters or MAX_WRITEABLE_LENGTH or 200
        local text
        if task.mode == "erase" then text = nil
        else
            local line = task.text .. " - " .. inst.aiv.name
            text = (task.mode == "add" and w.text and w.text ~= "") and (w.text .. " / " .. line) or line
            -- (over the sign's length: the oldest lines go)
            while #text > max and text:find(" / ", 1, true) do text = text:sub(text:find(" / ", 1, true) + 3) end
            if #text > max then text = text:sub(1, max) end
        end
        w:SetText(text)
        if w.onwritten then pcall(w.onwritten, sign, text, inst) end
        T.finish(inst, task.mode == "erase" and "you wiped the sign clean" or ('the sign now says: "' .. text .. '"'))
    end)
end

-- go to someone to say something: there, its AI is asked to say it (mind.taskEnded makes that urgent)
T.H.talk = function(inst, task)
    local to = task.to
    if not to:IsValid() or (to.components.health and to.components.health:IsDead()) or to:HasTag("playerghost") then
        T.finish(inst, ("%s is not there to talk to"):format(task.toName), true)
        return
    end
    local at = T.whereIs(inst, task)
    if not at then return end
    if not walk(inst, task, at, C.TALK_AT) then return end
    inst:ForceFacePoint(to.Transform:GetWorldPosition())
    if to.aiv then Mind().listen(to, inst) end
    T.finish(inst, ("You are with %s now. Say what you came to say (%s) in one short line that starts with \"%s,\""):format(
        task.toName, task.about, task.toName))
end

T.H.wait = function(inst, task)
    if now() >= task.untilT then T.finish(inst, "you waited") end
end

return T
