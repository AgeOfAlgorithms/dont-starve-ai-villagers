-- Offline checks of the pure parts (no game): focus, the state text narrowing with danger, directions, recipes' names.
--   cd aivillagers && luajit -joff tools/test_aivillagers.lua
package.path = "scripts/?.lua;" .. package.path
local C = require "aivillagers/config"
local S = require "aivillagers/sense"
local R = require "aivillagers/recipes"
local People = require "aivillagers/people"

local RULES_BYTES = #(io.open("scripts/aivillagers/mind.lua"):read("*a"):match("M%.RULES = %[%[(.-)%]%]"))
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
-- (the game's compass: up on the screen at the starting camera, heading 45, is north = (-x, -z); right is east = (-x, +z))
check("north is -x -z", S.dir(-7, -7) == "N")
check("east is -x +z", S.dir(-7, 7) == "E")
check("south is +x +z", S.dir(7, 7) == "S")
check("west is +x -z", S.dir(7, -7) == "W")
check("+x is south-west", S.dir(10, 0) == "SW")
check("here", S.dir(0.2, 0.1) == "here")
for _, d in ipairs({"N", "NE", "E", "SE", "S", "SW", "W", "NW"}) do
    local dx, dz = S.dirVec(d)
    check("dirVec round trip " .. d, S.dir(dx * 10, dz * 10) == d, S.dir(dx * 10, dz * 10))
end
check("dirVec words", S.dir(S.dirVec("north-east")) ~= nil and select(2, S.dirVec("north")) < 0 and S.dirVec("north") < 0 and S.dirVec("east") < 0 and select(2, S.dirVec("east")) > 0)
check("dirVec junk", S.dirVec("up") == nil)

-- the state text
local function scene(focus)
    return {
        focus = focus, name = "Woodie", day = 3, phase = "dusk", nextPhase = "night", phaseLeft = 40, season = "autumn",
        health = 0.62, hunger = 0.45, sanity = 0.9,
        heard = {{name = "Wolfgang", d = 62, dir = "NE", ago = 8}},
        stats = {health = {93, 150}, hunger = {67.5, 150}, sanity = {180, 200}},
        rates = {health = {-20, 0}, hunger = {-1.6, -1.6}, sanity = {0.5, nil}},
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
        pins = {{name = "home", note = "fire pit and chest", d = 3, dir = "N"}, {name = "danger", note = "spider nests, keep out", d = 62, dir = "SE"}},
        goals = {"keep the fire going", "make a spear"}, notes = {"Willow owes me logs"},
        events = {"day 3: you chopped 3 trees."}, craft = {"torch", "campfire"},
    }
end
local calm, alert, combat = S.describe(scene("calm")), S.describe(scene("alert")), S.describe(scene("combat"))
check("calm lists resources", calm:find("Berry Bush x3 8 m E", 1, true) ~= nil, calm)
check("calm has goals, notes, places, crafts", calm:find("Your goals", 1, true) and not calm:find("You remember", 1, true)
    and calm:find("You can craft now", 1, true) and calm:find("Your journal (1 entry): 1. Willow owes me logs.", 1, true))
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
check("calm shows its pins with their words", calm:find('"home" (here): fire pit and chest', 1, true) and calm:find('"danger" (60 m SE): spider nests, keep out', 1, true))
check("the numbers of its body", calm:find("health 62% (93 of 150)", 1, true) ~= nil, calm:sub(1, 300))
check("the pace of its body, and the change of pace", calm:find("Change in the last 10 seconds: health -20, hunger -1.6, sanity +0.5 - the pace changed: in the 10 seconds before it was health 0.", 1, true) ~= nil, calm:sub(1, 400))
check("a voice heard has its direction", calm:find("Heard: Wolfgang's voice came from 62 m NE, 8 s ago.", 1, true) ~= nil)
do
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1,
        people = {{name = "Willow", d = 6, dir = "E", kind = "villager", vitals = "health 90 of 150, hunger 40 of 150, sanity 120 of 120"}},
        threats = {{name = "Spider", d = 5, dir = "N", hp = 0.5, vitals = "health 50 of 100"}, {name = "Hound", d = 17, dir = "S", hp = 1}}})
    check("someone close: their numbers", st:find("Willow 6 m E (health 90 of 150, hunger 40 of 150, sanity 120 of 120", 1, true) ~= nil, st)
    check("a threat close: its numbers; far: a percentage", st:find("its health 50 of 100", 1, true) ~= nil and st:find("its health 100%", 1, true) ~= nil, st)
end
check("the book has a chapter on cooking", R.chapter("cooking"):find("IN A CROCK POT", 1, true) ~= nil and R.chapter("crock pot"):find("meatballs = any meat", 1, true) ~= nil
    and R.chapterNames():find("cooking", 1, true) ~= nil)
check("the best food by hunger, the best first", (R.best("hunger") or ""):find("^The best by hunger: 1%. [%a %(%)]+ 25; 2%. [%a %(%)]+ 25; 3%. [%a %(%)]+ 25; 4%. [%a %(%)]+ 18.8") ~= nil, R.best("hunger"))
check("an unknown stat names the stats", R.best("luck") == nil and select(2, R.best("luck")):find("damage", 1, true) ~= nil)
do
    local long = R.chapter("cooking")
    local p1, p2 = R.page(long, 1), R.page(long, 2)
    check("a long chapter comes in pages that fit a result", #long > 1000 and #p1 <= 1000 and #p2 <= 1000 and p1:find("page 1 of", 1, true) ~= nil
        and p2:find("page 2 of", 1, true) ~= nil and p1 ~= p2, #p1 .. " " .. #p2)
    check("a short text is not paged", R.page("short.", 1) == "short.")
end
do
    local notes = {}
    for i = 1, 30 do notes[i] = "day 2: entry number " .. i .. " is about something worth keeping for good, in some words" end
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, notes = notes})
    check("a long journal shows its newest entries and says how to read all", st:find("Your journal (30 entries, the newest", 1, true) ~= nil
        and st:find("30. day 2: entry number 30", 1, true) ~= nil and not st:find(" 1. day 2", 1, true), st:sub(-300))
end
do
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, wet = 80, isWet = true})
    local st2 = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, wet = 40, isWet = true})
    local st3 = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, wet = 0, isWet = false})
    check("the state tells how wet it is", st:find("wetness 80 of 100 (wet from 35) - soaked", 1, true) ~= nil
        and st2:find("wetness 40 of 100 (wet from 35) - wet", 1, true) ~= nil and st3:find("wetness 0 of 100 (wet from 35).", 1, true) ~= nil, st:sub(1, 200))
    local low = S.describe({focus = "calm", name = "W", health = 1, hunger = 0.15, sanity = 0.1, degrees = -4.6, freezeAt = 0, overheatAt = 70, temp = "freezing",
        stats = {health = {150, 150}, hunger = {22, 150}, sanity = {20, 200}}})
    check("a status comes as its value and its word", low:find("hunger 15% (22 of 150) - starving", 1, true) ~= nil
        and low:find("sanity 10% (20 of 200) - INSANE", 1, true) ~= nil
        and low:find("temperature -5 degrees (freezing below 0, overheating above 70) - freezing", 1, true) ~= nil, low:sub(1, 300))
end
do
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1,
        threats = {{name = "Spider", d = 9, dir = "E", vitals = "health 60 of 100"}},
        people = {{name = "Willow", d = 4, dir = "N", kind = "villager"}},
        things = {{name = "Berry Bush", n = 3, d = 6, dir = "W", note = "to pick"}, {name = "Flint", n = 1, d = 12, dir = "S", note = "on the ground"},
            {name = "Rabbit", n = 2, d = 7, dir = "S", note = "small animal", living = true}}})
    local w, b, sp, f = st:find("Willow 4 m N", 1, true), st:find("Berry Bush x3 6 m W (to pick)", 1, true),
        st:find("THREAT: Spider 9 m E, its health 60 of 100", 1, true), st:find("Flint 12 m S", 1, true)
    local rb, lv, tg = st:find("Rabbit x2 7 m S (small animal)", 1, true), st:find("Living around you, nearest first", 1, true),
        st:find("Things around you, nearest first", 1, true)
    check("the living in one list, the things in another, each nearest first", w and b and sp and f and rb and lv and tg
        and lv < w and w < rb and rb < sp and sp < tg and tg < b and b < f
        and not st:find("People:", 1, true) and not st:find("Threats:", 1, true), st)
    local crowd = {focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, things = {}}
    for i = 1, 30 do crowd.things[i] = {name = "Bee " .. i, n = 1, d = i, dir = "E", note = "animal", living = true} end
    local n = select(2, S.describe(crowd):gsub("Bee %d+ ", ""))
    check("the living: twenty at most", n <= 20 and n >= 10 and S.describe(crowd):find("nearest of 30", 1, true) ~= nil, n)
end
do
    -- (a Proximity Comms of agent API 7 with a Koetama that takes 8 KB states: the fifty fit)
    local was = rawget(_G, "ProxComms")
    ProxComms = {version = 7, statemax = function() return 8192 end}
    local many = {focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, things = {}}
    for i = 1, 60 do many.things[i] = {name = "Thing number " .. i, n = 2, d = i * 0.4, dir = "E", note = "on the ground"} end
    local st = S.describe(many)
    check("with an 8 KB state the fifty nearest things are listed", st:find("the 50 nearest of 60", 1, true) ~= nil
        and st:find("Thing number 50 ", 1, true) ~= nil and not st:find("Thing number 51 ", 1, true) and #st < 8192, #st)
    ProxComms = {version = 6, statemax = function() return 8192 end}
    check("an older Proximity Comms: 2 KB as before", #S.describe(many) < 2000)
    ProxComms = was
end
do
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, actions = {
        {what = "gathering grass", why = "Wendy asked for a fire before dusk", state = "going"},
        {what = "chopping trees", why = "the camp has no logs", state = "done: you chopped 2 trees"},
        {what = "exploring W, looking for flint", why = "no axe without flint", state = "it did not work: you went 301 m W: no flint seen on the way"}}})
    check("its last actions come with their why and how they went",
        st:find("Your last actions, newest first: 1. gathering grass - why: Wendy asked for a fire before dusk - still going; 2. chopping trees - why: the camp has no logs - done: you chopped 2 trees; 3. exploring W", 1, true) ~= nil, st)
    local Mem = require "aivillagers/memory"
    local who = {aiv = {mem = Mem.new()}}
    Mem.acted(who, "a", "x", true) Mem.acted(who, "b", "y", true) Mem.acted(who, "c", "", false) Mem.acted(who, "d", "z", true)
    local l = who.aiv.mem.actions
    check("three actions kept, the newest first; what was going when another began reads interrupted",
        #l == 3 and l[1].what == "d" and l[1].state == "going" and l[2].what == "c" and l[2].state == "done"
        and l[3].what == "b" and l[3].state:find("interrupted", 1, true) ~= nil, #l)
end
do
    local Mem = require "aivillagers/memory"
    local who = {aiv = {mem = Mem.new()}}
    Mem.setGoals(who, {{goal = "Build a fire pit", steps = {"twelve rocks", "two logs"}}, "Find grass", {goal = "Eat"}})
    local st = S.describe({focus = "calm", name = "W", health = 1, hunger = 1, sanity = 1, goals = who.aiv.mem.goals})
    Mem.setGoals(who, {{goal = "Trap rabbits", steps = {"✓ make a trap", "[x] find a hole", {step = "set it", done = true}, "empty it daily (done)", "cook the meat"}}})
    local tg = who.aiv.mem.goals[1]
    check("done steps keep a check mark", Mem.goalText(tg) == "Trap rabbits (steps: 1. ✓ make a trap; 2. ✓ find a hole; 3. ✓ set it; 4. ✓ empty it daily; 5. cook the meat)"
        and Mem.nextStep(tg) == "cook the meat", Mem.goalText(tg))
    check("goals carry their steps", st:find("Your goals: Build a fire pit (steps: 1. twelve rocks; 2. two logs); Find grass; Eat.", 1, true) ~= nil, st)
end
check("the book has a chapter on food", R.chapter("food"):find("Berries 9.4 / 0 / 0", 1, true) ~= nil and R.chapterNames():find("food", 1, true) ~= nil)
do  -- a state too long for a line loses whole parts, the least needed first - never its goals
    local long = {}
    for i = 1, 30 do long[i] = "day 3: something long happened here that takes a good many words to tell, number " .. i .. "." end
    local P2 = {focus = "calm", name = "Woodie", health = 1, hunger = 1, sanity = 1, things = {}, events = long,
        goals = {"keep the fire going"}, notes = {"Willow owes me logs"}, places = {{name = "Boulder", d = 80, dir = "NW"}}}
    local st = S.describe(P2)
    check("a long state fits", #st <= S.STATE_MAX, #st)
    check("a long state keeps its goals and drops the diary", st:find("Your goals", 1, true) ~= nil and not st:find("Lately", 1, true), st:sub(-200))
end
check("combat: no goals / places / time", not combat:find("goals", 1, true) and not combat:find("remember", 1, true)
    and not combat:find("Day 3", 1, true))
check("combat: only what helps in the pack", combat:find("Useful in your pack: Berries x4, Spear", 1, true) ~= nil
    and not combat:find("Log x12", 1, true), combat)
check("combat: the ally at hand, not the far player", combat:find("With you: Willow", 1, true) and not combat:find("Alex", 1, true))
check("combat: what the ally holds and does, not what she wears", combat:find("Willow 6 m S (holding Torch; walking E toward you, feeding the fire)", 1, true) ~= nil, combat)

-- movement over the last seconds
local function trail(pts) local t = {} for i, p in ipairs(pts) do t[i] = {x = p[1], z = p[2], act = p[3]} end return t end
check("standing", S.motion(trail({{0, 0}, {0.1, 0}, {0.1, 0.1}, {0, 0}, {0.2, 0}}), 20, 0) == "standing", S.motion(trail({{0, 0}, {0.1, 0}, {0.1, 0.1}, {0, 0}, {0.2, 0}}), 20, 0))
check("walking toward", S.motion(trail({{0, 0}, {2, 0}, {4, 0}, {6, 0}, {8, 0}}), 30, 0) == "walking SW toward you", S.motion(trail({{0, 0}, {2, 0}, {4, 0}, {6, 0}, {8, 0}}), 30, 0))
check("running away", S.motion(trail({{0, 0}, {-6, 0}, {-12, 0}, {-18, 0}, {-24, 0}}), 30, 0) == "running NE away from you")
check("running fast", S.motion(trail({{0, 0}, {0, 8}, {0, 16}, {0, 24}, {0, 32}}), 100, 16):find("running fast SE", 1, true) == 1)
check("a turn", S.motion(trail({{0, 0}, {4, 0}, {8, 0}, {8, -4}, {8, -8}}), 0, 40):find("just turned from SW", 1, true) ~= nil, S.motion(trail({{0, 0}, {4, 0}, {8, 0}, {8, -4}, {8, -8}}), 0, 40))
check("actions, the newest first", S.motion(trail({{0, 0, "chopping Evergreen"}, {0, 0, "chopping Evergreen"}, {0, 0}, {0, 0, "eating Berries"}}), 9, 9) == "standing, eating Berries, just chopping Evergreen", S.motion(trail({{0, 0, "chopping Evergreen"}, {0, 0, "chopping Evergreen"}, {0, 0}, {0, 0, "eating Berries"}}), 9, 9))
check("one sample: nothing yet", S.motion(trail({{0, 0}}), 1, 1) == nil)
check("combat: the way to light", combat:find("Nearest light: 22 m S", 1, true) ~= nil)
check("combat is the shortest", #combat < #alert and #alert < #calm, #combat .. " " .. #alert .. " " .. #calm)
check("under 2 KB", #calm < 2000)
local big = scene("calm")
for i = 1, 60 do big.things[#big.things + 1] = {name = "Thing number " .. i, n = 2, d = 3 + i * 0.4, dir = "E", note = "on the ground"} end
check("a busy scene stays under 2 KB", #S.describe(big) < 2000)
do
    local st = S.describe(big)
    -- (the scene's own things lie within 10 m or so; the sixty lie at 11 to 70 m: the radius is drawn in)
    local shown, all = st:match("Things around you, nearest first %(within 28 m; the (%d+) nearest of (%d+)%)")
    check("a busy scene lists the nearest and says how many of how many", tonumber(shown) ~= nil and tonumber(shown) <= 50 and tonumber(shown) >= 20
        and tonumber(all) > tonumber(shown) and st:find("Thing number 1 ", 1, true) ~= nil and not st:find("Thing number 60", 1, true),
        tostring(shown) .. " of " .. tostring(all))
    local a, b = st:find("Thing number 1 ", 1, true), st:find("Thing number 9 ", 1, true)
    check("nearest first", a ~= nil and b ~= nil and a < b)
    local few = S.describe(scene("calm"))
    check("a scene that fits is listed whole", few:find("Things around you, nearest first (within 28 m):", 1, true) ~= nil, few:match("Things around you[^:]*"))
end
local dark = scene("alert"); dark.light = "dark"
check("the dark is said", S.describe(dark):find("IN THE DARK", 1, true) ~= nil)
local mad = scene("combat"); mad.sanity = 0.1
check("insanity is said, in a fight too", S.describe(mad):find("INSANE", 1, true) ~= nil)
check("sanity as a number when calm", calm:find("sanity 90%", 1, true) ~= nil)
local timed = scene("calm"); timed.hour = 12; timed.hours = {day = 10, dusk = 3, night = 3}
check("the hour and the day's hours are said", S.describe(timed):find("hour 12 of 16 (dusk)", 1, true) ~= nil
    and S.describe(timed):find("day is hours 1 to 10, dusk is hours 11 to 13, night is hours 14 to 16", 1, true) ~= nil)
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
    -- (what goes before and after the rules in M.persona: the leaning, the others, the thrift, the book - under 1100)
    check("persona fits in 8 KB with the rules: " .. p.id, #p.persona + 1100 + RULES_BYTES <= 8000, #p.persona + 1100 + RULES_BYTES)
    ids[p.id] = true
end

-- the way on foot round water (S.flood): a channel 8 m wide along z, from z = -200 up to z = 30, land beyond its end
do
    local function water(x, z) return x > 6 and x < 14 and z < 30 end
    local keepWorld, keepTime = rawget(_G, "TheWorld"), rawget(_G, "GetTime")
    _G.GetTime = function() return 0 end
    _G.TheWorld = {
        Map = {
            GetTileCenterPoint = function(_, x, _, z) return math.floor(x / 4) * 4 + 2, 0, math.floor(z / 4) * 4 + 2 end,
            IsPassableAtPoint = function(_, x, _, z) return not water(x, z) end,
        },
        Pathfinder = {IsClear = function(_, ax, _, az, bx, _, bz)
            for k = 0, 40 do
                if water(ax + (bx - ax) * k / 40, az + (bz - az) * k / 40) then return false end
            end
            return true
        end},
    }
    local who = {aiv = {}, components = {}, Transform = {GetWorldPosition = function() return 2, 0, 2 end}}
    local d, straight = S.walkDist(who, 2, 22)
    check("on foot: nothing between is the straight line", straight and math.abs(d - 20) < 0.01, d)
    d, straight = S.walkDist(who, 22, 2)
    check("on foot: round the channel's end, not across it", not straight and d and d > 55 and d < 90, d)
    local r = S.route(who, 22, 2)
    local dry = r ~= nil
    for _, p in ipairs(r and r.pts or {}) do if water(p.x, p.z) then dry = false end end
    check("the way keeps to land and ends at the thing", dry and r.pts[#r.pts].x == 22 and r.pts[#r.pts].z == 2)
    -- the coast as markers: the channel's near bank is the line x = 2..6 (tiles at x = 2), water to its +x side
    local marks = S.coast(who)
    local txt = S.coastText(marks)
    check("coast: markers, the near bank 4 m off", marks and #marks >= 3 and #marks <= 8 and txt:find("4 m " .. S.dir(10, 0), 1, true) ~= nil, txt)
    check("coast: each bank with the side its water is on", txt:find("the water is on the " .. S.dir(10, 0) .. " side of these", 1, true) ~= nil
        and txt:find("the water is on the " .. S.dir(-10, 0) .. " side of these", 1, true) ~= nil, txt)
    check("coast: none far from water", S.coastText(nil) == nil)
    -- the walk itself (T.roundWater), a step at a time as the brain makes it: from one bank to the other it keeps to
    -- land and ends on the other bank with nothing but land between it and the thing - also on a coast where the game calls no line of more than 5 m "clear" (a jagged shore:
    -- every line clips a corner), which once sent it straight at the water
    local okT, T = pcall(require, "aivillagers/tasks")
    check("the tasks load without the game", okT, T)
    if okT then
        local keepV = rawget(_G, "Vector3")
        _G.Vector3 = function(x, y, z) return {x = x, y = y, z = z} end
        local clear0 = TheWorld.Pathfinder.IsClear
        for _, jagged in ipairs({false, true}) do
            TheWorld.Pathfinder.IsClear = function(self, ax, _, az, bx, _, bz)
                if jagged and (ax - bx) ^ 2 + (az - bz) ^ 2 > 25 then return false end
                return clear0(self, ax, 0, az, bx, 0, bz)
            end
            local pos, dest = {x = 2, z = 2}, nil
            local walker = {aiv = {}, components = {locomotor = {GoToPoint = function(_, p) dest = p end}},
                sg = {HasStateTag = function() return false end}, Transform = {GetWorldPosition = function() return pos.x, 0, pos.z end}}
            local task, wet, steps, res, walked = {skip = {}}, false, 0, nil, 0
            repeat
                steps = steps + 1
                res = T.roundWater(walker, task, 22, 2)
                if res == true and dest then
                    local dx, dz = dest.x - pos.x, dest.z - pos.z
                    local d = math.sqrt(dx * dx + dz * dz)
                    local step = math.min(1.5, d)
                    if d > 0 then pos.x, pos.z = pos.x + dx / d * step, pos.z + dz / d * step end
                    walked = walked + step
                    -- (wet: on a tile whose middle is water. The fixture's banks run through the middles of
                    --  the tiles at x = 6 and 14 and z = 30, which the flood - rightly, by their middles - calls land)
                    if pos.x > 8 and pos.x < 12 and pos.z < 28 then wet = true end
                end
            until res ~= true or steps > 400
            local left = math.sqrt((pos.x - 22) ^ 2 + (pos.z - 2) ^ 2)
            check("the walk round the channel arrives over land" .. (jagged and " (a jagged coast)" or ""),
                res == false and pos.x > 13.9 and S.clearLine(walker, pos.x, pos.z, 22, 2) and not wet and walked < 120,
                ("answer %s, %.1f m left, at %.1f %.1f, wet %s, walked %.0f m in %d steps"):format(tostring(res), left, pos.x, pos.z, tostring(wet), walked, steps))
        end
        TheWorld.Pathfinder.IsClear = clear0
        _G.Vector3 = keepV
    end
    -- (an island: water all round it)
    local sea = water
    water = function(x, z) return sea(x, z) or (math.abs(x - 60) < 12 and math.abs(z - 60) < 12 and not (math.abs(x - 60) < 4 and math.abs(z - 60) < 4)) end
    who.aiv.flood = nil
    check("on foot: no way to an island", S.walkDist(who, 60, 60) == nil and S.wayTo(who, 60, 60) == false)
    _G.TheWorld, _G.GetTime = keepWorld, keepTime
end

print(("%d checks, %d failed"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
