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
    for _, e in G.pairs(G.Ents) do if e.prefab == "globalmapiconnoproxy" or e.prefab == "globalmapicon" then icons = icons + 1 end end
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
    for _, name in G.ipairs({"axe", "armorwood", "strawhat", "log", "log", "log", "berries", "torch", "cutgrass"}) do
        local it = G.SpawnPrefab(name)
        if it.components.equippable then woodie.components.inventory:Equip(it) else woodie.components.inventory:GiveItem(it) end
    end
    local mem = woodie.aiv.mem
    mem.goals = {"Build a fire pit before night", "Stock 20 logs at the camp"}
    mem.notes = {"Flint lies north of the portal", "Willow has the only axe"}
    mem.places = {{name = "Berry Bush", x = X + 30, z = Z + 10, n = 3}, {name = "Sapling", x = X - 20, z = Z + 25, n = 4},
        {name = "Boulder", x = X + 15, z = Z - 35, n = 2}, {name = "Grass", x = X - 30, z = Z - 20, n = 5}}
    woodie.aiv.mem.pins = {{name = "home", note = "fire pit and chest, come back before dusk", x = X + 5, z = Z + 5, day = 1},
        {name = "danger", note = "spider nests, keep out", x = X - 35, z = Z + 30, day = 1}}
    willow.aiv.mem.places = {{name = "Flint", x = X + 40, z = Z - 15, n = 2}, {name = "Pond", x = X - 10, z = Z - 40, n = 1},
        {name = "Carrot", x = X + 55, z = Z + 20, n = 1}}
    for i = 1, 14 do mem.notes[#mem.notes + 1] = "day 1: journal entry " .. i .. " - gold lies by the two boulders east of the pond" end
    G.require("aivillagers/memory").add(woodie, "chopped 6 logs by the portal")
    out("staged: Woodie 9 units off, Willow 70 off")
end)
later(7, function()
    local function call(name, args)
        local r = Mind.onCall(woodie, {id = "p" .. name, name = name, args = args, from = {}, lines = {"scene " .. name}})
        out("CALL", name, "->", G.tostring(r):sub(1, 90))
    end
    call("pin_place", {name = "beefalo herd", note = "six of them, good for wool; keep clear in spring"})
    call("unpin_place", {name = "nothing"})
    call("go_to", {place = "danger"})
    out("STATE pins", (S.state(woodie):match("Places you pinned:[^%c]*") or "none"))
end)
later(8.8, function() Mind.onCall(woodie, {id = "pstop", name = "stop", args = {}, from = {}, lines = {"scene stop"}}) end)
later(9, function() report("before") out("STATE Woodie before", (S.state(woodie):gsub("Around you.-%. ", "")):sub(1, 700)) end)
later(10, function() press("KEY_F5") end)
later(12, function() report("observer on") out("STATE Woodie (the observer should not be in it)", S.state(woodie):sub(1, 260)) end)
later(12.5, function()
    local n, b = 0
    for _, e in G.pairs(G.Ents) do if e.prefab == "aivobs_body" then n = n + 1 b = e end end
    local bx, _, bz = 0, 0, 0
    if b then bx, _, bz = b.Transform:GetWorldPosition() end
    out("body: count", n, "from start", b and G.string.format("%.1f", G.math.sqrt((bx - X) ^ 2 + (bz - Z) ^ 2)) or "-", "build",
        G.tostring(b and b.AnimState:GetBuild()), "player build", G.ThePlayer.AnimState:GetBuild(), "asleep",
        G.tostring(b and (b.AnimState:IsCurrentAnimation("sleep_loop") or b.AnimState:IsCurrentAnimation("dozy"))))
    out("SHOT body")
end)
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
    local pk = hud.aivobs_pack
    out("pack: shown", G.tostring(pk and pk.shown), "slots", G.tostring(pk and #pk.slots), "string", G.tostring(woodie.aivinv:value()))
    out("SHOT follow1")
end)
later(16.5, function() woodie.components.health:DoDelta(-20) end)
later(17, function() press("KEY_RIGHTBRACKET") end)
later(18.5, function() out("STATE body and pack", (S.state(woodie):match("You:.-Pack:[^%c]*") or S.state(woodie):sub(1, 900))) end)
later(19, function()
    local w = G.ThePlayer.HUD.aivobs_mind
    out("mind panel: shown", G.tostring(w and w.shown), "text", (G.tostring(w and w:GetString()):gsub("\n", " / ")))
    G.ThePlayer.HUD.controls:ToggleMap()
end)
later(20.2, function() out("SHOT mapmind") end)
later(20.7, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(21, function() report("second villager") out("SHOT follow2") end)
later(21.3, function() press("KEY_J") end)
later(21.9, function() out("journal view:", (G.tostring(G.ThePlayer.HUD.aivobs_mind and G.ThePlayer.HUD.aivobs_mind:GetString()):gsub("%c", " / ")):sub(1, 400)) out("SHOT journal") end)
later(22.3, function() press("KEY_J") end)
later(22.7, function() out("journal page 2:", (G.tostring(G.ThePlayer.HUD.aivobs_mind:GetString()):gsub("%c", " / ")):sub(1, 200)) press("KEY_J") end)
later(23.4, function() press("KEY_LEFTBRACKET") end)
later(25, function()
    report("back to the first")
    G.TheCamera:SetDistance(150)
end)
later(30, function() report("zoomed out") out("SHOT far") end)
later(31, function() G.TheWorld:PushEvent("ms_setclocksegs", {day = 1, dusk = 1, night = 14}) G.TheWorld:PushEvent("ms_setphase", "night") G.TheCamera:SetDistance(60) end)
later(37, function() out("TIME at night", (S.state(woodie):match("Day %d+.-seconds%)%.") or "?")) report("night") out("SHOT night") end)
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
    local n = 0
    for _, e in G.pairs(G.Ents) do if e.prefab == "aivobs_body" then n = n + 1 end end
    out("bodies left", n, "player state", G.tostring(G.ThePlayer.sg and G.ThePlayer.sg.currentstate and G.ThePlayer.sg.currentstate.name))
    out("SHOT awake")
    local hud = G.ThePlayer.HUD
    out("hud after: own status", G.tostring(hud.controls.status.shown), "pack", G.tostring(hud.controls.inv.shown), "crafting",
        G.tostring(hud.controls.craftingmenu.shown), "villager badges", G.tostring(hud.aivobs_stats and hud.aivobs_stats.shown))
end)
later(60, function() out("DONE") end)
