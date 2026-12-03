-- AI Villagers: THE MIND. Each villager is a Proximity Comms agent (GLOBAL.ProxComms), played by the language model
-- of an admin's Koetama. This file: who they are for the model (persona, functions), what they are told (events,
-- their own time), what their calls do, and the village's clock (M.tick: focus, needs, who decides next).
--
-- THE LOOP: a villager with nothing to do (or whose task ended, or who is in trouble) gets one event line - "[Your own
-- time] ... what do you do next?" - with its state (aivillagers/sense.lua); it answers with a function call, which
-- starts a task the game carries out for minutes (aivillagers/tasks.lua). Requests are paced for the whole village
-- (config.PACE); urgent ones (danger, starving, the dark) go at once, at most every COMBAT_THINK s each.
-- FOCUS (the user, 2026-11-16): in danger the state narrows to the danger (sense.lua), the question is "fight, flee
-- or heal", and calls that are not about the danger are refused until it is over.
-- WITHOUT THE AI they stand still, needs paused, the reason over their heads (as the Teardown villagers: the user,
-- 2026-11-15, "freeze in place", "say on their head that koetama is not detected" / "budget ran out").
local C = require "aivillagers/config"
local S = require "aivillagers/sense"
local T = require "aivillagers/tasks"
local R = require "aivillagers/recipes"
local Memory = require "aivillagers/memory"
local Village = require "aivillagers/village"

local M = {}
M.DECIDE = 6            -- s its AI has to answer a danger before it acts on its own
M.AUTO_FOR = 20
M.FLEE_FOR = 14
M.PENDING = 25          -- s a question waits for its answer before the next may go
M.budgetUntil = 0
M.thinks = {}           -- times of the village's paced decisions (the last minute)
M.requests = 0
M.tokens = {input = 0, output = 0, cached = 0, replies = 0}    -- (Proximity Comms API 5: what the model's requests used)
local function count(tk)
    if type(tk) ~= "table" then return end
    M.tokens.input = M.tokens.input + (tonumber(tk.input) or 0)
    M.tokens.output = M.tokens.output + (tonumber(tk.output) or 0)
    M.tokens.cached = M.tokens.cached + (tonumber(tk.cached) or 0)
    M.tokens.replies = M.tokens.replies + 1
end

local function now() return GetTime() end

function M.api()
    local p = rawget(_G, "ProxComms")
    if type(p) == "table" and type(p.agent) == "function" then return p end
end

-- why the villagers can't think now: nil (they can), "absent" (no Proximity Comms / no admin's Koetama with a model),
-- "budget" (the model's month is spent)
function M.problem()
    local P = M.api()
    if not P then return "absent" end
    local s = P.status and P.status() or "off"
    if s == "budget" or now() < M.budgetUntil then return "budget" end
    if s == "ready" or s == "busy" or s == "error" then return nil end
    return "absent"
end

function M.scoring()
    local P = M.api()
    return P ~= nil and (tonumber(P.version) or 1) >= 2 and type(P.scores) == "function" and P.scores() == true
end

-- ---------------------------------------------------------------------------------------------------- the persona

M.RULES = [[You live in the Constant: a wilderness that wants you dead. A few other survivors live here with you, and sometimes players pass through. You decide what to do, by your nature.

Staying alive:
- FOOD. Plan ahead: have food for at least 2 days at all times ('Food' says how many days your pack holds). Early, as a high priority, establish a source of food that keeps coming back; which kind is yours to choose (the ways: the book's 'trapping', 'farming', 'cooking'). Meat feeds best; animals fight back: weapons and armours first ('fighting').
- Night: in full darkness, away from any light, Charlie attacks: the first blow 5 to 10 seconds after the dark closes in, then one every 5 to 11 seconds. Each takes 100 health and some sanity. Any light stops her: a burning fire near you, or a lit torch in your hand.
- Day and dusk are not dark: Charlie attacks only at night. CONSERVE: fuel burnt by day or at dusk is wasted unless you are cooking or cold: keep it for night. Fires and torches show the seconds they burn.
- A fire is out at 0% fuel and holds no more than 100%. A campfire that burns out is gone; a fire pit can be fed again (fuel_fire: logs, twigs, cut grass). The camp is where the first fire place was built; structures are built there.
- Time: a whole day is 8 minutes: 16 hours of 30 seconds, split into day, dusk, night.
- Sanity: dusk and night, darkness most of all, monsters near, being wet, raw or monster meat wear your mind down; by day it holds. Picking flowers, a garland on your head, some cooked dishes and rest by a fire mend it. Under 15%, shadow creatures hunt you.
- Tools: an axe chops trees, a pickaxe mines rocks, a shovel digs plants up whole. Where each raw thing comes from: chapter 'raw materials'.
- Cold: when freezing, stand by a fire.
- Monsters (spiders, hounds and worse): fight together, armed and armoured, or run to the others. Hurt badly, run and eat.
- HOARD. What you carry and what lies in the camp's chest keeps you alive later, and lets you give to a villager who lacks it. Want a lot of everything useful: when you gather, take far more than the job in hand needs (full stacks), and pick up gold, food and anything rare when you pass it. Hold back only for a reason: your pack is full (store it in the chest and go on), others need a share, something more urgent presses.

How you act:
- You act ONLY through your functions. One call starts a task that you carry out by yourself for a minute or more; then you are asked what next. ONE task call per turn. First check 'Things around you', your pack and 'You can craft now': don't gather what isn't listed near you or craft what you lack the parts for.
- Words alone do nothing: never say you did or will do something without calling its function. When a function fails, believe its reason. When it fails for lack of something, consider making it a goal with what it lacks as its steps (set_goals).
- In danger, deal with the danger first: attack, kite, flee, or eat to heal.

Living together:
- SURVIVE TOGETHER. Alone you die; the village lives. Build ONE camp early and make it home: work within reach of it and each other, be back before dusk, share one fire at night. Agree aloud who does what (wood, food, tools, fire, guard) and say where you go. Someone hungry, hurt, cold or losing their mind is everyone's problem.
- PREPARE before trouble comes. With today's needs met, build up for tomorrow: a fire pit with fuel beside it for several nights, cooked food in the chest, a spare torch each, spare tools, warm clothes and food well before winter.
- TALK. You are people, not tools: when others are near (listed under 'Living around you'), talk with them. Say what you found, what you are about to do, what worries you; ask what they need and what they have seen; tell how your day went, complain, joke, argue, comfort. By the fire in the evening, hold a meeting: who has what, what went wrong today, what tomorrow needs, who does it. Answer when you are spoken to.
- Who hears you: a line with a NAME in it ("Willow, ...") reaches that one at once; with "everyone" or "anyone" in it, or shouted with no name, all who hear it. Any other line the others only overhear, later. Someone far off: talk_to walks you to them, or shout. One or two short lines at a time; don't repeat what was just said. You can talk and work in the same turn: words, and a call.
- Alone, with nobody in earshot, say nothing: your reply is EMPTY but for the call - never "no words", "...", or a stage direction.
- Ask for what you lack, offer what you have too much of. When you agree to do something for someone, DO it in the same reply. You may also say no.
- The camp's chest is everyone's: store what the village needs, take what you need.
- You only know where someone is while you see them - otherwise where you last saw or heard them.
- SIGNS EARLY. Nobody knows what you learned unless you tell them or it is written. Once there is a Science Machine, make boards and put up signs (sign, directional sign: 1 board each) before much else: one at the camp as the village's board, others where you explore - the way to the camp, where grass, rocks or food are, what is dangerous. write_sign, add_to_sign, erase_sign; points_to adds the way and distance to a place. Signs you see are under 'Things around you'. For yourself: your journal (journal) - what is written there you never forget.
- PIN THE PLACES that matter (pin_place), in your own words: the camp, a rich patch of saplings or berries, rocks to mine, a herd, a spider den to keep away from. A pin is how you find a place again, with what you knew about it.
- ADVANCE. Beyond staying alive, a lasting goal of the village: better tools and buildings, for a more comfortable life and faster work. A Science Machine first, then an Alchemy Engine, and what each lets you make (the book's chapter 'science' shows the way up).
- Squares (⬚) in what someone said are words you were too far away to hear: you caught only part of it. Go closer, or ask them to say it again.
- Lines in [brackets] are things that happen, not speech. Distances are metres; directions N, NE, E, SE, S, SW, W, NW.
- Never start a line with your own name or a label. Never break character or mention being an AI or a game.]]

M.PERSONA_MAX = 8000
-- (the user, 2026-11-19: "8kb is still too small for rules. maybe it should be 32kb" - asked of Koetama and Proximity
--  Comms; from its API 8 Proximity Comms says what the brain's Koetama takes: ProxComms.personamax())
function M.personaMax()
    local P = M.api()
    local n = P and (tonumber(P.version) or 1) >= 8 and type(P.personamax) == "function" and tonumber(P.personamax()) or nil
    return n and n >= 8192 and (n - 192) or M.PERSONA_MAX
end
function M.provider(inst)
    if inst.aiv.person.provider then return true end
    local list = Village.list()
    for _, o in ipairs(list) do if o.aiv.person.provider then return false end end
    return list[1] == inst
end
function M.persona(inst)
    local v = inst.aiv
    local p = v.person
    local others = {}
    for _, o in ipairs(Village.list()) do
        if o ~= inst then
            local tie = p.ties and p.ties[o.aiv.person.id]
            others[#others + 1] = ("%s (%s)%s"):format(o.aiv.name, o.aiv.person.role, tie and (" - " .. tie) or "")
        end
    end
    local parts = {
        p.persona,
        ("Your leaning in the village: %s. %s"):format(p.role,
            p.brave >= 0.8 and "You are fearless in a fight." or p.brave >= 0.5 and "You fight when it makes sense."
            or "You are no fighter: you would rather run than be hit."),
        #others > 0 and ("The other villagers: " .. table.concat(others, "; ") .. ".") or "",
        (p.thrift >= 0.75 and "You are thrifty to the bone: waste offends you. You eat only when hungry, burn no more fuel than the night needs, keep a reserve of food, fuel and tools for bad days and winter, mend or replace a tool before it breaks, put surplus in the chest - and you tell wasteful people off."
            or p.thrift >= 0.5 and "You are careful with what you have: you don't eat when you aren't hungry or burn fuel for nothing, and you like some food and wood put by for the night."
            or p.thrift >= 0.35 and "You live for today: you'll save something if reminded, but stores and rationing are not what you think about."
            or "You are wasteful by nature: you use what there is while there is some - too much on the fire, too much in your belly - and others have to rein you in."),
        p.meat and "You eat only meat: nothing else counts as food for you." or "",
        -- (the user, 2026-11-20: "at least one of the characters, if not all, should be willing to establish it [a
        --  sustainable food harvesting practice] as a high priority": those whose nature it is, and where the village
        --  has none of them, the first of the village)
        M.provider(inst) and "The village's food is yours to see to: a source of food that keeps coming back, of whatever kind suits you, you establish before anything else and tend daily." or "",
        M.RULES,
        "You carry a book of recipes (read_book). Its chapters: " .. R.chapterNames() .. ".",
    }
    local s = table.concat(parts, "\n\n")
    -- (Proximity Comms and Koetama take 8 KB of persona. Cut silently, the END of the rules was lost - how to talk,
    --  the signs, the book: found 2026-11-17. tools/test_aivillagers.lua checks every villager's fits)
    local max = M.personaMax()
    if #s > max then
        print(("[AI Villagers] %s's persona is %d bytes, %d too many: its end is cut"):format(v.name, #s, #s - max))
        s = s:sub(1, max)
    end
    return s
end

-- ---------------------------------------------------------------------------------------------------- functions

local function fn(name, desc, props, req)
    return {name = name, description = desc, parameters = {type = "object", properties = props or {}, required = req}}
end
local str = function(d) return {type = "string", description = d} end
local int = function(d) return {type = "integer", description = d} end

-- (the first 16 are what an older Koetama takes: the ones survival needs)
M.FUNCTIONS = {
    fn("gather", "Pick or pick up things near you until you have the amount - only what is listed under 'Things around you' now (else go where it is first). What is in the water can't be reached.",
        {what = str("what to gather, as it is called around you; \"everything\": all that lies or grows within reach, until your pack is full"),
            amount = int("how many (default 10, up to 40)"), within = int("for everything: how many metres around you (default 10, up to 25)")}, {"what"}),
    fn("chop", "Chop trees with your axe and pick up the logs.", {trees = int("how many trees (default 2)"),
        what = str("optional: which kind, by its name around you or by what it gives (charcoal); empty: the nearest")}),
    fn("mine", "Mine rocks with your pickaxe and pick up what falls out.", {rocks = int("how many rocks (default 1)"),
        what = str("optional: which kind, by its name around you or by what it gives (gold, flint); empty: the nearest")}),
    fn("craft", "Make something from what is in your pack. The book (read_book) lists what you can make, what each takes and what it needs near. Structures are built at the camp.",
        {item = str("what to make"), amount = int("how many (default 1)")}, {"item"}),
    fn("eat", "Eat food from your pack, or food lying near you, until you are fed. Some things are food only once cooked, and most give more cooked (your pack says what): with a fire near, cook first.", {food = str("what to eat; empty: your best food")}),
    fn("cook", "Cook food from your pack: on a burning fire near you (at once), in a crock pot (four ingredients become one dish), or on a drying rack (meat becomes jerky in a day or two). The book's chapter 'cooking' tells what each gives.",
        {food = str("what to cook or dry; empty: anything raw"), amount = int("how many (default all)"),
            using = str("fire (default), crock pot, or drying rack"),
            ingredients = {type = "array", items = {type = "string"}, description = "for the crock pot: exactly four things from your pack (one may be named more than once)"}}),
    fn("fuel_fire", "Feed the nearest fire place with fuel from your pack (logs, twigs, cut grass)."),
    fn("attack", "Fight something near you until it is dead or you choose otherwise.",
        {target = str("what to attack, as it is called under 'Living around you'; \"it\": the nearest threat")}, {"target"}),
    fn("kite", "Fight by hit and run: strike, step out of its reach as it is about to strike, go in again. Fewer blows taken than with attack; the fight takes longer.",
        {target = str("what to kite, as it is called under 'Living around you'; \"it\": the nearest threat")}, {"target"}),
    fn("flee", "Get away from something. A threat: you run until it has lost you. Anything else you see - a fire, something burning, a person, a thing - you step back from it to the distance you give.",
        {from = str("what to get away from, by its name; empty: the nearest threat"),
         distance = {type = "number", description = "for what is not a threat: how many m from it you want to be (2 to 40; 8 when left out)"}}),
    fn("equip", "Take something from your pack in hand or put it on: a tool, a weapon, a torch, armour, a hat.",
        {item = str("what to equip")}, {"item"}),
    fn("go_to", "Walk somewhere: \"camp\", \"fire\" (the nearest burning fire), \"portal\", a person's name, a place you pinned (by the name you gave it), or a thing you see (by its name: the nearest).",
        {place = str("where to go")}, {"place"}),
    fn("explore", "Walk a good way (60 m) in a direction to see what is there. With look_for you keep walking that way (up to 300 m) until you see one of the things you named, or the way ends, or you are stuck. You are told what you found and how far you went, what else you passed on the way, where the camp lies from there and which ways are open. Nothing is remembered for you: pin what is worth coming back to.",
        {direction = str("N, NE, E, SE, S, SW, W or NW; empty with look_for: a way you have not tried yet"),
            look_for = {type = "array", items = {type = "string"}, description = "optional: the things you are looking for (grass, flint, boulder, berry bush ...): you stop at the first one you see"}}),
    fn("give", "Walk to someone and give them things from your pack.",
        {to = str("their name"), item = str("what to give"), amount = int("how many (default 1)")}, {"to", "item"}),
    fn("follow", "Keep up with someone or something that moves (a villager, a player, a creature) wherever it goes, until you stop or start a task. go_to only walks to where it is now.",
        {who = str("a person's name, or a creature as it is called around you")}, {"who"}),
    fn("stop", "Stop what you are doing: the task, following, fighting, fleeing."),
    fn("rest", "Sit by the fire and rest until morning (or 2 minutes by day): in light it gives health +20 and sanity +30 a minute. Hunger goes on; starving wakes you."),
    fn("store", "Put things from your pack into the camp's chest.",
        {item = str("what to store"), amount = int("how many (default all)")}, {"item"}),
    fn("take", "Take things out of a chest near you.",
        {item = str("what to take"), amount = int("how many (default 1)")}, {"item"}),
    fn("drop", "Drop things from your pack on the ground.",
        {item = str("what to drop"), amount = int("how many (default all)")}, {"item"}),
    fn("set_goals", "Replace your own list of goals (up to 5): what you mean to get done. A goal may carry its steps (up to 5 subgoals each): the smaller things that get it done, in order. Go through them methodically, one step at a time: each time a step is done, check it off by setting the goals again with ✓ before that step. Done steps stay on the list with their mark, so you know what is finished; a goal whose steps are all done is left out.",
        {goals = {type = "array", description = "your goals, most pressing first",
            items = {type = "object", properties = {goal = str("the goal, one short line"),
                steps = {type = "array", items = {type = "string"}, description = "optional: its subgoals, in order; one that is done starts with ✓"}}, required = {"goal"}}}}, {"goals"}),
    fn("pin_place", "Pin the spot where you stand on your own map, with a name and your words about it (home; danger: spider nests, keep out; beefalo herd). You see your pins with distance and direction from then on; go_to takes a pin's name; the same name replaces the old pin. Pins are private: nobody else sees yours and you see nobody else's - a place another should know has to be said to them.",
        {name = str("a short name for the place"), note = str("what to remember about it")}, {"name"}),
    fn("unpin_place", "Remove one of your pins.", {name = str("the pin's name")}, {"name"}),
    fn("journal", "Your own journal: what is written in it you never forget, until you erase it (it holds 40 entries). write adds an entry; erase removes one; with neither, you read all of it.",
        {write = str("a new entry"), erase = str("the number of the entry to erase"), page = int("when reading a long journal: which page")}),
    fn("read_book", "Look something up in your book of recipes; takes no time. One of: a chapter (what each thing is made of and needs near); ingredient (everything made with it); best (the ten best by a stat, best first).",
        {chapter = str("a chapter's name (raw materials: where flint, gold, charcoal, meat ... come from), or a thing you want to make"), ingredient = str("a thing: what can be made with it?"),
            best = str("a stat: damage, armour, uses, warmth, hunger, health or sanity"), page = int("for a long answer: which page (default 1)")}),
    fn("talk_to", "Go to someone (a villager or a player) and say something to them.",
        {who = str("their name"), about = str("what you want to say or ask, in a few words")}, {"who", "about"}),
    fn("shout", "Shout a short line that everyone far around hears: a call for help, a warning, calling the others together.",
        {message = str("what to shout")}, {"message"}),
    fn("write_sign", "Write a message on the nearest sign you can see (replacing what was there), for whoever comes by later. With points_to the sign also says which way and how far that place is from the sign (and a directional sign is turned to point there).",
        {text = str("the message, short"), points_to = str("optional: camp, fire, portal, a pin's name, a person's name, or a direction (N, NE, E, SE, S, SW, W, NW)")}, {"text"}),
    fn("add_to_sign", "Add a line to the nearest sign you can see, under what is already written.",
        {text = str("the line to add, short")}, {"text"}),
    fn("erase_sign", "Wipe the nearest sign you can see clean."),
    fn("set_trap", "Set a trap from your pack (craft one: trap, 2 twigs + 6 cut grass, no machine needed) right on top of the nearest rabbit hole you see: the best place, the rabbit living there steps into it (the book's chapter 'trapping'). With no trap in your pack, it moves a trap set in the open onto a free hole. A small animal that walks into it is caught. Take the catch later with gather trap: a caught rabbit becomes a morsel of meat in your pack, and the trap is set again (a trap lasts 8 catches).",
        {at = str("hole (default: the nearest rabbit hole in sight with no trap on it) or here (where you stand, in the open: it catches only what happens to walk into it)"), bait = str("optional: food from your pack to lure with (carrot, berries)")}),
    fn("wait", "Stay where you are and do nothing for a while.", {seconds = int("how long (default 30)")}),
}

-- BEYOND 32 FUNCTIONS (the user, 2026-11-19: "ok time to increase the functions to 64 then" - asked of Koetama and
-- Proximity Comms): what a villager has only when the brain's Koetama takes that many (ProxComms.agentfunctions()).
-- step_back is flee's "anything else you see" as a function of its own; flee is then for threats alone.
M.MORE_FUNCTIONS = {
    fn("dig", "Dig a berry bush, a grass tuft or a sapling you see out of the ground whole, with a shovel (craft: at a Science Machine), and take it in your pack - to plant it again where you want it (plant). What was on it falls out and is picked up too.",
        {what = str("what to dig up, as it is called around you (Berry Bush, Grass Tuft, Sapling)"), amount = int("how many (default 1, up to 10)")}, {"what"}),
    fn("plant", "Plant things from your pack in the ground: a berry bush, grass tuft or sapling that was dug up, a pine cone, a birchnut. At the camp's edge, 7 m or more from any fire place, side by side (with no camp, or at = here: around where you stand). A berry bush or grass tuft that was moved bears nothing until it is fertilized once (fertilize); a sapling needs nothing.",
        {item = str("what to plant; empty: whatever you carry that can be planted"), amount = int("how many (default all)"), at = str("camp (default) or here")}),
    fn("fertilize", "Put fertilizer from your pack - manure, or rot (food gone bad) - on the barren or withered plants near you, one each, the nearest first.",
        {what = str("optional: which plants, by name; empty: any that need it")}),
    fn("step_back", "Step back from something you see - a fire, something burning, a person, an animal, a thing - to the distance you give, straight away from it (to one side when that way is water).",
        {from = str("what to step back from, by its name"),
         distance = {type = "number", description = "how many m from it you want to be (2 to 40; 8 when left out)"}}, {"from"}),
}
local FLEE_ONLY = fn("flee", "Run away from danger: you run until it has lost you.", {from = str("what to run from; empty: the nearest threat")})
function M.functions()
    local P = M.api()
    local n = P and type(P.agentfunctions) == "function" and tonumber(P.agentfunctions()) or 0
    if n < #M.FUNCTIONS + #M.MORE_FUNCTIONS then return M.FUNCTIONS end
    local t = {}
    for _, f in ipairs(M.FUNCTIONS) do t[#t + 1] = f.name == "flee" and FLEE_ONLY or f end
    for _, f in ipairs(M.MORE_FUNCTIONS) do t[#t + 1] = f end
    return t
end

-- what may be called while in combat focus: the danger first
-- every action takes a WHY (one short sentence, its own): kept with the action, shown back with its last actions.
-- Not the calls that take no time and are no action: its goals, pins, journal, book
local NO_WHY = {set_goals = true, pin_place = true, unpin_place = true, journal = true, read_book = true}
local allFns = {FLEE_ONLY}
for _, f in ipairs(M.FUNCTIONS) do allFns[#allFns + 1] = f end
for _, f in ipairs(M.MORE_FUNCTIONS) do allFns[#allFns + 1] = f end
for _, f in ipairs(allFns) do
    if not NO_WHY[f.name] then
        f.parameters.properties.why = str("why you do this now: one short sentence")
        f.parameters.required = f.parameters.required or {}
        table.insert(f.parameters.required, "why")
    end
end

-- (in the dark these wait: all that is not light, a fight, a flight or a word)
local DARK_REFUSED = {gather = true, chop = true, mine = true, cook = true, rest = true, store = true, take = true, wait = true,
    explore = true, give = true, set_trap = true, write_sign = true, add_to_sign = true, erase_sign = true, fuel_fire = false,
    dig = true, plant = true, fertilize = true}
local IN_DANGER = {attack = true, kite = true, flee = true, step_back = true, eat = true, equip = true, go_to = true, stop = true, follow = true,
    fuel_fire = true, remember = true, journal = true, pin_place = true, set_goals = true, give = true, drop = true, shout = true}

local CALLS = {}
M.CALLS = CALLS
-- the calls that start a task (one a turn); the others (set_goals, remember, equip, shout, drop, stop...) are free
local TASK_CALLS = {gather = true, chop = true, mine = true, craft = true, eat = true, cook = true, fuel_fire = true,
    go_to = true, step_back = true, explore = true, give = true, rest = true, store = true, take = true, talk_to = true, wait = true,
    write_sign = true, add_to_sign = true, erase_sign = true, set_trap = true, dig = true, plant = true, fertilize = true}

local function amount(a, default, max)
    local n = math.floor(tonumber(a) or default)
    return math.max(1, math.min(max or 40, n))
end

-- a task begins: its first step is taken at once, so a task that can't even start (nothing of that near, no tool,
-- nothing to cook) is an error now, not a "done: it did not work" a request later. And a task is the END of a turn
-- (seen with the real model, 2026-11-16: told only "ok", it called gather, craft, explore, gather... every two
-- seconds in one turn, each a request and each undoing the last)
local function begin(inst, task)
    local v = inst.aiv
    local old = v.task
    T.start(inst, task)
    local n = #v.news
    pcall(T.step, inst)
    if not v.task then
        local why = v.news[#v.news]
        if #v.news > n then table.remove(v.news) end
        v.due = false
        if v.lastFailed then
            -- (a call that can't even start does not cost it what it was doing - seen in game: a failed write_sign
            --  cancelled the sign being built)
            if old then
                old.walk, old.actT = nil, nil
                v.task = old
            end
            return "error: " .. tostring(why):gsub("^It did not work: ", "")
        end
        return "ok: " .. tostring(why):gsub("^Done: ", "") .. " That is your turn: no more calls (an empty reply is right)."
    end
    v.turnTask = v.turnKey
    -- (a task under way ends the turn - M.onCall's second result: no follow-up request. In calm it may first name
    --  the ONE task to come after it: that is queued and starts by itself when this one is done)
    v.final = true
    return "ok: you set about " .. task.label .. ". It takes a while and you carry on by yourself. That is your turn: no more calls, and no words unless you are answering someone (an empty reply is right) - you will be asked again when it is done or something happens."
end

local function calm(inst)
    local v = inst.aiv
    v.flee, v.chase, v.kite = nil, nil, nil
    inst.components.combat:DropTarget()
    inst.components.follower:SetLeader(nil)
end

-- A PERSON BY NAME, as far as this villager knows where they are: who (the entity), seen (true: within its sensed
-- range now), last ({x, z, min}: where it last saw or heard them). Nobody of that name: nil
local function locate(inst, name)
    local who = Village.who(name)
    if not who or who == inst then return nil end
    local seen = inst:IsNear(who, C.FOCUS[inst.aiv.focus or "calm"].players)
    return who, seen, (not seen) and Memory.lastSeen(inst, S.nameOf(who)) or nil
end
local function lost(name)
    return ("error: you don't know where %s is: you have not seen them. Shout for them, or look for them (explore)"):format(name)
end
local function ago(last) return last.min <= 0 and "a moment ago" or (last.min .. " min ago") end

function CALLS.gather(inst, a)
    local term = T.norm(a.what)
    if term == "" then return "error: say what to gather" end
    calm(inst)
    -- ("everything", and what a model makes of it: "every", "everything nearby", "all of it" - live run 9: "there is
    --  no every within 40 m")
    if term == "everything" or term == "all" or term == "anything" or term == "every thing" or term == "every"
        or term:sub(1, 10) == "everything" or term:sub(1, 4) == "all " or term:sub(1, 6) == "every " then
        local x, _, z = inst.Transform:GetWorldPosition()
        local r = amount(a.within, 10, 25)
        return begin(inst, {kind = "gather", term = "everything", all = true, at = {x = x, z = z}, radius = math.max(3, r), want = 1000,
            max = 240, label = "picking up everything within " .. math.max(3, r) .. " m"})
    end
    return begin(inst, {kind = "gather", term = term, want = amount(a.amount, 10), label = "gathering " .. term})
end

-- which kind to chop or mine: nil for none said, or for the word that means them all
local function workTerm(what, all)
    local term = T.norm(what)
    if T.ANY[term] or term == all or term == all .. "s" or term == "nearest" or term == "nearest " .. all then return nil end
    return term
end

-- (names a model gave for a function that is there under another: "goto", twice in five runs)
local CALL_ALIAS = {goto = "go_to", ["go to"] = "go_to", goTo = "go_to", move_to = "go_to", walk_to = "go_to", stepback = "step_back", fuelfire = "fuel_fire"}

function CALLS.chop(inst, a)
    if not T.tool(inst, ACTIONS.CHOP) then return "error: you have no axe. Craft one first: 1 twigs + 1 flint" end
    calm(inst)
    return begin(inst, {kind = "chop", want = amount(a.trees, 2, 12), term = workTerm(a.what, "tree"), label = "chopping trees"})
end

function CALLS.mine(inst, a)
    if not T.tool(inst, ACTIONS.MINE) then return "error: you have no pickaxe. Craft one first: 2 twigs + 2 flint" end
    calm(inst)
    return begin(inst, {kind = "mine", want = amount(a.rocks, 1, 8), term = workTerm(a.what, "rock"), label = "mining rocks"})
end

-- WHERE WHAT IT LACKS IS (the runs of 2026-11-20: "craft pickaxe -> you lack 2 flint" and "craft torch -> you lack 2
-- cut grass" up to eleven times a run, each a turn spent; no run got past flint to a Science Machine). For each thing
-- short: the nearest of it in sight - lying there, growing, or in a rock or a tree - or that none is in sight
function M.whereLacking(inst, rec)
    local x, y, z = inst.Transform:GetWorldPosition()
    local ents
    local out = {}
    for _, ing in ipairs(rec.ingredients or {}) do
        if R.count(inst, ing.type) < ing.amount then
            ents = ents or TheSim:FindEntities(x, y, z, 64, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager", "fire", "burnt"})
            local best, bd, how
            for _, e in ipairs(ents) do
                if e:IsValid() and e.components.inspectable and not S.outOfReach(e) then
                    local h
                    local pk, wk = e.components.pickable, e.components.workable
                    if e.prefab == ing.type and e.components.inventoryitem then h = "lies"
                    elseif pk and pk.product == ing.type and pk:CanBePicked() and pk.caninteractwith ~= false then h = "grows"
                    elseif wk and wk:CanBeWorked() and (wk:GetWorkAction() == ACTIONS.MINE or wk:GetWorkAction() == ACTIONS.CHOP) then
                        local _, n = S.yields(e)
                        if n and n[ing.type] then h = wk:GetWorkAction() == ACTIONS.MINE and "mine" or "chop" end
                    end
                    if h then
                        local d = inst:GetDistanceSqToInst(e)
                        -- (what lies or grows there before what must be broken open for it)
                        local rank = (h == "lies" or h == "grows") and 0 or 1
                        if not best or rank < how.rank or (rank == how.rank and d < bd) then best, bd, how = e, d, {h = h, rank = rank} end
                    end
                end
            end
            local name = R.itemName(ing.type)
            if best then
                local ex, _, ez = best.Transform:GetWorldPosition()
                local at = ("%d m %s"):format(math.floor(math.sqrt(bd) + 0.5), S.dir(ex - x, ez - z))
                out[#out + 1] = (how.h == "lies" and ("%s lies %s"):format(name, at))
                    or (how.h == "grows" and ("%s is on the %s %s"):format(name, S.nameOf(best), at))
                    or ("%s is in the %s %s (%s)"):format(name, S.nameOf(best), at, how.h)
            else
                local sub = AllRecipes[ing.type]
                out[#out + 1] = (sub and R.level(sub)) and ("%s is made (%s)"):format(name, R.text(sub)) or ("no %s is in sight"):format(name)
            end
        end
    end
    return #out > 0 and (". In sight now: " .. table.concat(out, "; ")) or ""
end

function CALLS.craft(inst, a)
    local r = R.find(a.item)
    if not r then
        return ("error: you know no way to make \"%s\". What you can make, and what each takes, is in the book (read_book: its chapters tools, light and fire, fighting, materials, raw materials, camp, clothing and comfort, science)"):format(T.norm(a.item))
    end
    local rec = AllRecipes[r[2]]
    if not rec or not R.level(rec) then return ("error: %s takes knowledge you do not have (more than a Science Machine or an Alchemy Engine gives)"):format(r[1]) end
    if r.camp and inst.aiv.focus == "combat" and not (S.isFireRecipe(r) and inst.components.aivneeds:InDark()) then
        return "error: not now - you are in danger"
    end
    local miss = R.missing(inst, rec)
    if miss then return ("error: you lack %s (it takes %s)%s"):format(table.concat(miss, ", "), R.text(rec), M.whereLacking(inst, rec)) end
    return begin(inst, {kind = "craft", recipe = r, want = amount(a.amount, 1, 10),
        label = (r.camp and "building: " or "making: ") .. r[1]})
end

function CALLS.eat(inst, a)
    -- (it eats until it is fed, six bites at most: one call, not one a berry)
    local fill = 0.65 + 0.3 * (1 - inst.aiv.person.thrift)        -- (the thrifty stop sooner)
    local term = T.norm(a.food)
    if term == "nothing" or term == "none" or term == "whatever" or term == "all" or term == "everything" then term = "" end
    -- (the long runs: "eat pine cone" was taken and failed a turn later)
    if not T.ANY[term] then
        local held = T.packByTerm(inst, term)
        if held and not (held.components.edible and inst.components.eater:CanEat(held)) then
            local cooked = S.cookedNote(inst, held)
            return ("error: %s%s can't be eaten as it is%s"):format(
                T.exact(held, term) and "" or ("you carry no %s. What you carry is %s, and "):format(term, S.nameOf(held)),
                S.nameOf(held), cooked and (": " .. cooked .. " (cook)") or ": it is not food")
        end
    end
    return begin(inst, {kind = "eat", term = term, want = amount(a.amount, 6, 10), fill = fill, label = "eating", max = 60})
end

function CALLS.cook(inst, a)
    local using = T.norm(a.using)
    if using:find("rack", 1, true) or using:find("dry", 1, true) then
        calm(inst)
        return begin(inst, {kind = "dry", term = T.norm(a.food), want = amount(a.amount, 40), label = "hanging meat to dry", max = 120})
    end
    if not using:find("pot", 1, true) and not T.ANY[T.norm(a.food)] then
        -- ("cook Twiggy Tree Cone" -> "you have nothing raw to cook": it had the cone, and a cone does not cook)
        local held = T.packByTerm(inst, a.food)
        if held and not held.components.cookable then
            return ("error: %s is not something that cooks on a fire"):format(S.nameOf(held))
        end
    end
    if using:find("pot", 1, true) then
        if type(a.ingredients) ~= "table" or #a.ingredients ~= 4 then
            return "error: the crock pot takes exactly four ingredients (ingredients = four things from your pack; the same thing may be named more than once)"
        end
        local cooking = require "cooking"
        local I = inst.components.inventory
        local items, need = {}, {}
        for _, name in ipairs(a.ingredients) do
            local term = T.norm(name)
            -- (a thing of that name of which it still has one to spare)
            local it = T.packItem(inst, function(i)
                if not T.matches(i, term) or not cooking.IsCookingIngredient(i.prefab) then return false end
                local _, n = I:Has(i.prefab, 1)
                return (n or 0) > (need[i.prefab] or 0)
            end)
            if not it then
                return ("error: you have no %s to spare in your pack that a crock pot takes (it takes food, and twigs as a filler)"):format(term)
            end
            need[it.prefab] = (need[it.prefab] or 0) + 1
            items[#items + 1] = it.prefab
        end
        local pot = T.find(inst, {skip = {}}, C.SEARCH, function(e)
            local st = e.components.stewer
            return st ~= nil and not st:IsCooking() and not st:IsDone()
        end)
        if not pot then return "error: there is no free crock pot within " .. C.SEARCH .. " m (build one at the camp; a done one must be emptied first: gather crock pot)" end
        calm(inst)
        return begin(inst, {kind = "pot", pot = pot, items = items, label = "cooking in the crock pot", max = 90})
    end
    calm(inst)
    return begin(inst, {kind = "cook", term = T.norm(a.food), want = amount(a.amount, 40), label = "cooking"})
end

function CALLS.fuel_fire(inst)
    -- (how high they build it: the thrifty to a bit over half, the wasteful to the brim)
    return begin(inst, {kind = "fuel", want = 6, full = 0.5 + 0.45 * (1 - inst.aiv.person.thrift), label = "feeding the fire", max = 90})
end

-- who it may fight: creatures; a person only when that person hit it lately
local function foe(inst, term)
    term = T.norm(term)
    local v = inst.aiv
    local x, y, z = inst.Transform:GetWorldPosition()
    local nearest = term == "" or term == "it" or term == "them" or term == "threat" or term == "danger"
    local best, bd
    for _, e in ipairs(TheSim:FindEntities(x, y, z, 40, {"_combat", "_health"}, {"INLIMBO", "playerghost", "wall"})) do
        if e ~= inst and not e.components.health:IsDead() then
            local person = e:HasTag("player") or e.aiv ~= nil
            local ok
            if nearest then ok = S.hostile(inst, e)
            else ok = T.matches(e, term) end
            if ok and person and not (v.hitBy[e] and now() - v.hitBy[e] < 40) then ok = false end
            if ok then
                local d = inst:GetDistanceSqToInst(e)
                if not bd or d < bd then best, bd = e, d end
            end
        end
    end
    return best
end
M.foe = foe

function CALLS.attack(inst, a)
    local e = foe(inst, a.target)
    if not e then
        local term = T.norm(a.target)
        local who = Village.who(term)
        if who and who ~= inst and inst:IsNear(who, 40) then
            return ("error: %s has not hit you: you fight a person only after they hit you first"):format(S.nameOf(who))
        end
        local x, y, z = inst.Transform:GetWorldPosition()
        for _, o in ipairs(TheSim:FindEntities(x, y, z, 40, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR"})) do
            if o ~= inst and o.components.inspectable and term ~= "" and T.matches(o, term) and not o.components.combat then
                if not T.exact(o, term) then
                    return ("error: you see no %s within 40 m to fight now (the %s you see is not one, and is not something that can be fought)"):format(term, S.nameOf(o))
                end
                return ("error: %s is not something that can be fought"):format(S.nameOf(o))
            end
        end
        return ("error: you see %s within 40 m to fight"):format(term == "" and "nothing hostile" or ("no " .. term))
    end
    -- (unless it is at the very edge, within a blow's reach of the shore)
    if S.outOfReach(e) and inst:GetDistanceSqToInst(e) > inst.components.combat:CalcAttackRangeSq(e) + 1 then
        return ("error: the %s is on the water: out of reach on foot, and you fight hand to hand"):format(S.nameOf(e))
    end
    if not S.outOfReach(e) and S.cutOff(inst, e) then
        return ("error: the %s you see is across water: there is no way to it on foot within %d m of you (it may come to you)"):format(S.nameOf(e), S.FLOOD_TILES * 4)
    end
    local v = inst.aiv
    v.flee, v.kite = nil, nil
    v.fightChosen = now()
    -- (a weapon in the pack rather than a tool or bare hands)
    local I = inst.components.inventory
    local held = I:GetEquippedItem(EQUIPSLOTS.HANDS)
    local function fiery(i) return i ~= nil and (i.prefab == "torch" or (i.components.burnable ~= nil and i.components.burnable:IsBurning())) end
    local function dmg(i)
        local w = i.components.weapon
        local ok, d = pcall(function() return type(w.damage) == "function" and w.damage(i, inst, e) or w.damage end)
        return ok and tonumber(d) or 0
    end
    local keepLight = fiery(held) and inst.components.aivneeds:InDark() == false and TheWorld.state.isnight and not (function()
        -- (a fire's light where it stands: the torch can go)
        local x, y, z = inst.Transform:GetWorldPosition()
        for _, fp in ipairs(TheSim:FindEntities(x, y, z, 8.5, {"campfire"}, {"INLIMBO"})) do
            local r = inst.components.aivneeds.FireReach(fp)
            if r > 0 and inst:GetDistanceSqToInst(fp) <= (r - 0.5) ^ 2 then return true end
        end
        return false
    end)()
    if not keepLight then
        local best, bd = nil, (held and held.components.weapon and not fiery(held)) and dmg(held) or -1
        for _, i in ipairs(S.slots(inst)) do
            if i and i.components.weapon and i.components.equippable and not fiery(i) and dmg(i) > bd then best, bd = i, dmg(i) end
        end
        if best then I:Equip(best)
        elseif fiery(held) and not TheWorld.state.isnight then
            I:GiveItem(I:Unequip(EQUIPSLOTS.HANDS))             -- (bare hands rather than a torch that sets things alight)
        end
    end
    if v.task and (v.task.kind == "rest" or v.task.kind == "wait") then T.stop(inst) end
    inst.components.combat:SetTarget(e)
    return "ok: you are fighting " .. S.nameOf(e)
end

function M.startFlee(inst, from)
    local v = inst.aiv
    if v.task and (v.task.kind == "rest" or v.task.kind == "wait") then T.stop(inst) end
    v.flee = {from = from, untilT = now() + M.FLEE_FOR}
    v.kite = nil
    inst.components.combat:DropTarget()
    T.halt(inst)
end

-- hit and run (the user, 2026-11-17: "they should also have access to a function for kiting enemies"): a fight like
-- attack's, in which the brain steps it out of the foe's reach while the foe is about to strike (aivillagerbrain.lua)
function CALLS.kite(inst, a)
    local r = CALLS.attack(inst, a)
    if r:sub(1, 3) ~= "ok:" then return r end
    inst.aiv.kite = true
    return "ok: you are kiting " .. S.nameOf(inst.components.combat.target)
end

-- a thing it sees, by its name: the nearest
local function seesThing(inst, term)
    local x, y, z = inst.Transform:GetWorldPosition()
    local best, bd
    -- (as far as the list of things it is shown reaches: "go_to Boulder", one 50 m off in that list, was refused)
    for _, e in ipairs(TheSim:FindEntities(x, y, z, 64, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager"})) do
        if e.components.inspectable and T.matches(e, term) then
            local d = inst:GetDistanceSqToInst(e)
            if not bd or d < bd then best, bd = e, d end
        end
    end
    if not best then
        -- (a line of that list copied whole: "Boulder with rocks and flint about 18 m N of here")
        local short = term:gsub("%s+with%s.*$", ""):gsub("%s+about%s.*$", ""):gsub("%s*%(.*$", ""):gsub("%s*,.*$", ""):gsub("%s+%d+%s*m%s.*$", "")
        if short ~= term and short ~= "" then return seesThing(inst, short) end
    end
    return best
end

local function stepBack(inst, a, term)
    do
        local thing
        if term == "fire" or term == "campfire" or term == "fire pit" or term == "heat" or term == "flames" then thing = T.firePlace(inst, {skip = {}}, true) end
        if not thing then
            local who, seen = locate(inst, term)
            thing = (who and seen and who) or seesThing(inst, term)
        end
        if thing then
            local name = S.nameOf(thing)
            local want = math.max(2, math.min(40, tonumber(a.distance) or 8))
            local d = math.sqrt(inst:GetDistanceSqToInst(thing))
            if d >= want then return ("ok: you are %d m from the %s already"):format(math.floor(d + 0.5), name) end
            local tx, _, tz = thing.Transform:GetWorldPosition()
            local to = T.away(inst, tx, tz, want - d + 0.5)
            if not to then return ("error: there is no ground to stand on %d m from the %s on this side of it: water or the world's edge"):format(want, name) end
            return begin(inst, {kind = "go", pos = to, where = ("a spot %d m from the %s"):format(want, name), near = 0.8,
                label = "getting away from the " .. name, max = 20, fireChecked = true})
        end
    end
    return nil
end

function CALLS.step_back(inst, a)
    local term = T.norm(a.from)
    if term == "" then return "error: step back from what? Name something you see" end
    return stepBack(inst, a, term) or ("error: you see nothing called \"%s\" within %d m"):format(term, C.SEARCH)
end

function CALLS.flee(inst, a)
    local term = T.norm(a.from)
    local e = foe(inst, term)
    -- (not a threat: anything it names and sees - it steps back from it, by T.away)
    if not e and term ~= "" then
        local r = stepBack(inst, a, term)
        if r then return r end
    end
    e = e or foe(inst, "")
    if not e then
        local v = inst.aiv
        if v.lastAttacker and v.lastAttacker:IsValid() then e = v.lastAttacker end
    end
    if not e then return "error: there is nothing near to flee from" end
    M.startFlee(inst, e)
    return "ok: you are running from " .. S.nameOf(e)
end

function CALLS.equip(inst, a)
    local it = T.packByTerm(inst, a.item, function(i) return i.components.equippable ~= nil end)
    if not it then
        local any = T.packByTerm(inst, a.item)
        if any and any.prefab == "pumpkin_lantern" then
            -- (seven times in two runs: it was taken for a lantern to carry)
            return "error: Pumpkin Lantern is not held or worn. Set on the ground (drop) it glows there through dusk and night, about 2 m around it, until it rots"
        end
        if any then return ("error: %s is not something to hold as a tool or weapon, or to wear"):format(S.nameOf(any)) end
        return ("error: you have no %s in your pack"):format(T.norm(a.item))
    end
    -- (ALREADY ON: the game's Equip, given the thing that is in the hand already, loses it - seen in a scene: a
    --  burning torch equipped twice was gone. The sixth run of 2026-11-20: night, the fire out, two of them lit
    --  their torches by reflex, then called equip Torch to be sure - and stood in the dark; Charlie killed one)
    if it.components.equippable:IsEquipped() then
        return ("ok: %s is already %s%s"):format(S.nameOf(it), it.components.equippable.equipslot == EQUIPSLOTS.HANDS and "in your hand" or "on you",
            (it.components.burnable and it.components.burnable:IsBurning()) and ", and burning" or "")
    end
    inst.components.inventory:Equip(it)
    return "ok: " .. S.nameOf(it) .. " equipped"
end

function CALLS.go_to(inst, a)
    local place = T.norm(a.place)
    local task = {kind = "go", where = place, label = "going to " .. place}
    if place == "camp" or place == "home" or place == "base" then
        -- (the long runs of 2026-11-19: "my pin says the camp is 75 m S" - and go_to camp refused 13 times, because
        --  "camp" meant only the village's, which that villager had never been shown. Its own pin of that name is
        --  where it goes when it knows no other)
        local pin = Memory.place(inst, place)
        task.pos = Village.camp()
        if pin and (not task.pos or not inst.aiv.mem.knowsCamp) then
            task.pos, task.where = Vector3(pin.x, 0, pin.z), ('your pin "%s"'):format(pin.name)
        else
            if not task.pos then return "error: there is no camp yet: the first camp fire or fire pit makes it" end
            if not inst.aiv.mem.knowsCamp then return "error: you don't know where the camp is: find one of the others, or follow someone there" end
            task.where = "the camp"
        end
        -- (by its fire, as near as stays cool - not in it: live run 6, "get well clear of the campfire's heat" ->
        --  go_to camp -> 1 m from two fires)
        for _, e in ipairs(TheSim:FindEntities(task.pos.x, 0, task.pos.z, 4, {"campfire"}, {"INLIMBO"})) do
            if e.components.fueled and not e.components.fueled:IsEmpty() then task.near = T.fireNear(inst, e) + 0.5 break end
        end
    elseif place == "fire" or place == "light" or place == "campfire" or place == "fire pit" then
        local f = T.firePlace(inst, {skip = {}}, true)
        if not f then return "error: no burning fire within reach" end
        task.ent, task.where, task.near = f, "the fire", T.fireNear(inst, f)
    elseif place == "portal" then
        local p = TheSim:FindFirstEntityWithTag("multiplayer_portal")
        if not p then return "error: no portal here" end
        task.pos, task.where, task.near = p:GetPosition(), "the portal", 5
    else
        local who, seen, last = locate(inst, place)
        if who and seen then
            task.ent, task.where = who, S.nameOf(who)
        elseif who and last then
            task.pos, task.where = Vector3(last.x, 0, last.z), ("where you last saw %s (%s)"):format(S.nameOf(who), ago(last))
        elseif who then
            return lost(S.nameOf(who))
        else
            local pl = Memory.place(inst, place)
            if pl then
                task.pos, task.where = Vector3(pl.x, 0, pl.z), "the " .. pl.name
            else
                -- (a thing it sees, by its name: the nearest - "go_to Sapling", "go_to Overgrown Statue" were refused)
                local best = seesThing(inst, place)
                if best and S.outOfReach(best) then
                    return ("error: the %s you see is in the water: out of reach on foot"):format(S.nameOf(best))
                elseif best then
                    local bn = S.nameOf(best)
                    task.pos, task.where, task.near = best:GetPosition(), (bn:find("'s ", 1, true) and "" or "the ") .. bn, 2.5
                else
                    local sp = TheWorld.components.aivillagerspawner
                    for _, p in ipairs(require("aivillagers/people").list) do
                        if sp and sp.deaths and sp.deaths[p.id] and (p.name:lower() == place or p.id == place) then
                            return ("error: %s is dead"):format(p.name)
                        end
                    end
                    return ("error: you know no person or pinned place called \"%s\", and see no such thing within %d m. Places are the ones you pinned (pin_place); to look further: explore with a direction"):format(place, C.SEARCH)
                end
            end
        end
    end
    task.label = "going to " .. task.where
    if inst.aiv.focus ~= "combat" then calm(inst) end
    local r = begin(inst, task)
    -- (by night, to a place no fire lights, with no light of its own: said, with the numbers - Wendy went 23 m from
    --  the fire for a boulder ten seconds before dawn and Charlie took two thirds of her health)
    if r:sub(1, 3) == "ok:" and TheWorld.state.isnight and not TheWorld.state.isfullmoon then
        local held = inst.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        local own = held and held.components.burnable and held.components.burnable:IsBurning()
        local pos = task.pos or (task.ent and task.ent:IsValid() and task.ent:GetPosition())
        if pos and not own and not (task.ent and task.ent.aiv) then
            local lit, nearest = false, nil
            for _, e in ipairs(TheSim:FindEntities(pos.x, 0, pos.z, 60, {"campfire"}, {"INLIMBO"})) do
                local reach = inst.components.aivneeds.FireReach(e)
                if reach > 0 then
                    local d = math.sqrt(e:GetDistanceSqToPoint(pos.x, 0, pos.z))
                    if d <= reach then lit = true break end
                    if not nearest or d - reach < nearest then nearest = d - reach end
                end
            end
            if not lit then
                local warn = ("It is night, you hold no burning light, and that place is in the dark%s: Charlie strikes there."):format(
                    nearest and (", %d m beyond the nearest fire's light"):format(math.floor(nearest + 0.5)) or "")
                local i = r:find(". ", 1, true)
                r = i and (r:sub(1, i + 1) .. warn .. " " .. r:sub(i + 2)) or (r .. " " .. warn)
            end
        end
    end
    return r
end

function CALLS.explore(inst, a)
    local x, _, z = inst.Transform:GetWorldPosition()
    local v = inst.aiv
    -- (no direction: a way it has not tried since it last found something, the one with the most open ground ahead)
    if T.norm(a.direction) == "" and a.look_for ~= nil then
        v.tried = v.tried or {}
        local best, bestRun
        for pass = 1, 2 do
            for _, d in ipairs({"N", "NE", "E", "SE", "S", "SW", "W", "NW"}) do
                if not v.tried[d] then
                    local ux, uz = S.dirVec(d)
                    local run = 0
                    for r = 8, 120, 8 do
                        if not TheWorld.Map:IsPassableAtPoint(x + ux * r, 0, z + uz * r) then break end
                        run = r
                    end
                    if run >= 16 and (not bestRun or run > bestRun) then best, bestRun = d, run end
                end
            end
            if best then break end
            v.tried = {}                                      -- (all tried: start over)
        end
        if not best then return "error: there is no way on from here in any direction (water or the world's edge all around)" end
        a.direction = best
    end
    local dx, dz = S.dirVec(a.direction)
    if not dx then return "error: a direction is N, NE, E, SE, S, SW, W or NW" end
    local pos
    for d = C.EXPLORE, 12, -8 do
        local px, pz = x + dx * d, z + dz * d
        if TheWorld.Map:IsPassableAtPoint(px, 0, pz) then pos = Vector3(px, 0, pz) break end
    end
    if not pos then return "error: there is no way on in that direction (water or the world's edge)" end
    calm(inst)
    local dir = tostring(a.direction):upper()
    -- (looking for something: on that way until one of them is in sight)
    local terms = {}
    for _, t in ipairs(type(a.look_for) == "table" and a.look_for or {a.look_for}) do
        local n = T.norm(t)
        if n ~= "" and #terms < 8 then terms[#terms + 1] = n end
    end
    if #terms > 0 then
        v.tried = v.tried or {}
        v.tried[dir] = true
        return begin(inst, {kind = "search", dx = dx, dz = dz, dir = dir, terms = terms, from = {x = x, z = z}, max = 300, passed = {}, order = {},
            label = ("exploring %s, looking for %s"):format(dir, table.concat(terms, ", "))})
    end
    return begin(inst, {kind = "go", pos = pos, where = "new ground to the " .. dir, label = "exploring " .. dir, near = 4})
end

-- a dead villager by name: its person, or nil
local function deadOne(name)
    local sp = TheWorld.components.aivillagerspawner
    local term = T.norm(name):gsub("'s remains$", ""):gsub(" remains$", "")
    for _, p in ipairs(require("aivillagers/people").list) do
        if sp and sp.deaths[p.id] and sp.remains[p.id] and (p.name:lower() == term or p.id == term) then return p, sp end
    end
end

function CALLS.give(inst, a)
    -- (to the dead: only a telltale heart, to the remains - it brings them back)
    local p, sp = deadOne(a.to)
    if p then
        local heart = T.packItem(inst, function(i) return i.prefab == "reviver" end)
        if not heart then
            return ("error: %s is dead. See the book's chapter 'the dead' on how to bring someone back"):format(p.name)
        end
        local sk = sp:Remains(p.id)
        if not sk or not inst:IsNear(sk, C.SEARCH) then
            return ("error: you don't see %s's remains from here: they lie where %s died. Go there first"):format(p.name, p.name)
        end
        return begin(inst, {kind = "revive", ent = sk, person = p.id, toName = p.name, label = "bringing " .. p.name .. " back with a telltale heart", max = 60})
    end
    local to, seen, last = locate(inst, a.to)
    if not to then return "error: nobody of that name here" end
    if not seen and not last then return lost(S.nameOf(to)) end
    local term = T.norm(a.item)
    if not T.packByTerm(inst, term) then return "error: you have no " .. term .. " in your pack" end
    return begin(inst, {kind = "give", to = to, toName = S.nameOf(to), term = term, want = amount(a.amount, 1), lastPos = last,
        label = "bringing " .. term .. " to " .. S.nameOf(to), max = 90})
end

function CALLS.follow(inst, a)
    local who, seen = locate(inst, a.who)
    if not who then
        -- (not a person: a creature near, kept up with by the brain - the user, 2026-11-17: "a function that
        --  follows/chases something like a player, a villager, or a creature, instead of moving to the location
        --  where they were at". Not through the follower component: that would make the creature its leader)
        local term = T.norm(a.who)
        local x, y, z = inst.Transform:GetWorldPosition()
        local best, bd
        for _, e in ipairs(TheSim:FindEntities(x, y, z, C.SEARCH, nil, {"INLIMBO", "playerghost", "FX", "NOCLICK"})) do
            if e ~= inst and e.components.locomotor and not (e.components.health and e.components.health:IsDead())
                and T.matches(e, term) then
                local d = inst:GetDistanceSqToInst(e)
                if not bd or d < bd then best, bd = e, d end
            end
        end
        if not best then return "error: nobody and nothing that moves by that name within " .. C.SEARCH .. " m" end
        if not S.outOfReach(best) and S.cutOff(inst, best) then
            return ("error: the %s you see is across water: there is no way to it on foot within %d m of you"):format(S.nameOf(best), S.FLOOD_TILES * 4)
        end
        T.stop(inst)
        calm(inst)
        inst.aiv.chase = best
        return "ok: you follow the " .. S.nameOf(best) .. " wherever it goes"
    end
    if not seen then return "error: you can't see " .. S.nameOf(who) .. " from here: go to them first (go_to), or shout" end
    if S.cutOff(inst, who) then
        return ("error: %s is across water: there is no way to them on foot within %d m of you"):format(S.nameOf(who), S.FLOOD_TILES * 4)
    end
    T.stop(inst)
    inst.aiv.flee, inst.aiv.chase = nil, nil
    inst.components.follower:SetLeader(who)
    return "ok: you follow " .. S.nameOf(who)
end

function CALLS.stop(inst)
    inst.aiv.queued = nil
    T.stop(inst)
    calm(inst)
    return "ok: you stopped"
end

function CALLS.rest(inst)
    calm(inst)
    local day = TheWorld.state.isday
    return begin(inst, {kind = "rest", untilT = now() + (day and 120 or 480), max = 500, label = "resting"})
end

function CALLS.store(inst, a)
    local term = T.norm(a.item)
    return begin(inst, {kind = "store", term = term, want = amount(a.amount, 40), label = "storing " .. term, max = 90})
end

function CALLS.take(inst, a)
    local term = T.norm(a.item)
    return begin(inst, {kind = "take", term = term, want = amount(a.amount, 1), label = "fetching " .. term .. " from the chest", max = 90})
end

function CALLS.drop(inst, a)
    local term = T.norm(a.item)
    local items, n = T.takeOut(inst, term, amount(a.amount, 40))
    if n == 0 then return "error: you have no " .. term end
    local x, _, z = inst.Transform:GetWorldPosition()
    for _, it in ipairs(items) do
        it.Transform:SetPosition(x + math.random() - 0.5, 0, z + math.random() - 0.5)
        if it.components.inventoryitem then it.components.inventoryitem:OnDropped(true) end
    end
    local fire = T.firePlace(inst, {skip = {}}, true)
    local d = fire and math.sqrt(inst:GetDistanceSqToInst(fire))
    return ("ok: dropped %d %s%s"):format(n, term, d and d < 5
        and (" - %d m from a burning fire: what burns can catch fire that close to it"):format(math.floor(d + 0.5)) or "")
end

function CALLS.set_goals(inst, a)
    local g = a.goals
    -- (what a model sends for a list: one line, lines in one text, one goal alone, or the goal's fields at the top)
    if g == nil and (a.goal or a.text) then g = {{goal = a.goal or a.text, steps = a.steps}} end
    if type(g) == "string" then
        local t = {}
        for line in g:gmatch("[^%c;]+") do
            line = line:gsub("^%s*[%-%*%d%.%)]*%s*", ""):gsub("%s+$", "")
            if line ~= "" then t[#t + 1] = line end
        end
        g = t
    elseif type(g) == "table" and (g.goal or g.text) then g = {g} end
    if type(g) ~= "table" then return "error: goals is a list of short lines" end
    Memory.setGoals(inst, g)
    local first = inst.aiv.mem.goals[1]
    local nxt = Memory.nextStep(first)
    return "ok: goals set. Now act on the first" .. (nxt and (", its next step not yet done: " .. nxt) or "")
        .. ". When a step is done, check it off: set_goals again with ✓ before that step (it stays on the list, marked)."
end

function CALLS.read_book(inst, a)
    local function given(x) return type(x) == "string" and x:gsub("%s", "") ~= "" end
    local text, why
    if given(a.ingredient) then text, why = R.madeWith(a.ingredient)
    elseif given(a.best) then text, why = R.best(a.best)
    else
        text = R.chapter(a.chapter)
        why = "no such chapter. The chapters: " .. R.chapterNames()
    end
    if not text then return "error: " .. tostring(why) end
    return R.page(text, a.page)
end

function CALLS.pin_place(inst, a)
    if type(a.name) ~= "string" or a.name:gsub("%s", "") == "" then return "error: give the pin a name" end
    local x, _, z = inst.Transform:GetWorldPosition()
    local dropped = Memory.pin(inst, a.name, a.note, x, z)
    return "ok: pinned here" .. (dropped and (" (your oldest pin, \"" .. dropped .. "\", is gone: you keep " .. C.MEMORY_PINS .. ")") or "")
end

function CALLS.unpin_place(inst, a)
    if Memory.unpin(inst, a.name) then return "ok: pin removed" end
    return "error: you have no pin of that name"
end

function CALLS.journal(inst, a)
    local function given(x) return (type(x) == "string" and x:gsub("%s", "") ~= "") or type(x) == "number" end
    local done = {}
    if given(a.erase) then
        local gone = Memory.eraseNote(inst, a.erase)
        if not gone then return "error: your journal has no such entry (entries go by their number)" end
        done[#done + 1] = "erased: " .. gone:sub(1, 60)
    end
    if given(a.write) then
        local k = Memory.note(inst, a.write)
        if not k then return "error: your journal is full (" .. C.MEMORY_NOTES .. " entries): erase one you no longer need first" end
        done[#done + 1] = "written as entry " .. k
    end
    if #done > 0 then return "ok: " .. table.concat(done, "; ") end
    local all = Memory.journal(inst)
    if not all then return "ok: your journal is empty" end
    return R.page("Your journal: " .. all, a.page)
end
-- (the old name, for a model that still calls it)
function CALLS.remember(inst, a) return CALLS.journal(inst, {write = a.note or a.write}) end

function CALLS.talk_to(inst, a)
    local who, seen, last = locate(inst, a.who)
    if not who then return "error: nobody of that name here" end
    if not seen and not last then return lost(S.nameOf(who)) end
    if who.components.health and who.components.health:IsDead() or who:HasTag("playerghost") then
        return "error: they are dead"
    end
    local name = S.nameOf(who)
    local about = tostring(a.about or ""):sub(1, 120)
    if inst:IsNear(who, C.TALK_AT + 3) then
        M.listen(who, inst)
        inst:ForceFacePoint(who.Transform:GetWorldPosition())
        return ("ok: %s is right here. Say it to them now, in one short line that starts with \"%s,\""):format(name, name)
    end
    return begin(inst, {kind = "talk", to = who, toName = name, about = about, lastPos = last, label = "going to talk to " .. name, max = 120})
end

-- a line said at once in the yell mode (Proximity Comms carries it far; the others hear it as any line)
function CALLS.shout(inst, a)
    local P = M.api()
    local msg = tostring(a.message or ""):gsub("%s+", " "):sub(1, 160)
    if msg == "" then return "error: nothing to shout" end
    local v = inst.aiv
    if v.shoutT and now() - v.shoutT < 15 then return "error: you just shouted - give them a moment" end
    v.shoutT = now()
    v.mode = "yell"
    M.define(inst)
    P.say(v.id, msg)
    v.mode = nil
    inst:DoTaskInTime(1, function() M.define(inst) end)
    inst:PushEvent("aiv_talk", {time = 2})
    return "ok: you shouted it (don't say it again)"
end

local function signTask(mode, label)
    return function(inst, a)
        local text = tostring(a.text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):sub(1, 120)
        if mode ~= "erase" and text == "" then return "error: nothing to write" end
        -- (points_to: a place it knows - where, and what to call it on the sign)
        local point
        local to = T.norm(a.points_to)
        if mode ~= "erase" and to ~= "" then
            local dx, dz = S.dirVec(to)
            if to == "camp" or to == "home" or to == "base" then
                local c = inst.aiv.mem.knowsCamp and Village.camp()
                if not c then return "error: you know no camp to point to" end
                point = {x = c.x, z = c.z, name = "the camp"}
            elseif to == "fire" then
                local f = T.firePlace(inst, {skip = {}}, true)
                if not f then return "error: no burning fire within reach to point to" end
                local p = f:GetPosition()
                point = {x = p.x, z = p.z, name = "the fire"}
            elseif to == "portal" then
                local p = TheSim:FindFirstEntityWithTag("multiplayer_portal")
                if p then local q = p:GetPosition() point = {x = q.x, z = q.z, name = "the portal"} end
            elseif dx then
                point = {dir = to:upper()}
            else
                local pl = Memory.place(inst, to)
                local who, seen, last = locate(inst, to)
                if pl then point = {x = pl.x, z = pl.z, name = pl.name}
                elseif who and seen then local q = who:GetPosition() point = {x = q.x, z = q.z, name = "where " .. S.nameOf(who) .. " was"}
                elseif who and last then point = {x = last.x, z = last.z, name = "where " .. S.nameOf(who) .. " was"}
                else return ("error: you know no place called \"%s\" to point to: camp, fire, portal, one of your pins, a person you have seen, or a direction"):format(to) end
            end
        end
        return begin(inst, {kind = "sign", mode = mode, text = text, point = point, label = label, max = 90})
    end
end
CALLS.write_sign = signTask("write", "writing on the sign")
CALLS.add_to_sign = signTask("add", "writing on the sign")
CALLS.erase_sign = signTask("erase", "wiping the sign")

function CALLS.set_trap(inst, a)
    local here = T.norm(a.at) == "here"
    local hole = not here and T.freeHole(inst)
    local move
    if not T.packItem(inst, function(i) return i.components.trap ~= nil end) then
        -- (a trap set in the open could be neither taken up nor set again: three end to end runs, 2026-11-20 -
        --  "Move a spare trap onto the rabbit hole" answered "you carry no trap")
        local stray = T.strayTrap(inst)
        if not (stray and hole) then
            return "error: you carry no trap: craft one first (trap: 2 twigs + 6 cut grass, no machine needed)"
                .. (stray and (". The %s %d m from you is set in the open, and you see no rabbit hole without a trap within %d m to move it onto"):format(
                    S.nameOf(stray), math.floor(math.sqrt(inst:GetDistanceSqToInst(stray)) + 0.5), C.SEARCH) or "")
        end
        move = stray
    elseif not here and not hole then
        return ("error: you see no rabbit hole without a trap on it within %d m: the trap stays in your pack. On a rabbit hole a trap catches the rabbit that lives there; in the open it catches only what happens to walk into it (the book's chapter 'trapping'). at = here sets it where you stand all the same; explore with look_for 'rabbit hole' walks until you see one"):format(C.SEARCH)
    end
    calm(inst)
    return begin(inst, {kind = "trap", bait = T.norm(a.bait), here = here, move = move, label = move and "moving a trap onto a rabbit hole" or "setting a trap", max = 150})
end

-- FOOD THAT COMES BACK (the user, 2026-11-20): a shovel takes a plant out whole, plant puts it in the ground at the
-- camp, fertilize makes a moved one bear
function CALLS.dig(inst, a)
    local term = T.norm(a.what)
    if term == "" then return "error: say what to dig up: a berry bush, a grass tuft or a sapling you see" end
    if not T.tool(inst, ACTIONS.DIG) then
        local rec = AllRecipes and AllRecipes.shovel
        return ("error: you have no shovel. Craft one first: %s, at a Science Machine"):format(rec and R.text(rec) or "2 twigs + 2 flint")
    end
    calm(inst)
    return begin(inst, {kind = "dig", want = amount(a.amount, 1, 10), term = term, label = "digging up " .. term})
end
function CALLS.plant(inst, a)
    local term = T.norm(a.item)
    if not T.packByTerm(inst, term, T.plantable) then
        local have = {}
        for _, it in ipairs(S.slots(inst)) do
            if it and T.plantable(it) and not have[S.nameOf(it)] then have[S.nameOf(it)] = true; have[#have + 1] = S.nameOf(it) end
        end
        return #have > 0 and ("error: you carry no %s that can be planted. What you carry that can: %s"):format(term, table.concat(have, ", "))
            or "error: you carry nothing that can be planted. A shovel digs up berry bushes, grass tufts and saplings whole (dig); pine cones and birchnuts fall from chopped trees"
    end
    calm(inst)
    return begin(inst, {kind = "plant", term = term, want = amount(a.amount, 40), here = T.norm(a.at) == "here", label = "planting", max = 180})
end
function CALLS.fertilize(inst, a)
    if not T.packItem(inst, function(i) return i.components.fertilizer ~= nil end) then
        return "error: you carry no fertilizer. Manure (it lies where beefalo graze) and rot (what food turns into when it has gone bad) are"
    end
    calm(inst)
    local term = T.norm(a.what)
    return begin(inst, {kind = "fertilize", term = (not T.ANY[term] and term ~= "plants" and term ~= "plant") and term or nil, label = "fertilizing", max = 180})
end

function CALLS.wait(inst, a)
    return begin(inst, {kind = "wait", untilT = now() + amount(a.seconds, 30, 180), label = "waiting"})
end

function M.onCall(inst, call)
    local v = inst.aiv
    if not v or not inst:IsValid() or inst.components.health:IsDead() then return "error: you can't do that now" end
    v.pending = nil
    v.answered, v.unanswered = now(), 0
    if call.tokens and call.tokens ~= v.lastTokens then v.lastTokens = call.tokens; count(call.tokens) end
    -- (a player asked for something while its own-time question was out: what it agreed to with the player stands -
    --  the late own-time answer does not undo it. Seen in game: "follow me" undone a second later by a chop)
    local fromPlayer = false
    for _, uid in ipairs(type(call.from) == "table" and call.from or {}) do
        if type(uid) ~= "string" or uid:sub(1, 6) ~= "agent:" then fromPlayer = true break end
    end
    if fromPlayer then v.playerT, v.promise = now(), true
    elseif v.playerT and (v.askT or 0) < v.playerT and now() - v.playerT < 20 then
        return "error: never mind - you agreed to something else meanwhile"
    end
    if not fromPlayer then v.promise = nil end
    call.name = CALL_ALIAS[call.name] or call.name
    local f = CALLS[call.name]
    if not f then return "error: no such function" end
    -- one task a turn: the turn is the lines this call answers (or the own-time question)
    local okKey, key = pcall(table.concat, type(call.lines) == "table" and call.lines or {}, ",")
    v.turnKey = (okKey and key or "?") .. "|" .. tostring(v.askT)
    if TASK_CALLS[call.name] and v.turnTask == v.turnKey and v.task then
        if v.queued or v.focus ~= "calm" then
            return ("error: one task and one queued after it a turn. You are already %s; you will be asked again when it is done. Reply with nothing more."):format(v.task.label)
        end
        v.queued = {name = call.name, args = type(call.args) == "table" and call.args or {}}
        v.final = true
        print(("[AI Villagers] %s: queued %s after %s"):format(tostring(v.name), tostring(call.name), tostring(v.task.label)))
        return ("ok: queued - it starts when you are done %s. That is your turn: no more calls (an empty reply is right)."):format(v.task.label)
    end
    if TASK_CALLS[call.name] then v.queued = nil end              -- (a new task of a new turn: what was queued is off)
    if v.frozen then return "error: you can't move now" end
    if v.focus == "combat" and not IN_DANGER[call.name] and not (call.name == "craft") then
        return "error: not now - you are in danger. Deal with it first: attack, flee, eat, equip, or go_to the fire"
    end
    -- IN THE DARK only what brings light is taken: a task of another kind would take the place of its run for the
    -- light (live run 8: "gather grass" did, and Charlie had her 6 s later)
    if DARK_REFUSED[call.name] and TheWorld.state.isnight and inst.components.aivneeds:InDark() then
        return "error: not now - you are in the dark, and Charlie strikes within seconds. Only light helps: go_to (a fire, the camp, someone who carries light), craft (a torch, a campfire), equip (a torch)"
    end
    v.final = nil
    local ok, r = pcall(f, inst, type(call.args) == "table" and call.args or {})
    if not ok then
        print("[AI Villagers] " .. tostring(call.name) .. ": " .. tostring(r))
        return "error: that did not work"
    end
    -- (the server's log has what each villager decided and how it went: the only way to see, afterwards, what a
    --  village on a server of its own was doing - the user, 2026-11-17: "I don't see them talking at all")
    do
        local a = call.args
        local what = type(a) == "table" and (a.what or a.item or a.food or a.place or a.who or a.target or a.text) or ""
        print(("[AI Villagers] %s: %s %s -> %s"):format(tostring(v.name), tostring(call.name), tostring(what):sub(1, 60), tostring(r):sub(1, 80)))
    end
    -- (its last actions, each with its why: an action that began or was done - not what was refused)
    if type(r) == "string" and r:sub(1, 3) == "ok:" and not NO_WHY[call.name] then
        local a = type(call.args) == "table" and call.args or {}
        local began = v.task ~= nil and v.task.act == nil
        local what = began and v.task.label
            or (call.name .. " " .. tostring(a.what or a.item or a.food or a.place or a.who or a.target or a.to or a.from or a.message or "")):gsub("%s+$", "")
        local e = Memory.acted(inst, what, a.why, began)
        if began then v.task.act = e end
    end
    if v.danger then v.danger.chose = call.name end
    -- (what it started for someone who asked is a promise: its own time does not interrupt it)
    if v.promise then
        v.promise = nil
        if v.task then v.task.promised = true end
    end
    -- (the same call failing again and again: it is told to try something else, and asked less often)
    local ca = call.args or {}
    local key = call.name .. "|" .. tostring(ca.what or ca.item or ca.food or ca.place or ca.who or ca.target or "")
        .. (ca.using and ("|" .. tostring(ca.using)) or "")
        .. (ca.direction and ("|" .. tostring(ca.direction):upper()) or "")     -- (another way is another try)
        .. (type(ca.ingredients) == "table" and ("|" .. table.concat(ca.ingredients, ",")) or "")
    if type(r) == "string" and r:sub(1, 5) == "error" then
        v.failKey, v.failN = key, (v.failKey == key and (v.failN or 0) or 0) + 1
    elseif v.task then
        v.task.key = key
        if v.failKey == key and (v.failN or 0) >= 2 and now() - (v.failT or 0) < 120 then
            T.stop(inst)
            M.tag(inst)
            return "error: you tried exactly that just now and it did not work (" .. tostring(v.failWhy) .. "). Do something different: ask someone, explore, or another task"
        end
    end
    M.tag(inst)
    return r
end

-- ---------------------------------------------------------------------------------------------------- the agent

function M.criteria(inst)
    local v = inst.aiv
    return {
        {name = "topic", description = v.name .. " is the topic: someone talks to them or about them, asks them something, gives them an order or a request, or goes on with a conversation with them"},
        {name = "interest", description = "it is about something " .. v.name .. " cares for: " .. v.person.loves},
        {name = "wellbeing", description = "it is about danger, someone hurt or in trouble, a call for help, food, fire, the night"},
        {name = "ended", description = "the conversation with " .. v.name .. " just ended: goodbyes, 'that's all', 'never mind', 'go away'"},
    }
end

local function named(text, name)
    local t, n = " " .. tostring(text):lower() .. " ", tostring(name):lower()
    local i = 1
    while true do
        local a, b = t:find(n, i, true)
        if not a then return false end
        if not t:sub(a - 1, a - 1):find("%w") and not t:sub(b + 1, b + 1):find("%w") then return true end
        i = a + 1
    end
end
M.named = named

-- A LINE TO ALL who hear it (the user, 2026-11-19: "anyone", "everyone" etc. "should all trigger everyone"): one of
-- these as a word of its own
M.ALL_WORDS = {"everyone", "everybody", "anyone", "anybody", "all of you", "you all", "y'all"}
local function toAll(text)
    for _, w in ipairs(M.ALL_WORDS) do if named(text, w) then return true end end
    return false
end
M.toAll = toAll
-- A YELL is to all who hear it too - unless it names villagers: then it is theirs (the user, 2026-11-19: "if a
-- villager yells, that should also have the same effect as saying everyone", "unless the yell contains names")
local function yellToAll(text, mode)
    if mode ~= "y" then return false end
    for _, o in ipairs(Village.list()) do
        if o.aiv and named(text, o.aiv.name) then return false end
    end
    return true
end
M.yellToAll = yellToAll

-- a scored turn: answer it?
function M.judge(inst, scores, info)
    local v = inst.aiv
    local text = table.concat(info.text or {}, "\n")
    local sc = (scores.topic or 0) + (scores.interest or 0) * 0.4 + (scores.wellbeing or 0) * 0.5
    local yelled = M.yelled and now() - M.yelled.t < 15 and text:find(M.yelled.text, 1, true) ~= nil
    if named(text, v.name) or toAll(text) or yelled then sc = sc + 0.5 end
    -- (Proximity Comms API 6: a line heard from too far comes with squares for the words not made out. Mostly
    --  squares, there is little to answer: it counts for half)
    local _, squares = text:gsub("⬚", "")
    local _, letters = text:gsub("%w", "")
    if squares > letters then sc = sc * 0.5 end
    local t = now()
    for _, uid in ipairs(info.from or {}) do
        if v.talked[uid] and t - v.talked[uid] < 30 then sc = sc + 0.3 break end
    end
    if v.focus == "combat" then sc = sc - 0.4 end                    -- (in a fight it has no ear for chatter)
    local recent = 0
    for _, s in ipairs(v.lines) do if t - s < 20 then recent = recent + 1 end end
    sc = sc - math.max(0, recent - 1) * 0.25
    sc = sc + (v.person.chatty - 0.5) * 0.2
    if (scores.ended or 0) >= 0.6 then return false, sc end
    return sc >= 0.9, sc
end

function M.define(inst)
    local P = M.api()
    local v = inst.aiv
    if not P or not v or v.gone then return false end
    local scoring = M.scoring()
    local def = {
        persona = M.persona(inst),
        name = v.name,
        entity = inst,
        hears = (v.frozen or v.dead) and "none" or (scoring and "near" or (C.hears == "near" and "near" or "engaged")),
        mode = v.mode or "speak",
        functions = M.functions(),
        max_words = math.floor(8 + 14 * v.person.chatty + 0.5),
        state = function() return S.state(inst) end,
        -- (the second result, true: this result ENDS the turn - Koetama 0.5.16's "final", through a Proximity Comms that
        --  passes it on: no follow-up request after a task is started. Older ones ignore it and ask again as before)
        onCall = function(call)
            local r = M.onCall(inst, call)
            local final = inst.aiv ~= nil and inst.aiv.final == true and type(r) == "string" and r:sub(1, 3) == "ok:"
            if inst.aiv then inst.aiv.final = nil end
            return r, final or nil
        end,
        -- (the most requests in a turn - the user, 2026-11-18: "default response max limit should be 10": with
        --  three, a journal entry, a pin and goals left no request for the task itself)
        max_rounds = math.max(1, math.min(16, math.floor(tonumber(C.rounds) or 10))),
        onReply = function(text, info) M.onReply(inst, text, info) end,
        onSay = function(text) return M.onSay(inst, text) end,
        onError = function(code, why) M.onError(inst, code, why) end,
    }
    if scoring then
        def.criteria = M.criteria(inst)
        def.onScores = function(scores, info)
            local ok, ans = pcall(M.judge, inst, scores, info)
            return ok and ans or false
        end
    end
    -- (a villager's line reaches the other villagers through M.onSaid - what was said to it or near it comes with
    --  its next decision, or at once when it was spoken to. Not through Koetama's hearing of agents: that asked the
    --  model to score every line for every listener - live run 5: half the run's tokens)
    return P.agent(v.id, def)
end

function M.remove(inst)
    local P = M.api()
    local v = inst.aiv
    if P and v and not v.gone then P.agent(v.id, nil) end
    if v then v.gone = true end
end

-- (Proximity Comms' onSay, when it has it) a reply before it is said: the model's ways of "saying nothing" aloud
-- ("NO", "(NO words)", "NO WORDS.", "...", "*silence*" - seen with the real model, each one heard and scored by the
-- others) are dropped; its own name as a label ("Willow: ...") is cut off
function M.onSay(inst, text)
    local v = inst.aiv
    local s = tostring(text):gsub("^%s+", ""):gsub("%s+$", "")
    local name = v and v.name or ""
    if name ~= "" and s:sub(1, #name + 1):lower() == name:lower() .. ":" then s = s:sub(#name + 2):gsub("^%s+", "") end
    local bare = s:lower():gsub("[%p%s]", "")
    if bare == "" or bare == "no" or bare == "nowords" or bare == "none" or bare == "silence" or bare == "nothing"
        or bare == "noreply" or bare == "nowordsonlythecall" or bare == "saysnothing" or bare == "empty" then
        if v then v.pending = nil end
        return false
    end
    print(("[AI Villagers] %s says: %s"):format(name, s:sub(1, 160)))
    if s ~= text then return s end
    return nil
end

function M.onReply(inst, text, info)
    local v = inst.aiv
    if not v then return end
    count(info and info.tokens)
    local t = now()
    v.pending, v.answered, v.unanswered = nil, t, 0
    v.lines[#v.lines + 1] = t
    while #v.lines > 8 do table.remove(v.lines, 1) end
    for _, uid in ipairs(info and info.from or {}) do v.talked[uid] = t end
    if not (info and info.from and #info.from > 0) then v.ownLineT = t end      -- (a line of its own accord)
    if v.danger and not v.danger.chose then v.danger.chose = "spoke" end
    if inst:IsValid() and not inst.components.health:IsDead() then
        local words = 0
        for _ in tostring(text):gmatch("%S+") do words = words + 1 end
        inst:PushEvent("aiv_talk", {time = math.max(1.2, math.min(6, 0.6 + words * 0.3))})
    end
end

function M.onError(inst, code, why)
    local v = inst.aiv
    if v then v.pending = nil end
    -- (in the server's log, not more than once in 20 s each: an unanswered villager just stands about, and nothing
    --  else says why)
    if v and now() - (v.errSaid or -1000) > 20 then
        v.errSaid = now()
        print(("[AI Villagers] %s got no answer: %s%s"):format(v.name, tostring(code), why and (" (" .. tostring(why) .. ")") or ""))
    end
    if code == "budget" then M.budgetUntil = now() + 600 end
end

-- ---------------------------------------------------------------------------------------------------- listening

-- it stops what it does for a moment and faces whoever speaks to it (its task goes on after)
function M.listen(inst, speaker)
    local v = inst.aiv
    if not v or v.frozen or v.dead or v.focus == "combat" then return end
    v.holdUntil = now() + C.LISTEN_FOR
    v.listenTo = speaker
    T.halt(inst)
    if speaker and speaker:IsValid() and not inst.sg:HasStateTag("busy") then
        inst:ForceFacePoint(speaker.Transform:GetWorldPosition())
    end
end

-- (the world's proxcomms_said) a line was said: the villagers named in it, within earshot, listen
function M.onSaid(data)
    if type(data) ~= "table" or type(data.text) ~= "string" or not data.x then return end
    local speaker = data.player
    if not speaker and data.agent then
        for _, o in ipairs(Village.list()) do if o.aiv.id == data.agent then speaker = o break end end
        -- (its name tag is put away while its speech bubble is up: the bubble stands where the tag does, and the
        --  two were written over each other - seen in the Workshop page's pictures, 2026-12-03. As long as
        --  Proximity Comms shows a bubble: 2.5 s and 0.1 s a letter, 12 s at most)
        if speaker and speaker.aiv then
            local life = math.min(12, 2.5 + #data.text * 0.1) + 0.3
            speaker.aiv.bubbleT = now() + life
            M.tag(speaker)
            speaker:DoTaskInTime(life + 0.1, function(i) if i:IsValid() and i.aiv then M.tag(i) end end)
        end
    end
    local reach = tonumber(data.reach) or tonumber(data.range) or C.EARSHOT     -- (as far as it is audible at all)
    if data.player and yellToAll(data.text, data.mode) then M.yelled = {text = data.text, t = now()} end
    local clear = tonumber(data.range) or reach
    local sname = speaker and S.nameOf(speaker)
    for _, o in ipairs(Village.list()) do
        local d2 = o:GetDistanceSqToPoint(data.x, 0, data.z)
        -- A VILLAGER'S LINE, HEARD BY A VILLAGER: clear within its range, in pieces beyond it (squares for the words
        -- not made out), nothing past its reach. Spoken to by name, or with a word for all (M.ALL_WORDS): it is told at once and may answer (C.chatter
        -- answers in half a minute, so two of them don't go on for ever); else it overheard it, and knows with its
        -- next decision.
        local ov = o.aiv
        if data.agent and speaker and o ~= speaker and sname and d2 < reach * reach and (tonumber(C.chatter) or 0) > 0
            and ov and not ov.dead and not ov.frozen then
            local text = data.text:gsub("%s+", " "):sub(1, 220)
            if d2 > clear * clear then
                local k = 0
                text = text:gsub("%S+", function(w) k = k + 1 return (k % 2 == 0) and "⬚" or w end)
            end
            local all = toAll(data.text) or yellToAll(data.text, data.mode)
            if named(data.text, ov.name) or all then
                local t = now()
                ov.chatT = ov.chatT or {}
                while ov.chatT[1] and t - ov.chatT[1] > 30 do table.remove(ov.chatT, 1) end
                local may = #ov.chatT < C.chatter * (M.idle(ov) and 2 or 1) and ov.focus ~= "combat"
                ov.spokenTo = {name = sname, t = t}
                M.told(o, ('%s said to %s: "%s"'):format(sname, named(data.text, ov.name) and "you" or "everyone in earshot, you among them", text), may, false)
            else
                local line = ('You overheard %s: "%s"'):format(sname, text)
                local n = 0
                for i = #ov.news, 1, -1 do
                    if ov.news[i]:sub(1, 14) == "You overheard " then
                        n = n + 1
                        if n >= 2 then table.remove(ov.news, i) end
                    end
                end
                ov.news[#ov.news + 1] = line
                while #ov.news > 8 do table.remove(ov.news, 1) end
            end
        end
        if o ~= speaker and (named(data.text, o.aiv.name) or toAll(data.text) or yellToAll(data.text, data.mode)) and d2 < C.EARSHOT * C.EARSHOT then
            M.listen(o, speaker)
        end
        -- (and whoever hears one who knows the camp, clearly, knows it from then on: the village split in both long
        --  runs - told only within 12 m of one another, and at the founding)
        if data.agent and speaker and speaker.aiv and o ~= speaker and d2 <= clear * clear and Village.camp()
            and speaker.aiv.mem.knowsCamp and not o.aiv.mem.knowsCamp and not o.aiv.dead then
            o.aiv.mem.knowsCamp = true
            M.told(o, ("%s told you where the village's camp is"):format(sname), false)
        end
        -- (whoever hears a voice knows where it came from: a shout is the way to be found)
        if o ~= speaker and sname and d2 < reach * reach then
            Memory.sawPerson(o, sname, data.x, data.z)
            -- (and for the next while its state says where the voice came from - the user, 2026-11-17: "They have
            --  to know the direction of where the speakers are ... if it's audible to them at all")
            o.aiv.heard = o.aiv.heard or {}
            o.aiv.heard[sname] = {x = data.x, z = data.z, t = now()}
        end
    end
end

-- ---------------------------------------------------------------------------------------------------- events

-- something it should know. urgent: it is asked to decide at once (danger); else it waits for its next decision
function M.told(inst, text, urgent, remember)
    local v = inst.aiv
    if not v or v.gone or v.dead then return end
    for _, e in ipairs(v.news) do if e == text then return end end
    v.news[#v.news + 1] = text
    while #v.news > 8 do table.remove(v.news, 1) end
    if remember ~= false then Memory.add(inst, text) end
    if urgent then v.urgent = true end
    v.due = true
end

-- news for those who can know of it: the villagers within earshot of this one (then(o) for each)
function M.tellNear(inst, text, then_)
    for _, o in ipairs(Village.list()) do
        if o ~= inst and not o.aiv.dead and o:IsNear(inst, C.EARSHOT) then
            M.told(o, text, false)
            if then_ then then_(o) end
        end
    end
end

function M.tellAll(text, but)
    for _, o in ipairs(Village.list()) do
        if o ~= but then M.told(o, text, false) end
    end
end

-- WATER BETWEEN, and no way round it on foot, to someone it follows or something it fights (the brain's RoundNode):
-- it stops, and is told why - it does not stand at the shore
function M.cutOff(inst, e, what)
    local v = inst.aiv
    if not v then return end
    local name = S.nameOf(e)
    local person = e:HasTag("player") or e:HasTag("aivillager")
    if what == "fight" then
        inst.components.combat:DropTarget()
        v.kite = nil
        v.news[#v.news + 1] = ("You broke off the fight with %s%s: water lies between you, and there is no way round it on foot within %d m."):format(
            person and "" or "the ", name, S.FLOOD_TILES * 4)
    else
        v.chase = nil
        inst.components.follower:SetLeader(nil)
        v.news[#v.news + 1] = ("You stopped following %s%s: water lies between you, and there is no way round it on foot within %d m."):format(
            person and "" or "the ", name, S.FLOOD_TILES * 4)
    end
    v.due = true
end

function M.taskEnded(inst, task, text, failed)
    local v = inst.aiv
    if task.silent then return end                              -- (a step of its own body's: nothing to tell or decide)
    if task.act then task.act.state = (failed and "it did not work: " or "done: ") .. tostring(text):sub(1, 160) end
    v.due = true
    v.lastFailed = failed and true or false
    if failed then
        v.failKey, v.failN = task.key, (v.failKey == task.key and (v.failN or 0) or 0) + 1
        v.failT, v.failWhy = now(), text
    else v.failN = 0 end                                     -- (anything that worked: it is asked at the usual pace again)
    if task.kind == "talk" and not failed then
        v.urgent = true                                       -- (they stand there waiting: it speaks at once)
        v.news[#v.news + 1] = text
    else
        v.news[#v.news + 1] = (failed and "It did not work: " or "Done: ") .. text .. "."
    end
    while #v.news > 6 do table.remove(v.news, 1) end
    if not failed and task.kind ~= "go" and task.kind ~= "wait" and task.kind ~= "eat" and task.kind ~= "talk" then Memory.add(inst, text) end
    -- THE QUEUED TASK starts now, when the one before it worked and nothing presses; else it is off, and said so
    local q = v.queued
    if q then
        v.queued = nil
        if failed or v.focus == "combat" or v.urgent then
            v.news[#v.news + 1] = ("(What you had queued after it, %s, is off.)"):format(q.name)
        else
            v.queueing = true
            local ok, r = pcall(CALLS[q.name], inst, q.args)
            v.queueing = nil
            v.final = nil
            if ok and type(r) == "string" and r:sub(1, 3) == "ok:" and v.task then
                v.task.act = Memory.acted(inst, v.task.label, q.args.why, true)
                v.task.queued = true
                v.due = false                                    -- (it goes on by itself: asked when this one ends)
                print(("[AI Villagers] %s: queued %s -> started (%s)"):format(tostring(v.name), q.name, tostring(v.task.label)))
            else
                v.news[#v.news + 1] = ("What you had queued, %s, did not start: %s"):format(q.name,
                    (tostring(r):gsub("^error: ", ""):gsub(" That is your turn.*", "")))
                print(("[AI Villagers] %s: queued %s -> %s"):format(tostring(v.name), q.name, tostring(r):sub(1, 90)))
                v.due = true
            end
        end
    end
    M.tag(inst)
end


local function hpPct(inst) return math.floor(inst.components.health:GetPercent() * 100 + 0.5) end

-- the others near see one of them attacked or hunted (once per attacker and victim every 20 s): to help or not is
-- theirs to choose
function M.witness(inst, a)
    local v = inst.aiv
    local t = now()
    local name = S.nameOf(a)
    local x, y, z = inst.Transform:GetWorldPosition()
    for _, o in ipairs(Village.list()) do
        local ov = o.aiv
        if o ~= inst and o ~= a and not ov.dead and not ov.frozen and o:IsNear(inst, C.WITNESS) then
            local key = v.name .. "<" .. name
            if not ov.hitTold[key] or t - ov.hitTold[key] > 20 then
                ov.hitTold[key] = t
                local ox, _, oz = o.Transform:GetWorldPosition()
                M.told(o, ("%s is being attacked by %s, %d m %s of you (%s's health: %d%%)"):format(v.name, name,
                    math.floor(math.sqrt(o:GetDistanceSqToInst(inst)) + 0.5), S.dir(x - ox, z - oz), v.name, hpPct(inst)), true)
            end
        end
    end
end

function M.onAttacked(inst, data)
    local v = inst.aiv
    if not v or v.dead then return end
    local t = now()
    v.hitT = t
    if v.task and v.task.kind == "rest" then T.stop(inst) end      -- (nobody sits through a bite)
    local a = data and data.attacker
    if a and a:IsValid() then
        v.hitBy[a] = t
        v.lastAttacker = a
        local name = S.nameOf(a)
        -- (already fighting or fleeing this one by its own choice: asked again only when it has lost a fifth of its
        --  health since it last decided - not at every blow)
        local chosen = (inst.components.combat.target == a or (v.flee and v.flee.from == a))
        local hp = inst.components.health:GetPercent()
        if not chosen or (v.askHp or 1) - hp >= 0.2 then
            if not v.hitTold[name] or t - v.hitTold[name] > 10 then
                v.hitTold[name] = t
                M.told(inst, ("%s hit you (your health: %d%%)"):format(name, hpPct(inst)), true)
            end
        end
        if not v.danger or v.danger.ent ~= a then v.danger = {ent = a, t = t} end
        M.witness(inst, a)
    else
        local cause = data and data.cause or nil
        if not v.hitTold.dark or t - v.hitTold.dark > 15 then
            v.hitTold.dark = t
            M.told(inst, ("Charlie struck you in the dark (your health: %d%%): the next blow may kill - get to light"):format(hpPct(inst)), true)
        end
    end
end

-- Charlie is heard a moment before she strikes (the players' warning sound): the last chance to get to light
function M.onGrue(inst)
    local v = inst.aiv
    if not v or v.dead or v.frozen then return end
    local t = now()
    if v.hitTold.grue and t - v.hitTold.grue < 12 then return end
    v.hitTold.grue = t
    M.told(inst, "You hear Charlie close in the dark", true, false)
end

-- a shadow creature has come for it (its sanity is gone)
function M.onShadow(inst, data)
    local v = inst.aiv
    if not v or v.dead or v.frozen then return end
    M.told(inst, "Your mind is going: a shadow creature has come for you. They hunt you until your sanity is back", true)
end

function M.onDeath(inst, data)
    local v = inst.aiv
    if not v or v.dead then return end
    v.dead = true
    T.stop(inst)
    local by = data and data.afflicter and S.nameOf(data.afflicter) or nil
    print(("[AI Villagers] %s died (%s)"):format(tostring(v.name), tostring(by or (data and data.cause) or "?")))
    M.tellNear(inst, ("%s died%s."):format(v.name, by and (", killed by " .. by) or ""))
    Village.all[inst] = nil
    M.remove(inst)
    M.tag(inst)
end

-- a player handed it something (the trader component)
function M.onGiven(inst, giver, item)
    local n = item.components.stackable and item.components.stackable:StackSize() or 1
    M.told(inst, ("%s gave you %s%s"):format(S.nameOf(giver), S.nameOf(item), n > 1 and (" x" .. n) or ""), false)
    inst.aiv.urgent = true                                  -- (a word of thanks is due while they stand there)
end

-- ---------------------------------------------------------------------------------------------------- deciding

local function ask(inst, text)
    local P = M.api()
    local v = inst.aiv
    if not P then return end
    v.pending = now()
    v.lastThink = v.pending
    v.due, v.urgent = false, false
    v.news = {}
    v.askHp = inst.components.health:GetPercent()
    v.askT = v.pending
    M.requests = M.requests + 1
    P.event(v.id, text)
end

-- the names of those who would hear a spoken line
local function inEarshot(inst)
    local x, y, z = inst.Transform:GetWorldPosition()
    local out = {}
    for _, p in ipairs(AllPlayers) do
        if p:IsValid() and not p:HasTag("aivobserver") and p:GetDistanceSqToPoint(x, y, z) < C.EARSHOT * C.EARSHOT then
            out[#out + 1] = p.name or "someone"
        end
    end
    for _, o in ipairs(Village.list()) do
        if o ~= inst and not o.aiv.dead and not o.aiv.frozen and o:GetDistanceSqToPoint(x, y, z) < C.EARSHOT * C.EARSHOT then
            out[#out + 1] = o.aiv.name
        end
    end
    return out
end

-- nothing in hand: no task, or only waiting or resting (the time for a meeting)
function M.idle(v)
    return v.focus ~= "combat" and (not v.task or v.task.kind == "wait" or v.task.kind == "rest")
end

function M.thinkText(inst)
    local v = inst.aiv
    local news = table.concat(v.news, " ")
    local f = v.focus
    if f == "combat" then
        local help = #inEarshot(inst) > 0 and " Others are near: a few words to them (or shout) can bring help." or ""
        local what = "Fight (attack), run (flee), or heal (eat)"
        if inst.components.aivneeds:InDark() then
            -- (Charlie can't be fought: only light helps)
            what = "You are in the dark and Charlie can't be fought: get to light (go_to fire), take a torch in hand (equip, or craft one), or light a campfire (craft)"
                .. ((S.facts(inst).threats or 0) > 0 and " - and there are threats too: fight or flee" or "")
        elseif inst.components.burnable and inst.components.burnable:IsBurning() then
            what = "You are on fire: run"
        end
        return ("[DANGER - decide now.] %s %s: one call, at most a few words.%s"):format(news, what, help)
    end
    local N = inst.components.aivneeds
    local press = {}
    if N:HungerPercent() < C.STARVING then press[#press + 1] = "You are starving."
    elseif N:HungerPercent() < C.HUNGRY then press[#press + 1] = "You are hungry." end
    if N:InDark() then press[#press + 1] = "You are in the dark." end
    local tmp = N:Temp()
    if tmp == "freezing" then press[#press + 1] = "You are freezing." end
    if tmp == "overheating" then press[#press + 1] = "You are overheating." end
    local _, soggy = N:Wetness()
    if soggy then press[#press + 1] = "You are wet." end
    if inst.components.health:GetPercent() < C.HURT then press[#press + 1] = "You are hurt." end
    -- (what lies near and is worth having before an animal has it, or the fire: said each time, the nearest first)
    do
        local x, y, z = inst.Transform:GetWorldPosition()
        local byName, order = {}, {}
        for _, e in ipairs(TheSim:FindEntities(x, y, z, C.FOCUS[f] and C.FOCUS[f].radius or 16, nil, {"INLIMBO", "FX", "NOCLICK", "DECOR"})) do
            if S.important(e) and not S.outOfReach(e) then
                local n = S.nameOf(e)
                local d = math.sqrt(inst:GetDistanceSqToInst(e))
                if not byName[n] then byName[n] = d; order[#order + 1] = n elseif d < byName[n] then byName[n] = d end
            end
        end
        if #order > 0 then
            table.sort(order, function(a, b) return byName[a] < byName[b] end)
            local t = {}
            for i = 1, math.min(4, #order) do t[i] = ("%s %d m"):format(order[i], math.floor(byName[order[i]] + 0.5)) end
            press[#press + 1] = ("Lying on the ground near you: %s. What lies there is taken by animals, spoils or burns: pick up what matters before other work (gather)."):format(table.concat(t, ", "))
        end
    end
    -- (a fire burns near and it carries what a fire makes better, or makes food at all: said each time, with the fire)
    do
        local names, seen = {}, {}
        local I = inst.components.inventory
        for _, it in ipairs(S.slots(inst)) do
            if it and not seen[it.prefab] and S.cookedNote(inst, it) then
                seen[it.prefab] = true
                if #names < 5 then names[#names + 1] = S.nameOf(it) end
            end
        end
        local fire = #names > 0 and T.firePlace(inst, {skip = {}}, true)
        if fire then
            press[#press + 1] = ("A fire burns %d m from you and you carry food it cooks (%s): cook it before you eat it (cook)."):format(
                math.floor(math.sqrt(inst:GetDistanceSqToInst(fire)) + 0.5), table.concat(names, ", "))
        end
    end
    local W = TheWorld.state
    if #v.mem.goals == 0 and f == "calm" then press[#press + 1] = "You have set no goals." end
    local head = f == "alert" and "[Something needs your attention.]" or "[Your own time - nobody asked you anything.]"
    local doing = v.task and ("You are " .. v.task.label .. " (a new call replaces it; no call: you carry on).")
        or "You have no task."
    local near = inEarshot(inst)
    -- (every line said aloud costs requests: each listener's model is asked about it. On their own time they may
    --  speak once in C.OWN_LINE_EVERY s, and only when there is a need - with the real model, told "you may say one
    --  line", all three spoke at every turn: 25 lines in three minutes)
    local quiet
    if v.spokenTo and now() - v.spokenTo.t < 40 then
        -- (someone spoke to it: it may answer, whatever it said a moment ago)
        quiet = ("%s spoke to you: answer in one or two short lines that start with \"%s,\" - along with your call."):format(v.spokenTo.name, v.spokenTo.name)
        head = "[" .. v.spokenTo.name .. " spoke to you.]"
        v.chatT = v.chatT or {}
        v.chatT[#v.chatT + 1] = now()
        v.spokenTo = nil
    elseif #near > 0 and M.idle(v) and now() - (v.ownLineT or -1000) >= C.MEET_LINE_EVERY then
        -- (the user, 2026-11-19: "if they are waiting or have nothing to do (e.g. at night), they should be nudged to
        --  have meetings and discuss plans")
        -- (as the user worded it, the same day: "too prescriptive. Just say consider discussing plans and sharing
        --  important knowledge with others, or reviewing your goals")
        quiet = ("You have nothing in hand and %s in earshot: consider discussing plans and sharing important knowledge with them, or reviewing your goals."):format(
            table.concat(near, ", ") .. (#near == 1 and " is" or " are"))
    elseif #near > 0 and now() - (v.ownLineT or -1000) >= C.OWN_LINE_EVERY then
        quiet = "In earshot: " .. table.concat(near, ", ") .. ". You may talk to them now, along with your call: one or two short lines starting with a name - what you found, what you plan, a question, how your day goes."
    elseif #near > 0 then
        quiet = "You spoke a moment ago: no words now (leave your reply empty), only the call."
    else
        quiet = "Nobody is in earshot: say nothing (leave your reply empty), only the call."
        if M.idle(v) then quiet = quiet .. " You have nothing in hand: consider reviewing your goals." end
    end
    return ("%s %s %s %s What do you do next? Choose with one function call - or two task calls in the same reply: the second is queued and starts by itself when the first is done. (pin_place, journal and set_goals take no time and are not those calls: use them first when there is something worth keeping.) %s"):format(head, news, doing,
        table.concat(press, " "), quiet):gsub("%s+", " ")
end

-- (the pace's decisions a minute are for a village of three; more villagers, as many more decisions)
function M.perMinute()
    local p = C.PACE[C.pace] or C.PACE.lively
    local alive = 0
    for _, inst in ipairs(Village.list()) do
        if inst.aiv and not inst.aiv.dead and not inst.aiv.frozen and not inst.components.health:IsDead() then alive = alive + 1 end
    end
    return p.perMinute * math.max(1, alive / 3)
end
local function paceOk()
    local per = M.perMinute()
    if per <= 0 then return false end
    local t = now()
    while M.thinks[1] and t - M.thinks[1] > 60 do table.remove(M.thinks, 1) end
    return #M.thinks < per
end

-- acting on its own when its AI gave no answer to a danger in time: the brave fight back, the others run
local function reflex(inst)
    local v = inst.aiv
    local d = v.danger
    if not d then return end
    local t = now()
    if not d.ent:IsValid() or (d.ent.components.health and d.ent.components.health:IsDead()) or t - d.t > 30 then
        v.danger = nil
        return
    end
    if d.chose or t - d.t < M.DECIDE then return end
    d.chose = "reflex"
    if v.task and (v.task.kind == "rest" or v.task.kind == "wait") then T.stop(inst) end
    local hp = inst.components.health:GetPercent()
    if hp >= C.BADLY_HURT and v.person.brave >= 0.5 and not (d.ent:HasTag("player") and v.person.brave < 0.8) then
        inst.components.combat:SetTarget(d.ent)
    else
        M.startFlee(inst, d.ent)
    end
end

-- the text over its head: its name and what it does (or why it stands still)
function M.tag(inst)
    local v = inst.aiv
    if not v or not inst.aivtag then return end
    local line
    if v.dead then line = ""
    elseif v.frozen == "budget" then line = "Koetama's AI budget ran out"
    elseif v.frozen then line = "Koetama not detected"
    else line = T.doing(inst) or "" end
    local s = C.tags and (v.name .. (line ~= "" and ("\n" .. line) or "")) or ((v.frozen and not v.dead) and (v.name .. "\n" .. line) or "")
    if v.bubbleT and now() < v.bubbleT and not v.frozen then s = "" end
    if inst.aivtag:value() ~= s then inst.aivtag:set(s) end
    if inst.aivstat and inst.components.hunger and inst.components.sanity then
        local h, hu, sa = inst.components.health, inst.components.hunger, inst.components.sanity
        local st = ("%d %d %d %d %d %d"):format(math.ceil(h.currenthealth), math.ceil(h.maxhealth), math.ceil(hu.current),
            math.ceil(hu.max), math.ceil(sa.current), math.ceil(sa.max))
        if inst.aivstat:value() ~= st then inst.aivstat:set(st) end
    end
    if inst.aivinv then
        local p = M.pack(inst)
        if inst.aivinv:value() ~= p then inst.aivinv:set(p) end
    end
    if inst.aivmem then
        local m, pl = M.mindText(inst), M.placesText(inst)
        if inst.aivmem:value() ~= m then inst.aivmem:set(m) end
        if inst.aivplaces:value() ~= pl then inst.aivplaces:set(pl) end
        if inst.aivjournal then
            local j = M.journalText(inst)
            if inst.aivjournal:value() ~= j then inst.aivjournal:set(j) end
        end
    end
end

-- WHAT A VILLAGER HAS IN MIND, for a watcher's screen (the user, 2026-11-17: "can we see the markers + notes that are
-- put down by the villagers as well? it would be cool to debug"): its task, goals, notes to itself and its latest
-- diary lines, as text; and the places it remembers, with where they are (the Observer mod marks them on the map)
function M.mindText(inst)
    local v = inst.aiv
    if not v or not v.mem then return "" end
    local out = {}
    local function part(title, list, max)
        if #list == 0 then return end
        out[#out + 1] = title
        for i = math.max(1, #list - max + 1), #list do out[#out + 1] = "- " .. tostring(list[i]):sub(1, 110) end
    end
    -- (a goal's steps under it, each on its line)
    local goals = {}
    for _, g in ipairs(v.mem.goals or {}) do
        if type(g) == "table" then
            goals[#goals + 1] = tostring(g.text)
            for i, st in ipairs(g.steps or {}) do goals[#goals + 1] = ("   %d. %s"):format(i, st) end
        else goals[#goals + 1] = tostring(g) end
    end
    part("GOALS", goals, 30)
    -- (the journal is not here: it has its page - key J. The user, 2026-11-19: "hide the journal from the main page
    --  character follow mode ... it's duplicated on journal page")
    out[#out + 1] = ("JOURNAL: %d entries (the journal key, J, opens it)"):format(#(v.mem.notes or {}))
    part("LATELY", v.mem.events or {}, 5)
    return table.concat(out, "\n"):sub(1, 1500)
end

-- the whole journal for a watcher (the user, 2026-11-17: "I need to be able to see the journal in observer mode"):
-- an entry a line, numbered as the villager knows them
function M.journalText(inst)
    local v = inst.aiv
    if not v or not v.mem then return "" end
    local t = {}
    for i, e in ipairs(v.mem.notes or {}) do t[i] = ("%d. %s"):format(i, (tostring(e):gsub("[%c]", " "))) end
    return table.concat(t, "\n")
end

function M.placesText(inst)
    local v = inst.aiv
    if not v or not v.mem then return "" end
    local out = {}
    for _, p in ipairs(v.mem.pins or {}) do                     -- (its own pins first, with its words)
        out[#out + 1] = ("PIN %s%s|%d|%d"):format(p.name, p.note ~= "" and (": " .. p.note) or "", math.floor(p.x + 0.5), math.floor(p.z + 0.5))
    end
    return table.concat(out, ";"):sub(1, 2400)
end

-- what a villager carries, as one short string for a watcher's screen (the user, 2026-11-17: "I want to be able to see
-- the inventory of villagers when I am following them"): "slot|image|count|percent;..." - slot h, b or d for what is
-- held, worn on the body or on the head, else empty; percent only for things that wear out
function M.pack(inst)
    local inv = inst.components.inventory
    if not inv then return "" end
    local out = {}
    local function add(slot, item)
        if not (item and item:IsValid() and item.components.inventoryitem) then return end
        local c = item.components
        local image = c.inventoryitem.imagename or item.prefab
        local n = c.stackable and c.stackable:StackSize() or 1
        local pct = (c.finiteuses and c.finiteuses:GetPercent()) or (c.armor and c.armor:GetPercent())
            or (c.fueled and c.fueled:GetPercent()) or (c.perishable and c.perishable:GetPercent())
        out[#out + 1] = ("%s|%s|%d|%s"):format(slot, tostring(image):gsub("[|;]", ""), n, pct and tostring(math.floor(pct * 100 + 0.5)) or "")
    end
    local eq = inv.equipslots or {}
    add("h", eq[EQUIPSLOTS.HANDS])
    add("b", eq[EQUIPSLOTS.BODY])
    add("d", eq[EQUIPSLOTS.HEAD])
    for _, it in ipairs(S.slots(inst)) do add("", it) end
    return table.concat(out, ";"):sub(1, 900)
end

local function setFrozen(inst, why)
    local v = inst.aiv
    if v.frozen == why then return end
    local was = v.frozen
    v.frozen = why
    inst.components.aivneeds:SetPaused(why ~= nil)
    inst.components.health:SetInvincible(why ~= nil)
    if inst.components.temperature then
        if why then inst.components.temperature:SetTemp(25) else inst.components.temperature:SetTemp(nil) end
    end
    if why then
        T.stop(inst)
        v.flee = nil
        inst.components.combat:DropTarget()
        T.halt(inst)
    elseif was then
        v.due = true
        v.lastThink = now() - 1000 + v.person.order * 2      -- (they wake one after the other, not all at once)
    end
    M.define(inst)
    M.tag(inst)
end

-- one villager's second: its focus, its needs' news, its reflexes
local function second(inst, t, problem)
    local v = inst.aiv
    if v.dead or inst.components.health:IsDead() then return end
    setFrozen(inst, problem)
    if v.frozen then return end

    if v.flee and (t >= v.flee.untilT or not v.flee.from:IsValid()
        or (v.flee.from.components.health and v.flee.from.components.health:IsDead())) then
        v.flee = nil
        v.due = true
    end
    if v.chase then                                             -- (what it follows died, went, or got away)
        local c = v.chase
        local dead = not c:IsValid() or (c.components.health and c.components.health:IsDead())
        if dead or not inst:IsNear(c, 60) then
            v.chase = nil
            v.due = true
            M.told(inst, dead and "What you were following is gone" or ("The " .. S.nameOf(c) .. " you were following got away from you"), false, false)
        end
    end
    -- (the one it fights is out on the water: it can't get at it - three seconds of that and the fight is off)
    do
        local tg = inst.components.combat.target
        if tg and tg:IsValid() and S.outOfReach(tg) and inst:GetDistanceSqToInst(tg) > inst.components.combat:CalcAttackRangeSq(tg) + 1 then
            v.waterT = v.waterT or t
            if t - v.waterT > 3 then
                v.waterT = nil
                inst.components.combat:DropTarget()
                v.kite = nil
                M.told(inst, ("You can't get at the %s: it is on the water, out of reach on foot"):format(S.nameOf(tg)), false, false)
            end
        else v.waterT = nil end
    end
    if v.kite and not inst.components.combat.target then v.kite = nil end
    S.sample(inst)
    local f = S.facts(inst)
    -- (fleeing into the night kills: once it is out of the light it turns back for the nearest fire by itself -
    --  seen in game: Woodie ran from two spiders 34 units into the dark and died there)
    if v.flee and f.dark then
        local fire = T.firePlace(inst, {skip = {}}, true)
        if fire then
            v.flee = nil
            T.start(inst, {kind = "go", ent = fire, where = "the fire", near = T.fireNear(inst, fire), label = "running back to the fire", max = 60})
            M.told(inst, "You ran out into the dark and turned back for the fire", false, false)
        end
    end
    local focus = S.focus(f)
    if focus ~= v.focus then
        local was = v.focus
        v.focus = focus
        if focus == "combat" then v.queued = nil end
        if focus == "combat" and was ~= "combat" then
            v.urgent, v.due = true, true
            local hunter
            local x, y, z = inst.Transform:GetWorldPosition()
            for _, e in ipairs(TheSim:FindEntities(x, y, z, C.THREAT_NEAR, {"_combat"}, {"INLIMBO"})) do
                local h, victim = S.hostile(inst, e)
                if h and victim == inst then hunter = e break end
            end
            if hunter then
                if #v.news == 0 then v.news[1] = ("%s is coming for you."):format(S.nameOf(hunter)) end
                M.witness(inst, hunter)
            elseif #v.news == 0 then v.news[1] = "You are in danger." end
        elseif was == "combat" then
            v.due = true
            v.news[#v.news + 1] = "The danger is over."
        end
    end
    -- needs crossing a line
    local N = inst.components.aivneeds
    local h = N:HungerPercent()
    if h < C.STARVING and not v.said.starving then v.said.starving = true; M.told(inst, ("You are starving (hunger %d%%)"):format(h * 100), true)
    elseif h < C.HUNGRY and not v.said.hungry then v.said.hungry = true; M.told(inst, ("You are getting hungry (hunger %d%%)"):format(h * 100), false)
    elseif h >= C.HUNGRY + 0.1 then v.said.hungry, v.said.starving = nil, nil end
    if f.dark then
        -- THE DARK REFLEX. Charlie strikes 5-10 s after the light goes and two blows kill; a model's answer and the
        -- walk take longer (seen with the real model, 2026-11-16: a torch burnt out, the camp fire had died, and all
        -- three were dead within half a minute, each still being asked). So, as a player's hand would: a torch in the
        -- pack is lit at once; else it runs for the nearest burning fire; else it makes a torch if it has the parts.
        -- Only with none of those is it left to its AI (which is told in any case).
        if not v.darkT or t - v.darkT > 3 then
            v.darkT = t
            local I = inst.components.inventory
            local torch = T.packItem(inst, function(i) return i.prefab == "torch" or i.prefab == "lantern" end)
            local did
            if torch then
                if I:GetEquippedItem(EQUIPSLOTS.HANDS) ~= torch then I:Equip(torch) end
                did = "You lit your " .. S.nameOf(torch) .. " by reflex: it burns down, so get to a fire"
            else
                local fire = T.firePlace(inst, {skip = {}}, true)
                if fire then
                    if not (v.task and v.task.dark) then
                        v.flee = nil
                        T.start(inst, {kind = "go", ent = fire, where = "the fire", near = T.fireNear(inst, fire), label = "running to the fire's light", max = 60, dark = true})
                    end
                    did = "You are running for the fire's light by reflex"
                elseif not R.missing(inst, AllRecipes.torch) then
                    if not (v.task and v.task.dark) then
                        T.start(inst, {kind = "craft", recipe = R.find("torch"), want = 1, label = "making: torch", dark = true})
                    end
                    did = "You are making a torch in a hurry (equip it)"
                else
                    -- (the nearest of the others who stands in light; else the camp it knows, if a fire burns there)
                    local best, bd
                    for _, o in ipairs(Village.list()) do
                        if o ~= inst and o.aiv and not o.aiv.dead and not o.components.health:IsDead() and o.components.aivneeds:Lit() then
                            local d = inst:GetDistanceSqToInst(o)
                            if d < 150 * 150 and (not bd or d < bd) then best, bd = o, d end
                        end
                    end
                    local camp = v.mem.knowsCamp and Village.camp()
                    if best then
                        if not (v.task and v.task.dark) then
                            T.start(inst, {kind = "go", ent = best, where = S.nameOf(best), near = 2.2, label = "running to " .. S.nameOf(best) .. "'s light", max = 60, dark = true})
                        end
                        did = ("You have no torch and see no fire: you are running to %s, who stands in light %d m off, by reflex"):format(S.nameOf(best), math.sqrt(bd))
                    elseif camp then
                        if not (v.task and v.task.dark) then
                            T.start(inst, {kind = "go", pos = Vector3(camp.x, 0, camp.z), where = "the camp", near = 3, label = "running for the camp", max = 60, dark = true})
                        end
                        did = "You have no torch and see no fire: you are running for the camp by reflex"
                    end
                end
            end
            if not v.said.dark then
                v.said.dark = true
                M.told(inst, "You are standing in the dark" .. (did and (". " .. did) or ": you have no torch and see no fire"), true, false)
            end
        end
    else
        v.said.dark, v.darkT = nil, nil
    end
    -- THE DAYLIGHT REFLEX (live run 4, 2026-11-19: Willow's torch, in her hand since the afternoon, was burnt out
    -- when night came). A torch burns whenever it is held; Charlie comes only at night. As a person puts a torch out
    -- when the sun is up: by day and dusk a burning torch in the hand goes back in the pack (the dark reflex lights
    -- it again the moment it is dark). Not in a fight (it is a weapon then), and said once.
    if not TheWorld.state.isnight and not TheWorld:HasTag("cave") and focus ~= "combat" then
        local held = inst.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if held and held.prefab == "torch" and held.components.burnable and held.components.burnable:IsBurning()
            and not inst.components.combat.target then
            inst.components.inventory:GiveItem(inst.components.inventory:Unequip(EQUIPSLOTS.HANDS))
            if not v.said.torchday then
                v.said.torchday = true
                M.told(inst, ("You put your torch back in your pack: it burns its fuel whenever it is in your hand (%d%% left), and it is not night"):format(
                    held.components.fueled and held.components.fueled:GetPercent() * 100 or 0), false, false)
            end
        end
    else v.said.torchday = nil end
    -- THE BODY'S REFLEXES AGAINST HEAT AND FLAMES (live runs 2 and 6, 2026-11-19: half their health lost to a camp
    -- fire's heat in a night; then three dead by two fires side by side - tasks kept on while they burned, and a
    -- dead man's pack ablaze under the others). As a person does without thinking:
    --   flames within 4.5 m (anything burning that is not a fire place): away from them, whatever it was doing;
    --   overheating (losing health): away from what heats it, whatever it was doing;
    --   only hot: a step back when it has nothing in hand.
    -- A step at night stays inside light (its own, or a fire's reach) - but flames don't wait for Charlie.
    if not v.flee and focus ~= "combat" and (not v.heatT or t - v.heatT > 2) and not (v.task and v.task.silent) then
        local x, y, z = inst.Transform:GetWorldPosition()
        local hot = f.overheating or N:Temp() == "hot"
        local wx, wz, w, flames, heaters = 0, 0, 0, 0, 0
        for _, e in ipairs(TheSim:FindEntities(x, y, z, 4.5, {"fire"}, {"INLIMBO", "campfire"})) do
            if e ~= inst and e.components.burnable and e.components.burnable:IsBurning() and not S.isFirePlace(e) then
                local ex, _, ez = e.Transform:GetWorldPosition()
                wx, wz, w, flames = wx + ex * 300, wz + ez * 300, w + 300, flames + 1
            end
        end
        -- (the user, 2026-11-19: "they still keep stepping back from the flame and not learning their lesson ... maybe
        --  they should just stay a bit away from flames by default. Whatever the case, they should not go back and
        --  forth to flames like that". The third long run: 50 steps back, nearly all straight after a task that ends at
        --  the fire - feeding it, cooking on it, making something beside it - where they then stood until their body
        --  was hot, stepped out, cooled and were sent in again. Now it is the SPOT that counts, not the body: with
        --  nothing in hand it does not stand where a fire heats past T.COOL, hot or not - unless it is cold itself)
        local tempWord = N:Temp()
        local chilled = tempWord == "cold" or tempWord == "freezing"
        do
            for _, e in ipairs(TheSim:FindEntities(x, y, z, 10, {"HASHEATER"}, {"INLIMBO"})) do
                local h = e.components.heater
                if h and e ~= inst and (not h.IsExothermic or h:IsExothermic()) then
                    local ok, val = pcall(h.GetHeat, h, inst)
                    local ex, _, ez = e.Transform:GetWorldPosition()
                    local fct = 1 - ((ex - x) ^ 2 + (ez - z) ^ 2) / 100
                    if ok and type(val) == "number" and val > 0 and fct > 0 then
                        wx, wz, w, heaters = wx + ex * val * fct, wz + ez * val * fct, w + val * fct, heaters + 1
                    end
                end
            end
        end
        -- (from heat only while the spot it stands on is itself too warm: a body takes a while to cool, and on a
        --  cool spot there is nothing more to step away from - tools/devtest/fireside.lua: it went on to 10 m)
        local warmHere = heaters > 0 and T.heatAt(inst, x, z) >= T.WARM
        local must = flames > 0 or (f.overheating and warmHere)
        if w > 0 and (must or (warmHere and not chilled and (not v.task or v.task.kind == "wait"))) then
            v.heatT = t
            local cx, cz = wx / w, wz / w
            local dx, dz = x - cx, z - cz
            local l = math.sqrt(dx * dx + dz * dz)
            if l < 0.3 then dx, dz, l = 1, 0, 1 end
            local step = flames > 0 and 5 or 2.5
            -- (from heat: as far as it takes to be cool by the same line the tasks stand at - T.COOL - so that the
            --  next go_to does not walk it back in, nor this step leave it still hot)
            if flames == 0 then
                for d = 1, 9, 0.5 do
                    if T.heatAt(inst, x + dx / l * d, z + dz / l * d) < T.COOL then step = d + T.FIRE_MARGIN break end
                end
            end
            -- (at night, away from heat only: the step must end in light - its own, or a fire's reach)
            local lit
            if TheWorld.state.isnight and flames == 0 then
                local held = inst.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
                local own = held and held.components.burnable and held.components.burnable:IsBurning()
                lit = function(px, pz)
                    if own then return true end
                    for _, e in ipairs(TheSim:FindEntities(px, 0, pz, 8.5, {"campfire"}, {"INLIMBO"})) do
                        local r = N.FireReach(e)
                        if r > 0 and e:GetDistanceSqToPoint(px, 0, pz) <= (r - 0.5) ^ 2 then return true end
                    end
                    return false
                end
            end
            local to = T.away(inst, cx, cz, step, lit)
            if to then
                local was = v.task and not v.task.silent and v.task.label
                if v.task then T.stop(inst) end
                T.start(inst, {kind = "go", pos = to, where = "a cooler spot", near = 0.8, label = flames > 0 and "getting out of the flames" or "stepping back from the heat",
                    max = 8, silent = true})
                local key = flames > 0 and "flamed" or "stepped"
                -- (leaving a warm spot with nothing in hand is no news: only flames, or a task broken off, are told)
                if (flames > 0 and not v.said[key]) or was then
                    v.said[key] = true
                    M.told(inst, ("%s%s"):format(was and ("You broke off " .. was .. ": ") or "",
                        flames > 0 and ("%d thing%s burning within 4 m of you: you are getting away from the flames (they burn whoever stands in them)"):format(flames, flames == 1 and " is" or "s are")
                        or ("you are stepping back from the heat - %d degrees where you stood, from %d source%s of heat within 10 m (over 70 burns you; a fire's heat falls off to nothing at 10 m, and fires side by side add up)"):format(
                            math.floor((N:Degrees()) + 0.5), heaters, heaters == 1 and "" or "s")), was and true or false, false)
                end
            end
        end
        if not hot then v.said.stepped = nil end
        if flames == 0 then v.said.flamed = nil end
    end
    -- the fire they sit by is dying (at dusk and at night): whoever is near is told while there is time to feed it
    -- (not all through the dusk - the user, 2026-11-19: "are you sure they're aware that they only need fire at
    --  night?": a fire burning low two minutes before night is no news; from 45 s before it, it is)
    local toNight
    do
        local clock = TheWorld.net and TheWorld.net.components.clock
        toNight = TheWorld.state.isnight and 0 or (TheWorld.state.isdusk and clock and clock.GetTimeUntilPhase and clock:GetTimeUntilPhase("night")) or nil
    end
    if toNight and toNight <= 45 and (not v.fireT or t - v.fireT > 5) then
        v.fireT = t
        local burns
        local x, y, z = inst.Transform:GetWorldPosition()
        local state
        for _, e in ipairs(TheSim:FindEntities(x, y, z, 14, {"campfire"}, {"INLIMBO"})) do
            local fs = S.fireState(e)
            if fs == "burning" then state = "burning" break end
            if fs then state = (state == "low" or fs == "low") and "low" or fs end
            if fs == "low" then burns = math.max(burns or 0, S.burnLeft(e) or 0) end
        end
        if state == "low" or state == "out" then
            if not v.said.fire then
                v.said.fire = true
                local clock = TheWorld.net and TheWorld.net.components.clock
                local dark = TheWorld.state.isnight and clock and clock.GetTimeUntilPhase and clock:GetTimeUntilPhase("day") or nil
                local when = dark and (" The night lasts %d more seconds."):format(dark) or (" Night falls in %d seconds."):format(toNight)
                M.told(inst, (state == "low" and ("The fire near you is burning low: %s."):format(burns and burns > 0 and ("it burns %d more seconds"):format(burns) or "nearly out")
                    or "The fire near you has gone out.") .. when, true, false)
            end
        elseif state == "burning" then
            v.said.fire = nil
        end
    end
    -- A CHANGE OF STATUS is told when it happens (the user, 2026-11-18: "status changes like freezing, wet,
    -- sunburn"): what hurts at once is urgent, the rest comes with its next decision
    local function status(key, on, began, urgent, ended)
        if on and not v.said[key] then v.said[key] = true; M.told(inst, began, urgent, false)
        elseif not on and v.said[key] then
            v.said[key] = nil
            if ended then M.told(inst, ended, false, false) end
        end
    end
    -- (each with its value and the lines it is measured against, beside the word)
    local tmp = N:Temp()
    local deg, freezeAt, hotAt = N:Degrees()
    deg, freezeAt, hotAt = math.floor((deg or 20) + 0.5), freezeAt or 0, hotAt or 70
    local wetness, isWet = N:Wetness()
    local function at() return ("temperature %d degrees"):format(deg) end
    status("cold", f.freezing, ("You are freezing (%s; freezing is below %d): you lose health until you warm up"):format(at(), freezeAt), true,
        ("You are no longer freezing (%s)"):format(at()))
    status("heat", f.overheating, ("You are overheating (%s; overheating is above %d): you lose health until you cool down"):format(at(), hotAt), true,
        ("You are no longer overheating (%s)"):format(at()))
    status("chilly", tmp == "cold", ("You are getting cold (%s): below %d you freeze and lose health"):format(at(), freezeAt), false)
    status("warm", tmp == "hot", ("You are getting hot (%s): above %d you overheat and lose health"):format(at(), hotAt), false)
    status("wet", isWet, ("You are wet (wetness %d of 100): wet, you are colder and your sanity drains faster, until you dry (a fire dries you faster)"):format(wetness),
        false, ("You are dry again (wetness %d of 100)"):format(wetness))
    status("soaked", isWet and wetness >= C.SOAKED, ("You are soaked through (wetness %d of 100)"):format(wetness), false)
    local sp = N:SanityPercent()
    status("sanity", sp < C.SANITY_LOW or (v.said.sanity and sp < C.SANITY_LOW + 0.1),
        ("Your sanity is low (%d%%): under %d%% shadow creatures come for you"):format(sp * 100, C.INSANE * 100), false, ("Your sanity is back (%d%%)"):format(sp * 100))
    local hp = inst.components.health:GetPercent()
    status("hurt", hp < C.BADLY_HURT or (v.said.hurt and hp < C.BADLY_HURT + 0.1), ("You are badly hurt (health %d%%)"):format(hp * 100), true)
    -- THE LAST OF THE DUSK (live run 8: Wendy knew night was coming for a minute and a half, and was 150 m from any
    -- light when it came): 45 s before night, carrying no light and standing in no fire's light, it is told at once -
    -- how long, what light it knows of and how far - while there is time to walk there. The choice stays its own.
    do
        local clock = TheWorld.net and TheWorld.net.components.clock
        local left = TheWorld.state.isdusk and clock and clock.GetTimeUntilPhase and clock:GetTimeUntilPhase("night") or nil
        if left and left <= 45 and not v.said.lastdusk then
            v.said.lastdusk = true
            local I = inst.components.inventory
            local carries = T.packItem(inst, function(i) return i.prefab == "torch" or i.prefab == "lantern" or i.prefab == "minerhat" end) ~= nil
            local x, y, z = inst.Transform:GetWorldPosition()
            local inFire = false
            for _, e in ipairs(TheSim:FindEntities(x, y, z, 8.5, {"campfire"}, {"INLIMBO"})) do
                local r = N.FireReach(e)
                if r > 0 and inst:GetDistanceSqToInst(e) <= r * r then inFire = true break end
            end
            if not carries and not inFire then
                local fire = T.firePlace(inst, {skip = {}}, true)
                local parts = {}
                if fire then
                    local fx, _, fz = fire.Transform:GetWorldPosition()
                    parts[#parts + 1] = ("a burning %s %d m %s"):format(S.nameOf(fire), math.sqrt(inst:GetDistanceSqToInst(fire)), S.dir(fx - x, fz - z))
                end
                local camp = v.mem.knowsCamp and Village.camp()
                if camp and not fire then
                    parts[#parts + 1] = ("the camp %d m %s"):format(math.sqrt((camp.x - x) ^ 2 + (camp.z - z) ^ 2), S.dir(camp.x - x, camp.z - z))
                end
                for _, o in ipairs(Village.list()) do
                    if o ~= inst and o.aiv and not o.aiv.dead and inst:IsNear(o, C.FOCUS.calm.players) then
                        local ox, _, oz = o.Transform:GetWorldPosition()
                        local has = T.packItem(o, function(i) return i.prefab == "torch" or i.prefab == "lantern" end) ~= nil
                        parts[#parts + 1] = ("%s %d m %s (%s)"):format(o.aiv.name, math.sqrt(inst:GetDistanceSqToInst(o)), S.dir(ox - x, oz - z),
                            has and "carries a torch" or "carries no light")
                    end
                end
                M.told(inst, ("Night falls in %d seconds. You carry no light and stand in no fire's light. Light you know of: %s. You run about %d m in 10 seconds"):format(
                    left, #parts > 0 and table.concat(parts, "; ") or "none", math.floor((inst.components.locomotor.runspeed or 6) * 10)), true, false)
            end
        elseif not TheWorld.state.isdusk then v.said.lastdusk = nil end
    end
    local phase = TheWorld.state.isdusk and "dusk" or (TheWorld.state.isnight and "night" or "day")
    if phase ~= v.phase then
        if v.phase and phase == "dusk" then M.told(inst, "Dusk has come", false, false) end
        if v.phase and phase == "night" then M.told(inst, "Night has come", false, false) end
        if v.phase and phase == "day" then M.told(inst, "Morning has come", false, false) end
        v.phase = phase
    end
    -- the camp is known to those who see it, and to those who meet someone who knows
    local camp = Village.camp()
    if camp and not v.mem.knowsCamp then
        if inst:GetDistanceSqToPoint(camp.x, 0, camp.z) < C.FOCUS.calm.radius ^ 2 then
            v.mem.knowsCamp = true
            M.told(inst, "You found the others' camp", false)
        else
            for _, o in ipairs(Village.list()) do
                if o ~= inst and o.aiv.mem.knowsCamp and not o.aiv.dead and o:IsNear(inst, 12) then
                    v.mem.knowsCamp = true
                    M.told(inst, o.aiv.name .. " told you where the camp is", false)
                    break
                end
            end
        end
    end
    reflex(inst)
    M.tag(inst)
end

-- (the spawner calls this once a second) the whole village
function M.tick()
    local t = now()
    local problem = M.problem()
    local list = Village.list()
    pcall(S.track, AllPlayers)
    pcall(S.track, list)
    for _, inst in ipairs(list) do
        local ok, err = pcall(second, inst, t, problem)
        if not ok then print("[AI Villagers] tick: " .. tostring(err)) end
    end
    if problem then return end
    local P = M.api()
    if P.status() == "busy" and #list > 2 then
        -- (Koetama's queue is long: only urgent questions go)
    end
    local pace = C.PACE[C.pace] or C.PACE.lively
    -- who decides next: the urgent first (never paced), then whoever waited longest
    local pick, pickT, pickUrgent
    for _, inst in ipairs(list) do
        local v = inst.aiv
        if v.pending and t - v.pending > M.PENDING then
            v.pending = nil
            v.unanswered = (v.unanswered or 0) + 1
            if v.unanswered == 3 or v.unanswered % 20 == 0 then
                print(("[AI Villagers] %s: %d questions in a row with no answer at all (nothing said, no call, no error)"):format(v.name, v.unanswered))
            end
        end
        if not v.dead and not v.frozen and not v.pending and not inst.components.health:IsDead() then
            local since = t - (v.lastThink or -1000)
            local urgentGap = v.focus == "combat" and C.COMBAT_THINK or C.ALERT_THINK
            local want, urgent = false, false
            local busyFighting = v.focus == "combat" and (inst.components.combat.target ~= nil or v.flee ~= nil)
            if v.urgent and since >= urgentGap then want, urgent = true, true
            elseif busyFighting then want = false               -- (it chose: nothing but a new danger interrupts)
            elseif v.task and v.task.promised then want = false  -- (doing what it agreed to for someone)
            elseif (v.failN or 0) >= 2 and since < math.min(30, 8 * v.failN) and v.focus == "calm" then want = false   -- (failing: asked less often)
            elseif v.due and since >= 4 and not (v.task and v.focus == "calm" and #v.news == 0) then want = true
            elseif not v.task and not inst.components.follower:GetLeader() and not v.chase and v.focus ~= "combat" and since >= 10 then want = true
            elseif pace.every > 0 and since >= pace.every then want = true end
            if want and (urgent and not pickUrgent or (urgent == (pickUrgent or false) and (not pickT or (v.lastThink or -1000) < pickT))) then
                pick, pickT, pickUrgent = inst, v.lastThink or -1000, urgent
            end
        end
    end
    if not pick then return end
    if not pickUrgent then
        if not paceOk() or t < (M.nextThink or 0) then return end
        M.thinks[#M.thinks + 1] = t
        M.nextThink = t + 60 / M.perMinute() * 0.5
    elseif t < (M.nextUrgent or 0) then
        return
    else
        M.nextUrgent = t + 1.5
    end
    ask(pick, M.thinkText(pick))
end

-- ---------------------------------------------------------------------------------------------------- setting up

function M.setup(inst, person, mem)
    inst.aiv = {
        id = "aiv_" .. person.id, person = person, name = person.name,
        mem = Memory.fix(mem), news = {}, lines = {}, talked = {}, hitBy = {}, hitTold = {}, said = {},
        focus = "calm", due = true, lastThink = now() - 1000 + person.order * 3,
    }
    setmetatable(inst.aiv.hitBy, {__mode = "k"})
    Village.all[inst] = true
    inst:SetPrefabNameOverride("aivillager")
    if inst.components.named then inst.components.named:SetName(person.name) end
    M.define(inst)
    -- (the others' personas name who lives here, so each is defined again once all are there, and when one comes or
    --  goes. ONE AT A TIME, seconds apart: a definition is some 15 KB, Proximity Comms puts every definition Koetama
    --  lacks into one feed, and Koetama takes 64 KB a feed - four at once were over it, and three villagers of four
    --  never got an answer: the user, 2026-11-17, "wilson, willow, and wendy are just walking around doing
    --  absolutely nothing")
    inst.aivdefine = inst:DoPeriodicTask(16, function() M.define(inst) end, 4 + ((person.order or 1) - 1) % 4 * 4)
    M.tag(inst)
end

return M
