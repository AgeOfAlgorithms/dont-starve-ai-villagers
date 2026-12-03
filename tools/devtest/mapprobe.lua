-- Dev only: why a far villager has no marker on the map (SCENE_SRC=mapprobe). Villagers and plain things with the
-- game's map icons of several kinds, 60 units off in four directions; the map before and in observer mode.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"
local X, Z
local things = {}
local function press(k) G.TheInput:OnRawKey(G[k], true) G.TheInput:OnRawKey(G[k], false) out("key", k) end
local function icons(tag)
    for _, e in G.pairs(G.Ents) do
        if e.prefab and e.prefab:find("globalmapicon", 1, true) then
            local x, _, z = e.Transform:GetWorldPosition()
            out(tag, e.prefab, G.string.format("at %.0f %.0f", x - X, z - Z), "asleep", G.tostring(e:IsAsleep()), "target",
                G.tostring(e._target and (e._target.aivbuild and e._target.aivbuild:value() or e._target.prefab)),
                "target asleep", G.tostring(e._target and e._target:IsAsleep()))
        end
    end
end
later(5, function()
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 16, dusk = 0, night = 0})
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    local pos = G.ThePlayer:GetPosition()
    X, Z = pos.x, pos.z
    local a = G.SpawnPrefab("aivillager"); a.Transform:SetPosition(X + 60, 0, Z); a:SetPerson("woodie")
    local b = G.SpawnPrefab("aivillager"); b.Transform:SetPosition(X - 60, 0, Z); b:SetPerson("willow")
    out("staged: woodie E, willow W, wilson(proxy) S+z, wendy(noproxy) -z, wolfgang(noproxy cached) +45+45, wx78(seeable) -45-45")
end)
later(10, function() icons("A") G.ThePlayer.HUD.controls:ToggleMap() end)
later(13, function() out("SHOT mapA") end)
later(15, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(16, function() press("KEY_F5") end)
later(20, function() icons("B") G.ThePlayer.HUD.controls:ToggleMap() end)
later(23, function() out("SHOT mapB") end)
later(25, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(26, function() press("KEY_RIGHTBRACKET") end)
later(31, function() icons("C") G.ThePlayer.HUD.controls:ToggleMap() end)
later(34, function() out("SHOT mapC") end)
later(36, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(37, function() press("KEY_F5") end)
later(41, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(44, function() out("SHOT mapD") end)
later(46, function() G.ThePlayer.HUD.controls:ToggleMap() end)
later(48, function() out("DONE") end)
