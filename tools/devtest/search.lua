-- Dev only: explore with look_for (the user, 2026-11-18: "they walk towards a direction until they're stuck or they
-- detect that resource or any one on a list"): A, grass 110 m off in one direction - found; B, nothing of the kind the
-- other way - the way ends, it is stuck, or it has gone 300 m. SCENE_SRC=search sh tools/devtest/run.sh
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Mind = G.require "aivillagers/mind"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"

local w, X, Z, dir, back
local function call(name, args)
    local r = Mind.onCall(w, {id = "t" .. name .. G.tostring(args.direction), name = name, args = args, from = {}, lines = {"scene"}})
    out("CALL", name, args.direction, "->", G.tostring(r):sub(1, 150))
end
local VEC = {E = {1, 0}, S = {0, 1}, W = {-1, 0}, N = {0, -1}}
local OPP = {E = "W", W = "E", N = "S", S = "N"}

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
    -- no grass or flint anywhere near; then some 110 m off, in the first direction that is land all the way
    for _, e in G.ipairs(G.TheSim:FindEntities(X, 0, Z, 400)) do
        if e.prefab == "grass" or e.prefab == "flint" or e.prefab == "cutgrass" then e:Remove() end
    end
    for _, d in G.ipairs({"E", "S", "W", "N"}) do
        local v, ok = VEC[d], true
        for r = 6, 120, 6 do if not G.TheWorld.Map:IsPassableAtPoint(X + v[1] * r, 0, Z + v[2] * r) then ok = false break end end
        if ok and not dir then dir = d end
    end
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X, 0, Z); w:SetPerson("wilson")
    w.components.health:SetMinHealth(1)
    if dir then
        local v = VEC[dir]
        for i = 1, 3 do G.SpawnPrefab("grass").Transform:SetPosition(X + v[1] * 110 + i * 2, 0, Z + v[2] * 110 + i * 2) end
        back = OPP[dir]
    end
    out("staged: grass 110 m", G.tostring(dir))
end)
later(8, function() if dir then call("explore", {direction = dir, look_for = {"flint", "grass"}}) end end)
local done
for i = 1, 30 do
    later(8 + i * 2, function()
        if done or not dir then return end
        if not w.aiv.task then
            done = true
            out("A", "news:", G.tostring(w.aiv.news[#w.aiv.news]))
            w.aiv.news = {}
            call("explore", {look_for = {"gold vein"}})      -- (no direction: one it has not tried)
        end
    end)
end
local done2
for i = 1, 45 do
    later(70 + i * 2, function()
        if done2 then return end
        if done and not w.aiv.task then
            done2 = true
            out("B", "news:", G.tostring(w.aiv.news[#w.aiv.news]))
            out("DONE")
        end
    end)
end
later(165, function() if not done2 then out("B", "still going:", G.tostring(w.aiv.task and w.aiv.task.label), "news:", G.tostring(w.aiv.news[#w.aiv.news])) out("DONE") end end)
