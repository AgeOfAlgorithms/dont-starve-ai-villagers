-- Dev only: a villager sees EVERYTHING around it (the user, 2026-11-18: "reduce the radius if you need to, but the
-- villagers should see everything around them") - a pond, a picked bush, a bird, a stump; in a crowded place the
-- radius is drawn in. And a torch's blow no longer takes the server down (torch.lua:207 asked the attacker's skill
-- tree). SCENE_SRC=sight sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local S = G.require "aivillagers/sense"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z
local function around(tag)
    local st = S.state(w)
    local line = st:match("Living around you.*") or "(no list)"
    line = line:gsub("%s+You can craft now.*", "")
    out(tag, "state bytes", #st, "|", line:sub(1, 1500))
end
local function put(prefab, dx, dz)
    local e = G.SpawnPrefab(prefab)
    if e then e.Transform:SetPosition(X + dx, 0, Z + dz) end
    return e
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
    put("pond", 10, 0)
    local bush = put("berrybush", -6, 3); bush.components.pickable:Pick(w)
    put("berrybush", -6, 6)
    local tree = put("evergreen", 0, 12); tree.components.workable:WorkedBy(w, 20)
    put("crow", 4, -5)
    put("butterfly", -3, -6)
    put("skeleton", 12, 9)
    put("flint", 2, 2)
    local o = put("aivillager", -4, 0); o:SetPerson("willow"); o.components.health:SetPercent(0.5)
    out("staged: pond, picked bush, bush, stump, crow, butterfly, skeleton, flint")
end)
local bushes = {}
local function places(tag)
    local t = {}
    for _, p in G.ipairs(w.aiv.mem.places) do t[#t + 1] = p.name .. (p.bare and (" BARE day " .. p.bare) or "") .. " n" .. G.tostring(p.n) end
    out(tag, "places:", G.table.concat(t, ", "))
end
later(6, function() for i = 1, 3 do bushes[i] = put("berrybush", -9, -4 + i * 2) end end)
later(9, function() around("a quiet place") places("bushes full") end)
later(9.5, function() for _, b in G.ipairs(bushes) do b.components.pickable:Pick(w) end
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 30)) do if e.prefab == "berrybush" and e.components.pickable:CanBePicked() then e.components.pickable:Pick(w) end end end)
later(12.5, function() S.state(w) places("bushes picked") end)
later(13, function()
    -- a crowded place: forty kinds of thing, further and further out
    local kinds = {"flint", "rocks", "goldnugget", "log", "twigs", "cutgrass", "berries", "carrot", "seeds", "petals", "pinecone", "acorn",
        "charcoal", "ash", "nitre", "boards", "rope", "cutstone", "papyrus", "silk", "spidergland", "houndstooth", "stinger", "beefalowool",
        "horn", "pigskin", "manrabbit_tail", "feather_crow", "feather_robin", "honey", "meat", "smallmeat", "monstermeat", "fish", "froglegs",
        "drumstick", "egg", "butter", "mandrake", "gears"}
    for i, k in G.ipairs(kinds) do
        local a = i * 0.7
        put(k, G.math.cos(a) * (4 + i * 0.55), G.math.sin(a) * (4 + i * 0.55))
    end
end)
later(16, function() around("a crowded place") end)
later(17, function()
    local torch = G.SpawnPrefab("torch")
    w.components.inventory:Equip(torch)
    local pig = put("pigman", 2, 0)
    -- (the very call that took the server down: weapon.lua:107 -> torch.lua:207)
    local ok0, err0 = G.pcall(function() torch.components.weapon:OnAttack(w, pig) end)
    out("torch's own onattack: ok", G.tostring(ok0), G.tostring(err0 or ""))
    local ok, err = G.pcall(function() w.components.combat:DoAttack(pig) end)
    out("torch blow on a pig: ok", G.tostring(ok), G.tostring(err or ""), "pig health", G.tostring(pig.components.health.currenthealth))
    local spear = G.SpawnPrefab("spear")
    w.components.inventory:Equip(spear)
    ok, err = G.pcall(function() w.components.combat:DoAttack(pig) end)
    out("spear blow: ok", G.tostring(ok), G.tostring(err or ""))
    pig:Remove()
end)
later(20, function() out("DONE") end)
