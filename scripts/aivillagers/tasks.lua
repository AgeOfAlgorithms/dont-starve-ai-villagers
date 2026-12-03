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
T.ANY = ANY

-- a word found in a name, up to a word's END: "fire" is in "campfire" and "bush" in "berry bush", but "twig" is not
-- in "twiggy tree cone" nor "flint" in "flintless boulder" (the run of 2026-11-20: explore look_for twigs "found"
-- two Twiggy Tree Cones 22 m off, twice, and went nowhere)
function T.holds(hay, needle)
    if needle == "" then return false end
    local from = 1
    while true do
        local a, b = hay:find(needle, from, true)
        if not a then return false end
        if b == #hay or not hay:sub(b + 1, b + 1):match("%w") then return true end
        from = a + 1
    end
end

-- does an entity answer to a term: its name, its prefab, what picking it gives ("berries" for a berry bush)
function T.matches(e, term)
    if ANY[term] then return true end
    local want = singular(term)
    -- (a kind with a name of its own, asked for by it: that kind only - "gold vein boulder" holds the word "boulder",
    --  and is no plain Boulder)
    for _, own in ipairs(S.OWN_WORDS) do
        if term:find(own, 1, true) and not S.nameOf(e):lower():find(own, 1, true) then return false end
    end
    local function hit(s)
        if not s or s == "" then return false end
        s = singular(s:lower())
        return T.holds(s, want) or T.holds(want, s)
    end
    if hit(S.nameOf(e)) or hit(e.prefab) then return true, "name" end
    local pk = e.components.pickable
    if pk and pk.product and (hit(pk.product) or hit(R.itemName(pk.product))) then return true, "gives" end
    -- (by what falls out of it when mined or felled: "gold", "flint", "charcoal")
    local w = e.components.workable
    if w and (w:GetWorkAction() == ACTIONS.MINE or w:GetWorkAction() == ACTIONS.CHOP) then
        local _, n = S.yields(e)
        for p in pairs(n or {}) do
            if hit(p) or hit(R.itemName(p)) then return true, "gives" end
        end
    end
    return false
end
-- (is this the very thing named, not one whose name only holds the word: "tallbird" is no Tallbird Nest, "frog" no
--  Frog Legs, "roasted birchnut" no Birchnut - the runs of 2026-11-20)
function T.exact(e, term)
    local want = singular(term)
    return singular(S.nameOf(e):lower()) == want or singular(tostring(e.prefab)) == want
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
    -- (on the way round water to one it chose: that one still, though the way leads further from it than r for a
    --  while, and though from here another may look nearer)
    local tg, rt = task.target, task.route
    if rt and tg and tg:IsValid() and tg.Transform and not task.skip[tg] and GetTime() - rt.t < 60 then
        local tx, _, tz = tg.Transform:GetWorldPosition()
        if (rt.tx - tx) ^ 2 + (rt.tz - tz) ^ 2 <= 16 and reachable(tg) and test(tg) then return tg end
    end
    local clear, cd
    local rest = {}
    for _, e in ipairs(TheSim:FindEntities(x, y, z, r, must, cant or FIND_NOT)) do
        if not task.skip[e] and e:IsValid() and reachable(e) and not S.noWay(inst, e) and test(e) then
            local d = distSq(inst, e)
            -- (the nearest it can walk straight to: no water, no wall between)
            local ex, _, ez = e.Transform:GetWorldPosition()
            if S.clearLine(inst, x, z, ex, ez) then
                if not cd or d < cd then clear, cd = e, d end
            else
                rest[#rest + 1] = {e = e, d = d, x = ex, z = ez}
            end
        end
    end
    if clear then return clear end
    -- (none straight ahead: the nearest with a way round the water - see S.wayTo; a few are tried, no more)
    table.sort(rest, function(a, b) return a.d < b.d end)
    for i = 1, math.min(#rest, 6) do
        if S.wayTo(inst, rest[i].x, rest[i].z) then return rest[i].e end
    end
    return nil
end

-- an item in the pack (or in a hand) that test takes
function T.packItem(inst, test)
    local I = inst.components.inventory
    for _, it in ipairs(S.slots(inst)) do
        if test(it) then return it end
    end
    for _, it in pairs(I.equipslots) do
        if test(it) then return it end
    end
end

function T.packByTerm(inst, term, test)
    term = norm(term)
    -- (the one of that very name before one whose name only holds the word)
    return (not ANY[term] and T.packItem(inst, function(it) return (not test or test(it)) and T.exact(it, term) end))
        or T.packItem(inst, function(it) return (not test or test(it)) and T.matches(it, term) end)
end

-- a tool for a kind of work, in hand (equipped now if it was in the pack)
function T.tool(inst, action)
    local I = inst.components.inventory
    local function can(it) return it.components.tool ~= nil and it.components.tool:CanDoAction(action) end
    local held = I:GetEquippedItem(EQUIPSLOTS.HANDS)
    if held and can(held) then return held end
    local it = T.packItem(inst, can)
    if it then
        -- (a burning light in that hand, at night, and no fire by it: putting it away is Charlie's - live run 1,
        --  2026-11-19: Willow's chopping took the axe up again every time the dark reflex lit her torch)
        if held and held.components.burnable and held.components.burnable:IsBurning() and TheWorld.state.isnight then
            local x, y, z = inst.Transform:GetWorldPosition()
            local lit = false
            for _, e in ipairs(TheSim:FindEntities(x, y, z, 8.5, {"campfire"}, {"INLIMBO"})) do
                local r = inst.components.aivneeds.FireReach(e)
                if r > 0 and inst:GetDistanceSqToInst(e) <= (r - 0.5) ^ 2 then lit = true break end
            end
            if not lit then return nil, "light" end
        end
        I:Equip(it)
        return it
    end
end

-- ------------------------------------------------------------------------------------------------ running a task

-- drop whatever it was about to do. An action it is still WALKING to sits in the locomotor, not on the villager:
-- inst:ClearBufferedAction() doesn't touch that one and locomotor:Stop() keeps it, so the pair left the old action
-- in place with nowhere to walk - and T.step, seeing an action in hand, waited on it for ever. (That was the user's
-- "gathering sapling" freeze, 2026-11-17: anything that interrupted a walk - a new task, someone speaking - did it.)
function T.halt(inst)
    local v = inst.aiv
    if v then v.halting = true end                      -- (an action dropped here didn't fail: see act)
    inst:ClearBufferedAction()
    inst.components.locomotor:Clear()
    inst.components.locomotor:Stop()
    if v then v.halting = nil end
end

function T.start(inst, task)
    local v = inst.aiv
    task.t0, task.n, task.skip = now(), 0, {}
    v.task = task
    T.halt(inst)
    if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
    return task
end

function T.stop(inst)
    local v = inst.aiv
    if v.task then
        v.task = nil
        T.halt(inst)
        if inst.sg:HasStateTag("resting") then inst.sg:GoToState("idle") end
    end
end

function T.finish(inst, text, failed)
    local v = inst.aiv
    local task = v.task
    if not task then return end
    v.task = nil
    T.halt(inst)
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
    if tg and tg:IsValid() then return (v.kite and "kiting " or "fighting ") .. S.nameOf(tg) end
    if v.task then return v.task.label end
    local leader = inst.components.follower:GetLeader()
    if leader then return "following " .. S.nameOf(leader) end
    if v.chase and v.chase:IsValid() then return "following " .. S.nameOf(v.chase) end
    return nil
end

-- ROUND THE WATER: with water on the straight line to (px, pz), the next stretch of the way on foot (S.route) is
-- walked instead. true: it is on that way (nothing else to do this step); false: the line is clear - go on as
-- usual; nil: there is no way
-- keep (the brain's own walks, to a foe or to someone followed): a way once begun is walked to its end though the
-- line comes clear on the way - at the head of an inlet "clear" comes and goes with every step, and the walk below
-- this one (the game's chase) and this one took turns: 45 s to a rabbit 24 m off and never there, the suite of
-- 2026-12-03
function T.roundWater(inst, task, px, pz, keep)
    local x, _, z = inst.Transform:GetWorldPosition()
    local held = keep and task.route and (task.route.tx - px) ^ 2 + (task.route.tz - pz) ^ 2 <= 16 and now() - task.route.t < 60
    if not held and S.clearLine(inst, x, z, px, pz) then task.route = nil return false end
    -- (the user, 2026-11-19, the evening this was written: "wolfgang is stuck. it just goes back and forth between
    --  fire and picking up seed" - one gather call, a minute of it. Run as a test, tools/devtest/shoreseeds.lua: 131
    --  turns to and fro and no seed. The game calls a line "not clear" when it clips a corner of a jagged coast,
    --  though all of it is land; the last stretch to the seed was never "clear", so from the last waypoint the
    --  farthest one it could see was the one BEHIND it - and from there the last one again. Three rules now:
    --  the last 6 m are walked straight; a way is only ever followed FORWARD; and with nothing ahead to walk to,
    --  it goes straight - what truly can't be reached is given up by the watch on walks that get no nearer)
    if (px - x) ^ 2 + (pz - z) ^ 2 < 36 then task.route = nil return false end
    local r = task.route
    if not (r and (r.tx - px) ^ 2 + (r.tz - pz) ^ 2 <= 16 and now() - r.t < 60) then
        r = S.route(inst, px, pz)
        task.route = r
        if not r then return nil end
        r.k = 1
    end
    -- the farthest spot of the way AHEAD that it can walk straight to (the last of them is the thing itself: not that)
    local last = #r.pts - 1
    local wk
    for k = last, r.k, -1 do
        if S.clearLine(inst, x, z, r.pts[k].x, r.pts[k].z) then wk = k break end
    end
    -- (none of them "clear" - at the head of an inlet every line clips a corner of water: the NEXT spot of the way
    --  all the same, which is the tile beside this one, land by the flood. Going straight for the thing here was
    --  the walk into the water: the suite of 2026-12-03, tools/devtest/roundwater.lua, a gather round a 100 m inlet
    --  given up half way as "no way")
    if not wk then wk = math.min(r.k, last) end
    if wk < 1 then return false end
    if (r.pts[wk].x - x) ^ 2 + (r.pts[wk].z - z) ^ 2 < 2.25 then
        if wk >= last then                                      -- (at the last spot before the thing: straight on)
            if keep then task.route = nil end
            return false
        end
        wk = wk + 1                                             -- (on to the next: neighbouring land, by the flood)
    end
    r.k = wk
    local wp = r.pts[wk]
    if r.wp ~= wp or not inst.sg:HasStateTag("moving") then
        r.wp = wp
        inst.components.locomotor:GoToPoint(Vector3(wp.x, 0, wp.z), nil, true)
    end
    return true
end

local function act(inst, task, target, action, invobject, onOk)
    if target and target:IsValid() and target.Transform and not (target.components.inventoryitem and target.components.inventoryitem:IsHeld()) then
        local tx, _, tz = target.Transform:GetWorldPosition()
        local round = T.roundWater(inst, task, tx, tz)
        if round then task.target = target return end
        if round == nil then
            task.skip[target] = true
            S.markNoWay(inst, target)
            task.blocked, task.blockedName = (task.blocked or 0) + 1, S.nameOf(target)
            return
        end
    end
    local ba = BufferedAction(inst, target, action, invobject)
    -- (a burning fire place is fed and cooked on from where it leaves them cool, not from beside it: every feeding
    --  and every cooking was a walk into its heat and a step back out - the user, 2026-11-19: "they should not go
    --  back and forth to flames like that")
    if target and target:IsValid() and S.isFirePlace(target) and target.components.fueled and not target.components.fueled:IsEmpty() then
        ba.distance = math.max(ba.distance or 0, T.fireNear(inst, target))
    end
    ba:AddSuccessAction(function()
        task.n = task.n + 1
        if onOk then onOk() end
    end)
    ba:AddFailAction(function()
        if inst.aiv and inst.aiv.halting then return end        -- (dropped by T.halt: interrupted, not failed)
        if target then task.skip[target] = true end
        task.fails = (task.fails or 0) + 1
    end)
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
    -- (water on the line: the way round it, a stretch at a time)
    local round = T.roundWater(inst, task, pos.x, pos.z)
    if round == nil then
        task.walk = nil
        T.finish(inst, ("you could not get there: water is in the way, and there is no way round it on foot within %d m"):format(S.FLOOD_TILES * 4), true)
        return false
    elseif round then
        if task.walk then task.walk.bestT = now() end
        return false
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
    local L = inst.components.locomotor
    if ba and ba == L.bufferedaction and L.dest == nil then    -- (an action to walk to, and nowhere to walk: a hit
        T.halt(inst)                                            -- or a stagger stopped it mid-way. Start it over)
        ba = nil
    end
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
                T.halt(inst)
                if task.repushed == tg or not tg then
                    if tg then task.skip[tg] = true end
                    task.fails = (task.fails or 0) + 1
                else
                    task.repushed = tg
                end
                return
            end
        end
        -- (walking and no nearer for 4 s: the way is shut - water, a wall. That one is given up at once)
        local tg = task.target
        if tg and tg:IsValid() and inst.sg:HasStateTag("moving") then
            local d = math.sqrt(inst:GetDistanceSqToInst(tg))
            if not task.prog or task.prog.tg ~= tg or d < task.prog.d - 1 then task.prog = {tg = tg, d = d, t = t}
            elseif t - task.prog.t > 4 then
                task.skip[tg] = true
                S.markNoWay(inst, tg)
                task.blocked, task.blockedName = (task.blocked or 0) + 1, S.nameOf(tg)
                task.prog = nil
                T.halt(inst)
                return
            end
        end
        if t - (task.actT or t) > 10 then                   -- (it never got there: that one is given up)
            if task.target then task.skip[task.target] = true end
            T.halt(inst)
        end
        return
    end
    task.stillT = nil
    if (task.blocked or 0) >= 3 then
        T.finish(inst, ("you could not get to the %s: water or something else is in the way, and you found no way round from here"):format(
            tostring(task.blockedName)), true)
        return
    end
    if (task.fails or 0) >= 6 then
        T.finish(inst, "you gave up " .. task.label .. ": it kept failing", true)
        return
    end
    local h = T.H[task.kind]
    if h then h(inst, task) else T.finish(inst, "nothing to do", true) end
end

-- ------------------------------------------------------------------------------------------------ the tasks

local packFull = S.packFull         -- (the pack and a worn backpack)
T.slots = S.slots

-- A DISH READY in a crock pot, or something dried on a rack: taken with gather (by the thing's name, or the dish's)
-- (a drying rack is a container of three hooks - the game's dryingrack: meat put on it dries where it hangs, and
--  what no longer can be dried is done)
function T.rackDone(e)
    local box = e.components.dryingrack ~= nil and e.components.container
    if not box then return nil end
    for slot = 1, box:GetNumSlots() do
        local it = box:GetItemInSlot(slot)
        if it and not it.components.dryable then return it, slot end
    end
end
function T.rackFree(e)
    local box = e.components.dryingrack ~= nil and e.components.container
    if not box then return false end
    for slot = 1, box:GetNumSlots() do if not box:GetItemInSlot(slot) then return slot end end
    return false
end
function T.ready(e)
    return (e.components.stewer ~= nil and e.components.stewer:IsDone()) or T.rackDone(e) ~= nil
end
function T.readyName(e)
    local p = e.components.stewer and e.components.stewer.product
    if not p then local it = T.rackDone(e) p = it and it.prefab end
    return p and (STRINGS.NAMES[string.upper(p)] or p) or ""
end
function T.matchesName(name, term)
    name, term = tostring(name):lower(), tostring(term):lower()
    return name ~= "" and term ~= "" and (name:find(term, 1, true) ~= nil or term:find(name, 1, true) ~= nil)
end

-- WHY NOT (the audit, 2026-11-18): there is a thing of that name in view and it can't be gathered - it lies in the
-- water, it is picked bare, it is shut (a mushroom outside its hour), it is a tree or a rock or alive. The reason,
-- or nil when there is no such thing near at all
function T.whyNot(inst, term)
    local x, y, z = inst.Transform:GetWorldPosition()
    local best, bd, bhow
    for _, e in ipairs(TheSim:FindEntities(x, y, z, C.SEARCH, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager"})) do
        local ok, how = false, nil
        if e:IsValid() and e.components.inspectable then ok, how = T.matches(e, term) end
        if ok then
            local d = inst:GetDistanceSqToInst(e)
            if not bd or d < bd then best, bd, bhow = e, d, how end
        end
    end
    if not best then return nil end
    local e, name = best, S.nameOf(best)
    -- (asked for what a rock or a tree gives, by that thing's name - "gather flint" beside a boulder: none lies
    --  loose; the answer was "Gold Vein Boulder is rock", as if it had asked for the boulder)
    local wk0 = e.components.workable
    local a0 = wk0 and wk0:CanBeWorked() and wk0:GetWorkAction()
    if bhow == "gives" and (a0 == ACTIONS.MINE or a0 == ACTIONS.CHOP) then
        local ex, _, ez = e.Transform:GetWorldPosition()
        return ("no %s lies loose within %d m of you. The %s %d m %s gives it when %s"):format(term, C.SEARCH, name, math.floor(math.sqrt(bd) + 0.5),
            S.dir(ex - x, ez - z), a0 == ACTIONS.MINE and "broken with a pickaxe (mine)" or "felled with an axe (chop)")
    end
    local pk, wk = e.components.pickable, e.components.workable
    if S.outOfReach(e) then return ("the %s you see is in the water: out of reach on foot"):format(name) end
    if S.cutOff(inst, e) then
        return ("the %s you see is across water: there is no way to it on foot within %d m of you"):format(name, S.FLOOD_TILES * 4)
    end
    if e.components.burnable and e.components.burnable:IsBurning() then return ("the %s is on fire: it can't be picked up"):format(name) end
    if e.components.trap and not e.components.trap.issprung then
        return ("the %s here is set %s and has caught nothing yet: it is taken when it has sprung"):format(name,
            S.onRabbitHole(e) and "on a rabbit hole" or "in the open, on no rabbit hole (set_trap moves it onto a rabbit hole you see)")
    end
    if pk and not pk:CanBePicked() then
        -- (one with something on it further off than a task looks, and still in sight: where)
        local far, fd
        for _, o in ipairs(TheSim:FindEntities(x, y, z, 64, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager"})) do
            local p = o.components.pickable
            if p and p:CanBePicked() and p.caninteractwith ~= false and o.components.inspectable and T.matches(o, term) and not S.outOfReach(o) then
                local d = inst:GetDistanceSqToInst(o)
                if not fd or d < fd then far, fd = o, d end
            end
        end
        local fx, fz
        if far then fx, _, fz = far.Transform:GetWorldPosition() end
        return ("the %s here is picked bare: nothing on it until it grows back%s"):format(name, far
            and (". The nearest with something on it is %d m %s: further than the %d m a task looks, go nearer first"):format(
                math.floor(math.sqrt(fd) + 0.5), S.dir(fx - x, fz - z), C.SEARCH) or "")
    end
    if pk and pk.caninteractwith == false then
        local open = type(e.data) == "table" and e.data.open_time
        return ("the %s here cannot be picked now: %s"):format(name, open and ("it is closed in the ground and opens only at " .. open) or "it is closed")
    end
    local a = wk and wk:CanBeWorked() and wk:GetWorkAction()
    if a == ACTIONS.CHOP then return ("%s is a tree: it is felled with an axe (chop), which gives its wood and what else it drops"):format(name) end
    if a == ACTIONS.MINE then return ("%s is rock: it is broken with a pickaxe (mine)"):format(name) end
    -- (an Evergreen Sapling is a young tree, not the sapling twigs grow on: "gather Sapling" was answered with "dig")
    if a == ACTIONS.DIG and e.prefab:find("_sapling", 1, true) then
        return ("%s is a young tree, not a sapling that bears twigs: there is nothing to gather on it; it grows into a tree to chop"):format(name)
    end
    if a == ACTIONS.DIG and e.prefab == "rabbithole" then return ("%s is where a rabbit lives: a trap set on it catches the rabbit (set_trap)"):format(name) end
    if a == ACTIONS.DIG then return ("%s is dug up with a shovel (dig), not gathered by hand"):format(name) end
    if e.components.health and not e.components.health:IsDead() then return ("%s is alive: it is not gathered (it can be fought: attack)"):format(name) end
    if e:HasTag("structure") then return ("%s is a building, not something to gather"):format(name) end
    return nil
end

-- set_trap: a trap from the pack onto the nearest rabbit hole in sight (one with no trap on it yet), or where it
-- stands; dropped, the game's trap sets itself
local function holeFree(e)
    if e.prefab ~= "rabbithole" then return false end
    local hx, _, hz = e.Transform:GetWorldPosition()
    -- (not a trap in a pack: one carried by a villager standing at the hole made the hole "taken" - Wendy, 1.7 m from
    --  the only hole with her trap, was told there was none without a trap. The Workshop pictures' scene, 2026-12-03)
    for _, o in ipairs(TheSim:FindEntities(hx, 0, hz, 2, nil, {"INLIMBO"})) do if o.components.trap then return false end end
    return true
end
function T.freeHole(inst, task) return T.find(inst, task or {skip = {}}, C.SEARCH, holeFree) end
-- a trap lying set in the open: on no rabbit hole, nothing in it
function T.strayTrap(inst)
    return T.find(inst, {skip = {}}, C.SEARCH, function(e)
        local tr = e.components.trap
        return tr ~= nil and not tr.issprung and e.components.inventoryitem ~= nil and not S.onRabbitHole(e)
    end)
end
T.H.trap = function(inst, task)
    local I = inst.components.inventory
    local trap = T.packItem(inst, function(i) return i.components.trap ~= nil end)
    if not trap and task.move then
        -- (the trap set in the open, taken up first)
        local m = task.move
        local tr = m:IsValid() and m.components.trap
        if not tr or m.components.inventoryitem:IsHeld() then T.finish(inst, "the trap you went for is no longer there", true) return end
        if tr.issprung then T.finish(inst, "the trap has sprung meanwhile: gather trap takes what is in it", true) return end
        if not walk(inst, task, m:GetPosition(), 1.8) then return end
        I:GiveItem(m)
        task.move, task.moved = nil, true
        return
    end
    if not trap then T.finish(inst, "you no longer carry a trap", true) return end
    if task.spot == nil then
        local hole = not task.here and T.freeHole(inst, task)
        if not hole and not task.here then
            T.finish(inst, ("you see no rabbit hole without a trap on it within %d m now: the trap is in your pack"):format(C.SEARCH), true)
            return
        end
        local p = (hole or inst):GetPosition()
        task.spot, task.onHole = {x = p.x, z = p.z}, hole and true or false
    end
    if not walk(inst, task, task.spot, 1.6) then return end
    I:DropItem(trap, false, false, Vector3(task.spot.x, 0, task.spot.z))
    local tr = trap.components.trap
    if tr and not tr.isset then tr:Set() end
    local baited
    if task.bait ~= "" and tr then
        local b = T.packItem(inst, function(i) return i.components.bait ~= nil and T.matches(i, task.bait) end)
        if b then
            local one = I:RemoveItem(b, false)
            if one then tr:SetBait(one) baited = S.nameOf(one) end
        end
    end
    T.finish(inst, ("%s%s%s. Take the catch with gather trap"):format(
        task.moved and "you took up the trap that was set in the open and " or "you ",
        task.onHole and "set the trap right on a rabbit hole: the rabbit that lives there steps into it when it comes out by day"
            or "set the trap where you stand, in the open: it catches only a small animal that happens to walk into it",
        baited and (", baited with " .. baited) or (task.bait ~= "" and ", with no bait: you carry nothing of that name that lures" or "")))
end

-- what a sprung trap held, taken out: the game gives the animal alive; it becomes what it drops, there and then
local function emptyTrap(inst, trap)
    local tr = trap.components.trap
    local caught = {}
    for _, p in ipairs(tr.lootprefabs or {}) do caught[p] = true end
    tr:Harvest(inst)
    local I, got = inst.components.inventory, {}
    for _, it in ipairs(S.slots(inst)) do
        if it and caught[it.prefab] and it.components.health and it.components.lootdropper then
            local animal = S.nameOf(it)
            local n = it.components.stackable and it.components.stackable:StackSize() or 1
            local loot = it.components.lootdropper:GenerateLoot() or {}
            I:RemoveItem(it, true)
            it:Remove()
            local names = {}
            for _ = 1, n do
                for _, p in ipairs(loot) do
                    local m = SpawnPrefab(p)
                    if m then names[#names + 1] = S.nameOf(m) I:GiveItem(m) end
                end
            end
            got[#got + 1] = ("%s%s, now %s in your pack"):format(animal, n > 1 and (" x" .. n) or "", #names > 0 and table.concat(names, ", ") or "nothing")
        end
    end
    local left = trap:IsValid() and trap.components.finiteuses and trap.components.finiteuses:GetUses()
    return (#got > 0 and ("the trap held " .. table.concat(got, "; ")) or "the trap was sprung and empty")
        .. (left and (" - the trap is set again, " .. left .. " catches left in it") or " - the trap is worn out and gone")
end

-- gather: pick what grows, pick up what lies there
T.H.gather = function(inst, task)
    if task.n >= task.want then T.finish(inst, ("you gathered %s (%d)%s"):format(task.term, task.n, task.note and (": " .. task.note) or "")) return end
    -- (task.all: EVERYTHING within task.radius of where it stood when it began - what lies on the ground and what
    --  can be picked - until nothing is left there or the pack is full. The user, 2026-11-17: "can they have a
    --  function that picks up everything within an area?")
    local function wanted(e)
        if not task.all then return T.matches(e, task.term) end
        return e:GetDistanceSqToPoint(task.at.x, 0, task.at.z) <= task.radius * task.radius
    end
    local function takeable(e)
        if T.ready(e) then return wanted(e) or (not task.all and T.matchesName(T.readyName(e), task.term)) end
        -- (a trap: taken when it is sprung; one that is set and waiting is left where it is)
        if e.components.trap then return e.components.trap.issprung and wanted(e) end
        if e.components.pickable then
            return e.components.pickable:CanBePicked() and e.components.pickable.caninteractwith ~= false and wanted(e)
        end
        local it = e.components.inventoryitem
        return it ~= nil and not it:IsHeld() and it.canbepickedup and wanted(e)
            and not packFull(inst, e.prefab)
    end
    -- (everything: first what must not be left lying - meat an animal would take, gold, tools - then the rest)
    local r = task.all and (task.radius * 2 + 4) or C.SEARCH
    local target = (task.all and T.find(inst, task, r, function(e) return S.important(e) and takeable(e) end)) or T.find(inst, task, r, takeable)
    if not target and task.all then
        if task.n > 0 then
            T.finish(inst, ("you picked up %d things: %s"):format(task.n, packFull(inst)
                and ("your pack is full (store, drop, eat or use something to take more)." .. S.fullNote(inst)) or ("nothing more within " .. task.radius .. " m")))
        elseif packFull(inst) then T.finish(inst, "your pack is full: drop, store, eat or use something." .. S.fullNote(inst), true)
        else T.finish(inst, ("there is nothing to pick up within %d m"):format(task.radius), true) end
        return
    end
    if not target then
        if packFull(inst) then T.finish(inst, "your pack is full: drop, store, eat or use something." .. S.fullNote(inst), task.n == 0)
        elseif task.n > 0 then T.finish(inst, ("you gathered %s (%d): %s"):format(task.term, task.n, task.note or ("no more within " .. C.SEARCH .. " m")))
        else
            -- (one is there and can't be had: why, not "you see none")
            local why = T.whyNot(inst, task.term)
            if why then T.finish(inst, why, true) return end
            T.finish(inst, ("there is no %s within %d m of you. There may be some further off: explore with look_for walks a direction until you see some, up to %d m (or go to a place you pinned, or ask the others where they saw some)"):format(task.term, C.SEARCH, C.EXPLORE_FOR), true)
        end
        return
    end
    if target.components.trap then
        if walk(inst, task, target:GetPosition(), 1.8) then
            task.note = emptyTrap(inst, target)
            task.n = task.n + 1
            task.skip[target] = true
        end
        return
    end
    if target.components.dryingrack then
        -- (off the rack by hand: walk up, take what is done)
        task.rack = target
        if walk(inst, task, target:GetPosition(), 2.6) then
            local it, slot = T.rackDone(target)
            while it do
                inst.components.inventory:GiveItem(target.components.container:RemoveItemBySlot(slot))
                task.n = task.n + 1
                it, slot = T.rackDone(target)
            end
            task.skip[target] = true
        end
        return
    end
    if target.prefab == "mandrake_planted" and not TheWorld.state.isday then
        T.finish(inst, "a mandrake pulled at dusk or at night wakes and follows whoever pulled it: it does not go in the pack. By day it is picked like anything else", task.n == 0)
        return
    end
    act(inst, task, target, T.ready(target) and ACTIONS.HARVEST or (target.components.pickable and ACTIONS.PICK or ACTIONS.PICKUP))
end

local LOOT = {
    chop = {log = true, pinecone = true, twigs = true, acorn = true, charcoal = true, livinglog = true, palmcone_scale = true},
    mine = {rocks = true, flint = true, nitre = true, goldnugget = true, marble = true, moonrocknugget = true, ice = true,
        redgem = true, bluegem = true},
    dig = {dug_berrybush = true, dug_berrybush2 = true, dug_berrybush_juicy = true, dug_grass = true, dug_sapling = true,
        berries = true, berries_juicy = true, cutgrass = true, twigs = true},
}
-- WHAT A SHOVEL TAKES OUT WHOLE, to be planted again (the user, 2026-11-20: "starvation comes from them not establishing
-- a sustainable food harvesting practices"): the plants that give a "dug" thing. Not a rabbit hole (dug, it is gone,
-- and its rabbits with it), not a grave, not a stump
T.DUG = {berrybush = true, berrybush2 = true, berrybush_juicy = true, grass = true, sapling = true}
function T.plantable(it) return it.components.deployable ~= nil and it:HasTag("deployedplant") end
local function plantablesNote(inst)
    local t, seen = {}, {}
    for _, it in ipairs(S.slots(inst)) do
        if it and T.plantable(it) and not seen[it.prefab] then
            seen[it.prefab] = true
            t[#t + 1] = ("%s x%d"):format(S.nameOf(it), select(2, inst.components.inventory:Has(it.prefab, 1)))
        end
    end
    return #t > 0 and (". To plant, in your pack: " .. table.concat(t, ", ") .. " (plant)") or ""
end
local WORK = {
    chop = {action = "CHOP", tool = "an axe (1 twigs + 1 flint)", verb = "chopped", thing = "tree"},
    mine = {action = "MINE", tool = "a pickaxe (2 twigs + 2 flint)", verb = "mined", thing = "rock"},
    dig = {action = "DIG", tool = "a shovel (2 twigs + 2 flint, at a Science Machine)", verb = "dug up", thing = "plant",
        only = function(e) return T.DUG[e.prefab] == true end, after = plantablesNote},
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
            T.finish(inst, ("you %s %d %s%s"):format(W.verb, task.done, W.thing, task.done == 1 and "" or "s") .. (W.after and W.after(inst) or ""))
            return
        end
        local tool, why = T.tool(inst, action)
        if not tool then
            T.finish(inst, why == "light" and ("you stopped: the %s in your hand is your only light, and this work wants %s in that hand. By a burning fire both hands are free"):format(
                    S.nameOf(inst.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)), W.tool)
                or ("you have no tool for that any more: you need %s"):format(W.tool), (task.done or 0) == 0)
            return
        end
        local target = (tg and tg:IsValid() and task.working and tg) or T.find(inst, task, C.SEARCH, function(e)
            local w = e.components.workable
            return w ~= nil and w:CanBeWorked() and w:GetWorkAction() == action and (not task.term or T.matches(e, task.term))
                and (not W.only or W.only(e))
        end)
        if not target then
            local thing = task.term and ('%s of the kind "%s"'):format(W.thing, task.term) or W.thing
            if (task.done or 0) > 0 then T.finish(inst, ("you %s %d: no more %ss within %d m"):format(W.verb, task.done, W.thing, C.SEARCH)
                .. (task.term and (' of the kind "%s"'):format(task.term) or "") .. (W.after and W.after(inst) or ""))
            else T.finish(inst, ("there is no %s within %d m of you. There may be some further off: explore with look_for walks a direction until you see one, up to %d m"):format(thing, C.SEARCH, C.EXPLORE_FOR), true) end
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
T.H.dig = workTask("dig")

-- PLANT: what was dug up (or a pine cone, a birchnut) into the ground again - at the camp's edge, clear of where the
-- buildings go and of any fire place (a campfire sets alight what grows within 4 m of it), the next ones beside the
-- first; with no camp, or "here", around where it stands
T.PLANT_FROM_FIRE = 7
-- "Berry Bush x2, Sapling" of a tally {name = count, [i] = name}
local function tally(t, name)
    if not t[name] then t[name] = 0; t[#t + 1] = name end
    t[name] = t[name] + 1
end
local function tallied(t)
    local out = {}
    for i, name in ipairs(t) do out[i] = t[name] > 1 and ("%s x%d"):format(name, t[name]) or name end
    return table.concat(out, ", ")
end
local function plantSpot(inst, item, here, first)
    local camp = (not here and inst.aiv.mem.knowsCamp) and Village.camp() or nil
    local centre = first or camp or inst:GetPosition()
    for try = 1, 40 do
        local r = first and (2.2 + math.random() * (2 + try * 0.2)) or camp and (C.CAMP_RADIUS - 5 + math.random() * 9) or (2 + math.random() * 5)
        local off = FindWalkableOffset(centre, math.random() * 2 * PI, r, 10, true, false)
        if off then
            local pt = centre + off
            if #TheSim:FindEntities(pt.x, 0, pt.z, T.PLANT_FROM_FIRE, {"campfire"}, {"INLIMBO"}) == 0
                and item.components.deployable:CanDeploy(pt, nil, inst) then return pt end
        end
    end
end
T.H.plant = function(inst, task)
    local function item() return T.packByTerm(inst, task.term, T.plantable) end
    local function told()
        local s = ("you planted %s"):format(task.names and tallied(task.names) or "nothing")
        if task.first then
            local camp = inst.aiv.mem.knowsCamp and Village.camp() or nil
            if camp then s = s .. (", %d m from the camp's fire place"):format(math.sqrt((camp.x - task.first.x) ^ 2 + (camp.z - task.first.z) ^ 2) + 0.5) end
        end
        if task.barren then
            s = s .. (". Moved, %s bears nothing until it is fertilized once (fertilize: manure or rot from your pack); when each bears is said with it under 'Things around you'"):format(tallied(task.barren))
        end
        return s
    end
    if task.n >= task.want then T.finish(inst, told()) return end
    local it = item()
    if not it then T.finish(inst, task.n > 0 and (told() .. ". You carry no more of it") or "you no longer carry that", task.n == 0) return end
    if (task.fails or 0) >= 3 then T.finish(inst, (task.n > 0 and (told() .. ". ") or "") .. "the ground here did not take the rest: nothing was planted", task.n == 0) return end
    if not task.spot then
        task.spot = plantSpot(inst, it, task.here, task.first)
        if not task.spot then T.finish(inst, (task.n > 0 and (told() .. ". ") or "") .. "you found no free ground to plant on here", task.n == 0) return end
    end
    -- (from 3 m: the game takes no plant where somebody stands - a villager is no player to it, and its own feet
    --  on the spot were "the ground did not take it", three times, in the first scene)
    if not walk(inst, task, task.spot, 3) then return end
    local spot = task.spot
    work(inst, 1, function()
        local it2 = item()
        if not it2 then return end
        task.spot = nil
        local pt = Vector3(spot.x, 0, spot.z)
        local name = S.nameOf(it2)
        local one = inst.components.inventory:RemoveItem(it2)
        if not one then return end
        if one.components.deployable:Deploy(pt, inst) then
            task.n = task.n + 1
            task.first = task.first or pt
            task.names = task.names or {}
            tally(task.names, name)
            for _, e in ipairs(TheSim:FindEntities(pt.x, 0, pt.z, 0.6)) do
                local pk = e.components.pickable
                if pk and pk:IsBarren() then
                    task.barren = task.barren or {}
                    tally(task.barren, name)
                end
            end
        else
            inst.components.inventory:GiveItem(one)
            task.fails = (task.fails or 0) + 1
        end
    end)
end

-- FERTILIZE: manure or rot from the pack onto what is barren or withered (a berry bush or a grass tuft that was
-- moved bears nothing until then), the nearest first, while there is fertilizer and something that needs it
T.H.fertilize = function(inst, task)
    local function fert() return T.packItem(inst, function(i) return i.components.fertilizer ~= nil end) end
    local function told() return ("you fertilized %s: each grows again now, and when it bears is said with it under 'Things around you'"):format(task.names and tallied(task.names) or "nothing") end
    if not fert() then
        T.finish(inst, task.n > 0 and (told() .. ". You carry no more fertilizer") or "you carry no fertilizer any more", task.n == 0)
        return
    end
    local target = T.find(inst, task, C.SEARCH, function(e)
        local pk = e.components.pickable
        return pk ~= nil and pk:CanBeFertilized() and (not task.term or T.matches(e, task.term))
    end)
    if not target then
        T.finish(inst, task.n > 0 and (told() .. (". Nothing more within %d m needs it"):format(C.SEARCH))
            or ("nothing within %d m of you needs fertilizer: only a plant that is barren or withered does (it says so under 'Things around you')"):format(C.SEARCH), task.n == 0)
        return
    end
    if not walk(inst, task, target:GetPosition(), 1.8) then return end
    work(inst, 1, function()
        local f = fert()
        local pk = target:IsValid() and target.components.pickable
        task.skip[target] = true
        if not (f and pk and pk:CanBeFertilized()) then return end
        if pk:Fertilize(f, inst) then
            if f.components.fertilizer.OnApplied then f.components.fertilizer:OnApplied(inst, target) end
            task.n = task.n + 1
            task.names = task.names or {}
            tally(task.names, S.nameOf(target))
        end
    end)
end

local function edibleFor(inst, it)
    return it.components.edible ~= nil and inst.components.eater:CanEat(it)
end

-- the food in the pack it would rather eat: the most filling that does no harm
local function bestFood(inst)
    local best, bs
    local I = inst.components.inventory
    for _, it in ipairs(S.slots(inst)) do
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
    -- (as far as it sees: at 16 m it answered "you see no food on the ground" with food listed at 20 m)
    local ground = T.find(inst, task, C.FOCUS.calm.radius, function(e)
        local ii = e.components.inventoryitem
        return ii ~= nil and not ii:IsHeld() and ii.canbepickedup and edibleFor(inst, e) and T.matches(e, task.term)
    end)
    if ground then
        task.n = task.n - 1                                   -- (picking it up is not eating it)
        act(inst, task, ground, ACTIONS.PICKUP)
        return
    end
    if task.ate then task.n = task.want return end
    -- (the food named is not carried and is there to be picked: said so)
    if not any then
        local grows = T.find(inst, task, C.SEARCH, function(e)
            local pk = e.components.pickable
            return pk ~= nil and pk:CanBePicked() and pk.caninteractwith ~= false and T.matches(e, task.term)
        end)
        if grows and not T.packByTerm(inst, task.term) then
            T.finish(inst, ("you carry no %s; there is some to pick on a %s %d m away: gather it first"):format(task.term, S.nameOf(grows),
                math.floor(math.sqrt(inst:GetDistanceSqToInst(grows)) + 0.5)), true)
            return
        end
    end
    -- (it has the thing, and the thing is no food as it is: said so, with what a fire makes of it - a raw birchnut)
    local S = require "aivillagers/sense"
    local held = not any and T.packByTerm(inst, task.term)
    if held then
        local cooked = S.cookedNote(inst, held)
        T.finish(inst, ("%s can't be eaten as it is%s"):format(S.nameOf(held),
            cooked and (": " .. cooked .. " (cook)") or ": it is not food"), true)
        return
    end
    if any then
        -- (nothing to eat as it is - and something a fire would make food of?)
        local raw = T.packItem(inst, function(i) return S.cookedNote(inst, i) ~= nil end)
        if raw then
            T.finish(inst, ("you have nothing that can be eaten as it is; %s: %s (cook)"):format(S.nameOf(raw), S.cookedNote(inst, raw)), true)
            return
        end
    end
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

-- HOW HOT A SPOT IS, as the game's temperature reckons it: every heater within 10 m gives its heat falling off with
-- the square of the distance to nothing at 10 m, and a body there settles at the mean of the air and the heats above
-- it. Over 70 degrees it burns. (Two fires side by side are far hotter than one - live run 6.)
function T.heatAt(inst, x, z)
    local amb = (GetTemperatureAtXZ and GetTemperatureAtXZ(x, z)) or TheWorld.state.temperature or 20
    local hs = {}
    for _, e in ipairs(TheSim:FindEntities(x, 0, z, 10, {"HASHEATER"}, {"INLIMBO"})) do
        local h = e.components.heater
        if h and e ~= inst and (not h.IsExothermic or h:IsExothermic()) then
            local ok, val = pcall(h.GetHeat, h, inst)
            if ok and type(val) == "number" and val > 0 then
                local ex, _, ez = e.Transform:GetWorldPosition()
                local f = 1 - ((ex - x) ^ 2 + (ez - z) ^ 2) / 100
                if f > 0 then hs[#hs + 1] = val * f end
            end
        end
    end
    table.sort(hs, function(a, b) return a > b end)
    local temp, sum, n = amb, 0, 0
    for _, hf in ipairs(hs) do
        if hf > (amb + sum + hf) / (n + 2) then sum, n = sum + hf, n + 1; temp = (amb + sum) / (n + 1) else break end
    end
    return temp, #hs
end

-- HOW NEAR TO GO TO A FIRE: the nearest spot on its way there that stays under 58 degrees - and never beyond the
-- fire's light (a small fire lights little, and the dark is worse than the heat)
-- (the user, 2026-11-19: "they keep repeating standing right next to the flames and then getting out of the way and
--  then back in". Three causes, one rule against them: 1. a spot was "cool" under 58 degrees and the reflex steps
--  back from 60 - T.COOL is now 10 under "hot", for the spot a task walks to AND the spot the reflex steps to;
--  2. the fire's light held them near by day and dusk too - it binds only at night; 3. go_to a fire by its name
--  ("first campfire") or to anyone or anything beside one stopped 3 m from it - T.H.go now stands off any burning
--  fire place where it ends)
T.COOL = 50
-- (and the reflex leaves a spot only from T.WARM up. The user, 2026-11-19, a picture of three of them "stepping back
--  from the heat" by day: "they're doing the fire back and forth dance AGAIN". My own doing, that day: the reflex was
--  made to leave any spot at T.COOL or over - the very line a task walks up to, and a walk ends a little past its
--  mark. So every arrival by a fire was a step back out, and the next call a walk back in. Two lines now, a metre
--  apart by a full fire: tasks stop outside T.COOL with T.FIRE_MARGIN to spare; the reflex moves only from T.WARM)
-- (five end to end runs, 2026-11-20: still 11 to 27 single steps back a run, by idle villagers on spots of 55 to 65
--  degrees - where a body never passes 65, and it burns from 70. The reflex now leaves only a spot that would
--  overheat it: 66 and up)
T.WARM = 66
T.FIRE_MARGIN = 0.7

-- A SPOT AWAY FROM SOMETHING - one way of stepping back for all of it (the user, 2026-11-19: "stepping back from
-- something can be a generic function that's useful in many situations"): the reflexes against heat and flames, and
-- the villager's own flee from anything it names. From where it stands, `walk` m straight away from (cx, cz); when
-- that spot is no ground to stand on, or `ok(x, z)` says no (not lit at night, still too hot), the same distance
-- turned aside by steps to either hand, up to a right angle. nil: no such spot.
function T.away(inst, cx, cz, walk, ok)
    local x, _, z = inst.Transform:GetWorldPosition()
    local dx, dz = x - cx, z - cz
    if dx * dx + dz * dz < 0.09 then dx, dz = 1, 0 end
    local base = math.atan2(dz, dx)
    for _, turn in ipairs({0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.57, -1.57}) do
        local px, pz = x + math.cos(base + turn) * walk, z + math.sin(base + turn) * walk
        if TheWorld.Map:IsPassableAtPoint(px, 0, pz) and (not ok or ok(px, pz)) then return Vector3(px, 0, pz) end
    end
    return nil
end
function T.fireNear(inst, fire)
    local fx, _, fz = fire.Transform:GetWorldPosition()
    local x, _, z = inst.Transform:GetWorldPosition()
    local dx, dz = x - fx, z - fz
    local l = math.sqrt(dx * dx + dz * dz)
    if l < 0.5 then dx, dz, l = 1, 0, 1 end
    local reach = inst.components.aivneeds.FireReach(fire)
    local lit = TheWorld.state.isnight and math.max(2.2, reach - 0.8) or 9
    for d = 2.2, 9, 0.4 do
        if d >= lit then return lit end
        if T.heatAt(inst, fx + dx / l * d, fz + dz / l * d) < T.COOL then return math.min(lit, d + T.FIRE_MARGIN) end
    end
    return lit
end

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

-- THE CROCK POT (the user, 2026-11-17: "how to use crock pots and other cooking tools"): task.items are four
-- prefabs from its pack (checked at the call). It walks to the pot, puts the four in and starts it; what comes out
-- is the game's own reckoning (cooking.CalculateRecipe), told with what the dish gives and when it is ready
local function foodLine(rec)
    if not rec then return "" end
    return (" (hunger %s, health %s, sanity %s)"):format(S.num(rec.hunger or 0), S.num(rec.health or 0), S.num(rec.sanity or 0))
end
T.H.pot = function(inst, task)
    local pot = task.pot
    local st = pot and pot:IsValid() and pot.components.stewer
    if not st or st:IsCooking() or st:IsDone() or not pot.components.container then
        T.finish(inst, "the crock pot is gone or in use", true)
        return
    end
    if not walk(inst, task, pot:GetPosition(), 2.6) then return end
    local I, box = inst.components.inventory, pot.components.container
    local have = {}
    for _, p in ipairs(task.items) do
        have[p] = (have[p] or 0) + 1
        local _, n = I:Has(p, have[p])
        if (n or 0) < have[p] then T.finish(inst, "you no longer have the four ingredients", true) return end
    end
    for slot = 1, box:GetNumSlots() do                          -- (what someone left in it comes out first)
        local left = box:RemoveItemBySlot(slot)
        if left then I:GiveItem(left) end
    end
    for _, p in ipairs(task.items) do
        local it = I:FindItem(function(i) return i.prefab == p end)
        local one = it and I:RemoveItem(it, false)
        if one then box:GiveItem(one) end
    end
    if not st:CanCook() then T.finish(inst, "the crock pot would not take the four ingredients", true) return end
    st:StartCooking(inst)
    local cooking = require "cooking"
    local rec = st.product and cooking.GetRecipe(pot.prefab, st.product)
    T.finish(inst, ("you put the four in the crock pot: it is cooking %s%s, ready in %d seconds. Take it out when it is done (gather crock pot); left in the pot it spoils in time")
        :format(st.product and (STRINGS.NAMES[string.upper(st.product)] or st.product) or "something", foodLine(rec), math.ceil(st:GetTimeToCook() or 0)))
end

-- THE DRYING RACK: meat from the pack hung on free racks near, one each
T.H.dry = function(inst, task)
    local DONE = "it takes a day or two (not while it rains). Take it when it is done (gather drying rack)"
    if task.n >= task.want then T.finish(inst, ("you hung %d to dry: %s"):format(task.n, DONE)) return end
    local it = T.packItem(inst, function(i) return i.components.dryable ~= nil and T.matches(i, task.term) end)
    local rack = it and T.find(inst, task, C.SEARCH, function(e) return T.rackFree(e) ~= false end)
    if it and rack then
        if not walk(inst, task, rack:GetPosition(), 2.6) then return end
        local one = inst.components.inventory:RemoveItem(it, false)
        if one and rack.components.container:GiveItem(one) then task.n = task.n + 1
        else
            if one then inst.components.inventory:GiveItem(one) end
            task.skip[rack] = true
        end
        return
    end
    if not (it and rack) then
        if task.n > 0 then
            T.finish(inst, ("you hung %d to dry: it takes a day or two (not while it rains). Take it when it is done (gather drying rack)"):format(task.n))
        elseif not it then T.finish(inst, "you have nothing that can be dried in your pack (meat, morsels, monster meat)", true)
        else T.finish(inst, "there is no free drying rack near: build one (drying rack), or wait for one to be done", true) end
        return
    end
end

local FUEL_ORDER = {"log", "pinecone", "twigs", "cutgrass", "charcoal", "boards", "rope", "petals"}
local function fuelItem(inst, fire)
    for _, p in ipairs(FUEL_ORDER) do
        local it = T.packItem(inst, function(i) return i.prefab == p end)
        if it and it.components.fuel and fire.components.fueled:CanAcceptFuelItem(it) then return it end
    end
end

-- (a fed fire against the night, in seconds: the long runs fed fires through every day and dusk "so it lasts the night")
local function fireWhen(fire)
    local left = S.burnLeft(fire)
    local clock = TheWorld.net and TheWorld.net.components.clock
    local when = ""
    if clock and clock.GetTimeUntilPhase then
        if TheWorld.state.isnight then when = ("; the night lasts %d more seconds"):format(clock:GetTimeUntilPhase("day"))
        else
            local _, hours = S.clock()
            when = ("; night falls in %d seconds%s"):format(clock:GetTimeUntilPhase("night"),
                (hours and hours.night) and (" and lasts %d"):format(hours.night * (TUNING.SEG_TIME or 30)) or "")
        end
    end
    return (left and (" and burns %s more"):format(S.span(left)) or "") .. when
end

T.H.fuel = function(inst, task)
    local fire = (task.fire and task.fire:IsValid() and task.fire) or firePlace(inst, task, false)
    if not fire then T.finish(inst, "there is no fire place near: build a campfire or a fire pit", true) return end
    task.fire = fire
    local pc = fire.components.fueled:GetPercent()
    if task.n >= task.want or pc >= (task.full or 0.92) then
        T.finish(inst, ("you fed the fire: it is at %d%%%s%s"):format(pc * 100, fireWhen(fire), S.fireSpread(fire, true)))
        return
    end
    local it = fuelItem(inst, fire)
    if not it then
        T.finish(inst, task.n > 0 and ("you fed the fire (now %d%%%s) and have no more fuel"):format(pc * 100, fireWhen(fire))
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

-- a telltale heart given to a dead villager's remains
T.H.revive = function(inst, task)
    local sk = task.ent
    if not sk or not sk:IsValid() then T.finish(inst, ("%s's remains are gone"):format(task.toName), true) return end
    local heart = T.packItem(inst, function(i) return i.prefab == "reviver" end)
    if not heart then T.finish(inst, "you have no telltale heart", true) return end
    if not walk(inst, task, sk:GetPosition(), 2.2) then return end
    inst:ForceFacePoint(sk.Transform:GetWorldPosition())
    inst.sg:GoToState("give_act", function()
        local sp = TheWorld.components.aivillagerspawner
        local one = heart.components.stackable and heart.components.stackable:Get(1) or heart
        local back = sp and sp:Revive(task.person, inst)
        if back then
            one:Remove()
            T.finish(inst, ("you gave the telltale heart to %s's remains: %s is alive again, with half their health and nothing in their pack"):format(task.toName, task.toName))
        else
            if one ~= heart then inst.components.inventory:GiveItem(one) end
            T.finish(inst, ("the heart did nothing: %s is not dead here"):format(task.toName), true)
        end
    end)
end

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
    -- (wherever it goes: when a fire place burns where the way ends, it stops where that fire leaves it cool)
    if not task.fireChecked then
        task.fireChecked = true
        for _, e in ipairs(TheSim:FindEntities(pos.x, 0, pos.z, 4, {"campfire"}, {"INLIMBO"})) do
            if e.components.fueled and not e.components.fueled:IsEmpty() then
                local need = T.fireNear(inst, e)
                local off = math.sqrt(e:GetDistanceSqToPoint(pos.x, 0, pos.z))
                if (task.near or 3) < need + off then
                    task.ent, task.pos, task.near = e, nil, need
                    pos = e:GetPosition()
                end
                task.fire = e
                break
            end
        end
    end
    if walk(inst, task, pos, task.near or 3) then
        local by = ""
        if task.fire and task.fire:IsValid() then
            by = (": %d m from the burning fire - nearer, it heats you past %d degrees (over 70 burns you)"):format(
                math.floor(math.sqrt(inst:GetDistanceSqToInst(task.fire)) + 0.5), T.COOL)
        end
        T.finish(inst, "you are at " .. task.where .. by)
    end
end

-- explore with look_for: on in its direction until one of the things it looks for is in sight (what can be had now:
-- not picked bare, not shut, not in the water), or the way ends, or it is stuck, or it has gone C.EXPLORE_FOR
T.H.search = function(inst, task)
    local x, y, z = inst.Transform:GetWorldPosition()
    local gone = math.sqrt((x - task.from.x) ^ 2 + (z - task.from.z) ^ 2)
    local function went() return ("you went %d m %s"):format(math.floor(gone + 0.5), task.dir) end
    -- how it ends is told with where that leaves it: what else it passed, the camp from there, the ways open
    local function report()
        local t = {}
        if task.order and #task.order > 0 then
            local p = {}
            for i, name in ipairs(task.order) do
                if i > 8 then p[#p + 1] = ("%d more kinds"):format(#task.order - 8) break end
                p[#p + 1] = ("%s (%d m along)"):format(name, task.passed[name])
            end
            t[#t + 1] = "On the way you passed: " .. table.concat(p, ", ") .. "."
        end
        local camp = inst.aiv.mem.knowsCamp and Village.camp()
        if camp then
            local dx, dz = camp.x - x, camp.z - z
            t[#t + 1] = ("The camp is %d m %s of you now."):format(math.floor(math.sqrt(dx * dx + dz * dz) + 0.5), S.dir(dx, dz))
        end
        local open = {}
        for _, d in ipairs({"N", "NE", "E", "SE", "S", "SW", "W", "NW"}) do
            local ux, uz = S.dirVec(d)
            if TheWorld.Map:IsPassableAtPoint(x + ux * 16, 0, z + uz * 16) and TheWorld.Map:IsPassableAtPoint(x + ux * 40, 0, z + uz * 40) then open[#open + 1] = d end
        end
        t[#t + 1] = #open > 0 and ("Open ground from here: " .. table.concat(open, ", ") .. ".") or "There is water or the world's edge on every side here."
        return " " .. table.concat(t, " ")
    end
    local function ended(text, failed)
        if not failed and inst.aiv.tried then inst.aiv.tried = {} end
        T.finish(inst, (text .. "." .. report()):gsub("%.$", ""), failed)
    end
    local best, bd, bterm
    for _, e in ipairs(TheSim:FindEntities(x, y, z, C.FOCUS.calm.radius, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager"})) do
        if e.components.inspectable and not S.outOfReach(e) then
            local pk = e.components.pickable
            -- (what it passes that is worth knowing of: what can be picked, felled, mined or fished, and buildings)
            -- (from 10 m on: what it saw from where it set out it knew already)
            if task.passed and gone >= 10 then
                local wk = e.components.workable
                local a = wk and wk:CanBeWorked() and wk:GetWorkAction()
                if (pk and pk:CanBePicked() and pk.caninteractwith ~= false) or a == ACTIONS.CHOP or a == ACTIONS.MINE
                    or e.components.fishable or e:HasTag("structure") then
                    local name = S.nameOf(e)
                    if not task.passed[name] then
                        task.passed[name] = math.floor(gone + 0.5)
                        task.order[#task.order + 1] = name
                    end
                end
            end
            if not pk or (pk:CanBePicked() and pk.caninteractwith ~= false) then
                for _, term in ipairs(task.terms) do
                    if T.matches(e, term) then
                        local d = inst:GetDistanceSqToInst(e)
                        if not bd or d < bd then best, bd, bterm = e, d, term end
                        break
                    end
                end
            end
        end
    end
    if best then
        local n = 0
        for _, e in ipairs(TheSim:FindEntities(x, y, z, C.FOCUS.calm.radius, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR"})) do
            if e.prefab == best.prefab then n = n + 1 end
        end
        local bx, _, bz = best.Transform:GetWorldPosition()
        if task.passed then                                 -- (what it found is not "passed")
            local name = S.nameOf(best)
            for i, o in ipairs(task.order) do if o == name then table.remove(task.order, i) break end end
        end
        ended(("%s and found %s%s, %d m %s of you now"):format(went(), S.nameOf(best), n > 1 and (" x" .. n) or "",
            math.floor(math.sqrt(bd) + 0.5), S.dir(bx - x, bz - z)))
        return
    end
    local none = "no " .. table.concat(task.terms, ", no ") .. " seen on the way"
    if gone >= C.EXPLORE_FOR then ended(("%s: %s"):format(went(), none), true) return end
    -- the way on: straight, or a little to either side of what is in the way
    if not task.wp or (task.wp.x - x) ^ 2 + (task.wp.z - z) ^ 2 < 9 then
        task.wp = nil
        for _, turn in ipairs({0, 0.5, -0.5, 1, -1}) do
            local c, s = math.cos(turn), math.sin(turn)
            local ux, uz = task.dx * c - task.dz * s, task.dx * s + task.dz * c
            if TheWorld.Map:IsPassableAtPoint(x + ux * 6, 0, z + uz * 6) and TheWorld.Map:IsPassableAtPoint(x + ux * 14, 0, z + uz * 14) then
                task.wp = {x = x + ux * 14, z = z + uz * 14}
                break
            end
        end
        if not task.wp then
            ended(("%s and the way ends there (water or the world's edge): %s"):format(went(), none), true)
            return
        end
        inst.components.locomotor:GoToPoint(Vector3(task.wp.x, 0, task.wp.z), nil, true)
    end
    -- stuck: no nearer its way for a while
    if not task.best or gone > task.best + 1.5 then task.best, task.bestT = gone, now()
    elseif now() - task.bestT > 9 then
        ended(("%s and are stuck there (something is in the way): %s"):format(went(), none), true)
        return
    elseif not inst.sg:HasStateTag("moving") then
        inst.components.locomotor:GoToPoint(Vector3(task.wp.x, 0, task.wp.z), nil, true)
    end
end

T.H.rest = function(inst, task)
    local W = TheWorld.state
    if now() >= task.untilT or (task.sawNight and W.isday) then
        T.finish(inst, ("you rested%s: health now %d%%, sanity %d%%"):format(W.isday and ", it is day" or "",
            inst.components.health:GetPercent() * 100, inst.components.aivneeds:SanityPercent() * 100))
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
    -- (as near as stays cool, by the fire's heat and the others' beside it; hot all the same: a step further, inside
    --  its light)
    local base = (fire and fire:IsValid()) and T.fireNear(inst, fire) or 5.5
    if tmp == "hot" or tmp == "overheating" then
        task.back = math.max(base, math.min(base + 2, ((fire and fire:IsValid()) and inst.components.aivneeds.FireReach(fire) or 8) - 0.5))
    elseif tmp == "cold" or tmp == "freezing" then task.back = nil end
    local want = task.back or base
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
        T.finish(inst, "you see no sign near to write on: craft a sign or a directional sign first (1 boards each, with a Science Machine near; boards are 4 logs there)", true)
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
            -- (the way: which way and how far the place is FROM THE SIGN, so whoever reads it can walk it)
            local way = ""
            if task.point then
                local sx, _, sz = sign.Transform:GetWorldPosition()
                if task.point.x then
                    local dx, dz = task.point.x - sx, task.point.z - sz
                    way = (" [%s: %d m %s of this sign]"):format(task.point.name, math.floor(math.sqrt(dx * dx + dz * dz) + 0.5), S.dir(dx, dz))
                    if sign.prefab == "arrowsign_post" then sign:ForceFacePoint(task.point.x, 0, task.point.z) end
                else
                    way = (" [this way: %s]"):format(task.point.dir)
                end
            end
            local line = task.text .. way .. " - " .. inst.aiv.name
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
