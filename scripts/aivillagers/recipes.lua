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
    {"healing salve", "healingsalve"}, {"sign", "homesign", here = true}, {"directional sign", "arrowsign_post", here = true}, {"straw roll", "bedroll_straw"}, {"umbrella", "grass_umbrella"},
    -- (further up the tree - the user, 2026-11-17: "advance the tech tree to make their lives more comfortable and
    --  make their work more efficient")
    {"electrical doodad", "transistor"}, {"alchemy engine", "researchlab2", camp = true},
    {"golden axe", "goldenaxe"}, {"golden pickaxe", "goldenpickaxe"}, {"golden shovel", "goldenshovel"},
    {"ham bat", "hambat"}, {"beefalo hat", "beefalohat"}, {"lightning rod", "lightning_rod", camp = true},
    {"ice box", "icebox", camp = true},
    -- (the game's own way back from death: 3 cut grass + 1 spider gland + 40 of the maker's health)
    {"telltale heart", "reviver"},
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
    -- (paid for in the maker's own health - the telltale heart: it must have more than that; anything else of a
    --  character's - sanity, a skill - they have not)
    for _, ing in ipairs(rec.character_ingredients or {}) do
        local hp = CHARACTER_INGREDIENT and ing.type == CHARACTER_INGREDIENT.HEALTH and inst.components.health
        if hp then
            local need = ing.amount * (times or 1)
            if hp.currenthealth <= need then
                miss = miss or {}
                miss[#miss + 1] = ("%d health (it takes %d of your own health and you have %d)"):format(
                    math.ceil(need - hp.currenthealth + 1), need, math.floor(hp.currenthealth))
            end
        else
            miss = miss or {}
            miss[#miss + 1] = "something only players have"
        end
    end
    if rec.tech_ingredients and #rec.tech_ingredients > 0 then
        miss = miss or {}
        miss[#miss + 1] = "something only players have"
    end
    return miss
end

function R.text(rec)
    local t = {}
    for _, ing in ipairs(rec.ingredients or {}) do t[#t + 1] = ("%d %s"):format(ing.amount, itemName(ing.type)) end
    for _, ing in ipairs(rec.character_ingredients or {}) do
        if CHARACTER_INGREDIENT and ing.type == CHARACTER_INGREDIENT.HEALTH then t[#t + 1] = ("%d of your own health"):format(ing.amount) end
    end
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

-- THE BOOK OF RECIPES (the user, 2026-11-17: "They should have access to a book of recipes. Tool calls to choose
-- chapters maybe?"): the recipes are no longer in every villager's head (the whole sheet in the persona, sent with
-- every request) - each carries the book and reads the chapter it wants (read_book). The persona names the chapters.
R.CHAPTERS = {
    {"tools", {"axe", "pickaxe", "shovel", "hammer", "trap"}},
    {"light and fire", {"torch", "campfire", "fire pit"}, function()
        local T = TUNING or {}
        return ("how long each burns from new, in seconds: torch %d, campfire %d (full of fuel %d), fire pit %d (full %d); rain shortens it. "
            .. "Light is needed only at night: one lit at dusk has burnt that much less when night comes. "
            .. "A campfire sets alight what burns near it - grass, saplings, trees, things lying there - by how full it is: within 1 m "
            .. "under 25%% fuel, 2 m under 50%%, 3 m under 75%%, and from 75%% up within 4 m and twice as fast. A fire pit never spreads. "
            .. "Fuel: a log adds %d seconds to a campfire, twigs, cut grass or a pine cone %d each; in a fire pit each counts double. "
            .. "A campfire kept burning from dawn to nightfall eats about %d logs; a new one costs 2 logs and 3 cut grass"):format(
            T.TORCH_FUEL or 75, T.CAMPFIRE_FUEL_START or 135, T.CAMPFIRE_FUEL_MAX or 270, T.FIREPIT_FUEL_START or 180, T.FIREPIT_FUEL_MAX or 360,
            T.MED_FUEL or 45, T.SMALL_FUEL or 15, math.floor(((T.TOTAL_DAY_TIME or 480) - 60) / (T.MED_FUEL or 45) + 0.5))
    end},
    {"fighting", {"spear", "grass suit", "log suit", "football helmet"}, function()
        local T = TUNING or {}
        return ("what a blow does: bare fists %d, a torch %d, an axe or a pickaxe %s, a spear %d, a ham bat %s. "
            .. "What armour takes of each blow: grass suit %d%%, log suit %d%%, football helmet %d%%. "
            .. "Rope is made at a Science Machine: until there is one, a spear and a log suit cannot be made - a grass suit can, and an axe is a weapon"):format(
            T.UNARMED_DAMAGE or 10, T.TORCH_DAMAGE or 17, tostring(T.AXE_DAMAGE or 27.2), T.SPEAR_DAMAGE or 34, tostring(T.HAMBAT_DAMAGE or 59.5),
            (T.ARMORGRASS_ABSORPTION or 0.6) * 100, (T.ARMORWOOD_ABSORPTION or 0.8) * 100, (T.ARMOR_FOOTBALLHAT_ABSORPTION or 0.8) * 100)
    end},
    {"materials", {"rope", "boards", "cut stone"}},
    {"camp", {"science machine", "chest", "crock pot", "drying rack", "tent", "sign", "directional sign"}},
    {"clothing and comfort", {"backpack", "garland", "straw hat", "winter hat", "rabbit earmuffs", "thermal stone",
        "umbrella", "straw roll", "healing salve"}},
    {"the dead", {"telltale heart"},
        "A villager who dies stays dead. Their remains lie where they fell, with what they carried. A telltale heart given "
        .. "to the remains (give: to their name, item telltale heart) brings them back there with half their health, an empty "
        .. "pack and all they knew. Spider glands come from spiders"},
    {"science", {"science machine", "electrical doodad", "alchemy engine", "golden axe", "golden pickaxe", "golden shovel",
        "ham bat", "beefalo hat", "lightning rod", "ice box"},
        "THE WAY UP: by hand you make the simplest things; a Science Machine at the camp lets you make what is marked for it, "
        .. "an Alchemy Engine what is marked for that - each thing is made standing near its machine. What it buys: golden tools "
        .. "last four times as long; a ham bat hits far harder than a spear; a beefalo hat keeps the cold out; an ice box makes "
        .. "food keep twice as long; a lightning rod keeps lightning from setting the camp on fire. Gold comes from Gold Vein Boulders "
        .. "(mine: what gold); a plain Boulder has none"},
}

-- the chapter 'food': what the common foods give, raw and cooked on a fire (the game's own values; what is in a
-- pack or on the ground is given with the thing itself, as it is then - stale food gives less)
R.FOOD = "hunger / health / sanity. Berries 9.4 / 0 / 0, roasted 12.5 / +1 / 0; juicy berries 12.5 / +1 / 0, roasted 18.8 / +3 / 0; "
    .. "carrot 12.5 / +1 / 0, roasted 12.5 / +3 / 0; seeds 4.7 / 0 / 0, toasted 4.7 / +1 / 0; "
    .. "morsel 12.5 / 0 / -10, cooked 12.5 / +1 / 0; meat 25 / +1 / -10, cooked 25 / +3 / 0; "
    .. "monster meat 18.8 / -20 / -15, cooked 18.8 / -3 / -10; drumstick 12.5 / 0 / -10, fried 12.5 / +1 / 0; "
    .. "egg 9.4 / 0 / 0, cooked 12.5 / 0 / 0; honey 9.4 / +3 / 0; petals 0 / +1 / 0; "
    .. "red cap 12.5 / -20 / 0, cooked 0 / +1 / -10; green cap 12.5 / 0 / -50, cooked 0 / -1 / +15; "
    .. "blue cap 12.5 / +20 / -15, cooked 0 / -3 / +10. Stale food gives less, spoiled food little and costs sanity. "
    .. "Cooking is done on a burning fire (cook)"

-- the chapter 'cooking': the three ways, what each costs and gives (the user, 2026-11-17: "do they know how to
-- cook? and how to use crock pots and other cooking tools? and what the consequences are of using these tools?").
-- The dishes' worth is read from the game's own table when there is a game (preparedfoods)
local DISHES = {
    {"meatballs", "meatballs", "any meat + three fillers such as berries or carrots (no twigs)"},
    {"bonestew", "meaty stew", "three or four pieces of meat"},
    {"baconeggs", "bacon and eggs", "two pieces of meat + two eggs"},
    {"kabobs", "kabobs", "meat + one twigs + two fillers"},
    {"jammypreserves", "fist full of jam", "fruit only, such as four berries"},
    {"ratatouille", "ratatouille", "vegetables only, such as four carrots"},
    {"monsterlasagna", "monster lasagna", "two or more monster meat: it harms"},
    {"wetgoop", "wet goop", "a mix that makes nothing: wasted"},
}
function R.cookingText()
    local ok, foods = pcall(require, "preparedfoods")
    local dishes = {}
    for _, d in ipairs(DISHES) do
        local f = ok and type(foods) == "table" and foods[d[1]]
        local worth = f and (" [hunger %s / health %s / sanity %s]"):format(tostring(f.hunger or 0), tostring(f.health or 0), tostring(f.sanity or 0)) or ""
        dishes[#dishes + 1] = ("%s = %s%s"):format(d[2], d[3], worth)
    end
    return "ON A FIRE (cook): at once, one raw thing becomes its cooked form - usually a little more health, and cooked meat no longer costs sanity (chapter 'food'); it must be a burning fire. "
        .. "IN A CROCK POT (cook, using crock pot, four ingredients): the four are used up and ONE dish comes out, after 10 to 40 seconds, usually worth far more than the four eaten apart; "
        .. "what comes out depends on the mix, and a bad mix is wasted. The pot is busy until the dish is taken out (gather crock pot), and a dish left in it spoils in time. Dishes: "
        .. table.concat(dishes, "; ") .. ". "
        .. "ON A DRYING RACK (cook, using drying rack): three pieces of meat a rack; it takes a day or two and stops while it rains; then take it (gather drying rack). "
        .. "Meat becomes jerky [hunger 25 / health 20 / sanity 15], a morsel small jerky [12.5 / 8 / 10], monster meat monster jerky [18.8 / -3 / -5]. Jerky keeps for 20 days, raw meat for 6"
end

local function line(r)
    local rec = AllRecipes and AllRecipes[r[2]]
    local lv = rec and R.level(rec)
    if not (rec and lv) then return nil end
    return ("%s = %s%s%s"):format(r[1], R.text(rec), lv > 0 and (lv > 1 and " [needs an Alchemy Engine near]" or " [needs a Science Machine near]") or "",
        r.camp and " (built at the camp)" or (r.here and " (put up where you stand; write on it with write_sign)" or ""))
end

-- the chapter 'raw materials': where each thing that is not made comes from (the game's own ways; live run 7,
-- 2026-11-19: rope asked for with no machine, "mine the statues for gold" - marble - and charcoal never thought of)
R.RAW = "twigs: picked from saplings, and from twiggy trees when they are chopped; cut grass: picked from grass tufts; "
    .. "logs: any tree chopped with an axe (pine cones and birchnuts fall too, and can be planted); "
    .. "flint: lies on the ground, most of it on rocky ground and near boulders, and falls out of a Boulder or a Gold Vein Boulder mined (a Flintless Boulder has none); "
    .. "rocks: lie on the ground and fall out of any boulder mined with a pickaxe; nitre: out of a plain Boulder, mined; "
    .. "gold nugget: out of a Gold Vein Boulder, mined (a plain Boulder has none) - each boulder you see says what it gives; marble: out of marble statues and pillars, mined (no gold in them); "
    .. "charcoal: a tree that has burnt, chopped down (a standing forest set alight gives a lot - and burns all near it); "
    .. "meat and morsels: animals - rabbits in a trap on their hole, birds, frogs (frog legs), beefalo and pigs (they fight in herds); "
    .. "monster meat, silk and spider glands: spiders; berries, carrots, seeds, mushrooms: picked or lying on the ground; "
    .. "reeds: picked in marshes; manure: where beefalo graze; petals: picked flowers. "
    .. "Made of these with a Science Machine near: rope (3 cut grass), boards (4 logs), cut stone (3 rocks), papyrus (4 reeds)"

-- the chapter 'farming': food that comes back (the user, 2026-11-20: "starvation comes from them not establishing a
-- sustainable food harvesting practices") - the game's own times, and what a day's hunger is in each food
function R.farmingText()
    local T = TUNING or {}
    local day = T.TOTAL_DAY_TIME or 480
    local function d(v, fallback) return (("%.1f"):format((v or fallback * day) / day):gsub("%.0$", "")) end
    local perDay = (T.WILSON_HUNGER_RATE or 75 / day) * day
    return ("FOOD THAT COMES BACK. What is picked or caught once is gone; these give again and again. "
        .. "A day takes %d hunger from most (Wolfgang half as much again): that is %d roasted berries, or %d cooked morsels, or %d cooked meat a day each. "
        .. "RABBIT HOLES with a trap right on each: meat again and again (chapter 'trapping'). "
        .. "BERRY BUSHES: a bush picked bears again after %s to %s days (a juicy one %s to %s, three berries), where it grows, for ever. "
        .. "A shovel (dig) takes a bush out whole; planted at the camp (plant) it is barren until fertilized once (fertilize), then bears, "
        .. "and is barren again after %d to %d pickings. Fertilizer: manure (where beefalo graze), rot (food gone bad in a pack or chest). "
        .. "GRASS TUFTS (cut grass again after %s days) and SAPLINGS (twigs, %s days) move the same way; a moved tuft needs fertilizing once, a sapling nothing. "
        .. "Planted within 4 m of a campfire, a plant burns: plant puts them 7 m or more from fire places. "
        .. "TREES: a pine cone or birchnut planted grows a tree in some days. "
        .. "KEEPING: raw meat keeps 6 days, jerky from a drying rack 20; an ice box doubles what is in it (chapter 'cooking', 'science')"):format(
        perDay, math.ceil(perDay / 12.5), math.ceil(perDay / 12.5), math.ceil(perDay / 25),
        d(T.BERRY_REGROW_TIME, 3), d((T.BERRY_REGROW_TIME or 3 * day) + (T.BERRY_REGROW_VARIANCE or 2 * day), 5),
        d(T.BERRY_JUICY_REGROW_TIME, 9), d((T.BERRY_JUICY_REGROW_TIME or 9 * day) + (T.BERRY_JUICY_REGROW_VARIANCE or 2 * day), 11),
        (T.BERRYBUSH_CYCLES or 3) + 1, (T.BERRYBUSH_CYCLES or 3) + 2,
        d(T.GRASS_REGROW_TIME, 3), d(T.SAPLING_REGROW_TIME, 4))
end

-- the chapter 'trapping' (the user, 2026-11-20: "trapping chapter in the book should contain entry that explains that
-- putting trap on top of rabbit hole is the best methods for trapping rabbit": in three runs most traps lay in the open)
function R.trappingText()
    local T = TUNING or {}
    local day = T.TOTAL_DAY_TIME or 480
    local rec = AllRecipes and AllRecipes.trap
    return ("TRAPPING. A trap (%s, no machine needed) catches a small animal that walks into it. "
        .. "THE BEST WAY to trap rabbits: set the trap right on top of a rabbit hole (set_trap does that with a hole in sight). "
        .. "The rabbit that lives in the hole comes out of it by day and runs back into it at dusk or when frightened, so it steps into a trap lying on the hole; no bait is needed. "
        .. "A trap set in the open, away from any hole, catches only an animal that happens to walk over it: often nothing for days. "
        .. "Bait in it (carrot, berries) draws a rabbit that is near; it is still less sure than a hole. "
        .. "A trap set in the wrong place: set_trap with no trap in your pack takes it up and sets it on a free rabbit hole you see. "
        .. "Each hole holds one rabbit; after a catch a new one lives there about %s days later, so several holes with a trap each give meat most days. "
        .. "A sprung trap is emptied with gather trap: a rabbit is 1 morsel, and the trap is set again where it lies. A trap lasts %d catches. A set trap with nothing in it is left alone. "
        .. "Rabbit holes are in open grassland; 'Things around you' lists a Rabbit Hole in sight, and explore with look_for 'rabbit hole' walks until one is seen. "
        .. "Birds are caught with a bird trap (chapter 'science'), not this one"):format(
        rec and R.text(rec) or "2 twigs + 6 cut grass",
        (("%.1f"):format((T.RABBIT_RESPAWN_TIME or day * 4) / day):gsub("%.0$", "")), T.TRAP_USES or 8)
end

function R.chapterNames()
    local t = {}
    for _, c in ipairs(R.CHAPTERS) do t[#t + 1] = c[1] end
    t[#t + 1] = "raw materials"
    t[#t + 1] = "food"
    t[#t + 1] = "cooking"
    t[#t + 1] = "farming"
    t[#t + 1] = "trapping"
    return table.concat(t, ", ")
end

-- a chapter's text, or nil (no such chapter); a thing's name finds the chapter it is in
function R.chapter(name)
    name = norm(name)
    if name:find("cook", 1, true) or name:find("crock", 1, true) or name:find("dry", 1, true) or name:find("jerky", 1, true) then
        return ("Chapter 'cooking': %s."):format(R.cookingText())
    end
    if name:find("trap", 1, true) or name:find("rabbit", 1, true) or name:find("snare", 1, true) then
        return ("Chapter 'trapping': %s."):format(R.trappingText())
    end
    if name:find("farm", 1, true) or name:find("plant", 1, true) or name:find("berry bush", 1, true) or name:find("fertiliz", 1, true)
        or name:find("food that comes back", 1, true) then
        return ("Chapter 'farming': %s."):format(R.farmingText())
    end
    if name == "food" or name == "foods" or name:find("food", 1, true) then return ("Chapter 'food': %s."):format(R.FOOD) end
    if name:find("raw", 1, true) or name:find("source", 1, true) or name:find("where", 1, true) then return ("Chapter 'raw materials': %s."):format(R.RAW) end
    local found
    for _, c in ipairs(R.CHAPTERS) do
        if c[1] == name or c[1]:find(name, 1, true) or name:find(c[1], 1, true) then found = c break end
    end
    if not found and name ~= "" then
        local r = R.find(name)
        for _, c in ipairs(R.CHAPTERS) do
            for _, n in ipairs(c[2]) do if r and n == r[1] then found = c end end
        end
    end
    if not found then return nil end
    local lines = {}
    for _, n in ipairs(found[2]) do
        local l = byName[n] and line(byName[n])
        if l then lines[#lines + 1] = l end
    end
    local intro = found[3]
    if type(intro) == "function" then intro = intro() end
    return ("Chapter '%s': %s%s."):format(found[1], intro and (intro .. ". ") or "", table.concat(lines, "; "))
end

-- LOOKING THINGS UP (the user, 2026-11-17: "search recipes and tools by their stat value (top 10 in descending order,
-- for example) and also by ingredient (i.e. what can they make with X?)").
-- The foods the book knows, with what each gives: {name, hunger, health, sanity} - the chapter 'food' in numbers,
-- the crock pot's dishes from the game's own table, the drying rack's jerky
R.FOODS = {
    {"berries", 9.4, 0, 0}, {"roasted berries", 12.5, 1, 0}, {"juicy berries", 12.5, 1, 0}, {"roasted juicy berries", 18.8, 3, 0},
    {"carrot", 12.5, 1, 0}, {"roasted carrot", 12.5, 3, 0}, {"seeds", 4.7, 0, 0}, {"toasted seeds", 4.7, 1, 0},
    {"morsel", 12.5, 0, -10}, {"cooked morsel", 12.5, 1, 0}, {"meat", 25, 1, -10}, {"cooked meat", 25, 3, 0},
    {"monster meat", 18.8, -20, -15}, {"cooked monster meat", 18.8, -3, -10}, {"drumstick", 12.5, 0, -10},
    {"fried drumstick", 12.5, 1, 0}, {"egg", 9.4, 0, 0}, {"cooked egg", 12.5, 0, 0}, {"honey", 9.4, 3, 0}, {"petals", 0, 1, 0},
    {"red cap", 12.5, -20, 0}, {"cooked red cap", 0, 1, -10}, {"green cap", 12.5, 0, -50}, {"cooked green cap", 0, -1, 15},
    {"blue cap", 12.5, 20, -15}, {"cooked blue cap", 0, -3, 10},
    {"jerky (drying rack)", 25, 20, 15}, {"small jerky (drying rack)", 12.5, 8, 10}, {"monster jerky (drying rack)", 18.8, -3, -5},
}
local function foods()
    local out = {}
    for _, f in ipairs(R.FOODS) do out[#out + 1] = f end
    local ok, pf = pcall(require, "preparedfoods")
    if ok and type(pf) == "table" then
        for _, d in ipairs(DISHES) do
            local f = pf[d[1]]
            if f then out[#out + 1] = {d[2] .. " (crock pot)", f.hunger or 0, f.health or 0, f.sanity or 0} end
        end
    end
    return out
end

-- what a made thing is worth, read off the thing itself once (a moment's copy of it, never a building): damage,
-- armour (% of a blow it takes), uses (how long it lasts), warmth (insulation against the cold)
local itemStats = {}
function R.statsOf(prefab)
    if itemStats[prefab] ~= nil then return itemStats[prefab] or nil end
    local st = false
    local rec = AllRecipes and AllRecipes[prefab]
    if rec and not rec.placer and SpawnPrefab then
        local ok, e = pcall(SpawnPrefab, prefab)
        if ok and e then
            st = {}
            local c = e.components
            pcall(function()
                if c.weapon and type(c.weapon.damage) == "number" then st.damage = c.weapon.damage end
                if c.armor then st.armour = (c.armor.absorb_percent or 0) * 100; st.uses = c.armor.maxcondition end
                if c.finiteuses then
                    local cost = 1
                    for _, v in pairs(c.finiteuses.consumption or {}) do if type(v) == "number" and v > 0 and v < cost then cost = v end end
                    st.uses = c.finiteuses.total / cost
                end
                if c.insulator and c.insulator.insulation and c.insulator.insulation > 0 then st.warmth = c.insulator.insulation end
                if c.equippable and (c.equippable.dapperness or 0) ~= 0 then st.sanity = c.equippable.dapperness * 60 end
            end)
            e:Remove()
        end
    end
    itemStats[prefab] = st
    return st or nil
end

local STAT_WORDS = {damage = "damage", attack = "damage", weapon = "damage", weapons = "damage",
    armour = "armour", armor = "armour", protection = "armour", defence = "armour", defense = "armour",
    uses = "uses", durability = "uses", lasting = "uses", warmth = "warmth", insulation = "warmth", cold = "warmth", warm = "warmth",
    hunger = "hunger", food = "hunger", health = "health", healing = "health", sanity = "sanity"}
R.STATS = "damage, armour, uses, warmth, hunger, health, sanity"

-- the ten best by a stat, the best first; nil and why when the stat is not one of the book's
function R.best(stat)
    local key = STAT_WORDS[norm(stat)]
    if not key then return nil, "the book ranks by: " .. R.STATS end
    local rows = {}
    if key == "hunger" or key == "health" or key == "sanity" then
        local i = key == "hunger" and 2 or key == "health" and 3 or 4
        for _, f in ipairs(foods()) do rows[#rows + 1] = {f[1], f[i]} end
        if key == "sanity" then
            for _, r in ipairs(R.LIST) do
                local st = R.statsOf(r[2])
                if st and st.sanity then rows[#rows + 1] = {r[1] .. " (worn, a minute)", st.sanity} end
            end
        end
    else
        for _, r in ipairs(R.LIST) do
            local st = R.statsOf(r[2])
            if st and st[key] then rows[#rows + 1] = {r[1], st[key]} end
        end
    end
    table.sort(rows, function(a, b) return a[2] > b[2] end)
    local t = {}
    for i = 1, math.min(10, #rows) do
        local v = rows[i][2]
        t[i] = ("%d. %s %s"):format(i, rows[i][1], (("%.1f"):format(v):gsub("%.0$", "")))
    end
    if #t == 0 then return nil, "the book has nothing with " .. key end
    local unit = key == "armour" and " (% of a blow it takes)" or key == "uses" and " (how many uses, or how much damage it takes, before it breaks)"
        or key == "warmth" and " (seconds of cold it keeps out)" or key == "sanity" and " (eaten: at once; worn: a minute)" or ""
    return ("The best by %s%s: %s."):format(key, unit, table.concat(t, "; "))
end

-- what can be made with a thing: every recipe of the book that takes it, and what cooking does with it
function R.madeWith(term)
    term = norm(term)
    if term == "" then return nil, "name the ingredient" end
    local function is(prefab)
        local n = itemName(prefab)
        return prefab == term or n == term or n:find(term, 1, true) ~= nil or term:find(n, 1, true) ~= nil
    end
    local lines = {}
    for _, r in ipairs(R.LIST) do
        local rec = AllRecipes and AllRecipes[r[2]]
        if rec and R.level(rec) then
            for _, ing in ipairs(rec.ingredients or {}) do
                if is(ing.type) then lines[#lines + 1] = line(r) break end
            end
        end
    end
    local extra = ""
    local okc, cooking = pcall(require, "cooking")
    if okc and type(cooking) == "table" and cooking.ingredients then
        for prefab in pairs(cooking.ingredients) do
            if is(prefab) then extra = " It also goes in a crock pot (chapter 'cooking')." break end
        end
    end
    if #lines == 0 and extra == "" then return nil, "the book has nothing made with " .. term end
    return ("Made with %s: %s.%s"):format(term, #lines > 0 and table.concat(lines, "; ") or "nothing in the book's recipes", extra)
end

-- a text too long for one answer (Proximity Comms cuts a result at 1000 bytes), as pages cut between its entries
function R.page(text, n)
    local MAX = 880
    if #text <= MAX + 60 then return text end
    local pages, cur = {}, ""
    for piece in (text .. " "):gmatch("(.-[;%.] )") do
        if #cur + #piece > MAX and cur ~= "" then pages[#pages + 1] = cur cur = "" end
        cur = cur .. piece
    end
    if cur ~= "" then pages[#pages + 1] = cur end
    n = math.max(1, math.min(#pages, math.floor(tonumber(n) or 1)))
    return ("[page %d of %d] %s%s"):format(n, #pages, pages[n]:gsub("%s+$", ""),
        n < #pages and (" [more: read_book the same with page = " .. (n + 1) .. "]") or "")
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
    for _, ing in ipairs(rec.character_ingredients or {}) do
        if CHARACTER_INGREDIENT and ing.type == CHARACTER_INGREDIENT.HEALTH and inst.components.health then
            inst.components.health:DoDelta(-ing.amount, false, "telltale heart")
        end
    end
end

return R
