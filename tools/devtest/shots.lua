-- Dev only: THE WORKSHOP PAGE'S SCREENSHOTS (the user, 2026-12-03: "I need to publish dst villagers mod. can you make
-- sure the quality of the mod page is as good as teardown mods?"). Seven staged scenes, each shot two or three times
-- ("[PCTEST] SHOT <name>": the harness saves the game's frame): talking with the player, work, a trap on a rabbit
-- hole, a fight, the camp at dusk, the fire at night, torches in the dark. No language model: the villagers' tasks are
-- their own functions called by the scene, their lines are said through Proximity Comms as a model's would be - lines
-- of the kind a model has said in the runs. Nothing is asked of the model while this runs.
-- Places are given as they fall on the screen: pixels right and down of the picture's middle in a 2562-wide frame at
-- camera distance 17 (measured from the first take). The player stands in every scene (a line from further than
-- Proximity Comms' range is shown in squares, and light is only reckoned near a player), unseen but in the first.
-- SCENE_SRC=shots RUN_SECONDS=480 sh tools/devtest/run.sh <out>   (through the turn broker, --minutes 9; the session
-- must outlast the game's loading: with 150 s Koetama had gone and the villagers stood "frozen")
-- tools/workshop/make_pictures.py turns the frames into the page's pictures.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
local Cfg = G.require "aivillagers/config"
Cfg.pace = "quiet"
Cfg.count = 0
-- (no request to the model: a scripted one would answer with lines of its own)
G.ProxComms.event = function() end

local X, Z
local v = {}                -- by id
local props = {}
local anchor
local dist = 17
local n = 0
-- screen pixels (right, down) -> world offset, at the camera's distance now
local function W(sx, sy)
    local k = dist / 17
    return (-50 * sx + 60 * sy) / 7737 * k, (56.7 * sx + 86.7 * sy) / 7737 * k
end
local function call(w, name, args)
    n = n + 1
    args = args or {}
    args.why = args.why or "shot"
    local r = Mind.onCall(w, {id = "s" .. n, name = name, args = args, from = {}, lines = {"scene" .. n}})
    out("CALL", w.aiv.name, name, "->", G.tostring(r):sub(1, 110))
end
local function say(w, text)
    G.pcall(function() G.ProxComms.say(w.aiv.id, text) end)
    local words = 0
    for _ in text:gmatch("%S+") do words = words + 1 end
    w:PushEvent("aiv_talk", {time = G.math.max(1.2, G.math.min(6, 0.6 + words * 0.3))})
    out("SAID", w.aiv.name, text)
end
local function face(e, x, z)
    local ex, _, ez = e.Transform:GetWorldPosition()
    e.Transform:SetRotation(G.math.deg(G.math.atan2(-(z - ez), x - ex)))
end
-- a villager at a place on the screen, turned to another place on it
local function put(w, sx, sy, tx, ty)
    G.pcall(function() Mind.CALLS.stop(w, {}) end)
    local dx, dz = W(sx, sy)
    w.Physics:Teleport(X + dx, 0, Z + dz)
    if tx then
        local ax, az = W(tx, ty)
        face(w, X + ax, Z + az)
    end
end
local function prop(prefab, sx, sy)
    local e = G.SpawnPrefab(prefab)
    local dx, dz = W(sx, sy)
    if e then e.Transform:SetPosition(X + dx, 0, Z + dz) props[#props + 1] = e end
    return e
end
local function give(w, id, k)
    for _ = 1, (k or 1) do w.components.inventory:GiveItem(G.SpawnPrefab(id)) end
end
local function clear()
    for _, e in G.ipairs(props) do if e:IsValid() then e:Remove() end end
    props = {}
    CL.bubbles, CL.live = {}, {}
    -- (what a scene left lying: dropped things, what a felled tree or a broken rock gave)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "aivillager"})) do
        if e.prefab and e.components.inventoryitem and not e.components.inventoryitem:IsHeld() then e:Remove() end
    end
end
local function away(...)            -- (those not in this picture: out of it)
    for i, id in G.ipairs({...}) do
        G.pcall(function() Mind.CALLS.stop(v[id], {}) end)
        v[id].Physics:Teleport(X - 70 - i * 3, 0, Z + 70)
    end
end
-- the player: seen at a place on the screen, or unseen in the scene (in earshot, and the light near it reckoned)
local function player(sx, sy, seen)
    local dx, dz = W(sx, sy)
    G.ThePlayer.Physics:Teleport(X + dx, 0, Z + dz)
    if seen then G.ThePlayer:Show() else G.ThePlayer:Hide() end
    G.pcall(function() G.ThePlayer.DynamicShadow:Enable(seen and true or false) end)
end
local function cam(d, sx, sy)
    dist = d
    local dx, dz = W(sx or 0, sy or 0)
    anchor.Transform:SetPosition(X + dx, 0, Z + dz)
    G.TheCamera:SetTarget(anchor)
    G.TheCamera:SetDistance(d)
    G.pcall(function() G.TheCamera:Snap() end)
end
local function shot(name) out("SHOT " .. name) end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.pcall(function() G.ThePlayer.components.hunger:Pause() end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 6, dusk = 4, night = 6})
    G.TheWorld:PushEvent("ms_setphase", "day")
    for _, w in G.ipairs(Village.list()) do w:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 50, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    anchor = G.CreateEntity()
    anchor.entity:AddTransform()
    anchor.persists = false
    anchor.Transform:SetPosition(X, 0, Z)
    for i, id in G.ipairs({"willow", "wolfgang", "wendy", "wickerbottom", "wathgrithr", "woodie"}) do
        local w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X + i * 2, 0, Z); w:SetPerson(id)
        w.components.health:SetMinHealth(1)
        w.components.aivneeds.hunger = 140
        w.aiv.mem.knowsCamp = true
        v[id] = w
    end
    out("staged")
    -- (no gobbler out of a berry bush across a picture)
    G.TheWorld:DoPeriodicTask(0.5, function()
        for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 60, nil, {"INLIMBO"})) do if e.prefab == "perd" then e:Remove() end end
    end)
    -- 1. TALK: the player asks, they answer
    away("wathgrithr", "woodie")
    cam(17)
    player(0, 170, true)
    put(v.willow, -540, -40, 0, 170); put(v.wickerbottom, -200, -190, 0, 170); put(v.wendy, 230, -190, 0, 170); put(v.wolfgang, 560, -30, 0, 170)
    prop("evergreen", -950, -330); prop("evergreen", 900, -400); prop("evergreen", -1050, 330); prop("evergreen", 1080, 120)
    prop("berrybush", 880, 330); prop("grass", -820, 430); prop("sapling", 420, 420); prop("grass", -700, -420); prop("flower", 620, 480)
end)
later(8, function() G.pcall(function() CL.say("Everyone, what's the plan before dark?") end) end)
later(9.3, function() say(v.willow, "Fire first. I'll have one burning before dusk.") end)
later(10.6, function() say(v.wolfgang, "Wolfgang chops! Mighty arms need trees.") end)
later(12, function() shot("1_talk_a") end)
later(17.5, function() say(v.wickerbottom, "Twigs and flint for an axe, then food for two days.") end)
later(19, function() say(v.wolfgang, "Wolfgang is hungry already.") end)
later(20.4, function() shot("1_talk_b") end)
later(26, function() say(v.wendy, "I will see to the traps. Everything ends... but not today.") end)
later(27.3, function() say(v.willow, "Cheerful as ever, Wendy.") end)
later(28.8, function() shot("1_talk_c") end)

-- 2. WORK: a tree, a boulder, berries, grass
later(31, function()
    clear()
    cam(19)
    player(0, 560, false)
    away("wickerbottom", "wathgrithr")
    put(v.woodie, -520, -80); put(v.wolfgang, 520, -40); put(v.wendy, 0, 400); put(v.willow, 200, -130)
    prop("evergreen", -700, -110); prop("evergreen", -860, 60); prop("evergreen", -800, -300); prop("evergreen", -1000, -160)
    prop("rock1", 700, -60); prop("rock2", 880, 120); prop("rock1", 900, -220)
    prop("berrybush", 0, 250); prop("berrybush", -230, 210); prop("berrybush", 230, 220); prop("berrybush", -420, 330)
    for _, p in G.ipairs({{200, -270}, {380, -300}, {60, -330}, {300, -420}, {120, -440}, {480, -400}, {-80, -400}, {210, -520}}) do prop("grass", p[1], p[2]) end
    prop("sapling", -300, -380); prop("sapling", 520, 420)
    give(v.woodie, "axe"); give(v.wolfgang, "pickaxe")
    call(v.woodie, "chop", {trees = 3})
    call(v.wolfgang, "mine", {rocks = 3})
    call(v.wendy, "gather", {what = "Berry Bush", amount = 8})
    call(v.willow, "gather", {what = "Grass", amount = 8})
end)
later(35, function() shot("2_work_a") end)
later(36, function() say(v.woodie, "Logs for the night, eh? Two more trees.") end)
later(37.5, function() say(v.wolfgang, "Rocks for fire pit! Wolfgang breaks them.") end)
later(39, function() shot("2_work_b") end)
later(41, function() shot("2_work_c") end)

-- 3. A TRAP ON A RABBIT HOLE
later(43, function()
    clear()
    cam(12)
    player(0, 700, false)
    away("woodie", "wolfgang", "wickerbottom", "wathgrithr")
    put(v.wendy, -260, 60, 0, 60); put(v.willow, 420, -60, 0, 60)
    prop("rabbithole", 0, 60)
    prop("grass", -700, -260); prop("grass", 760, -300); prop("sapling", -560, 380); prop("carrot_planted", 330, 360); prop("carrot_planted", -160, -330)
    prop("rabbit", 560, 120)
    give(v.wendy, "trap")
    call(v.wendy, "set_trap", {at = "hole"})
end)
later(48.5, function()
    local wx, _, wz = v.wendy.Transform:GetWorldPosition()
    local hx, hz = W(0, 60)
    out("TRAPSCENE Wendy from the hole", G.math.floor(G.math.sqrt((wx - X - hx) ^ 2 + (wz - Z - hz) ^ 2) * 10) / 10, "traps on it",
        #G.TheSim:FindEntities(X + hx, 0, Z + hz, 2, {"trap"}), "doing", G.tostring(v.wendy.aiv.task and v.wendy.aiv.task.label))
end)
later(49, function() say(v.wendy, "A trap on the hole. Meat by morning, if the rabbit is unlucky.") end)
later(50.5, function() shot("3_trap_a") end)
later(51.5, function() say(v.willow, "Good. I'll make a second one for the next hole.") end)
later(53, function() shot("3_trap_b") end)

-- 4. A FIGHT: spiders
local sp = {}
later(55, function()
    clear()
    cam(15)
    player(0, 650, false)
    away("woodie", "willow", "wickerbottom")
    put(v.wathgrithr, 60, 40, -400, 0); put(v.wolfgang, 420, 330, -400, 60); put(v.wendy, 760, 330)
    prop("spiderden", -820, -120)
    for _, w in G.ipairs({v.wathgrithr, v.wolfgang}) do
        give(w, "spear"); give(w, "armorwood")
        call(w, "equip", {item = "Spear"}); call(w, "equip", {item = "Log Suit"})
    end
    give(v.wathgrithr, "footballhat"); call(v.wathgrithr, "equip", {item = "Football Helmet"})
    for i, p in G.ipairs({{-300, -40}, {-360, 150}, {-200, 250}, {-480, 40}, {-420, -160}}) do
        sp[i] = prop(i == 4 and "spider_warrior" or "spider", p[1], p[2])
        sp[i].components.combat:SetTarget(i % 2 == 0 and v.wolfgang or v.wathgrithr)
        G.pcall(function() sp[i].components.health:SetMaxHealth(400) end)
    end
    call(v.wathgrithr, "attack", {target = "Spider"})
    call(v.wolfgang, "attack", {target = "Spider"})
    call(v.wendy, "flee", {})
    say(v.wathgrithr, "To battle! They shall not have our camp!")
end)
later(57, function() shot("4_fight_a") end)
later(58.3, function() say(v.wolfgang, "Wolfgang is not afraid of little spiders!") end)
later(59.5, function() shot("4_fight_b") end)
later(61, function() shot("4_fight_c") end)
later(62.5, function() shot("4_fight_d") end)

-- 5. THE CAMP AT DUSK: cooking, sharing
local fire
local function circle()
    put(v.wickerbottom, -380, -150, 0, 0); put(v.willow, 400, -130, 0, 0); put(v.wendy, -520, 110, 0, 0); put(v.wolfgang, 540, 130, 0, 0)
    put(v.woodie, -60, -250, 0, 0)
end
later(64.5, function()
    for i = 1, 5 do if sp[i] and sp[i]:IsValid() then sp[i]:Remove() end end
    for _, w in G.ipairs({v.wolfgang, v.wathgrithr}) do G.pcall(function() w.components.inventory:DropEverything() end) end
    clear()
    G.TheWorld:PushEvent("ms_setphase", "dusk")
    cam(15, 0, -40)
    player(0, 520, false)
    fire = prop("firepit", 0, 0)
    G.pcall(function() fire.components.fueled:SetPercent(0.85) end)
    G.pcall(function() if not fire.components.burnable:IsBurning() then fire.components.burnable:Ignite() end end)
    Village.setCamp(X, Z)
    prop("treasurechest", -820, -200); prop("researchlab", 860, -260); prop("meatrack", -900, 200); prop("homesign", 780, 300)
    prop("evergreen", -1100, -380); prop("evergreen", 1150, -60); prop("evergreen", 300, -520); prop("evergreen", -500, -520)
    away("wathgrithr")
    v.wathgrithr.Physics:Teleport(X - 90, 0, Z + 90)
    circle()
    give(v.willow, "smallmeat", 3); give(v.wendy, "berries_cooked", 4)
    v.wolfgang.components.aivneeds.hunger = 40
    call(v.willow, "cook", {food = "Morsel", amount = 3})
    call(v.wendy, "give", {to = "Wolfgang", item = "Roasted Berries", amount = 4})
end)
later(68.5, function() say(v.willow, "Three morsels on the fire. Nobody goes to bed hungry.") end)
later(70, function() shot("5_camp_a") end)
later(71, function() say(v.wolfgang, "Wolfgang's belly thanks little Wendy.") end)
later(72.5, function() shot("5_camp_b") end)

-- 6. THE FIRE AT NIGHT: the evening's meeting
later(77, function()
    G.TheWorld:PushEvent("ms_setphase", "night")
    v.wolfgang.components.aivneeds.hunger = 140
    cam(13, 0, -40)
    circle()
    for _, w in G.ipairs({v.wendy, v.wolfgang}) do call(w, "rest", {}) end
end)
later(86, function() say(v.wickerbottom, "A meeting, then. Who has what, and what does tomorrow need?") end)
later(87.5, function() say(v.willow, "The fire's fed till dawn. I like watching it.") end)
later(89, function() shot("6_night_a") end)
later(95, function() say(v.woodie, "Logs for three nights, eh. We need gold for a Science Machine.") end)
later(96.5, function() shot("6_night_b") end)

later(105, function()
    Cfg.tags = false
    for _, w in G.pairs(v) do w.Label:Enable(false) end
end)
later(107, function() for _, w in G.pairs(v) do w.Label:Enable(false) end shot("6_night_clean") end)
later(109, function() for _, w in G.pairs(v) do w.Label:Enable(false) end shot("6_night_clean2") end)
later(110.5, function() Cfg.tags = true end)

-- 7. TORCHES IN THE DARK, away from the fire
later(111, function()
    local ox, oz = X + 34, Z + 10
    X, Z = ox, oz
    cam(12)
    player(0, 600, false)
    put(v.wathgrithr, -160, 20, 300, 20); put(v.wendy, 220, 60, -160, 20)
    prop("evergreen", -700, -260); prop("evergreen", 640, -330); prop("grass", 520, 330); prop("rock1", -560, 300); prop("sapling", -200, -330)
    give(v.wathgrithr, "torch"); give(v.wendy, "torch")
    call(v.wathgrithr, "equip", {item = "Torch"}); call(v.wendy, "equip", {item = "Torch"})
end)
later(115, function() say(v.wendy, "Charlie is out there. Stay in the light.") end)
later(116.5, function() say(v.wathgrithr, "Then we walk together, torches high!") end)
later(118, function() shot("7_torch_a") end)
later(120, function() shot("7_torch_b") end)
later(123, function()
    G.TheWorld:PushEvent("ms_setphase", "day")
    G.ThePlayer:Show()
    G.TheCamera:SetTarget(G.ThePlayer)
    out("DONE")
end)
