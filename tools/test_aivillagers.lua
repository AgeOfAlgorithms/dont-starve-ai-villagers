-- Offline checks of the pure parts (no game): focus, the state text narrowing with danger, directions, recipes' names.
--   cd aivillagers && luajit -joff tools/test_aivillagers.lua
package.path = "scripts/?.lua;" .. package.path
local C = require "aivillagers/config"
local S = require "aivillagers/sense"
local R = require "aivillagers/recipes"
local People = require "aivillagers/people"

local n, bad = 0, 0
local function check(name, ok, got)
    n = n + 1
    if not ok then bad = bad + 1; print("FAIL " .. name .. (got ~= nil and (": " .. tostring(got)) or "")) end
end

-- focus
check("calm", S.focus({health = 1, hunger = 1, threats = 0}) == "calm")
check("a threat near: alert", S.focus({health = 1, hunger = 1, threats = 1}) == "alert")
check("starving: alert", S.focus({health = 1, hunger = 0.1}) == "alert")
check("dark: alert", S.focus({dark = true}) == "alert")
check("freezing: alert", S.focus({freezing = true}) == "alert")
check("fighting: combat", S.focus({fighting = true}) == "combat")
check("fleeing: combat", S.focus({fleeing = true}) == "combat")
check("just hit: combat", S.focus({sinceHit = 2}) == "combat")
check("hit long ago: calm", S.focus({sinceHit = 60, health = 1, hunger = 1}) == "calm")
check("on fire: combat", S.focus({onFire = true}) == "combat")
check("the radius shrinks", C.FOCUS.calm.radius > C.FOCUS.alert.radius and C.FOCUS.alert.radius > C.FOCUS.combat.radius)

-- directions
check("east", S.dir(10, 0) == "E")
check("north is -z", S.dir(0, -10) == "N")
check("south-west", S.dir(-7, 7) == "SW")
check("here", S.dir(0.2, 0.1) == "here")
for _, d in ipairs({"N", "NE", "E", "SE", "S", "SW", "W", "NW"}) do
    local dx, dz = S.dirVec(d)
    check("dirVec round trip " .. d, S.dir(dx * 10, dz * 10) == d, S.dir(dx * 10, dz * 10))
end
check("dirVec words", S.dir(S.dirVec("north-east")) ~= nil and select(2, S.dirVec("north")) < 0)
check("dirVec junk", S.dirVec("up") == nil)

-- the state text
local function scene(focus)
    return {
        focus = focus, name = "Woodie", day = 3, phase = "dusk", nextPhase = "night", phaseLeft = 40, season = "autumn",
        health = 0.62, hunger = 0.45, sanity = 0.9,
        hands = "Axe", inv = {{name = "Log", n = 12, tag = "fuel"}, {name = "Berries", n = 4, tag = "heal"},
            {name = "Spear", n = 1, tag = "weapon"}, {name = "Twigs", n = 6, tag = "fuel"}},
        doing = "chopping trees",
        threats = {{name = "Spider", d = 5, dir = "N", hp = 0.8, on = "you"}, {name = "Spider", d = 15, dir = "NE", hp = 1}},
        people = {{name = "Willow", d = 6, dir = "S", kind = "villager", holding = "Torch", wearing = {"Grass Suit", "Garland"},
                move = "walking E toward you, feeding the fire"},
            {name = "Alex", d = 30, dir = "W", kind = "player", holding = "Spear", wearing = {"Log Suit"}, move = "standing"}},
        things = {{name = "Berry Bush", n = 3, d = 8, dir = "E", note = "to pick"},
            {name = "Evergreen", n = 14, d = 4, dir = "W", note = "tree: chop"},
            {name = "Flint", n = 2, d = 11, dir = "S", note = "on the ground"}},
        camp = {d = 22, dir = "S", fire = "low", has = {"Science Machine"}},
        lightAt = {d = 22, dir = "S"},
        places = {{name = "Boulder", d = 80, dir = "NW"}},
        goals = {"keep the fire going", "make a spear"}, notes = {"Willow owes me logs"},
        events = {"day 3: you chopped 3 trees."}, craft = {"torch", "campfire"},
    }
end
local calm, alert, combat = S.describe(scene("calm")), S.describe(scene("alert")), S.describe(scene("combat"))
check("calm lists resources", calm:find("Berry Bush x3 8 m E", 1, true) ~= nil, calm)
check("calm has goals, notes, places, crafts", calm:find("Your goals", 1, true) and calm:find("You remember", 1, true)
    and calm:find("You can craft now", 1, true) and calm:find("Notes to yourself", 1, true))
check("calm sees the far player", calm:find("Alex 30 m W", 1, true) ~= nil)
check("calm: a villager's gear and movement", calm:find("Willow 6 m S (holding Torch; wearing Grass Suit and Garland; walking E toward you, feeding the fire)", 1, true) ~= nil, calm)
check("calm: a player's gear", calm:find("Alex 30 m W (holding Spear; wearing Log Suit; standing)", 1, true) ~= nil, calm)
check("alert has no goals", not alert:find("Your goals", 1, true))
check("alert has no far player", not alert:find("Alex", 1, true))
check("alert keeps some resources", alert:find("Berry Bush", 1, true) ~= nil)
check("alert says its radius", alert:find("within 16 m", 1, true) ~= nil)
check("combat: the banner first", combat:sub(1, 9) == "IN DANGER", combat)
check("combat: threats", combat:find("Spider 5 m N, its health 80%, attacking you", 1, true) ~= nil, combat)
check("combat: no resources", not combat:find("Berry Bush", 1, true) and not combat:find("Around you", 1, true))
check("combat: no goals / places / time", not combat:find("goals", 1, true) and not combat:find("remember", 1, true)
    and not combat:find("Day 3", 1, true))
check("combat: only what helps in the pack", combat:find("Useful in your pack: Berries x4, Spear", 1, true) ~= nil
    and not combat:find("Log x12", 1, true), combat)
check("combat: the ally at hand, not the far player", combat:find("With you: Willow", 1, true) and not combat:find("Alex", 1, true))
check("combat: what the ally holds and does, not what she wears", combat:find("Willow 6 m S (holding Torch; walking E toward you, feeding the fire)", 1, true) ~= nil, combat)

-- movement over the last seconds
local function trail(pts) local t = {} for i, p in ipairs(pts) do t[i] = {x = p[1], z = p[2], act = p[3]} end return t end
check("standing", S.motion(trail({{0, 0}, {0.1, 0}, {0.1, 0.1}, {0, 0}, {0.2, 0}}), 20, 0) == "standing", S.motion(trail({{0, 0}, {0.1, 0}, {0.1, 0.1}, {0, 0}, {0.2, 0}}), 20, 0))
check("walking toward", S.motion(trail({{0, 0}, {2, 0}, {4, 0}, {6, 0}, {8, 0}}), 30, 0) == "walking E toward you", S.motion(trail({{0, 0}, {2, 0}, {4, 0}, {6, 0}, {8, 0}}), 30, 0))
check("running away", S.motion(trail({{0, 0}, {-6, 0}, {-12, 0}, {-18, 0}, {-24, 0}}), 30, 0) == "running W away from you")
check("running fast", S.motion(trail({{0, 0}, {0, 8}, {0, 16}, {0, 24}, {0, 32}}), 100, 16):find("running fast S", 1, true) == 1)
check("a turn", S.motion(trail({{0, 0}, {4, 0}, {8, 0}, {8, -4}, {8, -8}}), 0, 40):find("just turned from E", 1, true) ~= nil, S.motion(trail({{0, 0}, {4, 0}, {8, 0}, {8, -4}, {8, -8}}), 0, 40))
check("actions, the newest first", S.motion(trail({{0, 0, "chopping Evergreen"}, {0, 0, "chopping Evergreen"}, {0, 0}, {0, 0, "eating Berries"}}), 9, 9) == "standing, eating Berries, just chopping Evergreen", S.motion(trail({{0, 0, "chopping Evergreen"}, {0, 0, "chopping Evergreen"}, {0, 0}, {0, 0, "eating Berries"}}), 9, 9))
check("one sample: nothing yet", S.motion(trail({{0, 0}}), 1, 1) == nil)
check("combat: the way to light", combat:find("Nearest light: 22 m S", 1, true) ~= nil)
check("combat is the shortest", #combat < #alert and #alert < #calm, #combat .. " " .. #alert .. " " .. #calm)
check("under 2 KB", #calm < 2000)
local big = scene("calm")
for i = 1, 60 do big.things[#big.things + 1] = {name = "Thing number " .. i, n = 2, d = 10 + i, dir = "E", note = "on the ground"} end
check("a busy scene stays under 2 KB", #S.describe(big) < 2000)
check("a busy scene lists at most 12 things", not S.describe(big):find("Thing number 12", 1, true))
local dark = scene("alert"); dark.light = "dark"
check("the dark is said", S.describe(dark):find("IN THE DARK", 1, true) ~= nil)
local mad = scene("combat"); mad.sanity = 0.1
check("insanity is said, in a fight too", S.describe(mad):find("INSANE", 1, true) ~= nil)
check("sanity as a number when calm", calm:find("sanity 90%", 1, true) ~= nil)
local nolight = scene("calm"); nolight.lightPlan = "torch: you lack 2 cut grass; campfire: you lack 3 cut grass; fire pit: you lack 12 rocks"
check("what light still lacks is said", S.describe(nolight):find("Light for the night - you have NONE yet. torch: you lack 2 cut grass", 1, true) ~= nil)
local nolightc = scene("combat"); nolightc.lightPlan = "torch: you lack 2 cut grass"
check("not in a fight", not S.describe(nolightc):find("Light for the night", 1, true))
local lostcamp = scene("calm"); lostcamp.camp = nil; lostcamp.campUnknown = true
check("a camp it has not seen is not located", S.describe(lostcamp):find("you don't know where", 1, true) ~= nil
    and not S.describe(lostcamp):find("Camp:", 1, true))
local nocamp = scene("calm"); nocamp.camp = nil
check("no camp is said", S.describe(nocamp):find("No camp yet", 1, true) ~= nil)

-- recipes' names
check("recipe by name", R.find("fire pit")[2] == "firepit")
check("recipe by prefab", R.find("firepit")[1] == "fire pit")
check("recipe with an article", R.find("an axe")[2] == "axe")
check("recipe run together", R.find("Science Machine")[2] == "researchlab")
check("unknown recipe", R.find("spaceship") == nil)
check("science level", R.level({level = {SCIENCE = 1, MAGIC = 0}}) == 1 and R.level({level = {MAGIC = 2}}) == nil
    and R.level({level = {}}) == 0)

-- people
local ids = {}
for _, p in ipairs(People.list) do
    check("persona " .. p.id, #p.persona > 200 and #p.persona < 1500 and not ids[p.id])
    ids[p.id] = true
end

print(("%d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
