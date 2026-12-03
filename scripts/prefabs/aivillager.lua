-- AI Villagers: the villager - one of DST's survivors on the player rig (bank "wilson" with the character's build,
-- as Maxwell's shadow workers are: prefabs/shadowwaxwell.lua), with a real pack (inventory: tools, weapons, armour
-- work as for players), health, temperature, and the needs players have (components/aivneeds.lua).
local C = require "aivillagers/config"
local People = require "aivillagers/people"

local assets = {
    Asset("ANIM", "anim/player_basic.zip"), Asset("ANIM", "anim/player_idles.zip"),
    Asset("ANIM", "anim/player_actions.zip"), Asset("ANIM", "anim/player_actions_axe.zip"),
    Asset("ANIM", "anim/player_actions_pickaxe.zip"), Asset("ANIM", "anim/player_actions_shovel.zip"),
    Asset("ANIM", "anim/player_actions_eat.zip"), Asset("ANIM", "anim/player_actions_item.zip"),
    Asset("ANIM", "anim/player_attacks.zip"), Asset("ANIM", "anim/player_emotes_sit.zip"),
}
for _, p in ipairs(People.list) do assets[#assets + 1] = Asset("ANIM", "anim/" .. p.build .. ".zip") end

local brain = require "brains/aivillagerbrain"

local function setPerson(inst, id, mem)
    local person = People.byId[id] or People.list[1]
    inst.personid = person.id
    inst.AnimState:SetBuild(person.build)
    inst.aivbuild:set(person.build)
    -- (the character's own health, hunger and sanity, as the game has them; their perks, roughly)
    inst.components.aivneeds:Setup(person)
    inst.components.combat.damagemultiplier = person.damage or 1
    if person.meat then inst.components.eater:SetDiet({FOODTYPE.MEAT, FOODTYPE.GOODIES}, {FOODTYPE.MEAT, FOODTYPE.GOODIES}) end
    require("aivillagers/mind").setup(inst, person, mem)
end

local function onSave(inst, data)
    data.person = inst.personid
    if inst.aiv then data.mem = inst.aiv.mem end
end

local function onLoad(inst, data)
    if data and data.person then
        inst.loaded = true
        setPerson(inst, data.person, data.mem)
    end
end

-- (a foe is let go beyond 45 m - but not while it walks the way round water to it, which may lead further off than
--  that before it leads there: the brain's RoundNode marks the time. A fight with a rabbit 24 m off across an inlet
--  was dropped at the head of the inlet, 49 m from it, tools/devtest/roundwater.lua 2026-12-03)
local function keepTarget(inst, target)
    local v = inst.aiv
    local far = (v and v.roundT and GetTime() - v.roundT < 1.5) and 130 or 45
    return inst.components.combat:CanTarget(target) and inst:IsNear(target, far)
        and not (inst.aiv and (inst.aiv.flee or inst.aiv.frozen))
end

-- (clients) the name and what it does, over its head
local function onTag(inst)
    local s = inst.aivtag:value()
    if s == "" then inst.Label:Enable(false) return end
    inst.Label:SetText(s)
    inst.Label:Enable(true)
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddLabel()
    inst.entity:AddLightWatcher()
    inst.entity:AddNetwork()

    MakeCharacterPhysics(inst, 75, .5)
    -- (light as players sense it: what Charlie and sanity go by - player_common's thresholds)
    inst.LightWatcher:SetLightThresh(.075)
    inst.LightWatcher:SetMinLightThresh(0.61)
    inst.LightWatcher:SetDarkThresh(.05)
    inst.DynamicShadow:SetSize(1.3, .6)
    inst.Transform:SetFourFaced()

    inst.AnimState:SetBank("wilson")
    inst.AnimState:SetBuild("wilson")
    inst.AnimState:PlayAnimation("idle_loop", true)
    inst.AnimState:Hide("ARM_carry")
    inst.AnimState:Hide("HAT")
    inst.AnimState:Hide("HAIR_HAT")
    inst.AnimState:Show("HAIR_NOHAT")
    inst.AnimState:Show("HAIR")
    inst.AnimState:Show("HEAD")
    inst.AnimState:Hide("HEAD_HAT")
    inst.AnimState:Hide("HEAD_HAT_NOHELM")
    inst.AnimState:Hide("HEAD_HAT_HELM")

    inst:AddTag("character")
    inst:AddTag("aivillager")
    inst:AddTag("scarytoprey")
    inst:AddTag("trader")
    inst:AddTag("_named")

    inst.Label:SetFontSize(18)
    inst.Label:SetFont(BODYTEXTFONT)
    inst.Label:SetWorldOffset(0, 2.7, 0)      -- (just over the head: at 3.3 a tag read as nobody's)
    inst.Label:SetColour(1, 1, 1)
    inst.Label:Enable(false)

    inst.aivtag = net_string(inst.GUID, "aivillager.tag", "aivtagdirty")
    inst.aivbuild = net_string(inst.GUID, "aivillager.build", "aivbuilddirty")
    -- (its health, hunger and sanity, "now max now max now max": for whoever watches it - the Observer mod's badges)
    inst.aivstat = net_string(inst.GUID, "aivillager.stat", "aivstatdirty")
    -- (what it carries, for the Observer mod: "slot|image|count|percent;..." - M.pack)
    inst.aivinv = net_string(inst.GUID, "aivillager.inv", "aivinvdirty")
    -- (what it has in mind, for the Observer mod: its goals, notes and latest diary lines as text; the places it
    --  remembers as "name|x|z;..." - M.mindText, M.placesText)
    inst.aivmem = net_string(inst.GUID, "aivillager.mem", "aivmemdirty")
    inst.aivplaces = net_string(inst.GUID, "aivillager.places", "aivplacesdirty")
    -- (its whole journal, an entry a line, for the Observer's journal view: M.journalText)
    inst.aivjournal = net_string(inst.GUID, "aivillager.journal", "aivjournaldirty")

    -- (they live whether or not a player is near: DST puts entities far from every player to sleep - no brain, no
    --  tasks - which would stop the village whenever nobody watches)
    inst.entity:SetCanSleep(false)

    inst.entity:SetPristine()

    if not TheNet:IsDedicated() then
        inst:ListenForEvent("aivtagdirty", onTag)
        inst:DoTaskInTime(0, onTag)
    end

    if not TheWorld.ismastersim then return inst end

    inst:RemoveTag("_named")
    inst:AddComponent("named")
    inst:AddComponent("inspectable")
    inst:AddComponent("knownlocations")

    inst:AddComponent("locomotor")
    inst.components.locomotor.walkspeed = C.WALK
    inst.components.locomotor.runspeed = C.RUN
    inst.components.locomotor:SetAllowPlatformHopping(false)

    inst:AddComponent("health")
    inst.components.health:SetMaxHealth(C.HEALTH)
    inst.components.health.nofadeout = true

    inst:AddComponent("combat")
    inst.components.combat.hiteffectsymbol = "torso"
    inst.components.combat:SetDefaultDamage(C.DAMAGE)
    inst.components.combat:SetAttackPeriod(C.ATTACK_PERIOD)
    inst.components.combat:SetRange(2)
    inst.components.combat:SetKeepTargetFunction(keepTarget)

    inst:AddComponent("inventory")
    -- (the players' own needs: the eater feeds hunger and sanity, Charlie strikes in the dark)
    inst:AddComponent("hunger")
    inst.components.hunger:SetMax(TUNING.WILSON_HUNGER)
    inst.components.hunger:SetPercent(0.8)
    inst:AddComponent("sanity")
    inst.components.sanity:SetMax(TUNING.WILSON_SANITY)
    inst:AddComponent("grue")
    inst.components.grue:SetSounds("dontstarve/charlie/warn", "dontstarve/charlie/attack")
    inst:AddComponent("eater")
    inst:AddComponent("temperature")
    inst.components.temperature.inherentinsulation = 30
    -- (wet as a player gets: rain soaks them, a fire dries them; the game's own temperature and sanity components
    --  read it - wet is colder and wears on the mind)
    inst:AddComponent("moisture")
    -- (the game's weapons and gear ask their holder's skill tree without checking it has one - a torch's blow did,
    --  and the server went down: the user's world, 2026-11-18, torch.lua:207. A villager has no skills: this answers so)
    inst.components.skilltreeupdater = {
        inst = inst,
        IsActivated = function() return false end,
        IsValidSkill = function() return false end,
        HasSkillTag = function() return false end,
        CountSkillTag = function() return 0 end,
        GetActivatedSkills = function() return {} end,
        GetSkillXP = function() return 0 end,
        GetAvailableSkillPoints = function() return 0 end,
    }
    inst:AddComponent("aivneeds")
    inst:AddComponent("follower")
    inst.components.follower.keepleaderonattacked = true

    inst:AddComponent("trader")
    inst.components.trader:SetAcceptTest(function() return true end)
    inst.components.trader.deleteitemonaccept = false
    inst.components.trader.onaccept = function(self, giver, item)
        require("aivillagers/mind").onGiven(self, giver, item)
    end

    MakeMediumBurnableCharacter(inst, "torso")
    MakeMediumFreezableCharacter(inst, "torso")

    inst:SetStateGraph("SGaivillager")
    inst:SetBrain(brain)

    inst:ListenForEvent("attacked", function(i, data) require("aivillagers/mind").onAttacked(i, data) end)
    inst:ListenForEvent("heargrue", function(i) require("aivillagers/mind").onGrue(i) end)
    inst:ListenForEvent("aiv_shadow", function(i, d) require("aivillagers/mind").onShadow(i, d) end)
    inst:ListenForEvent("onhitother", function(i) if i.aiv then i.aiv.hitT = GetTime() end end)
    inst:ListenForEvent("death", function(i, data)
        require("aivillagers/mind").onDeath(i, data)
        local sp = TheWorld.components.aivillagerspawner
        if sp then sp:OnDied(i) end
        i.components.inventory:DropEverything(true)
    end)
    inst:ListenForEvent("onremove", function(i)
        local Mind = require "aivillagers/mind"
        require("aivillagers/village").all[i] = nil
        Mind.remove(i)
    end)

    inst.SetPerson = setPerson
    inst.OnSave = onSave
    inst.OnLoad = onLoad
    return inst
end

return Prefab("aivillager", fn, assets)
