-- Dev only: does a torch in a villager's hand keep Charlie off? (live01, 2026-11-19: three died in the dark with
-- torches lit.) Night; a torch from the pack by the dark reflex; in light or not, each second.
local G, out, later = ...
local D = G.require "proxcomms/dummies"
local CL = G.require "proxcomms/client"
local Village = G.require "aivillagers/village"
G.require("aivillagers/config").pace = "quiet"
local w, w2
local Mind = G.require "aivillagers/mind"
later(2.4, function() D.CL = CL local px, pz = D.ahead(-6, -30) G.ThePlayer.Physics:Teleport(px, 0, pz) end)
later(5, function()
    G.pcall(function() G.ThePlayer.components.health:SetInvincible(true) end)
    for _, v in G.ipairs(Village.list()) do v:Remove() end
    D.CL = CL
    local X, Z = D.ahead(0, 6)
    w = G.SpawnPrefab("aivillager"); w.Transform:SetPosition(X + 40, 0, Z); w:SetPerson("wendy")
    w.components.inventory:GiveItem(G.SpawnPrefab("torch"))
    w.components.inventory:GiveItem(G.SpawnPrefab("torch"))
    w2 = G.SpawnPrefab("aivillager"); local far
    for r = 220, 100, -10 do for a = 0, 6.2, 0.3 do local fx, fz = X + G.math.cos(a) * r, Z + G.math.sin(a) * r if not far and G.TheWorld.Map:IsPassableAtPoint(fx, 0, fz) then far = {fx, fz} end end end
    out("far spot", G.tostring(far and G.math.floor(G.math.sqrt((far[1] - X) ^ 2 + (far[2] - Z) ^ 2))))
    w2.Transform:SetPosition(far[1], 0, far[2]); w2:SetPerson("wilson")
    for _ = 1, 2 do w2.components.inventory:GiveItem(G.SpawnPrefab("cutgrass")) w2.components.inventory:GiveItem(G.SpawnPrefab("twigs")) end
    w2.components.inventory:Equip(G.SpawnPrefab("axe"))
    G.TheWorld:PushEvent("ms_setclocksegs", {day = 0, dusk = 0, night = 16})
    G.TheWorld:PushEvent("ms_setphase", "night")
    out("staged: Wendy 40 m from the player, a torch in her pack, night")
end)
local function row(tag, e)
    local held = e.components.inventory:GetEquippedItem(G.EQUIPSLOTS.HANDS)
    out(tag, e.aiv.name, "hand", G.tostring(held and held.prefab), "burning", G.tostring(held and held.components.burnable and held.components.burnable:IsBurning()),
        "fires", G.tostring(held and held.fires and #held.fires), "IsInLight", G.tostring(e:IsInLight()), "Lit", G.tostring(e.components.aivneeds:Lit()), "hp", G.math.floor(e.components.health:GetPercent() * 100),
        "task", G.tostring(e.aiv.task and e.aiv.task.label), "awake", G.tostring(e.entity:IsAwake()), "lightval", G.string.format("%.2f", e.LightWatcher:GetLightValue()))
end
later(14, function()
    out("CALL", G.tostring(Mind.onCall(w, {id = "g1", name = "go_to", args = {place = "portal", why = "light"}, from = {}, lines = {"s1"}})):sub(1, 60))
end)
for i = 1, 30 do later(6 + i, function() row("T+" .. i, w) row("T+" .. i, w2) end) end
later(38, function() out("DONE") end)
