-- Dev only: the audit of 2026-11-18 (the user: "find other mistakes like that where descriptions are wrong or not
-- enough information is given"): a raw birchnut, a closed mushroom, a thing in the water, go_to a thing in view,
-- equip what can't be equipped, craft what is unknown, attack what can't be fought, the wear of what is carried.
-- SCENE_SRC=audit sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z
local n = 0
local function call(name, args)
    n = n + 1
    local r = Mind.onCall(w, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", name, G.tostring(args and (args.what or args.food or args.item or args.place or args.target) or ""), "->", G.tostring(r):sub(1, 230))
end
local function news(tag) out(tag, "news:", G.tostring(w.aiv.news[#w.aiv.news])) end
local function put(prefab, dx, dz)
    local e = G.SpawnPrefab(prefab)
    if e then e.Transform:SetPosition(X + dx, 0, Z + dz) end
    return e
end
local function give(prefab, k)
    for _ = 1, k or 1 do w.components.inventory:GiveItem(G.SpawnPrefab(prefab)) end
end

later(2.4, function()
    D.CL = CL
    local px, pz = D.ahead(-6, -30)
    G.ThePlayer.Physics:Teleport(px, 0, pz)
end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    X, Z = D.ahead(0, 6)
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 45, nil, {"player", "INLIMBO", "multiplayer_portal"})) do
        if e.prefab and (e.components.inspectable or e.components.pickable or e.components.workable) then e:Remove() end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    w.components.health:SetMinHealth(1)
    give("acorn", 2) give("carrot", 2) give("twigs", 2)
    local axe = G.SpawnPrefab("axe"); axe.components.finiteuses:SetPercent(0.4); w.components.inventory:GiveItem(axe)
    local torch = G.SpawnPrefab("torch"); w.components.inventory:Equip(torch); torch.components.fueled:SetPercent(0.3)
    put("blue_mushroom", 6, 0)          -- (by day: shut)
    put("red_mushroom", 6, 3)           -- (by day: open)
    put("evergreen", -8, 0)
    put("rock1", -8, 5)
    put("skeleton", 0, 9)
    put("butterfly", 3, -3)
    -- a thing in the water: the nearest sea point, if the scene is near a coast
    for r = 10, 60, 5 do
        for a = 0, 6.2, 0.4 do
            local x, z = X + G.math.cos(a) * r, Z + G.math.sin(a) * r
            if G.TheWorld.Map:IsOceanAtPoint(x, 0, z) and not w.sea then
                local s = G.SpawnPrefab("seeds"); s.Transform:SetPosition(x, 0, z)
                w.sea = r
            end
        end
    end
    out("staged; seeds in the sea at", G.tostring(w.sea))
end)
later(8, function()
    local st = S.state(w)
    out("GEAR", st:match("Gear: [^%.]*%."))
    out("PACK", st:match("Pack: .-%)%."))
    out("THINGS", (st:match("Things around you.*") or ""):gsub("%s+You can craft.*", ""):sub(1, 900))
end)
later(9, function() call("eat", {food = "Birchnut"}) end)
later(11, function() news("eat birchnut") call("equip", {item = "Twigs"}) call("equip", {item = "Spear"}) call("craft", {item = "rocket"})
    call("attack", {target = "Evergreen"}) call("attack", {target = "Spider"}) call("go_to", {place = "Wendy"}) end)
later(12, function() call("gather", {what = "Blue Mushroom"}) end)
later(14, function() news("gather blue mushroom") call("gather", {what = "Evergreen"}) end)
later(16, function() news("gather evergreen") call("gather", {what = "Boulder"}) end)
later(18, function() news("gather boulder") call("gather", {what = "Butterfly"}) end)
later(20, function() news("gather butterfly") if w.sea and w.sea <= 40 then call("gather", {what = "Seeds"}) end end)
later(22, function() news("gather seeds in the sea") call("eat", {food = "Red Cap"}) end)
later(24, function() news("eat red cap") call("go_to", {place = "Skeleton", why = "to see whose bones these are"}) end)
later(30, function() news("go_to skeleton")
    put("researchlab", 3, 3) give("boards", 2)
    call("craft", {item = "directional sign"}) end)
later(38, function() news("craft directional sign") call("write_sign", {text = "grass and rocks", points_to = "portal", why = "so the others find the way back"}) end)
later(44, function() news("write with points_to") call("write_sign", {text = "nothing here", points_to = "nowhere at all"})
    local st = S.state(w)
    out("SIGN SEEN", (st:match("Directional Sign[^;%.]*[^;]*") or "(no directional sign in the list)"):sub(1, 260))
    out("ACTIONS", (st:match("Your last actions[^%c]*") or "(no actions line)"):gsub("%s+Lately.*", ""):sub(1, 700))
    out("DONE") end)
