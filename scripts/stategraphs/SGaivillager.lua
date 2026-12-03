-- AI Villagers: the villager's stategraph - the player rig's animations for what a villager does (after Maxwell's
-- shadow workers, SGshadowwaxwell): run, attack, chop, mine, pick, pick up, eat, cook / add fuel / build (the long
-- action), give, talk, rest, die. The actions are DST's own (tasks.lua issues BufferedActions).
require("stategraphs/commonstates")

local function longOrShort(inst, action)
    local t = action.target
    local p = t and t.components.pickable
    if p and (p.quickpick or p.jostlepick) then return "doshortaction" end
    return "dolongaction"
end

local actionhandlers = {
    ActionHandler(ACTIONS.CHOP, function(inst)
        if not inst.sg:HasStateTag("prework") then
            return inst.sg:HasStateTag("chopping") and "chop" or "chop_start"
        end
    end),
    ActionHandler(ACTIONS.MINE, function(inst)
        if not inst.sg:HasStateTag("prework") then
            return inst.sg:HasStateTag("mining") and "mine" or "mine_start"
        end
    end),
    ActionHandler(ACTIONS.DIG, function(inst)
        if not inst.sg:HasStateTag("prework") then
            return inst.sg:HasStateTag("digging") and "dig" or "dig_start"
        end
    end),
    ActionHandler(ACTIONS.PICK, longOrShort),
    ActionHandler(ACTIONS.PICKUP, "doshortaction"),
    ActionHandler(ACTIONS.EAT, "eat"),
    ActionHandler(ACTIONS.COOK, "dolongaction"),
    ActionHandler(ACTIONS.HARVEST, "dolongaction"),     -- (a dish out of the crock pot, jerky off the rack)
    ActionHandler(ACTIONS.DRY, "doshortaction"),
    ActionHandler(ACTIONS.ADDFUEL, "doshortaction"),
    ActionHandler(ACTIONS.GIVE, "give"),
    ActionHandler(ACTIONS.DROP, "doshortaction"),
}

local events = {
    CommonHandlers.OnLocomote(true, false),
    EventHandler("death", function(inst) inst.sg:GoToState("death") end),
    EventHandler("attacked", function(inst)
        if not inst.components.health:IsDead() and not inst.sg:HasStateTag("attack") then
            inst.sg:GoToState("hit")
        end
    end),
    EventHandler("doattack", function(inst, data)
        if not inst.components.health:IsDead() and not inst.sg:HasStateTag("busy") then
            inst.sg:GoToState("attack", data and data.target or nil)
        end
    end),
    EventHandler("aiv_talk", function(inst, data)
        if not inst.components.health:IsDead() and (inst.sg:HasStateTag("idle") or inst.sg:HasStateTag("talking")) then
            inst.sg:GoToState("talk", data and data.time or 2)
        end
    end),
}

local function toIdle(inst) inst.sg:GoToState("idle") end
-- THE ACTION A STATE IS FOR, and no other, is dropped when the state ends (five end to end runs, 2026-11-20: 47 times
-- "there is no burning fire near to cook on" beside a burning fire). The busy tag goes when the action is done, the
-- animation plays out for some frames more, and in those frames the task pushes the NEXT cook - which the end of
-- this state then dropped as its own: a failed action, the fire given up for the rest of the task. Every third cook
-- in a row, and every third log on a fire ("you gave up feeding the fire: it kept failing").
local function holdAction(inst) inst.sg.statemem.action = inst:GetBufferedAction() end
local function dropAction(inst)
    local ba = inst:GetBufferedAction()
    if ba ~= nil and ba == inst.sg.statemem.action then inst:ClearBufferedAction() end
end
local function idleOnAnimOver()
    return EventHandler("animover", function(inst) if inst.AnimState:AnimDone() then toIdle(inst) end end)
end
local function idleOnQueueOver()
    return EventHandler("animqueueover", function(inst) if inst.AnimState:AnimDone() then toIdle(inst) end end)
end

local states = {
    State{
        name = "idle",
        tags = {"idle", "canrotate"},
        onenter = function(inst, pushanim)
            inst.components.locomotor:StopMoving()
            local N = inst.components.aivneeds
            local temp = N and N:Temp()
            if pushanim then inst.AnimState:PushAnimation("idle_loop", true)
            elseif temp == "freezing" then
                inst.AnimState:PlayAnimation("idle_shiver_pre")
                inst.AnimState:PushAnimation("idle_shiver_loop", true)
            else inst.AnimState:PlayAnimation("idle_loop", true) end
        end,
    },

    State{
        name = "run_start",
        tags = {"moving", "running", "canrotate"},
        onenter = function(inst)
            inst.components.locomotor:RunForward()
            inst.AnimState:PlayAnimation("run_pre")
        end,
        onupdate = function(inst) inst.components.locomotor:RunForward() end,
        events = {EventHandler("animover", function(inst) inst.sg:GoToState("run") end)},
    },
    State{
        name = "run",
        tags = {"moving", "running", "canrotate"},
        onenter = function(inst)
            inst.components.locomotor:RunForward()
            if not inst.AnimState:IsCurrentAnimation("run_loop") then inst.AnimState:PlayAnimation("run_loop", true) end
            inst.sg:SetTimeout(inst.AnimState:GetCurrentAnimationLength())
        end,
        onupdate = function(inst) inst.components.locomotor:RunForward() end,
        timeline = {
            TimeEvent(7 * FRAMES, function(inst) PlayFootstep(inst) end),
            TimeEvent(15 * FRAMES, function(inst) PlayFootstep(inst) end),
        },
        ontimeout = function(inst) inst.sg:GoToState("run") end,
    },
    State{
        name = "run_stop",
        tags = {"canrotate", "idle"},
        onenter = function(inst)
            inst.components.locomotor:Stop()
            inst.AnimState:PlayAnimation("run_pst")
        end,
        events = {idleOnAnimOver()},
    },

    State{
        name = "attack",
        tags = {"attack", "abouttoattack", "busy"},
        onenter = function(inst, target)
            inst.components.locomotor:Stop()
            local weapon = inst.components.combat:GetWeapon()
            if weapon then
                inst.AnimState:PlayAnimation("atk_pre")
                inst.AnimState:PushAnimation("atk", false)
            else
                inst.AnimState:PlayAnimation("punch")
            end
            inst.sg.statemem.punch = weapon == nil
            inst.components.combat:StartAttack()
            target = target or inst.components.combat.target
            if target and target:IsValid() then
                inst.sg.statemem.target = target
                inst:ForceFacePoint(target.Transform:GetWorldPosition())
            end
        end,
        timeline = {
            TimeEvent(8 * FRAMES, function(inst)
                inst.sg:RemoveStateTag("abouttoattack")
                inst.SoundEmitter:PlaySound(inst.sg.statemem.punch and "dontstarve/wilson/attack_whoosh" or "dontstarve/wilson/attack_weapon")
                inst.components.combat:DoAttack(inst.sg.statemem.target)
            end),
            TimeEvent(13 * FRAMES, function(inst)
                inst.sg:RemoveStateTag("busy")
                inst.sg:RemoveStateTag("attack")
            end),
        },
        events = {idleOnQueueOver()},
        onexit = function(inst)
            if inst.sg:HasStateTag("abouttoattack") then inst.components.combat:CancelAttack() end
        end,
    },

    State{
        name = "hit",
        tags = {"busy"},
        onenter = function(inst)
            inst:ClearBufferedAction()
            inst.Physics:Stop()
            inst.AnimState:PlayAnimation("hit")
            inst.SoundEmitter:PlaySound("dontstarve/wilson/hit")
        end,
        timeline = {TimeEvent(3 * FRAMES, function(inst) inst.sg:RemoveStateTag("busy") end)},
        events = {idleOnAnimOver()},
    },

    State{
        name = "death",
        tags = {"busy", "dead"},
        onenter = function(inst)
            inst:ClearBufferedAction()
            inst.components.locomotor:Stop()
            inst.Physics:Stop()
            inst.AnimState:Hide("swap_arm_carry")
            inst.AnimState:PlayAnimation("death")
            inst.SoundEmitter:PlaySound("dontstarve/wilson/death")
            RemovePhysicsColliders(inst)
        end,
        events = {
            EventHandler("animover", function(inst)
                if inst.AnimState:AnimDone() then
                    local x, y, z = inst.Transform:GetWorldPosition()
                    local sk = SpawnPrefab("skeleton")
                    if sk then sk.Transform:SetPosition(x, 0, z) end
                    local sp = TheWorld.components.aivillagerspawner
                    if sp and sk then sp:Mark(sk, inst.personid) end
                    local fx = SpawnPrefab("die_fx")
                    if fx then fx.Transform:SetPosition(x, 0, z) end
                    inst:Remove()
                end
            end),
        },
    },

    State{
        name = "doshortaction",
        tags = {"doing", "busy"},
        onenter = function(inst)
            inst.components.locomotor:Stop()
            holdAction(inst)
            inst.AnimState:PlayAnimation("pickup")
            inst.AnimState:PushAnimation("pickup_pst", false)
        end,
        timeline = {
            TimeEvent(6 * FRAMES, function(inst) inst:PerformBufferedAction() end),
            TimeEvent(9 * FRAMES, function(inst) inst.sg:RemoveStateTag("busy") end),
        },
        events = {idleOnQueueOver()},
        onexit = dropAction,
    },

    State{
        name = "dolongaction",
        tags = {"doing", "busy"},
        onenter = function(inst)
            inst.components.locomotor:Stop()
            holdAction(inst)
            inst.AnimState:PlayAnimation("build_pre")
            inst.AnimState:PushAnimation("build_loop", true)
            inst.SoundEmitter:PlaySound("dontstarve/wilson/make_trap", "make")
            inst.sg:SetTimeout(1)
        end,
        ontimeout = function(inst)
            inst.SoundEmitter:KillSound("make")
            inst.AnimState:PlayAnimation("build_pst")
            inst:PerformBufferedAction()
            inst.sg:RemoveStateTag("busy")
        end,
        events = {idleOnQueueOver()},
        onexit = function(inst)
            inst.SoundEmitter:KillSound("make")
            dropAction(inst)
        end,
    },

    -- work on the spot (crafting, building): data = {time, fn}
    State{
        name = "work",
        tags = {"doing", "busy"},
        onenter = function(inst, data)
            inst.components.locomotor:Stop()
            inst.sg.statemem.fn = data and data.fn
            inst.AnimState:PlayAnimation("build_pre")
            inst.AnimState:PushAnimation("build_loop", true)
            inst.SoundEmitter:PlaySound("dontstarve/wilson/make_trap", "make")
            inst.sg:SetTimeout(data and data.time or 1)
        end,
        ontimeout = function(inst)
            inst.SoundEmitter:KillSound("make")
            inst.AnimState:PlayAnimation("build_pst")
            local fn = inst.sg.statemem.fn
            inst.sg.statemem.fn = nil
            if fn then
                local ok, err = pcall(fn)
                if not ok then print("[AI Villagers] work: " .. tostring(err)) end
            end
            inst.sg:RemoveStateTag("busy")
        end,
        events = {idleOnQueueOver()},
        onexit = function(inst) inst.SoundEmitter:KillSound("make") end,
    },

    -- hand something over (to a person, into a chest): fn at the moment the hand opens
    State{
        name = "give_act",
        tags = {"busy"},
        onenter = function(inst, fn)
            inst.components.locomotor:Stop()
            inst.sg.statemem.fn = fn
            inst.AnimState:PlayAnimation("give")
            inst.AnimState:PushAnimation("give_pst", false)
        end,
        timeline = {
            TimeEvent(13 * FRAMES, function(inst)
                local fn = inst.sg.statemem.fn
                inst.sg.statemem.fn = nil
                if fn then
                    local ok, err = pcall(fn)
                    if not ok then print("[AI Villagers] give: " .. tostring(err)) end
                end
            end),
        },
        events = {idleOnQueueOver()},
    },
    State{
        name = "give",
        tags = {"busy"},
        onenter = function(inst)
            inst.components.locomotor:Stop()
            inst.AnimState:PlayAnimation("give")
            inst.AnimState:PushAnimation("give_pst", false)
        end,
        timeline = {TimeEvent(13 * FRAMES, function(inst) inst:PerformBufferedAction() end)},
        events = {idleOnQueueOver()},
    },

    State{
        name = "eat",
        tags = {"busy"},
        onenter = function(inst)
            inst.components.locomotor:Stop()
            holdAction(inst)
            inst.AnimState:PlayAnimation("quick_eat_pre")
            inst.AnimState:PushAnimation("quick_eat", false)
        end,
        timeline = {
            TimeEvent(12 * FRAMES, function(inst)
                inst.SoundEmitter:PlaySound("dontstarve/wilson/eat", "eating")
                inst:PerformBufferedAction()
            end),
            TimeEvent(21 * FRAMES, function(inst)
                inst.SoundEmitter:KillSound("eating")
                inst.sg:RemoveStateTag("busy")
            end),
        },
        events = {idleOnQueueOver()},
        onexit = function(inst)
            inst.SoundEmitter:KillSound("eating")
            dropAction(inst)
        end,
    },

    State{
        name = "chop_start",
        tags = {"prework", "working"},
        onenter = function(inst)
            inst.Physics:Stop()
            inst.AnimState:PlayAnimation("chop_pre")
        end,
        events = {EventHandler("animover", function(inst) inst.sg:GoToState("chop") end)},
    },
    State{
        name = "chop",
        tags = {"prework", "chopping", "working"},
        onenter = function(inst)
            inst.AnimState:PlayAnimation("chop_loop")
        end,
        timeline = {
            TimeEvent(2 * FRAMES, function(inst) inst:PerformBufferedAction() end),
            TimeEvent(14 * FRAMES, function(inst) inst.sg:RemoveStateTag("prework") end),
            TimeEvent(20 * FRAMES, function(inst) inst.sg:RemoveStateTag("chopping") end),
        },
        events = {idleOnAnimOver()},
    },
    State{
        name = "mine_start",
        tags = {"prework", "working"},
        onenter = function(inst)
            inst.Physics:Stop()
            inst.AnimState:PlayAnimation("pickaxe_pre")
        end,
        events = {EventHandler("animover", function(inst) inst.sg:GoToState("mine") end)},
    },
    State{
        name = "mine",
        tags = {"prework", "mining", "working"},
        onenter = function(inst)
            inst.AnimState:PlayAnimation("pickaxe_loop")
        end,
        timeline = {
            TimeEvent(7 * FRAMES, function(inst)
                inst:PerformBufferedAction()
                inst.SoundEmitter:PlaySound("dontstarve/wilson/use_pick_rock")
            end),
            TimeEvent(14 * FRAMES, function(inst) inst.sg:RemoveStateTag("prework") end),
            TimeEvent(22 * FRAMES, function(inst) inst.sg:RemoveStateTag("mining") end),
        },
        events = {
            EventHandler("animover", function(inst)
                inst.AnimState:PlayAnimation("pickaxe_pst")
                inst.sg:GoToState("idle", true)
            end),
        },
    },

    -- (a shovel: a berry bush, a grass tuft or a sapling out of the ground whole - the player's own animation)
    State{
        name = "dig_start",
        tags = {"prework", "working"},
        onenter = function(inst)
            inst.Physics:Stop()
            inst.AnimState:PlayAnimation("shovel_pre")
        end,
        events = {EventHandler("animover", function(inst) inst.sg:GoToState("dig") end)},
    },
    State{
        name = "dig",
        tags = {"prework", "digging", "working"},
        onenter = function(inst)
            inst.AnimState:PlayAnimation("shovel_loop")
        end,
        timeline = {
            TimeEvent(15 * FRAMES, function(inst)
                inst.SoundEmitter:PlaySound("dontstarve/wilson/dig")
                inst:PerformBufferedAction()
            end),
            TimeEvent(22 * FRAMES, function(inst) inst.sg:RemoveStateTag("prework") end),
            TimeEvent(30 * FRAMES, function(inst) inst.sg:RemoveStateTag("digging") end),
        },
        events = {
            EventHandler("animover", function(inst)
                inst.AnimState:PlayAnimation("shovel_pst")
                inst.sg:GoToState("idle", true)
            end),
        },
    },

    State{
        name = "talk",
        tags = {"idle", "talking", "canrotate"},
        onenter = function(inst, time)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation("dial_loop", true)
            inst.sg:SetTimeout(time or 2)
        end,
        ontimeout = toIdle,
    },

    State{
        name = "rest",
        tags = {"resting", "idle", "canrotate"},        -- (idle: it gets up to walk, fight, talk)
        onenter = function(inst)
            inst.components.locomotor:Stop()
            inst.AnimState:PlayAnimation("emote_pre_sit2")
            inst.AnimState:PushAnimation("emote_loop_sit2", true)
        end,
    },
}

return StateGraph("aivillager", states, events, "idle", actionhandlers)
