-- The observer's body, left asleep where they were (the user, 2026-11-17: "can my body still be in the game where I
-- left it while I'm in observer mode? make it sleep or something"). A stand-in: the player's own entity goes with the
-- camera, unseen (the world only runs near a player), and this lies in its place, in the player's look and clothes,
-- until they come back. Nothing can target, hit or pick it: observing stays safe.
local assets = {}

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()

    inst.Transform:SetFourFaced()
    inst.AnimState:SetBank("wilson")
    inst.AnimState:SetBuild("wilson")
    inst.AnimState:PlayAnimation("sleep_loop", true)
    inst.AnimState:Hide("ARM_carry")
    inst.AnimState:Hide("HAT")
    inst.AnimState:Hide("HAIR_HAT")
    inst.AnimState:Show("HAIR_NOHAT")
    inst.AnimState:Show("HAIR")
    inst.AnimState:Show("HEAD")
    inst.AnimState:Hide("HEAD_HAT")
    inst.AnimState:Hide("HEAD_HAT_NOHELM")
    inst.AnimState:Hide("HEAD_HAT_HELM")
    inst.DynamicShadow:SetSize(1.3, 0.6)

    inst:AddTag("notarget")
    inst:AddTag("NOCLICK")
    inst:AddTag("NOBLOCK")
    inst:AddTag("aivobsbody")

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst.persists = false

    -- the look of this player: their build, skin and clothes (as the game dresses a player)
    inst.Dress = function(inst, player)
        inst.AnimState:SetBuild(player.AnimState:GetBuild())
        local sk = player.components.skinner
        if sk then
            pcall(function()
                local mode = sk:GetSkinMode() or "normal_skin"
                local base = (sk.skin_data and sk.skin_data[mode]) or player.prefab
                SetSkinsOnAnim(inst.AnimState, player.prefab, base, sk.clothing or {}, sk.monkey_curse, mode)
            end)
        end
        inst.Transform:SetRotation(player.Transform:GetRotation())
        inst.AnimState:PlayAnimation("dozy")
        inst.AnimState:PushAnimation("sleep_loop", true)
    end
    return inst
end

return Prefab("aivobs_body", fn, assets)
