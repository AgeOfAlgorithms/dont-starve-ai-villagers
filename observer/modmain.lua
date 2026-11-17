-- AI Villagers Observer: a way to WATCH the villagers (the user, 2026-11-16: "easily switch between villagers' povs,
-- see the map with everyone on it with shared fog of war (map revealed if any of the agents reveal it, excluding
-- myself the player), see from farther up without clouds blocking my view, see clearly in the dark").
--
-- OBSERVER MODE (an admin's, F5): the server makes the player unseen and untouchable - hidden, no collisions, no
-- target for anything, needs paused, tagged "aivobserver" (the villagers leave such players out of what they see) -
-- and, while a villager is watched, keeps the player ON that villager (a moment's teleport every 0.3 s). That matters
-- beyond the camera: DST only runs the world near a player, so the watched villager's surroundings are alive, and a
-- client gets its entities. The camera itself follows the villager's entity on the watcher's screen.
-- THE MAP: every villager has a map icon drawn over the fog for everyone; an observer's own exploring is switched
-- off and the villagers' positions are revealed into their map instead (what any villager has seen, the map has).
-- ZOOM AND CLOUDS: the camera's furthest distance is raised and the HUD's cloud layer is kept off.
-- THE DARK: always seen through while observing (the user: "it should look obviously like night time, and it should
-- be on all the time ... no reason to toggle darkness") - the game's own night vision for this player's screen, with
-- the night's own colours kept (dusk looks like dusk, night like night, only nothing is black). Visual only: the
-- world's real light, which Charlie and the villagers go by, is not touched.
-- THE ZOOM STAYS where it is put: the game only pulls a far camera back in while its cloud layer is up, which is
-- off here; and if something resets the camera (the game does on some events), the limit and the distance are put back.
local G = GLOBAL
local NS = "aivobserver"
local ZOOM = GetModConfigData("zoom") or 160
local MAPON = GetModConfigData("map") ~= false

local function isVillager(e) return e:IsValid() and e:HasTag("aivillager") and e.aivbuild ~= nil and e.aivbuild:value() ~= "" end
local function alive(e) return isVillager(e) and not (e.components.health and e.components.health:IsDead()) end

-- ======================================================================================================= server

local function villagers()
    local list = {}
    for _, e in G.pairs(G.Ents) do
        if alive(e) then list[#list + 1] = e end
    end
    G.table.sort(list, function(a, b) return a.aivbuild:value() < b.aivbuild:value() end)
    return list
end

local function tell(player, build)
    if player.userid then G.SendModRPCToClient(G.GetClientModRPC(NS, "target"), player.userid, build or "", player._aivobs ~= nil) end
end

local function setHidden(player, on)
    local c = player.components
    if on then
        player:Hide()
        player:AddTag("aivobserver")
        player:AddTag("notarget")
        if player.DynamicShadow then player.DynamicShadow:Enable(false) end
        -- (not on the map either: the user, "I don't want myself to be in the map in observer mode")
        if player.MiniMapEntity then player.MiniMapEntity:SetEnabled(false) end
        c.health:SetInvincible(true)
        if c.hunger then c.hunger:Pause() end
        if c.sanity then c.sanity.ignore = true end
        if c.temperature then c.temperature:SetTemp(20) end
        if c.moisture then G.pcall(function() c.moisture:ForceDry(true, player) end) end
        G.RemovePhysicsColliders(player)
        -- (with no collisions it can walk out over the sea, and drowning hurts even the invincible: no drowning)
        if c.drownable then c.drownable.enabled = false end
        c.locomotor:SetExternalSpeedMultiplier(player, NS, 2.5)
        if c.combat then c.combat:SetTarget(nil) end
    else
        player:Show()
        player:RemoveTag("aivobserver")
        player:RemoveTag("notarget")
        if player.DynamicShadow then player.DynamicShadow:Enable(true) end
        if player.MiniMapEntity then player.MiniMapEntity:SetEnabled(true) end
        c.health:SetInvincible(false)
        if c.hunger then c.hunger:Resume() end
        if c.sanity then c.sanity.ignore = nil end
        if c.temperature then c.temperature:SetTemp(nil) end
        if c.moisture then G.pcall(function() c.moisture:ForceDry(false, player) end) end
        G.ChangeToCharacterPhysics(player)
        if c.drownable then c.drownable.enabled = true end
        c.locomotor:RemoveExternalSpeedMultiplier(player, NS)
    end
    if MAPON and player.player_classified and player.player_classified.MapExplorer then
        G.pcall(function() player.player_classified.MapExplorer:EnableUpdate(not on) end)
    end
end

local function stopFollow(player)
    local o = player._aivobs
    if o and o.task then o.task:Cancel() o.task = nil end
    if o then o.target = nil end
end

local function follow(player, v)
    local o = player._aivobs
    stopFollow(player)
    o.target = v
    local function step()
        if not (o.target and alive(o.target)) then
            stopFollow(player)
            tell(player, "")
            return
        end
        local x, _, z = o.target.Transform:GetWorldPosition()
        if player:GetDistanceSqToPoint(x, 0, z) > 0.25 then player.Physics:Teleport(x, 0, z) end
    end
    o.task = player:DoPeriodicTask(0.3, step)
    step()
    tell(player, v.aivbuild:value())
end

local function setMode(player, on)
    if on == (player._aivobs ~= nil) then return end
    if on then
        local x, y, z = player.Transform:GetWorldPosition()
        player._aivobs = {from = G.Vector3(x, y, z), index = 0}
        setHidden(player, true)
        tell(player, "")
    else
        local o = player._aivobs
        stopFollow(player)
        setHidden(player, false)
        player._aivobs = nil
        if o.from then player.Physics:Teleport(o.from.x, 0, o.from.z) end
        tell(player, "")
    end
end

local function admin(player)
    local c = player.userid and G.TheNet:GetClientTableForUser(player.userid)
    return c ~= nil and c.admin == true
end

AddModRPCHandler(NS, "mode", function(player, on)
    if not admin(player) then return end
    setMode(player, on == true)
end)

AddModRPCHandler(NS, "cycle", function(player, dir)
    if not admin(player) then return end
    if not player._aivobs then setMode(player, true) end
    local o = player._aivobs
    local list = villagers()
    if #list == 0 then tell(player, "") return end
    local i = 0
    for k, v in G.ipairs(list) do if v == o.target then i = k end end
    i = (i - 1 + (dir == -1 and -1 or 1)) % #list + 1
    if o.target == nil and dir ~= -1 then i = 1 end
    follow(player, list[i])
end)

-- what is written on a thing the player clicked (a sign): the text goes back to that player's screen
AddModRPCHandler(NS, "read", function(player, thing)
    if G.type(thing) ~= "table" or not thing.IsValid or not thing:IsValid() then return end
    local w = thing.components.writeable
    if not w or not player.userid then return end
    local text = w.text
    G.SendModRPCToClient(G.GetClientModRPC(NS, "text"), player.userid, (text and text ~= "") and text or "(nothing is written on it)")
end)

AddModRPCHandler(NS, "free", function(player)
    if not admin(player) or not player._aivobs then return end
    stopFollow(player)
    tell(player, "")
end)

-- the villagers on the map (an icon each, over the fog, for everyone) and, for observers, what the villagers see
local function world(inst)
    if not inst.ismastersim then return end
    local icons = G.setmetatable({}, {__mode = "k"})
    inst:DoPeriodicTask(1, function()
        local list = villagers()
        for _, v in G.ipairs(list) do
            if not icons[v] then
                local icon = G.SpawnPrefab("globalmapicon")
                if icon then
                    icon:TrackEntity(v, nil, v.aivbuild:value() .. ".png")
                    icon.MiniMapEntity:SetPriority(11)
                    icons[v] = icon
                end
            end
        end
        if not MAPON then return end
        for _, p in G.ipairs(G.AllPlayers) do
            local ex = p._aivobs and p.player_classified and p.player_classified.MapExplorer
            if ex then
                for _, v in G.ipairs(list) do
                    local x, y, z = v.Transform:GetWorldPosition()
                    G.pcall(function() ex:RevealArea(x, 0, z) end)
                end
            end
        end
    end, 2)
end
AddPrefabPostInit("forest", world)
AddPrefabPostInit("cave", world)

AddPlayerPostInit(function(player)
    if not G.TheWorld.ismastersim then return end
    player:ListenForEvent("onremove", function() stopFollow(player) end)
end)

-- ======================================================================================================= client

if G.TheNet:IsDedicated() then return end

local hudFor                -- (defined further down: the HUD while observing)
local C = {on = false, want = "", target = nil, dark = false, maxdist = nil, dist = nil}
-- (the game's usual colours for each part of the day: with night vision's light under them, night is blue and dim
--  but everything in it can be seen)
local NIGHT_CC = {
    day = "images/colour_cubes/day05_cc.tex", dusk = "images/colour_cubes/dusk03_cc.tex",
    night = "images/colour_cubes/night03_cc.tex", full_moon = "images/colour_cubes/purple_moon_cc.tex",
}

local function camTo(e)
    if C.target == e then return end
    C.target = e
    G.TheCamera:SetTarget(e or G.TheFocalPoint)     -- (the game's own target is the focal point, which follows the player)
    if e then
        -- (never leave the camera on an entity that goes: followcamera crashes on a removed target)
        e:ListenForEvent("onremove", function()
            if C.target == e then
                C.target = nil
                G.TheCamera:SetTarget(G.TheFocalPoint)
            end
        end)
    end
end

-- how light the observer's night is (the game's night vision uses 200 of 255 - "super clear"; the user: "dark should
-- be darker ... it doesn't have to be super clear"): the day and the dusk as the game lights them, the night a dim blue
local NIGHT = GetModConfigData("night") or 80
local AMBIENT = {
    PHASE_COLOURS = {
        default = {
            day = {colour = G.Point(255 / 255, 230 / 255, 158 / 255), time = 4},
            dusk = {colour = G.Point(110 / 255, 105 / 255, 110 / 255), time = 6},
            night = {colour = G.Point(NIGHT * 0.85 / 255, NIGHT * 0.95 / 255, NIGHT * 1.15 / 255), time = 8},
        },
    },
    FULL_MOON_COLOUR = {colour = G.Point(84 / 255, 122 / 255, 156 / 255), time = 8},
    CAVE_COLOUR = {colour = G.Point(NIGHT * 0.85 / 255, NIGHT * 0.9 / 255, NIGHT / 255), time = 2},
}

local function setDark(on)
    local p = G.ThePlayer
    if not p or C.dark == on then return end
    C.dark = on
    local pv = p.components.playervision
    if not pv then return end
    if on then pv:PushForcedNightVision(NS, 10, NIGHT_CC, true, AMBIENT) else pv:PopForcedNightVision(NS) end
end

local function setOn(on)
    if C.on == on then return end
    C.on = on
    local cam = G.TheCamera
    if on then
        C.maxdist = C.maxdist or cam.maxdist
        C.dist0 = cam.distancetarget
        cam:SetMaxDistance(ZOOM)
        C.dist = cam.distancetarget
        setDark(true)
    else
        if C.maxdist then cam:SetMaxDistance(C.maxdist) end
        if C.dist0 then cam:SetDistance(math.min(C.dist0, C.maxdist or C.dist0)) end      -- (the zoom it had before)
        camTo(nil)
        setDark(false)
    end
end

AddClientModRPCHandler(NS, "target", function(build, on)
    setOn(on == true)
    C.want = build or ""
    if C.want == "" then camTo(nil) end
end)

-- the watched villager's entity, once this game has it: the camera goes to it
local function seek()
    hudFor(C.on)
    if not (C.on and G.ThePlayer) then return end
    -- (the zoom stays: a camera reset by the game gets its far limit and the distance it had back)
    local cam = G.TheCamera
    if cam.maxdist ~= ZOOM then
        cam:SetMaxDistance(ZOOM)
        if C.dist then cam:SetDistance(C.dist) end
    else
        C.dist = cam.distancetarget
    end
    if not C.dark then setDark(true) end
    if C.want == "" then return end
    if C.target and C.target:IsValid() and C.target.aivbuild and C.target.aivbuild:value() == C.want then return end
    local x, y, z = G.ThePlayer.Transform:GetWorldPosition()
    for _, e in G.ipairs(G.TheSim:FindEntities(x, y, z, 40, {"aivillager"})) do
        if e.aivbuild and e.aivbuild:value() == C.want then
            camTo(e)
            return
        end
    end
end

-- THE HUD WHILE OBSERVING (the user: "I don't want my statuses showing nor my inventory nor crafting UI. I do want time
-- of day UI though. When following a villager, I want to see their statuses instead"): the player's own badges, pack
-- and crafting menu are put away (the clock stays); where the badges were, the watched villager's health, hunger and
-- sanity, with their numbers - from the villager's own net string (aivillager.stat)
local Widget = G.require "widgets/widget"
local Badge = G.require "widgets/badge"
local STATS = {
    {key = "hunger", build = "status_hunger", tint = {255 / 255, 204 / 255, 51 / 255, 1}, x = -40, y = 20},
    {key = "health", build = "status_health", tint = {174 / 255, 21 / 255, 21 / 255, 1}, x = 40, y = 20},
    {key = "sanity", build = "status_sanity", tint = {232 / 255, 123 / 255, 15 / 255, 1}, x = 0, y = -40},
}
local function villagerBadges(hud)
    if hud.aivobs_stats then return hud.aivobs_stats end
    local ctl = hud.controls
    local root = ctl.status:GetParent():AddChild(Widget("aivobs_stats"))
    root:SetPosition(ctl.status:GetPosition():Get())
    root.badges = {}
    for _, s in G.ipairs(STATS) do
        local b = root:AddChild(Badge(nil, G.ThePlayer, s.tint, s.build, nil, nil, true))
        b:SetPosition(s.x, s.y, 0)
        root.badges[s.key] = b
    end
    root:Hide()
    hud.aivobs_stats = root
    return root
end

hudFor = function(observing)
    local hud = G.ThePlayer and G.ThePlayer.HUD
    local ctl = hud and hud.controls
    if not ctl then return end
    local function vis(w, on) if w then if on then w:Show() else w:Hide() end end end
    if C.hudOff ~= observing then
        C.hudOff = observing
        if not observing then
            vis(ctl.status, true)
            vis(ctl.inv, true)
            vis(ctl.craftingmenu, true)
            if hud.aivobs_stats then hud.aivobs_stats:Hide() end
            return
        end
    end
    if not observing then return end
    -- (again and again: the game shows the pack and the crafting menu itself after the map and other screens)
    vis(ctl.status, false)
    vis(ctl.inv, false)
    vis(ctl.craftingmenu, false)
    local root = villagerBadges(hud)
    local t = C.target
    local st = t and t:IsValid() and t.aivstat and t.aivstat:value() or ""
    local hp, hpmax, hu, humax, sa, samax = st:match("^(%-?%d+) (%d+) (%-?%d+) (%d+) (%-?%d+) (%d+)$")
    if not hp then root:Hide() return end
    root:Show()
    local function set(key, cur, max)
        cur, max = G.tonumber(cur), G.math.max(1, G.tonumber(max))
        local b = root.badges[key]
        b:SetPercent(G.math.max(0, G.math.min(1, cur / max)), max)
        b.num:SetString(G.tostring(G.math.max(0, cur)))
        b.num:Show()
    end
    set("health", hp, hpmax)
    set("hunger", hu, humax)
    set("sanity", sa, samax)
end

-- no clouds while observing (the HUD puts them up by how far out the camera is)
AddClassPostConstruct("screens/playerhud", function(self)
    local update = self.UpdateClouds
    self.UpdateClouds = function(hud, camera)
        if not C.on then return update(hud, camera) end
        if hud.clouds_on then
            camera.should_push_down = false
            hud.clouds_on = false
            hud.clouds:Hide()
            G.TheFocalPoint.SoundEmitter:KillSound("windsound")
            G.TheMixer:PopMix("high")
        end
    end
end)

-- A SIGN CLICKED: what is written on it, on the screen for a while (the user: "the observer mod should let me see
-- what's written on these items if I click on them") - asked of the server, which has the text
local Text = G.require "widgets/text"
local function showText(text)
    local hud = G.ThePlayer and G.ThePlayer.HUD
    if not hud then return end
    if not hud.aivobs_sign then
        local t = hud.controls.top_root:AddChild(Text(G.NEWFONT_OUTLINE, 30))
        t:SetPosition(0, -170)
        t:SetColour(1, 0.95, 0.8, 1)
        t:SetClickable(false)
        hud.aivobs_sign = t
    end
    local t = hud.aivobs_sign
    t:SetString("A sign says:\n" .. (G.tostring(text):gsub(" / ", "\n")))
    t:Show()
    if t.hidetask then t.hidetask:Cancel() end
    t.hidetask = G.ThePlayer:DoTaskInTime(12, function() t:Hide() t.hidetask = nil end)
end
AddClientModRPCHandler(NS, "text", showText)

local function hudUp()
    local s = G.TheFrontEnd and G.TheFrontEnd:GetActiveScreen()
    return G.ThePlayer ~= nil and s ~= nil and s.name == "HUD"
end
local function key(name, fn)
    local k = G[GetModConfigData(name) or ""]
    if k then G.TheInput:AddKeyDownHandler(k, function() if hudUp() then fn() end end) end
end
local function rpc(name, ...) G.SendModRPCToServer(G.GetModRPC(NS, name), ...) end

key("key_mode", function()
    rpc("mode", not C.on)
end)
key("key_next", function() rpc("cycle", 1) end)
key("key_prev", function() rpc("cycle", -1) end)
key("key_free", function() if C.on then rpc("free") end end)

G.TheInput:AddMouseButtonHandler(function(button, down)
    if button ~= G.MOUSEBUTTON_LEFT or not down or not hudUp() then return end
    local e = G.TheInput:GetWorldEntityUnderMouse()
    if e and e:IsValid() and (e:HasTag("_writeable") or e.prefab == "homesign" or e.prefab == "arrowsign_post") then
        rpc("read", e)
    end
end)

AddPlayerPostInit(function(player)
    player:DoTaskInTime(1, function()
        if player ~= G.ThePlayer then return end
        C.on, C.want, C.target, C.dark, C.maxdist, C.hudOff = false, "", nil, false, nil, nil
        player:DoPeriodicTask(0.25, seek)
    end)
end)
