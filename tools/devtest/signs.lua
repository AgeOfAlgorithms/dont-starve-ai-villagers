-- Dev only: signs and whereabouts (SCENE_SRC=signs sh tools/devtest/run.sh). No model decides here (the pace is set
-- to quiet): the scene makes Woodie's calls itself, as his AI would, and logs what comes back.
-- Whereabouts: Willow is 90 units off and never seen -> go_to / talk_to / give / follow fail ("you don't know where");
-- she is brought near (seen), taken away again -> go_to walks to where she was last seen. Signs: a Science Machine
-- and boards -> craft sign, write_sign, add_to_sign (Willow, brought near, reads it in her state), erase_sign.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local S = G.require "aivillagers/sense"
local T = G.require "aivillagers/tasks"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local woodie, willow, X, Z
local n = 0
local function call(inst, name, args)
    n = n + 1
    local r = Mind.onCall(inst, {id = "t" .. n, name = name, args = args or {}, from = {}, lines = {"scene" .. n}})
    out("CALL", inst.aiv.name, name, "->", G.tostring(r))
    return r
end
local function signs()
    local t = {}
    for _, e in G.pairs(G.Ents) do
        if e.prefab == "homesign" then t[#t + 1] = G.tostring(e.components.writeable.text) end
    end
    return #t .. " sign(s): " .. G.table.concat(t, " || ")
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
    woodie = G.SpawnPrefab("aivillager"); woodie.Transform:SetPosition(X, 0, Z); woodie:SetPerson("woodie")
    willow = G.SpawnPrefab("aivillager"); willow.Transform:SetPosition(X + 90, 0, Z); willow:SetPerson("willow")
    willow:StopBrain()
    local lab = G.SpawnPrefab("researchlab"); lab.Transform:SetPosition(X + 3, 0, Z + 3)
    woodie.components.inventory:GiveItem(G.SpawnPrefab("boards"))
    woodie.components.inventory:GiveItem(G.SpawnPrefab("log"))
    out("staged: Woodie with boards by a Science Machine; Willow 90 units east, never seen")
end)
later(9, function()
    out("STATE", S.state(woodie))
    call(woodie, "go_to", {place = "Willow"})
    call(woodie, "talk_to", {who = "Willow", about = "logs"})
    call(woodie, "give", {to = "Willow", item = "log"})
    call(woodie, "follow", {who = "Willow"})
end)
local seenAt
later(11, function() call(woodie, "craft", {item = "sign"}) call(woodie, "write_sign", {text = "too early"}) end)
later(24, function() out(signs(), "doing", G.tostring(T.doing(woodie))) call(woodie, "write_sign", {text = "Gone east for gold"}) end)
later(34, function() out(signs()) call(woodie, "add_to_sign", {text = "Back by dusk"}) end)
later(44, function()
    out(signs())
    out("SHOT sign")
    -- Willow is brought near: she reads the sign, Woodie sees her
    local x, _, z = woodie.Transform:GetWorldPosition()
    seenAt = {x = x + 6, z = z - 2}
    willow.Transform:SetPosition(seenAt.x, 0, seenAt.z)
end)
later(47, function() S.state(woodie) end)
later(48, function()
    out("STATE Willow", S.state(willow))
    out("woodie's memory of Willow", G.tostring(G.require("aivillagers/memory").lastSeen(woodie, "Willow") ~= nil))
    willow.Transform:SetPosition(X + 120, 0, Z)
    local x, _, z = woodie.Transform:GetWorldPosition()
    woodie.Transform:SetPosition(x - 25, 0, z)
end)
later(52, function()
    out("STATE Woodie", S.state(woodie))
    call(woodie, "follow", {who = "Willow"})
    call(woodie, "go_to", {place = "Willow"})
end)
later(62, function()
    local x, _, z = woodie.Transform:GetWorldPosition()
    out("woodie is", G.string.format("%.0f", G.math.sqrt((x - seenAt.x) ^ 2 + (z - seenAt.z) ^ 2)), "from where he last saw Willow (she is 120 off)", "news", G.table.concat(woodie.aiv.news, " | "))
    call(woodie, "talk_to", {who = "Willow", about = "logs"})
end)
later(70, function() out("after talk_to", G.tostring(T.doing(woodie)), "news", G.table.concat(woodie.aiv.news, " | ")) call(woodie, "erase_sign") end)
later(82, function() out(signs()) out("DONE") end)
