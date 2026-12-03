-- Dev only: THE OBSERVER'S WORKSHOP PAGE PICTURES (the user, 2026-12-03: "also, the observer mod as well"). A staged
-- camp of four villagers (no language model: their tasks are their own functions called by the scene, their goals,
-- journal and pins written here as a model has written them in the runs); the scene presses the Observer's keys as a
-- player would and takes the frames: following Wilson with his status, pack and mind on the screen, his journal, the
-- camp from far up, the villagers' map with their pins, the night seen through, a sign read, the body left asleep.
--   python tools/devtest/winsize.py <client_log.txt> &      (a 1920 x 1080 window for the run)
--   SCENE_SRC=obsshots RUN_SECONDS=420 sh tools/devtest/run.sh <out>     (through the turn broker, --minutes 9)
local G, out, later = ...
local Mind = G.require "aivillagers/mind"
local Mem = G.require "aivillagers/memory"
local Village = G.require "aivillagers/village"
local Cfg = G.require "aivillagers/config"
Cfg.pace = "quiet"
Cfg.count = 0
Cfg.respawn_days = 0
G.ProxComms.event = function() end

local X, Z
local v = {}
local n = 0
local function press(k) G.TheInput:OnRawKey(G[k], true) G.TheInput:OnRawKey(G[k], false) out("key", k) end
local function call(w, name, args)
    n = n + 1
    args = args or {}
    args.why = args.why or "shot"
    local r = Mind.onCall(w, {id = "o" .. n, name = name, args = args, from = {}, lines = {"scene" .. n}})
    out("CALL", w.aiv.name, name, "->", G.tostring(r):sub(1, 110))
end
local function prop(prefab, dx, dz)
    local e = G.SpawnPrefab(prefab)
    e.Transform:SetPosition(X + dx, 0, Z + dz)
    return e
end
local function give(w, list)
    for _, name in G.ipairs(list) do
        local it = G.SpawnPrefab(name)
        if it.components.equippable then w.components.inventory:Equip(it) else w.components.inventory:GiveItem(it) end
    end
end
local function work()
    call(v.woodie, "chop", {trees = 3})
    call(v.wendy, "gather", {what = "Grass"})
    call(v.willow, "fuel_fire", {})
end

later(2.4, function()
    local D = G.require "proxcomms/dummies"
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    for _ = 1, 3 do G.TheWorld:PushEvent("ms_nextcycle") end
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, e in G.ipairs(Village.list()) do e:Remove() end
    local pos = G.ThePlayer:GetPosition()
    X, Z = pos.x, pos.z
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 26, nil, {"player", "INLIMBO", "multiplayer_portal", "aivillager"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable or e.components.health) then e:Remove() end
    end
    -- the camp: a fire pit, a chest, a drying rack, a sign; trees to one side, berry bushes to the other
    local fire = prop("firepit", 0, 0)
    G.pcall(function() fire.components.fueled:InitializeFuelLevel(fire.components.fueled.maxfuel * 0.8) end)
    prop("treasurechest", -4, 3)
    prop("meatrack", 1, 9)
    local sign = prop("homesign", -5.5, -3)
    G.pcall(function() sign.components.writeable:SetText("Camp. Back before dusk - Willow / Gold: follow my pin - Wilson") end)
    v.sign = sign
    for _, p in G.ipairs({{-13, -6}, {-15, -1}, {-12, 4}, {-17, 5}, {-14, 9}, {-19, -4}, {-10, -11}}) do
        local t = prop("evergreen", p[1], p[2])
        G.pcall(function() t.components.growable:SetStage(3) end)
    end
    for _, p in G.ipairs({{9, -7}, {12, -4}, {11, -10}, {14, -8}}) do prop("berrybush", p[1], p[2]) end
    for _, p in G.ipairs({{8, 8}, {10, 10}, {6, 11}}) do prop("grass", p[1], p[2]) end
    prop("log", -2.5, -2.5) prop("log", -3.2, -1.8)
    local at = {wilson = {2.5, -2}, willow = {-2, 2}, woodie = {-8, -2}, wendy = {7, -4}}
    for _, id in G.ipairs({"wilson", "willow", "woodie", "wendy"}) do
        local w = G.SpawnPrefab("aivillager")
        w.Transform:SetPosition(X + at[id][1], 0, Z + at[id][2])
        w:SetPerson(id)
        v[id] = w
    end
    give(v.wilson, {"axe", "armorgrass", "flowerhat", "flint", "flint", "twigs", "twigs", "twigs", "cutgrass", "cutgrass", "berries", "berries", "torch", "goldnugget"})
    give(v.woodie, {"axe", "strawhat", "log", "log", "log"})
    give(v.willow, {"torch", "log", "log", "cutgrass"})
    give(v.wendy, {"spear", "berries", "carrot"})
    v.wilson.components.hunger:SetPercent(0.62)
    v.wilson.components.health:SetPercent(0.85)
    v.wilson.components.sanity:SetPercent(0.74)
    local mem = v.wilson.aiv.mem
    mem.goals = {"Build a Science Machine: 1 gold nugget, 4 logs, 4 rocks", "Keep the fire pit fed through the night", "Find more flint for a pickaxe"}
    mem.notes = {
        "Day 1: arrived with nothing. Flint lies along the road north of the portal.",
        "Day 1: Woodie chops faster than any of us. Leave the trees to him.",
        "Day 2: gold in the two boulders by the pond. Took one nugget; need a pickaxe for the rest.",
        "Day 2: Willow fed the fire far too much. Agreed she asks before adding logs.",
        "Day 3: a spider den past the berry bushes. Pinned it. Nobody goes there alone.",
        "Day 3: Wendy's trap on the rabbit hole caught one. Two more traps would feed us.",
        "Day 4: a Science Machine needs rocks. The boulders are a long walk; go in the morning.",
    }
    mem.pins = {{name = "camp", note = "fire pit and chest, back before dusk", x = X, z = Z, day = 1},
        {name = "gold", note = "two boulders by the pond", x = X + 34, z = Z - 50, day = 2},
        {name = "spiders", note = "a den, do not go alone", x = X - 48, z = Z + 36, day = 3}}
    v.woodie.aiv.mem.pins = {{name = "old forest", note = "the big trees", x = X - 45, z = Z - 30, day = 1}}
    v.wendy.aiv.mem.pins = {{name = "rabbits", note = "three holes, traps set", x = X + 42, z = Z + 20, day = 2},
        {name = "carrots", note = "a patch by the road", x = X + 10, z = Z + 52, day = 3}}
    v.willow.aiv.mem.pins = {{name = "pond", note = "frogs, fish later", x = X + 22, z = Z - 40, day = 2}}
    v.woodie.aiv.mem.goals = {"Stock 20 logs at the camp"}
    Mem.add(v.wilson, "picked a gold nugget from the boulders by the pond")
    Mem.add(v.wilson, "told Willow to ask before she feeds the fire")
    -- (the map: what the villagers have walked - the ground round the camp)
    for i = -6, 6 do
        for j = -6, 6 do
            if i * i + j * j <= 38 then G.pcall(function() G.ThePlayer.player_classified.MapExplorer:RevealArea(X + i * 14, 0, Z + j * 14) end) end
        end
    end
    out("staged")
end)
later(8, function() work() call(v.wilson, "gather", {what = "Twigs"}) end)
later(9.5, function()
    -- (the player's body will lie by the fire; the finger pointer, if the settings have it on, is put away)
    G.ThePlayer.Physics:Teleport(X + 7.5, 0, Z + 5)
    for _, c in G.pairs(G.TheFrontEnd.overlayroot.children or {}) do
        if c.name == "aivobs_pointer" and c.shown then press("KEY_F6") end
    end
end)
later(10, function() press("KEY_F5") end)
later(12, function() press("KEY_RIGHTBRACKET") end)
-- (the villagers go by their builds' order: step on until Wilson is the one watched)
for i = 0, 4 do
    later(13 + i * 0.8, function()
        local t = G.TheCamera.target
        if not (t and t.aivbuild and t.aivbuild:value() == "wilson") then press("KEY_RIGHTBRACKET") end
    end)
end
later(18, function()
    local t = G.TheCamera.target
    out("camera on", G.tostring(t and t.aivbuild and t.aivbuild:value()))
    v.wilson.Physics:Teleport(X + 2.5, 0, Z - 2)
    call(v.wilson, "stop", {})
    G.TheCamera:SetDistance(24)
    work()
end)
later(21, function() out("SHOT follow_a") end)
later(23, function() out("SHOT follow_b") end)
later(24, function() press("KEY_J") G.TheCamera:SetDistance(15) end)
later(25.5, function() out("SHOT journal") end)
later(26, function() press("KEY_J") end)
later(26.6, function() press("KEY_J") end)
later(27.2, function() press("KEY_J") end)
later(28, function() out("journal closed:", (G.tostring(G.ThePlayer.HUD.aivobs_mind and G.ThePlayer.HUD.aivobs_mind:GetString()):gsub("%c", " / ")):sub(1, 80)) work() press("KEY_BACKSLASH") end)
later(29, function() G.ThePlayer.Physics:Teleport(X, 0, Z) G.TheCamera:SetDistance(95) end)
later(34, function() out("SHOT far_a") end)
later(35, function() G.TheCamera:SetDistance(150) end)
later(40, function() out("SHOT far_b") end)
later(40.3, function() press("KEY_RIGHTBRACKET") end)
for i = 0, 4 do
    later(41.3 + i * 0.8, function()
        local t = G.TheCamera.target
        if not (t and t.aivbuild and t.aivbuild:value() == "wilson") then press("KEY_RIGHTBRACKET") end
    end)
end
later(45.5, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(46.5, function()
    local sc = G.TheFrontEnd:GetActiveScreen()
    G.pcall(function() sc.minimap:OnZoomIn(1 - sc.minimap.minimap:GetZoom()) end)
    out("map screen", G.tostring(sc and sc.name), "zoom", G.tostring(sc and sc.minimap and sc.minimap.minimap and sc.minimap.minimap:GetZoom()))
end)
later(48.5, function() out("SHOT map") end)
later(49.5, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(50, function() G.SendModRPCToServer(G.GetModRPC("aivobserver", "read"), v.sign) G.TheCamera:SetDistance(30) end)
later(51.2, function() out("SHOT sign") end)
later(55, function()
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 1, dusk = 1, night = 14})
    G.TheWorld:PushEvent("ms_setphase", "night")
    G.TheCamera:SetDistance(34)
    -- (night: round the fire, Willow with her torch)
    for id, p in G.pairs({wilson = {-2.5, 1.5}, willow = {2.5, -2}, woodie = {-2, -2.5}, wendy = {3, 1.5}}) do
        call(v[id], "stop", {})
        v[id].Physics:Teleport(X + p[1], 0, Z + p[2])
        v[id]:ForceFacePoint(X, 0, Z)
    end
end)
later(66, function() out("camera on", G.tostring(G.TheCamera.target and G.TheCamera.target.aivbuild and G.TheCamera.target.aivbuild:value())) out("SHOT night_a") end)
later(67, function() G.TheCamera:SetDistance(70) end)
later(72, function() out("SHOT night_b") end)
later(75, function() press("KEY_F5") end)
later(78, function() out("observer off; bodies left:", (function() local c = 0 for _, e in G.pairs(G.Ents) do if e.prefab == "aivobs_body" then c = c + 1 end end return c end)()) end)
later(79, function() out("DONE") end)
