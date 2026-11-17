-- AI Villagers: WHAT THEY CAN MAKE. The game's own recipes (AllRecipes: the ingredients are always the game's), a
-- short list of them with plain names. A villager crafts from its pack; a recipe above the hands' level needs a
-- Science Machine (or better) within reach, as for players. Structures are put down at the camp.
local C = require "aivillagers/config"
local R = {}

-- name the AI uses -> the game's recipe; camp = true: put down at the camp
R.LIST = {
    {"axe", "axe"}, {"pickaxe", "pickaxe"}, {"torch", "torch"}, {"campfire", "campfire", camp = true},
    {"fire pit", "firepit", camp = true}, {"spear", "spear"}, {"grass suit", "armorgrass"}, {"log suit", "armorwood"},
    {"rope", "rope"}, {"boards", "boards"}, {"cut stone", "cutstone"}, {"science machine", "researchlab", camp = true},
    {"chest", "treasurechest", camp = true}, {"shovel", "shovel"}, {"hammer", "hammer"}, {"backpack", "backpack"},
    {"football helmet", "footballhat"}, {"garland", "flowerhat"}, {"straw hat", "strawhat"}, {"trap", "trap"},
    {"crock pot", "cookpot", camp = true}, {"drying rack", "meatrack", camp = true}, {"tent", "tent", camp = true},
    {"thermal stone", "heatrock"}, {"winter hat", "winterhat"}, {"rabbit earmuffs", "earmuffshat"},
    {"healing salve", "healingsalve"}, {"sign", "homesign", here = true}, {"straw roll", "bedroll_straw"}, {"umbrella", "grass_umbrella"},
}
local byName = {}
for _, r in ipairs(R.LIST) do byName[r[1]] = r; byName[r[2]] = r end

local function norm(s)
    return tostring(s or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("^an? ", ""):gsub("^the ", "")
end

function R.find(term)
    term = norm(term)
    if byName[term] then return byName[term] end
    local t2 = term:gsub("[%s_%-]", "")
    for _, r in ipairs(R.LIST) do
        if r[1]:gsub("%s", "") == t2 or r[2] == t2 then return r end
    end
    for _, r in ipairs(R.LIST) do
        if r[1]:find(term, 1, true) or term:find(r[1], 1, true) then return r end
    end
end

local function itemName(prefab)
    local n = STRINGS and STRINGS.NAMES and STRINGS.NAMES[prefab:upper()]
    return n and n:lower() or prefab
end
R.itemName = itemName

-- the science level a recipe needs (0: bare hands), or nil when it needs something else (magic, ...)
function R.level(rec)
    local sci = 0
    for k, v in pairs(rec.level or {}) do
        if type(v) == "number" and v > 0 then
            if k == "SCIENCE" then sci = v else return nil end
        end
    end
    return sci
end

-- the science level at hand: a prototyper within reach
function R.science(inst)
    local x, y, z = inst.Transform:GetWorldPosition()
    local best = 0
    for _, e in ipairs(TheSim:FindEntities(x, y, z, 5, {"prototyper"}, {"INLIMBO", "burnt"})) do
        local t = e.components.prototyper and e.components.prototyper.trees
        if t and (t.SCIENCE or 0) > best then best = t.SCIENCE end
    end
    return best
end

function R.count(inst, prefab)
    local has, n = inst.components.inventory:Has(prefab, 1)
    return n or 0
end

-- what of a recipe's ingredients is missing from the pack: {name = missing}, or nil when nothing is
function R.missing(inst, rec, times)
    local miss
    for _, ing in ipairs(rec.ingredients or {}) do
        local need = ing.amount * (times or 1)
        local have = R.count(inst, ing.type)
        if have < need then
            miss = miss or {}
            miss[#miss + 1] = ("%d %s"):format(need - have, itemName(ing.type))
        end
    end
    if (rec.character_ingredients and #rec.character_ingredients > 0) or (rec.tech_ingredients and #rec.tech_ingredients > 0) then
        miss = miss or {}
        miss[#miss + 1] = "something only players have"
    end
    return miss
end

function R.text(rec)
    local t = {}
    for _, ing in ipairs(rec.ingredients or {}) do t[#t + 1] = ("%d %s"):format(ing.amount, itemName(ing.type)) end
    return table.concat(t, " + ")
end

-- the sheet for the persona: every recipe they know, as the game has it now
function R.sheet()
    local lines = {}
    for _, r in ipairs(R.LIST) do
        local rec = AllRecipes and AllRecipes[r[2]]
        local lv = rec and R.level(rec)
        if rec and lv then
            lines[#lines + 1] = ("%s = %s%s%s"):format(r[1], R.text(rec), lv > 0 and (lv > 1 and " [needs an Alchemy Engine near]" or " [needs a Science Machine near]") or "",
                r.camp and " (built at the camp)" or (r.here and " (put up where you stand; write on it with write_sign)" or ""))
        end
    end
    return table.concat(lines, "; ")
end

-- what it could make right now (pack and the machine at hand)
function R.craftable(inst)
    local out, sci = {}, R.science(inst)
    for _, r in ipairs(R.LIST) do
        local rec = AllRecipes[r[2]]
        local lv = rec and R.level(rec)
        if lv and lv <= sci and not R.missing(inst, rec) then out[#out + 1] = r[1] end
    end
    return out
end

-- take a recipe's ingredients out of the pack
function R.pay(inst, rec)
    for _, ing in ipairs(rec.ingredients or {}) do
        inst.components.inventory:ConsumeByName(ing.type, ing.amount)
    end
end

return R
