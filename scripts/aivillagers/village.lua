-- AI Villagers: THE VILLAGE (server): the camp all villagers share (where the first fire place stands; saved by the
-- world's aivillagerspawner), who lives, and finding each other.
local V = {}
V.all = {}            -- inst -> true (alive villagers in this world)

local function comp() return TheWorld and TheWorld.components.aivillagerspawner end

function V.camp()
    local c = comp()
    return c and c.camp and Vector3(c.camp.x, 0, c.camp.z) or nil
end

function V.setCamp(x, z)
    local c = comp()
    if c then c.camp = {x = x, z = z} end
end

-- where they gather before there is a camp: the portal
function V.home()
    local c = V.camp()
    if c then return c end
    local p = TheSim:FindFirstEntityWithTag("multiplayer_portal")
    return p and p:GetPosition() or nil
end

function V.list()
    local out = {}
    for inst in pairs(V.all) do
        if inst:IsValid() and inst.aiv then out[#out + 1] = inst end
    end
    table.sort(out, function(a, b) return a.aiv.person.order < b.aiv.person.order end)
    return out
end

function V.byName(name)
    local n = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if n == "" then return nil end
    local starts
    for _, inst in ipairs(V.list()) do
        local vn = inst.aiv.name:lower()
        if vn == n or inst.aiv.person.id == n then return inst end
        if vn:sub(1, #n) == n then starts = starts == nil and inst or false end
    end
    return starts or nil
end

function V.player(name)
    local n = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if n == "" then return nil end
    local starts
    for _, p in ipairs(AllPlayers) do
        local pn = p:HasTag("aivobserver") and "" or (p.name or ""):lower()
        if pn == n then return p end
        if pn:sub(1, #n) == n then starts = starts == nil and p or false end
    end
    return starts or nil
end

-- a person by name: a villager or a player
function V.who(name) return V.byName(name) or V.player(name) end

return V
