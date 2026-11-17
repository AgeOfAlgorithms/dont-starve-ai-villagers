-- Dev only: the Observer mod (SCENE_SRC=observer sh tools/devtest/run.sh). Two villagers, one near and one 70 units
-- off; the scene presses the mod's keys (F5, ], ], [, \, F6) as a player would and logs what the player, the camera
-- and the map are after each; screenshots: following a villager, zoomed far out at night with and without seeing
-- in the dark, the map.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local woodie, willow, X, Z
local function press(k)
    G.TheInput:OnRawKey(G[k], true)
    G.TheInput:OnRawKey(G[k], false)
    out("key", k)
end
local function report(tag)
    local p = G.ThePlayer
    local x, _, z = p.Transform:GetWorldPosition()
    local t = G.TheCamera.target
    local icons = 0
    for _, e in G.pairs(G.Ents) do if e.prefab == "globalmapicon" then icons = icons + 1 end end
    local function dist(e) return e and e:IsValid() and G.string.format("%.0f", G.math.sqrt(p:GetDistanceSqToInst(e))) or "-" end
    out(tag, "observer tag", G.tostring(p:HasTag("aivobserver")), "notarget", G.tostring(p:HasTag("notarget")), "invincible",
        G.tostring(p.components.health:IsInvincible()), "visible", G.tostring(p.entity:IsVisible()), "from start",
        G.string.format("%.0f", G.math.sqrt((x - X) ^ 2 + (z - Z) ^ 2)), "to Woodie", dist(woodie), "to Willow", dist(willow),
        "camera on", G.tostring((t == p or t == G.TheFocalPoint) and "the player" or (t and t.aivbuild and t.aivbuild:value()) or t),
        "maxdist", G.tostring(G.TheCamera.maxdist), "dist", G.string.format("%.0f", G.TheCamera.distance or 0),
        "clouds", G.tostring(p.HUD.clouds_on), "nightvision", G.tostring(p.components.playervision:HasNightVision()), "map icons", icons)
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    local pos = G.ThePlayer:GetPosition()
    X, Z = pos.x, pos.z
    woodie = G.SpawnPrefab("aivillager"); woodie.Transform:SetPosition(X + 8, 0, Z + 4); woodie:SetPerson("woodie")
    willow = G.SpawnPrefab("aivillager"); willow.Transform:SetPosition(X + 70, 0, Z); willow:SetPerson("willow")
    out("staged: Woodie 9 units off, Willow 70 off")
end)
later(9, function() report("before") out("STATE Woodie before", S.state(woodie):sub(1, 260)) end)
later(10, function() press("KEY_F5") end)
later(12, function() report("observer on") out("STATE Woodie (the observer should not be in it)", S.state(woodie):sub(1, 260)) end)
later(13, function() press("KEY_RIGHTBRACKET") end)
later(16, function()
    report("first villager")
    local hud = G.ThePlayer.HUD
    local st = hud.aivobs_stats
    out("hud: own status shown", G.tostring(hud.controls.status.shown), "pack", G.tostring(hud.controls.inv.shown), "crafting",
        G.tostring(hud.controls.craftingmenu.shown), "clock", G.tostring(hud.controls.clock.shown), "villager badges",
        G.tostring(st and st.shown), "health", G.tostring(st and st.badges.health.num:GetString()), "hunger",
        G.tostring(st and st.badges.hunger.num:GetString()), "sanity", G.tostring(st and st.badges.sanity.num:GetString()),
        "stat", G.tostring(G.TheCamera.target and G.TheCamera.target.aivstat and G.TheCamera.target.aivstat:value()))
    out("SHOT follow1")
end)
later(17, function() press("KEY_RIGHTBRACKET") end)
later(21, function() report("second villager") out("SHOT follow2") end)
later(22, function() press("KEY_LEFTBRACKET") end)
later(25, function()
    report("back to the first")
    G.TheCamera:SetDistance(150)
end)
later(30, function() report("zoomed out") out("SHOT far") end)
later(31, function() G.TheWorld:PushEvent("ms_setclocksegs", {day = 1, dusk = 1, night = 14}) G.TheWorld:PushEvent("ms_setphase", "night") G.TheCamera:SetDistance(60) end)
later(37, function() report("night") out("SHOT night") end)
later(38, function()
    -- (a camera reset, as the game does on some events: the far limit and the distance must come back)
    G.TheCamera:SetDistance(120)
end)
later(40, function() G.TheCamera:SetDefault() end)
later(42, function() report("after a camera reset (dist should be 120 again)") end)
later(43, function() press("KEY_BACKSLASH") end)
later(45, function()
    report("free camera")
    local hud = G.ThePlayer.HUD
    out("hud in free camera: villager badges", G.tostring(hud.aivobs_stats and hud.aivobs_stats.shown), "own status", G.tostring(hud.controls.status.shown))
    hud.controls:ToggleMap()
end)
later(48, function() out("SHOT map") end)
later(50, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(50.5, function()
    local sign = G.SpawnPrefab("homesign")
    local x, _, z = G.ThePlayer.Transform:GetWorldPosition()
    sign.Transform:SetPosition(x + 3, 0, z)
    sign.components.writeable:SetText("Flint and gold: 60 m NE of camp - Woodie / Torch before dusk - Willow")
    later(1, function() G.SendModRPCToServer(G.GetModRPC("aivobserver", "read"), sign) end)
end)
later(53, function()
    local t = G.ThePlayer.HUD.aivobs_sign
    out("sign text shown:", (G.tostring(t and t:GetString()):gsub("\n", " | ")))
    out("SHOT sign")
end)
later(54, function() press("KEY_F5") end)
later(57, function()
    report("observer off")
    local hud = G.ThePlayer.HUD
    out("hud after: own status", G.tostring(hud.controls.status.shown), "pack", G.tostring(hud.controls.inv.shown), "crafting",
        G.tostring(hud.controls.craftingmenu.shown), "villager badges", G.tostring(hud.aivobs_stats and hud.aivobs_stats.shown))
    out("DONE")
end)
