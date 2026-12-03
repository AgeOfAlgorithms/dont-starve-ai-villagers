-- AI Villagers: a villager's NEEDS are the players' own (the user, 2026-11-16: "villagers need to get damaged in the
-- dark just like players. they should have the same statuses as players, including sanity"): the game's `hunger`,
-- `sanity`, `health`, `temperature` and `grue` (Charlie) components, with the character's own numbers from TUNING.
-- This component is the villager's view of them (what the mind and the state text ask), the pause while it is frozen
-- (no AI: nobody to feed it), and what the game does for players elsewhere: the shadow creatures that come for the
-- insane (the world's shadowcreaturespawner only knows players).
local C = require "aivillagers/config"

local Needs = Class(function(self, inst)
    self.inst = inst
    self.paused = false
    self.shadows = {}
    self.nextShadow = 0
    inst:StartUpdatingComponent(self)
end)

-- the character's numbers (TUNING.<CHARACTER>_HEALTH / _HUNGER / _SANITY; Wilson's where the game has none)
function Needs:Setup(person)
    local inst = self.inst
    local id = person.id:upper()
    local hp = TUNING[id .. "_HEALTH"] or person.health or TUNING.WILSON_HEALTH
    local hunger = TUNING[id .. "_HUNGER"] or TUNING.WILSON_HUNGER
    local sanity = TUNING[id .. "_SANITY"] or TUNING.WILSON_SANITY
    local pct = inst.components.health:GetPercent()
    inst.components.health:SetMaxHealth(hp)
    inst.components.health:SetPercent(pct)
    local hpct = inst.components.hunger:GetPercent()
    inst.components.hunger:SetMax(hunger)
    inst.components.hunger:SetPercent(hpct)
    inst.components.hunger:SetRate(TUNING.WILSON_HUNGER_RATE * (person.hunger or 1))
    inst.components.hunger:SetKillRate(hp / TUNING.STARVE_KILL_TIME)
    local spct = inst.components.sanity:GetPercent()
    inst.components.sanity:SetMax(sanity)
    inst.components.sanity:SetPercent(spct)
end

function Needs:HungerPercent() return self.inst.components.hunger:GetPercent() end
function Needs:SanityPercent() return self.inst.components.sanity:GetPercent() end
function Needs:DoHunger(d) self.inst.components.hunger:DoDelta(d) end
function Needs:DoSanity(d) self.inst.components.sanity:DoDelta(d) end
function Needs:Insane() return self.inst.components.sanity:IsCrazy() end

-- HOW FAR A FIRE'S LIGHT REACHES (units): by its size (the game's fire levels light a radius of 2, 3, 4, 5; a
-- player stands lit to about 1.6 times that)
function Needs.FireReach(fire)
    local f = fire.components.fueled
    if not f or f:IsEmpty() then return 0 end
    local section = math.max(1, math.min(4, f.GetCurrentSection and f:GetCurrentSection() or 1))
    return ({3.2, 4.8, 6.4, 8})[section]
end

local function burns(it)
    if not it then return false end
    if it.components.burnable and it.components.burnable:IsBurning() then return true end
    if it.components.machine and it.components.machine:IsOn() and it.components.fueled and not it.components.fueled:IsEmpty() then return true end
    return it.prefab == "minerhat" and it.components.fueled ~= nil and it.components.fueled.consuming == true
end
local function carriesLight(e)
    local I = e.components.inventory
    if not I then return false end
    for _, it in pairs(I.equipslots) do if burns(it) then return true end end
    return false
end

-- LIT BY ITS OWN RECKONING, whatever the engine says (which reckons light only near players): above ground by day
-- and dusk and under a full moon; a burning light in its hand or on its head; someone right by it carrying one; a
-- burning fire place within its light's reach; anything else ablaze right by it
function Needs:OwnLight()
    local inst = self.inst
    local W = TheWorld.state
    if not TheWorld:HasTag("cave") and (not W.isnight or W.isfullmoon) then return true end
    if carriesLight(inst) then return true end
    local x, y, z = inst.Transform:GetWorldPosition()
    for _, e in ipairs(TheSim:FindEntities(x, y, z, 8.5, nil, {"INLIMBO"}, {"campfire", "fire", "player", "aivillager"})) do
        if e ~= inst then
            local d2 = inst:GetDistanceSqToInst(e)
            if e:HasTag("campfire") then
                local r = Needs.FireReach(e)
                if r > 0 and d2 <= r * r then return true end
            elseif (e:HasTag("player") or e:HasTag("aivillager")) then
                if d2 <= 3.5 * 3.5 and carriesLight(e) then return true end
            elseif d2 <= 4 * 4 and e.components.burnable and e.components.burnable:IsBurning() then
                return true
            end
        end
    end
    return false
end

-- in light: the engine's (near players) or its own reckoning
function Needs:Lit()
    return self.inst:IsInLight() or self:OwnLight()
end
function Needs:InDark()
    return not self:Lit()
end

-- Charlie and the mind go by the engine's light: where that fails (far from players) and it is lit by its own
-- reckoning, Charlie is kept off (the grue's own immunity) and the dark does not eat its mind
function Needs:SyncLight()
    local inst = self.inst
    local own = (not inst:IsInLight()) and self:OwnLight()
    if own == self.ownlit then return end
    self.ownlit = own
    local g, s = inst.components.grue, inst.components.sanity
    if own then
        if g then g:AddImmunity("aivlight") end
        if s and s.SetLightDrainImmune then s:SetLightDrainImmune(true, "aivlight") end
    else
        if g then g:RemoveImmunity("aivlight") end
        if s and s.SetLightDrainImmune then s:SetLightDrainImmune(false, "aivlight") end
    end
end

-- wetness, 0 to 100, and whether the game counts it as wet (its own threshold, with some slack on the way down)
function Needs:Wetness()
    local m = self.inst.components.moisture
    if not m then return 0, false end
    return m:GetMoisture(), m:IsWet()
end

-- its temperature in the game's degrees, and the two lines it hurts beyond (freezing below, overheating above)
function Needs:Degrees()
    local t = self.inst.components.temperature
    if not t then return nil end
    return t:GetCurrent(), 0, t.overheattemp or 70
end

function Needs:Temp()
    local t = self.inst.components.temperature
    if not t then return nil end
    local c = t:GetCurrent()
    if t:IsFreezing() then return "freezing" end
    if t:IsOverheating() then return "overheating" end
    if c < 10 then return "cold" end
    if c > (t.overheattemp or 70) - 10 then return "hot" end
    return nil
end

-- frozen (no AI): nothing drains, nothing hurts
function Needs:SetPaused(on)
    if self.paused == on then return end
    self.paused = on
    local inst = self.inst
    if on then inst.components.hunger:Pause() else inst.components.hunger:Resume() end
    inst.components.sanity.ignore = on or nil
    if on then
        for sh in pairs(self.shadows) do if sh:IsValid() then sh:Remove() end end
        self.shadows = {}
    end
end

local SHADOWS = {"crawlinghorror", "crawlinghorror", "terrorbeak"}
function Needs:OnUpdate(dt)
    local inst = self.inst
    if self.paused or inst.components.health:IsDead() then return end
    -- (its light, reckoned twice a second)
    self.lightT = (self.lightT or 0) - dt
    if self.lightT <= 0 then
        self.lightT = 0.5
        self:SyncLight()
    end
    -- the insane are hunted by shadow creatures, as players are: one comes now and then, two at most at once; they
    -- lose interest when its mind is back (the creature's own rule, by the villager's sanity)
    for sh in pairs(self.shadows) do
        if not sh:IsValid() or (sh.components.health and sh.components.health:IsDead()) then self.shadows[sh] = nil end
    end
    if not self:Insane() then
        for sh in pairs(self.shadows) do sh.wantstodespawn = true end
        return
    end
    local t = GetTime()
    if t < self.nextShadow then return end
    self.nextShadow = t + 25 + math.random() * 25
    local n = 0
    for _ in pairs(self.shadows) do n = n + 1 end
    if n >= 2 then return end
    local pos = inst:GetPosition()
    local off = FindWalkableOffset(pos, math.random() * 2 * PI, 10 + math.random() * 4, 12, true, false)
    local sh = off and SpawnPrefab(SHADOWS[math.random(#SHADOWS)])
    if sh then
        sh.Transform:SetPosition((pos + off):Get())
        sh.persists = false
        sh.components.combat:SetTarget(inst)
        self.shadows[sh] = true
        inst:PushEvent("aiv_shadow", {shadow = sh})
    end
end

return Needs
