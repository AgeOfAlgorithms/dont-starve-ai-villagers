-- AI Villagers Observer: a way to WATCH the villagers (the user, 2026-11-16: "easily switch between villagers' povs,
-- see the map with everyone on it with shared fog of war (map revealed if any of the agents reveal it, excluding
-- myself the player), see from farther up without clouds blocking my view, see clearly in the dark").
--
-- OBSERVER MODE (an admin's, F5): the server makes the player unseen and untouchable - hidden, no collisions, no
-- target for anything, needs paused, tagged "aivobserver" (the villagers leave such players out of what they see) -
-- and, while a villager is watched, keeps the player ON that villager (a moment's teleport every 0.3 s). That matters
-- beyond the camera: DST only runs the world near a player, so the watched villager's surroundings are alive, and a
-- client gets its entities. The camera itself follows the villager's entity on the watcher's screen.
-- THE BODY: the player's body stays where it was, asleep (a stand-in that nothing can touch), and they wake up in it
-- on leaving observer mode.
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
PrefabFiles = {"aivobs_body"}
-- THE PINS: the places each villager remembers, on the map, in that villager's colour (the user, 2026-11-17: "places
-- remembered should show on the map with different colored markers for each villager"). The pictures are this mod's
-- own (tools/make_pins.py: aivpin_1 .. aivpin_12); a villager's colour goes by who it is, so the server (which puts
-- the pins down) and a watcher's screen (which names the colour) agree without sending anything.
Assets = {Asset("ATLAS", "images/aivobs_pins.xml"), Asset("IMAGE", "images/aivobs_pins.tex"),
    Asset("ATLAS", "images/aivobs_pointer.xml"), Asset("IMAGE", "images/aivobs_pointer.tex")}
AddMinimapAtlas("images/aivobs_pins.xml")
local PINS = {"red", "orange", "yellow", "lime", "green", "teal", "sky blue", "blue", "purple", "pink", "white", "grey"}
local WHO = {wilson = 1, willow = 2, wolfgang = 3, wendy = 5, woodie = 12, wickerbottom = 9, waxwell = 8, wathgrithr = 7,
    webber = 4, winona = 6, wes = 11, wx78 = 10}
local function pinOf(build)
    if WHO[build] then return WHO[build] end
    local h = 0
    for i = 1, #build do h = (h * 31 + build:byte(i)) % 9973 end
    return h % #PINS + 1
end
local ZOOM = GetModConfigData("zoom") or 160
-- (the free camera's pace - the user, 2026-11-17: "pan much faster in observer's free view")
local SPEED = GetModConfigData("speed") or 6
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
        c.locomotor:SetExternalSpeedMultiplier(player, NS, SPEED)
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

-- THE BODY LEFT BEHIND (the user: "can my body still be in the game where I left it while I'm in observer mode? make
-- it sleep or something"): a sleeping stand-in in the player's look, where they were; they wake up there on leaving.
-- (A ghost leaves none.)
local function leaveBody(player, o)
    if player:HasTag("playerghost") then return end
    local body = G.SpawnPrefab("aivobs_body")
    if not body then return end
    body.Transform:SetPosition(o.from.x, 0, o.from.z)
    body:Dress(player)
    o.body = body
end
local function takeBody(o)
    if o and o.body then
        if o.body:IsValid() then o.body:Remove() end
        o.body = nil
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
        leaveBody(player, player._aivobs)
        setHidden(player, true)
        tell(player, "")
    else
        local o = player._aivobs
        stopFollow(player)
        setHidden(player, false)
        player._aivobs = nil
        if o.from then player.Physics:Teleport(o.from.x, 0, o.from.z) end
        -- (back in the body: it gets up where it lay)
        if o.body then
            if o.body:IsValid() then player.Transform:SetRotation(o.body.Transform:GetRotation()) end
            takeBody(o)
            if player.sg and player.sg:HasState("wakeup") and not player.components.health:IsDead() then player.sg:GoToState("wakeup") end
        end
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
    local pins = {}                                             -- villager -> {text = its places as sent, ents = {...}}
    local function unpin(v)
        for _, e in G.ipairs(pins[v].ents) do if e:IsValid() then e:Remove() end end
        pins[v] = nil
    end
    local function pin(v)
        local text = v.aivplaces ~= nil and v.aivplaces:value() or ""
        local was = pins[v]
        if was and was.text == text then return end
        if was then unpin(v) end
        local ents = {}
        local icon = "aivpin_" .. pinOf(v.aivbuild:value()) .. ".tex"
        for part in text:gmatch("[^;]+") do
            local x, z = part:match("|(%-?%d+)|(%-?%d+)$")
            if x then
                for _, kind in G.ipairs({"globalmapicon", "globalmapiconnoproxy"}) do     -- (both kinds: see below)
                    local e = G.SpawnPrefab(kind)
                    if e then
                        e.Transform:SetPosition(G.tonumber(x), 0, G.tonumber(z))
                        e.MiniMapEntity:SetIcon(icon)
                        e.MiniMapEntity:SetPriority(6)
                        ents[#ents + 1] = e
                    end
                end
            end
        end
        pins[v] = {text = text, ents = ents}
    end
    inst:DoPeriodicTask(1, function()
        local list = villagers()
        for v in G.pairs(pins) do if not v:IsValid() then unpin(v) end end
        if MAPON then for _, v in G.ipairs(list) do pin(v) end end
        for _, v in G.ipairs(list) do
            if not icons[v] then
                -- (TWO markers each, of the game's two kinds - seen in a probe, 2026-11-17: the plain "globalmapicon"
                --  is drawn only while it is OUT of the watcher's range (it stands in for an icon the thing itself
                --  would show near - a villager has none), and "globalmapiconnoproxy" only while it is IN range. One
                --  kind alone left the near villagers, or the far ones, off the map: the user, "map is still not
                --  showing everyone". Each goes when its villager goes.)
                for _, kind in G.ipairs({"globalmapicon", "globalmapiconnoproxy"}) do
                    local icon = G.SpawnPrefab(kind)
                    if icon then
                        icon:TrackEntity(v, nil, v.aivbuild:value() .. ".png")
                        icon.MiniMapEntity:SetPriority(11)
                    end
                end
                icons[v] = true
            end
        end
        -- (a watcher stays unseen and unharmed: the game shows a player again and ends its invincibility by itself at
        --  times - at the end of arriving through the portal, for one; seen in a test run, 2026-11-17)
        for _, p in G.ipairs(G.AllPlayers) do
            if p._aivobs then
                if p.entity:IsVisible() then p:Hide() end
                if p.components.health and not p.components.health:IsInvincible() then p.components.health:SetInvincible(true) end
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
    player:ListenForEvent("onremove", function() stopFollow(player) takeBody(player._aivobs) end)
    -- (a game saved while observing: the player is saved where the BODY lies, not where the camera was)
    local save, load = player.OnSave, player.OnLoad
    player.OnSave = function(inst, data)
        local refs = save and save(inst, data)
        local o = inst._aivobs
        if o and o.from then data.aivobs_from = {x = o.from.x, z = o.from.z} end
        return refs
    end
    player.OnLoad = function(inst, data, ...)
        if load then load(inst, data, ...) end
        local f = data and data.aivobs_from
        if f and f.x and f.z then
            inst:DoTaskInTime(0, function() if not inst._aivobs then inst.Physics:Teleport(f.x, 0, f.z) end end)
        end
    end
end)

-- ======================================================================================================= client

-- (the messages to a watcher's screen are registered HERE, on every machine: a world with caves runs as a server of
--  its own, and a server that had not registered them crashed sending the first one - the user's F5, 2026-11-17)
local onTarget, onText
AddClientModRPCHandler(NS, "target", function(...) if onTarget then onTarget(...) end end)
AddClientModRPCHandler(NS, "text", function(...) if onText then onText(...) end end)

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

onTarget = function(build, on)
    setOn(on == true)
    C.want = build or ""
    if C.want == "" then camTo(nil) end
end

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

-- THE FOLLOWED VILLAGER'S PACK (the user: "I want to be able to see the inventory of villagers when I am following
-- them"): where the player's own pack was, what the villager holds and wears, then what it carries - the game's own
-- item pictures, with how many and, for things that wear out, how much is left. From the villager's net string.
local Image = G.require "widgets/image"
local TextW = G.require "widgets/text"
local function villagerPack(hud, s)
    local ctl = hud.controls
    if not hud.aivobs_pack then
        local root = ctl.bottom_root:AddChild(Widget("aivobs_pack"))
        root:SetPosition(0, 58)
        root:SetScale(0.8)
        root.slots = {}
        hud.aivobs_pack = root
    end
    local root = hud.aivobs_pack
    if s == nil or s == "" then root:Hide() root.was = nil return end
    root:Show()
    if root.was == s then return end
    root.was = s
    for _, w in G.ipairs(root.slots) do w:Kill() end
    root.slots = {}
    local items = {}
    for part in s:gmatch("[^;]+") do
        local slot, image, n, pct = part:match("^(%a?)|([^|]*)|(%d+)|(%d*)$")
        if image then items[#items + 1] = {slot = slot, image = image, n = G.tonumber(n), pct = pct} end
    end
    local STEP, GAP = 74, 26
    local worn = 0
    for _, it in G.ipairs(items) do if it.slot ~= "" then worn = worn + 1 end end
    local width = (#items - 1) * STEP + ((worn > 0 and worn < #items) and GAP or 0)
    local x = -width / 2
    for i, it in G.ipairs(items) do
        if i > 1 and it.slot == "" and items[i - 1].slot ~= "" then x = x + GAP end
        local w = root:AddChild(Widget("slot"))
        w:SetPosition(x, 0)
        w:AddChild(Image("images/hud.xml", it.slot ~= "" and "equip_slot.tex" or "inv_slot.tex"))
        local tex = it.image .. ".tex"
        local atlas = G.GetInventoryItemAtlas(tex, true)
        if atlas then w:AddChild(Image(atlas, tex)) end
        if it.n > 1 then
            local t = w:AddChild(TextW(G.NUMBERFONT, 42, G.tostring(it.n)))
            t:SetPosition(2, 16)
        end
        if it.pct ~= "" then
            local t = w:AddChild(TextW(G.NUMBERFONT, 36, it.pct .. "%"))
            t:SetPosition(5, -30)
        end
        root.slots[#root.slots + 1] = w
        x = x + STEP
    end
end

-- WHAT THE FOLLOWED VILLAGER HAS IN MIND (the user: "can we see the markers + notes that are put down by the villagers
-- as well? it would be cool to debug"): on the left, its goals, its notes to itself, its latest diary lines and the
-- places it remembers (how far and which way from it). (No markers of its own on the map for those: tried, 2026-11-17 -
-- the game's map already draws the bushes, saplings and boulders themselves wherever a villager has been.)
local COMPASS = {"SW", "S", "SE", "E", "NE", "N", "NW", "W"}      -- (the game's compass: scripts/aivillagers/sense.lua)
local function compass(dx, dz)
    -- (the villagers' own directions: sense.lua's S.dir)
    local i = G.math.floor(G.math.atan2(dz, dx) / (G.math.pi / 4) + 0.5) % 8
    return COMPASS[i + 1]
end
local function villagerMind(hud, t)
    local ctl = hud.controls
    if not hud.aivobs_mind then
        local w = ctl.left_root:AddChild(TextW(G.NEWFONT_OUTLINE, 22))
        w:SetHAlign(G.ANCHOR_LEFT)
        w:SetVAlign(G.ANCHOR_TOP)
        w:SetRegionSize(460, 640)
        w:EnableWordWrap(true)
        w:SetPosition(250, -50)
        w:SetColour(1, 0.96, 0.85, 1)
        w:SetClickable(false)
        hud.aivobs_mind = w
    end
    local w = hud.aivobs_mind
    -- THE JOURNAL VIEW (key J): the villager's whole journal in the panel's place, a page at a time
    if (C.journal or 0) > 0 and t and t:IsValid() and t.aivjournal ~= nil then
        local entries = {}
        for e in t.aivjournal:value():gmatch("[^\n]+") do entries[#entries + 1] = e end
        local PER = 12
        local pages = G.math.max(1, G.math.ceil(#entries / PER))
        if C.journal > pages then C.journal = 0
        else
            local lines = {}
            for i = (C.journal - 1) * PER + 1, G.math.min(#entries, C.journal * PER) do lines[#lines + 1] = entries[i] end
            local text = ("JOURNAL (%d entries) - page %d of %d - J: %s\n"):format(#entries, C.journal, pages, C.journal < pages and "next page" or "close")
                .. (#entries > 0 and G.table.concat(lines, "\n") or "- nothing written yet")
            if w.was ~= text then w.was = text w:SetString(text) end
            w:Show()
            return
        end
    end
    local ok = t and t:IsValid() and t.aivmem ~= nil
    local text = ok and t.aivmem:value() or ""
    local places = ok and t.aivplaces:value() or ""
    if places ~= "" then
        local tx, _, tz = t.Transform:GetWorldPosition()
        local lines, own = {}, {}
        for part in places:gmatch("[^;]+") do
            local name, x, z = part:match("^(.-)|(%-?%d+)|(%-?%d+)$")
            if name then
                local dx, dz = G.tonumber(x) - tx, G.tonumber(z) - tz
                local where = ("%d m %s"):format(G.math.floor(G.math.sqrt(dx * dx + dz * dz) / 5 + 0.5) * 5, compass(dx, dz))
                -- (its own pins, "PIN name: its words", read better with the place before the words)
                local pin, note = name:match("^PIN ([^:]*):? ?(.*)$")
                if pin then own[#own + 1] = ("- %s (%s)%s"):format(pin, where, note ~= "" and (": " .. note) or "")
                else lines[#lines + 1] = ("- %s: %s"):format(name, where) end
            end
        end
        -- (two lists: what the villager PINNED itself, in its own words (pin_place), and the resources it has seen,
        --  which are noted for it by kind. The user took the second for the first, 2026-11-17)
        local colour = PINS[pinOf(t.aivbuild:value())]
        text = text .. (text ~= "" and "\n" or "") .. "ITS OWN PINS (its words; " .. colour .. " on the map)\n"
            .. (#own > 0 and G.table.concat(own, "\n") or "- none yet")
        if #lines > 0 then text = text .. "\nRESOURCES SEEN (noted automatically)\n" .. G.table.concat(lines, "\n") end
    end
    if text == "" then w:Hide() return end
    if w.was ~= text then w.was = text w:SetString(text) end
    w:Show()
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
            if hud.aivobs_pack then hud.aivobs_pack:Hide() hud.aivobs_pack.was = nil end
            if hud.aivobs_mind then hud.aivobs_mind:Hide() end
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
    villagerPack(hud, t and t:IsValid() and t.aivinv and t.aivinv:value() or "")
    villagerMind(hud, t)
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
onText = showText

local function hudUp()
    local s = G.TheFrontEnd and G.TheFrontEnd:GetActiveScreen()
    return G.ThePlayer ~= nil and s ~= nil and s.name == "HUD"
end
-- A PIN UNDER THE CURSOR ON THE MAP: its name, its words and whose it is (the user, 2026-11-19: "can you make the
-- descriptions appear on pins when I hover them on the map?", "and who it belongs to as well"). From what each villager
-- sends of its places (aivplaces: "PIN name: words|x|z;..."), which this screen has for every villager it knows of: all
-- of them where the game is hosted, and on a server's client those near enough to be on it - what it had of the others
-- is kept, so a pin of one who walked off still answers.
local seenPlaces = {}                                           -- a villager's look -> what it last sent
local function mapPins()
    local host = G.TheWorld ~= nil and G.TheWorld.ismastersim
    if host then seenPlaces = {} end                            -- (the host sees every villager: nothing stale kept)
    for _, v in G.ipairs(villagers()) do
        if v.aivplaces ~= nil then seenPlaces[v.aivbuild:value()] = v.aivplaces:value() end
    end
    local list = {}
    for build, text in G.pairs(seenPlaces) do
        local who = G.STRINGS.CHARACTER_NAMES[build] or (build:sub(1, 1):upper() .. build:sub(2))
        for part in text:gmatch("[^;]+") do
            local name, x, z = part:match("^(.-)|(%-?%d+)|(%-?%d+)$")
            if name then
                local pin, note = name:match("^PIN ([^:]*):? ?(.*)$")
                list[#list + 1] = {x = G.tonumber(x), z = G.tonumber(z), who = who, colour = PINS[pinOf(build)],
                    name = pin or name, note = pin and note or ""}
            end
        end
    end
    return list
end
local HOVER_PX = 22                                             -- (how near the cursor is to a pin's middle, on the screen)
AddClassPostConstruct("screens/mapscreen", function(self)
    if not MAPON then return end
    local TextW = G.require "widgets/text"
    local tip = self:AddChild(TextW(G.NEWFONT_OUTLINE, 26))
    tip:SetColour(1, 0.95, 0.8, 1)
    tip:SetClickable(false)
    tip:Hide()
    local pins, at = {}, -1
    local update = self.OnUpdate
    self.OnUpdate = function(scr, dt)
        update(scr, dt)
        local ok = G.pcall(function()
            if G.GetTime() - at >= 0.5 then pins, at = mapPins(), G.GetTime() end
            local w, h = G.TheSim:GetScreenSize()
            local cx, cy = scr:GetCursorPosition()
            local hit = {}
            for _, pn in G.ipairs(pins) do
                local mx, my = scr.minimap:WorldPosToMapPos(pn.x, pn.z, 0)
                local dx, dy = (mx - cx) * w / 2, (my - cy) * h / 2
                local d2 = dx * dx + dy * dy
                if d2 <= HOVER_PX * HOVER_PX then hit[#hit + 1] = {d2 = d2, pin = pn} end
            end
            if #hit == 0 or G.TheInput:ControllerAttached() then tip:Hide() return end
            G.table.sort(hit, function(a, b) return a.d2 < b.d2 end)
            local lines = {}
            for i = 1, G.math.min(#hit, 4) do
                local pn = hit[i].pin
                lines[#lines + 1] = ("%s%s\n%s's pin (%s)"):format(pn.name, pn.note ~= "" and (": " .. pn.note) or "", pn.who, pn.colour)
            end
            local text = G.table.concat(lines, "\n\n")
            if tip.was ~= text then tip.was = text tip:SetString(text) end
            -- (above the cursor, and kept on the screen)
            local tw, th = tip:GetRegionSize()
            local sx, sy = G.TheSim:GetPosition()
            tip:SetPosition(G.math.clamp(sx, tw / 2 + 8, w - tw / 2 - 8), G.math.clamp(sy + th / 2 + 26, th / 2 + 8, h - th / 2 - 8))
            tip:Show()
        end)
        if not ok then tip:Hide() end
    end
end)

local function key(name, fn)
    local k = G[GetModConfigData(name) or ""]
    if k then G.TheInput:AddKeyDownHandler(k, function() if hudUp() then fn() end end) end
end
local function rpc(name, ...) G.SendModRPCToServer(G.GetModRPC(NS, name), ...) end

-- THE FINGER POINTER (the user, 2026-11-19: "can you make an animated finger icon for my in-game mouse pointer? I
-- need this for streaming cuz I'm not streaming my mouse positions. Make this a toggleable option"): a gloved hand
-- over everything on the screen - the game, the map, the menus - its fingertip where the mouse is. It breathes a
-- little, presses down while a button is held, and a ring spreads from every click. On this screen only; the option
-- "Finger pointer" says whether it is there to begin with, its key shows and hides it. (tools/make_pointer.py)
local PTR = {on = GetModConfigData("pointer") == true, size = GetModConfigData("pointer_size") or 1}
local PTR_ATLAS = "images/aivobs_pointer.xml"
local PTR_TIP = {22, 14}                                         -- (the fingertip in the 128 x 128 picture, from its top left)
local function pointer()
    local fe = G.TheFrontEnd
    if not (fe and fe.overlayroot) or (G.TheNet and G.TheNet:IsDedicated()) then return nil end
    if PTR.root and PTR.root.inst:IsValid() then return PTR.root end
    local Widget = G.require "widgets/widget"
    local Image = G.require "widgets/image"
    local root = fe.overlayroot:AddChild(Widget("aivobs_pointer"))
    root:SetClickable(false)
    root.rings = {}
    root.hand = root:AddChild(Image(PTR_ATLAS, "aivptr_up.tex"))
    root.hand:SetClickable(false)
    root.t, root.down, root.press = 0, 0, 0
    root.OnUpdate = function(self, dt)
        dt = dt or 0.033
        self.t = self.t + dt
        local _, h = G.TheSim:GetScreenSize()
        local pos = G.TheInput:GetScreenPosition()
        local held = self.down > 0
        -- (pressing: quick down, a little slower up)
        self.press = held and G.math.min(1, self.press + dt * 14) or G.math.max(0, self.press - dt * 7)
        local tex = self.press > 0.5 and "aivptr_down.tex" or "aivptr_up.tex"
        if self.tex ~= tex then self.tex = tex self.hand:SetTexture(PTR_ATLAS, tex) end
        -- (its size by the screen's height; it breathes 3%, and is a touch smaller pressed - always about the fingertip)
        local sc = PTR.size * (h / 1080) * 0.62 * (1 + 0.03 * G.math.sin(self.t * 3.2)) * (1 - 0.06 * self.press)
        self.hand:SetScale(sc, sc)
        self.hand:SetPosition(pos.x + (64 - PTR_TIP[1]) * sc, pos.y - (64 - PTR_TIP[2]) * sc)
        for i = #self.rings, 1, -1 do
            local r = self.rings[i]
            r.age = r.age + dt
            local k = r.age / 0.38
            if k >= 1 then r.w:Kill() G.table.remove(self.rings, i)
            else
                local rs = PTR.size * (h / 1080) * (0.25 + 1.0 * k)
                r.w:SetScale(rs, rs)
                r.w:SetTint(1, 1, 1, 1 - k)
            end
        end
    end
    root.Click = function(self)
        local pos = G.TheInput:GetScreenPosition()
        local w = self:AddChild(Image(PTR_ATLAS, "aivptr_ring.tex"))
        w:SetClickable(false)
        w:SetPosition(pos.x, pos.y)
        w:SetScale(0.01, 0.01)
        w:MoveToBack()
        self.rings[#self.rings + 1] = {w = w, age = 0}
    end
    root:StartUpdating()
    PTR.root = root
    return root
end
local function pointerShow()
    local root = pointer()
    if not root then return end
    if PTR.on then root:Show() root:MoveToFront() else root:Hide() end
end
G.TheInput:AddMouseButtonHandler(function(button, down)
    local root = PTR.on and PTR.root
    if not (root and root.inst:IsValid()) then return end
    if button ~= G.MOUSEBUTTON_LEFT and button ~= G.MOUSEBUTTON_RIGHT and button ~= G.MOUSEBUTTON_MIDDLE then return end
    root.down = G.math.max(0, root.down + (down and 1 or -1))
    if down then root:Click() end
end)
AddSimPostInit(function() pointerShow() end)
do
    -- (its key works wherever you are - on the map too, not only with the HUD up - but not while you type)
    local k = G[GetModConfigData("key_pointer") or ""]
    if k then
        G.TheInput:AddKeyDownHandler(k, function()
            local s = G.TheFrontEnd and G.TheFrontEnd:GetActiveScreen()
            if s and s.name == "ConsoleScreen" or (G.TheFrontEnd and G.TheFrontEnd.textProcessorWidget ~= nil) then return end
            PTR.on = not PTR.on
            pointerShow()
            if PTR.root then PTR.root.down = 0 end
        end)
    end
end

key("key_mode", function()
    rpc("mode", not C.on)
end)
key("key_next", function() rpc("cycle", 1) end)
key("key_prev", function() rpc("cycle", -1) end)
key("key_free", function() if C.on then rpc("free") end end)
key("key_journal", function() if C.on then C.journal = (C.journal or 0) + 1 end end)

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
