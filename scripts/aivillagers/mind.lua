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

M.RULES = [[You live in the Constant: a wilderness that wants you dead. A few other survivors live here with you (the villagers), and sometimes players pass through. Nobody runs your life: you decide what to do, by your nature, and you stay alive by your own choices.

Staying alive:
- Hunger: eat before you starve. Berries, carrots and seeds can be gathered; meat comes from animals; cooking food on a fire makes it better.
- Night: whoever stands in the dark is attacked by Charlie within seconds, again and again, and two blows kill. Before night be at a burning fire, or hold a torch (craft one: 2 cut grass + 2 twigs, then equip it).
- Sanity: the dark, dusk and night, monsters near you, rain, raw or monster meat wear your mind down. Picking flowers, wearing a garland, cooked food, daylight and resting by a fire mend it. When it is nearly gone, shadow creatures come and hunt you until it is back.
- Fire: a campfire burns down and is gone. A fire pit can be fed again (fuel_fire) with logs, twigs, cut grass. The camp is where the first fire place was built; structures are built there.
- Tools: an axe to chop trees, a pickaxe to mine rocks. Flint and rocks lie on the ground, twigs come from saplings, cut grass from grass tufts, logs from trees.
- Cold and heat: when freezing, stand by a fire; winter needs warm clothes and stores of food.
- Monsters (spiders, hounds, tentacles and worse): fight with a spear and armour, together, or run to the others. Hurt badly, run and eat.

How you act:
- You act ONLY through your functions. One call starts a task (gather, chop, mine, craft, cook...) that you then carry out by yourself, for a minute or more, until it is done; then you are asked what next. ONE task call per turn: after it, stop - a second call would only undo the first. Before you call, check 'Around you', your pack and 'You can craft now': don't gather what isn't listed near you, don't craft what you lack the parts for.
- Words alone do nothing: never say you did or will do something without calling its function. When a function fails, believe the reason it gives.
- Silence is an EMPTY reply: when you have nothing to say, write nothing at all - never "no words", "NO", "...", or a stage direction. On your own time, when nobody is within earshot, your reply is empty: only the call. Speak when someone is near (listed under People) and you have something to say, in ONE short line, in your own manner. Don't narrate what you do.
- In danger your view narrows to the danger. Deal with it first: attack, flee, or eat to heal.
- You may help or refuse others as your nature says: share food, ask for things, give orders, sulk.

Living together (you survive better as a village than alone):
- The others hear what you say aloud. To speak to someone START YOUR LINE WITH THEIR NAME ("Willow, ..."): a line without a name is to nobody. Someone far off: talk_to walks you to them first; shout reaches the whole area (for help, for warnings).
- Ask for what you lack ("Woodie, can you spare two logs?"), offer what you have too much of, say what you are about to do so work is not done twice, split the work by what each is good at. When someone asks you for something and you agree, DO it in the same reply (give, follow, attack...). You may also say no.
- When one of you is attacked, the others near are told: help, or don't, as your nature says.
- The camp's chest is everyone's: store what the village needs, take what you need.
- You only know where someone is while you see them (they are listed under People) - otherwise only where you last saw or heard them. To find someone: go where you last saw them, shout, or look.
- A sign keeps a message for those who are not near: craft one (sign), write_sign / add_to_sign / erase_sign. What a sign near you says is listed under 'Around you'.
- WRITE DOWN WHAT THE OTHERS SHOULD KNOW. Nobody else knows what you have learned unless you tell them or write it. The village's signs (best at the camp, by the fire) are its shared memory: where things are ("flint and gold: 60 m NE of camp", "berry bushes W by the pond"), what is dangerous and where ("spider den S - keep away at dusk"), what works ("torch = 2 grass + 2 twigs; make one BEFORE dusk"), what the village needs or has decided. When you find out something worth knowing, add a short line to a sign (add_to_sign); when a sign is wrong or stale, fix it. Read the signs when you come to camp. Until there is a sign (it takes boards and a Science Machine), tell the others aloud and keep a note for yourself (remember).
- Talk like people who work side by side: one short line, to the point, then back to work. Don't answer only to be polite - let a talk end. Never repeat what was just said.
- Lines in [brackets] are things that happen, not speech. Distances are metres; directions are N, NE, E, SE, S, SW, W, NW.
- Never start a line with your own name or a label ("Willow: ..."): say only the words.
- Never break character and never mention being an AI or a game.]]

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
        M.RULES,
        "What you know how to make (ingredients from your pack): " .. R.sheet() .. ".",
    }
    local s = table.concat(parts, "\n\n")
    if #s > 8000 then s = s:sub(1, 8000) end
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
    fn("gather", "Pick or pick up things near you until you have the amount: berries, carrots, grass, twigs, flint, rocks, logs, seeds, flowers - only what is listed under 'Around you' now (else go where it is first: explore, or go_to a place you remember).",
        {what = str("what to gather, as it is called around you"), amount = int("how many (default 5)")}, {"what"}),
    fn("chop", "Chop trees with your axe and pick up the logs.", {trees = int("how many trees (default 2)")}),
    fn("mine", "Mine rocks with your pickaxe and pick up what falls out.", {rocks = int("how many rocks (default 1)")}),
    fn("craft", "Make something from what is in your pack (see what you know how to make). Structures are built at the camp.",
        {item = str("what to make"), amount = int("how many (default 1)")}, {"item"}),
    fn("eat", "Eat food from your pack, or food lying near you, until you are fed.", {food = str("what to eat; empty: your best food")}),
    fn("cook", "Cook raw food from your pack on a burning fire near you.",
        {food = str("what to cook; empty: anything raw"), amount = int("how many (default all)")}),
    fn("fuel_fire", "Feed the nearest fire place with fuel from your pack (logs, twigs, cut grass)."),
    fn("attack", "Fight something near you until it is dead or you choose otherwise.",
        {target = str("what to attack, as it is called under Threats or around you; \"it\": the nearest threat")}, {"target"}),
    fn("flee", "Run away from danger.", {from = str("what to run from; empty: the nearest threat")}),
    fn("equip", "Take something from your pack in hand or put it on: a tool, a weapon, a torch, armour, a hat.",
        {item = str("what to equip")}, {"item"}),
    fn("go_to", "Walk somewhere: \"camp\", \"fire\" (the nearest burning fire), \"portal\", a person's name, or a kind of thing you remember (\"berry bushes\").",
        {place = str("where to go")}, {"place"}),
    fn("explore", "Walk a good way in a direction to see what is there (new things are remembered).",
        {direction = str("N, NE, E, SE, S, SW, W or NW")}, {"direction"}),
    fn("give", "Walk to someone and give them things from your pack.",
        {to = str("their name"), item = str("what to give"), amount = int("how many (default 1)")}, {"to", "item"}),
    fn("follow", "Go along with someone wherever they go, until you call stop or start a task.",
        {who = str("their name")}, {"who"}),
    fn("stop", "Stop what you are doing: the task, following, fighting, fleeing."),
    fn("rest", "Sit by the fire and rest until morning (or a few minutes by day): mends you a little."),
    fn("store", "Put things from your pack into the camp's chest.",
        {item = str("what to store"), amount = int("how many (default all)")}, {"item"}),
    fn("take", "Take things out of a chest near you.",
        {item = str("what to take"), amount = int("how many (default 1)")}, {"item"}),
    fn("drop", "Drop things from your pack on the ground.",
        {item = str("what to drop"), amount = int("how many (default all)")}, {"item"}),
    fn("set_goals", "Replace your own short list of goals (up to 5 short lines): what you mean to get done.",
        {goals = {type = "array", items = {type = "string"}, description = "your goals, most pressing first"}}, {"goals"}),
    fn("remember", "Write a short note to yourself that you will still know later.", {note = str("the note")}, {"note"}),
    fn("talk_to", "Go to someone (a villager or a player) to tell or ask them something; when you are with them you say it.",
        {who = str("their name"), about = str("what you want to say or ask, in a few words")}, {"who", "about"}),
    fn("shout", "Shout a short line that everyone far around hears: a call for help, a warning, calling the others together.",
        {message = str("what to shout")}, {"message"}),
    fn("write_sign", "Write a message on the nearest sign you can see (it replaces what was there). A sign keeps your words for whoever comes by later - a way to tell the others something when they are not near.",
        {text = str("the message, short")}, {"text"}),
    fn("add_to_sign", "Add a line to the nearest sign you can see, under what is already written.",
        {text = str("the line to add, short")}, {"text"}),
    fn("erase_sign", "Wipe the nearest sign you can see clean."),
    fn("wait", "Stay where you are and do nothing for a while.", {seconds = int("how long (default 30)")}),
}

-- what may be called while in combat focus: the danger first
local IN_DANGER = {attack = true, flee = true, eat = true, equip = true, go_to = true, stop = true, follow = true,
    fuel_fire = true, remember = true, set_goals = true, give = true, drop = true, shout = true}

local CALLS = {}
M.CALLS = CALLS
-- the calls that start a task (one a turn); the others (set_goals, remember, equip, shout, drop, stop...) are free
local TASK_CALLS = {gather = true, chop = true, mine = true, craft = true, eat = true, cook = true, fuel_fire = true,
    go_to = true, explore = true, give = true, rest = true, store = true, take = true, talk_to = true, wait = true,
    write_sign = true, add_to_sign = true, erase_sign = true}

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
    v.final = true              -- (a task under way ends the turn: no follow-up request - M.onCall's second result)
    return "ok: you set about " .. task.label .. ". It takes a while and you carry on by yourself. That is your turn: no more calls, and no words unless you are answering someone (an empty reply is right) - you will be asked again when it is done or something happens."
end

local function calm(inst)
    local v = inst.aiv
    v.flee = nil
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
    return begin(inst, {kind = "gather", term = term, want = amount(a.amount, 5), label = "gathering " .. term})
end

function CALLS.chop(inst, a)
    if not T.tool(inst, ACTIONS.CHOP) then return "error: you have no axe. Craft one first: 1 twigs + 1 flint" end
    calm(inst)
    return begin(inst, {kind = "chop", want = amount(a.trees, 2, 12), label = "chopping trees"})
end

function CALLS.mine(inst, a)
    if not T.tool(inst, ACTIONS.MINE) then return "error: you have no pickaxe. Craft one first: 2 twigs + 2 flint" end
    calm(inst)
    return begin(inst, {kind = "mine", want = amount(a.rocks, 1, 8), label = "mining rocks"})
end

function CALLS.craft(inst, a)
    local r = R.find(a.item)
    if not r then return "error: you don't know how to make that. You know: see your list" end
    local rec = AllRecipes[r[2]]
    if not rec or not R.level(rec) then return "error: that can't be made here" end
    if r.camp and inst.aiv.focus == "combat" and not (S.isFireRecipe(r) and inst.components.aivneeds:InDark()) then
        return "error: not now - you are in danger"
    end
    local miss = R.missing(inst, rec)
    if miss then return ("error: you lack %s (it takes %s)"):format(table.concat(miss, ", "), R.text(rec)) end
    return begin(inst, {kind = "craft", recipe = r, want = amount(a.amount, 1, 10),
        label = (r.camp and "building: " or "making: ") .. r[1]})
end

function CALLS.eat(inst, a)
    -- (it eats until it is fed, six bites at most: one call, not one a berry)
    local fill = 0.65 + 0.3 * (1 - inst.aiv.person.thrift)        -- (the thrifty stop sooner)
    return begin(inst, {kind = "eat", term = T.norm(a.food), want = amount(a.amount, 6, 10), fill = fill, label = "eating", max = 60})
end

function CALLS.cook(inst, a)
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
    if not e then return "error: nothing by that name within 40 m that you may fight (people only when they hit you first)" end
    local v = inst.aiv
    v.flee = nil
    v.fightChosen = now()
    -- (a weapon in the pack rather than a tool or bare hands)
    local I = inst.components.inventory
    local held = I:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not (held and held.components.weapon and not held.components.tool) then
        local w = T.packItem(inst, function(i) return i.components.weapon ~= nil and i.components.equippable ~= nil and not i.components.tool end)
        if w then I:Equip(w) end
    end
    if v.task and (v.task.kind == "rest" or v.task.kind == "wait") then T.stop(inst) end
    inst.components.combat:SetTarget(e)
    return "ok: you are fighting " .. S.nameOf(e)
end

function M.startFlee(inst, from)
    local v = inst.aiv
    if v.task and (v.task.kind == "rest" or v.task.kind == "wait") then T.stop(inst) end
    v.flee = {from = from, untilT = now() + M.FLEE_FOR}
    inst.components.combat:DropTarget()
    inst:ClearBufferedAction()
end

function CALLS.flee(inst, a)
    local term = T.norm(a.from)
    local e = foe(inst, term) or foe(inst, "")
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
    if not it then return "error: you have no such thing to equip in your pack" end
    inst.components.inventory:Equip(it)
    return "ok: " .. S.nameOf(it) .. " equipped"
end

function CALLS.go_to(inst, a)
    local place = T.norm(a.place)
    local task = {kind = "go", where = place, label = "going to " .. place}
    if place == "camp" or place == "home" or place == "base" then
        task.pos = Village.camp()
        if not task.pos then return "error: there is no camp yet: the first camp fire or fire pit makes it" end
        if not inst.aiv.mem.knowsCamp then return "error: you don't know where the camp is: find one of the others, or follow someone there" end
        task.where = "the camp"
    elseif place == "fire" or place == "light" or place == "campfire" or place == "fire pit" then
        local f = T.firePlace(inst, {skip = {}}, true)
        if not f then return "error: no burning fire within reach" end
        task.ent, task.where, task.near = f, "the fire", 3.2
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
            if not pl then return "error: you know no such place or person. Try explore with a direction" end
            task.pos, task.where = Vector3(pl.x, 0, pl.z), "the " .. pl.name
        end
    end
    task.label = "going to " .. task.where
    if inst.aiv.focus ~= "combat" then calm(inst) end
    return begin(inst, task)
end

function CALLS.explore(inst, a)
    local dx, dz = S.dirVec(a.direction)
    if not dx then return "error: a direction is N, NE, E, SE, S, SW, W or NW" end
    local x, _, z = inst.Transform:GetWorldPosition()
    local pos
    for d = C.EXPLORE, 12, -8 do
        local px, pz = x + dx * d, z + dz * d
        if TheWorld.Map:IsPassableAtPoint(px, 0, pz) then pos = Vector3(px, 0, pz) break end
    end
    if not pos then return "error: there is no way on in that direction (water or the world's edge)" end
    calm(inst)
    local dir = tostring(a.direction):upper()
    return begin(inst, {kind = "go", pos = pos, where = "new ground to the " .. dir, label = "exploring " .. dir, near = 4})
end

function CALLS.give(inst, a)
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
    if not who then return "error: nobody of that name here" end
    if not seen then return "error: you can't see " .. S.nameOf(who) .. " from here: go to them first (go_to), or shout" end
    T.stop(inst)
    inst.aiv.flee = nil
    inst.components.follower:SetLeader(who)
    return "ok: you follow " .. S.nameOf(who)
end

function CALLS.stop(inst)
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
    return ("ok: dropped %d %s"):format(n, term)
end

function CALLS.set_goals(inst, a)
    local g = a.goals
    if type(g) == "string" then g = {g} end
    if type(g) ~= "table" then return "error: goals is a list of short lines" end
    Memory.setGoals(inst, g)
    return "ok: goals set. Now act on the first."
end

function CALLS.remember(inst, a)
    if type(a.note) ~= "string" or a.note == "" then return "error: no note" end
    Memory.note(inst, a.note)
    return "ok: noted"
end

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
        return begin(inst, {kind = "sign", mode = mode, text = text, label = label, max = 90})
    end
end
CALLS.write_sign = signTask("write", "writing on the sign")
CALLS.add_to_sign = signTask("add", "writing on the sign")
CALLS.erase_sign = signTask("erase", "wiping the sign")

function CALLS.wait(inst, a)
    return begin(inst, {kind = "wait", untilT = now() + amount(a.seconds, 30, 180), label = "waiting"})
end

function M.onCall(inst, call)
    local v = inst.aiv
    if not v or not inst:IsValid() or inst.components.health:IsDead() then return "error: you can't do that now" end
    v.pending = nil
    v.answered = now()
    if call.tokens and call.tokens ~= v.lastTokens then v.lastTokens = call.tokens; count(call.tokens) end
    -- (a player asked for something while its own-time question was out: what it agreed to with the player stands -
    --  the late own-time answer does not undo it. Seen in game: "follow me" undone a second later by a chop)
    local fromPlayer = type(call.from) == "table" and #call.from > 0
    if fromPlayer then v.playerT, v.promise = now(), true
    elseif v.playerT and (v.askT or 0) < v.playerT and now() - v.playerT < 20 then
        return "error: never mind - you agreed to something else meanwhile"
    end
    if not fromPlayer then v.promise = nil end
    local f = CALLS[call.name]
    if not f then return "error: no such function" end
    -- one task a turn: the turn is the lines this call answers (or the own-time question)
    local okKey, key = pcall(table.concat, type(call.lines) == "table" and call.lines or {}, ",")
    v.turnKey = (okKey and key or "?") .. "|" .. tostring(v.askT)
    if TASK_CALLS[call.name] and v.turnTask == v.turnKey and v.task then
        return ("error: one task a turn. You are already %s; you will be asked again when it is done. Reply with nothing more."):format(v.task.label)
    end
    if v.frozen then return "error: you can't move now" end
    if v.focus == "combat" and not IN_DANGER[call.name] and not (call.name == "craft") then
        return "error: not now - you are in danger. Deal with it first: attack, flee, eat, equip, or go_to the fire"
    end
    v.final = nil
    local ok, r = pcall(f, inst, type(call.args) == "table" and call.args or {})
    if not ok then
        print("[AI Villagers] " .. tostring(call.name) .. ": " .. tostring(r))
        return "error: that did not work"
    end
    if v.danger then v.danger.chose = call.name end
    -- (what it started for someone who asked is a promise: its own time does not interrupt it)
    if v.promise then
        v.promise = nil
        if v.task then v.task.promised = true end
    end
    -- (the same call failing again and again: it is told to try something else, and asked less often)
    local key = call.name .. "|" .. tostring(call.args and (call.args.what or call.args.item or call.args.food or call.args.place or call.args.who or call.args.target) or "")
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

-- a scored turn: answer it?
function M.judge(inst, scores, info)
    local v = inst.aiv
    local text = table.concat(info.text or {}, "\n")
    local sc = (scores.topic or 0) + (scores.interest or 0) * 0.4 + (scores.wellbeing or 0) * 0.5
    if named(text, v.name) then sc = sc + 0.5 end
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
        functions = M.FUNCTIONS,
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
        max_rounds = 3,          -- (a turn is at most three requests: e.g. goals, an error, the task)
        onReply = function(text, info) M.onReply(inst, text, info) end,
        onSay = function(text) return M.onSay(inst, text) end,
        onError = function(code) M.onError(inst, code) end,
    }
    if scoring then
        def.criteria = M.criteria(inst)
        def.onScores = function(scores, info)
            local ok, ans = pcall(M.judge, inst, scores, info)
            return ok and ans or false
        end
    end
    if (tonumber(C.chatter) or 0) > 0 then def.hearagents = C.chatter end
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
    if s ~= text then return s end
    return nil
end

function M.onReply(inst, text, info)
    local v = inst.aiv
    if not v then return end
    count(info and info.tokens)
    local t = now()
    v.pending, v.answered = nil, t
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

function M.onError(inst, code)
    local v = inst.aiv
    if v then v.pending = nil end
    if code == "budget" then M.budgetUntil = now() + 600 end
end

-- ---------------------------------------------------------------------------------------------------- listening

-- it stops what it does for a moment and faces whoever speaks to it (its task goes on after)
function M.listen(inst, speaker)
    local v = inst.aiv
    if not v or v.frozen or v.dead or v.focus == "combat" then return end
    v.holdUntil = now() + C.LISTEN_FOR
    v.listenTo = speaker
    inst.components.locomotor:Stop()
    inst:ClearBufferedAction()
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
    end
    local reach = tonumber(data.range) or C.EARSHOT
    local sname = speaker and S.nameOf(speaker)
    for _, o in ipairs(Village.list()) do
        local d2 = o:GetDistanceSqToPoint(data.x, 0, data.z)
        if o ~= speaker and named(data.text, o.aiv.name) and d2 < C.EARSHOT * C.EARSHOT then
            M.listen(o, speaker)
        end
        -- (whoever hears a voice knows where it came from: a shout is the way to be found)
        if o ~= speaker and sname and d2 < reach * reach then Memory.sawPerson(o, sname, data.x, data.z) end
    end
end

-- ---------------------------------------------------------------------------------------------------- events

-- something it should know. urgent: it is asked to decide at once (danger); else it waits for its next decision
function M.told(inst, text, urgent, remember)
    local v = inst.aiv
    if not v or v.gone or v.dead then return end
    for _, e in ipairs(v.news) do if e == text then return end end
    v.news[#v.news + 1] = text
    while #v.news > 6 do table.remove(v.news, 1) end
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

function M.taskEnded(inst, task, text, failed)
    local v = inst.aiv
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
    M.told(inst, "You hear Charlie close in the dark: she strikes within seconds, and hard (a hundred health a blow). Light, NOW", true, false)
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
    if N:HungerPercent() < C.STARVING then press[#press + 1] = "You are starving: eat now."
    elseif N:HungerPercent() < C.HUNGRY then press[#press + 1] = "You are hungry." end
    if N:InDark() then press[#press + 1] = "You are in the dark: get to light at once." end
    local tmp = N:Temp()
    if tmp == "freezing" then press[#press + 1] = "You are freezing: get to a fire." end
    if tmp == "overheating" then press[#press + 1] = "You are overheating: get away from fire, into shade." end
    if inst.components.health:GetPercent() < C.HURT then press[#press + 1] = "You are hurt." end
    local W = TheWorld.state
    if W.isdusk then press[#press + 1] = "It is dusk: night is near." end
    if #v.mem.goals == 0 and f == "calm" then press[#press + 1] = "You have no goals yet: set them (set_goals), then act." end
    local head = f == "alert" and "[Something needs your attention.]" or "[Your own time - nobody asked you anything.]"
    local doing = v.task and ("You are " .. v.task.label .. " (a new call replaces it; no call: you carry on).")
        or "You have no task."
    local near = inEarshot(inst)
    -- (every line said aloud costs requests: each listener's model is asked about it. On their own time they may
    --  speak once in C.OWN_LINE_EVERY s, and only when there is a need - with the real model, told "you may say one
    --  line", all three spoke at every turn: 25 lines in three minutes)
    local quiet
    if #near > 0 and now() - (v.ownLineT or -1000) >= C.OWN_LINE_EVERY then
        quiet = "In earshot: " .. table.concat(near, ", ") .. ". Say nothing unless you NEED something from one of them or must warn them: then one short line starting with their name. Otherwise say nothing (leave your reply empty), only the call."
    else
        quiet = "Say nothing now (leave your reply empty), only the call."
    end
    return ("%s %s %s %s What do you do next? Choose with one function call. %s"):format(head, news, doing,
        table.concat(press, " "), quiet):gsub("%s+", " ")
end

local function paceOk()
    local p = C.PACE[C.pace] or C.PACE.lively
    if p.perMinute <= 0 then return false end
    local t = now()
    while M.thinks[1] and t - M.thinks[1] > 60 do table.remove(M.thinks, 1) end
    return #M.thinks < p.perMinute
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
    if inst.aivtag:value() ~= s then inst.aivtag:set(s) end
    if inst.aivstat and inst.components.hunger and inst.components.sanity then
        local h, hu, sa = inst.components.health, inst.components.hunger, inst.components.sanity
        local st = ("%d %d %d %d %d %d"):format(math.ceil(h.currenthealth), math.ceil(h.maxhealth), math.ceil(hu.current),
            math.ceil(hu.max), math.ceil(sa.current), math.ceil(sa.max))
        if inst.aivstat:value() ~= st then inst.aivstat:set(st) end
    end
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
        inst.components.locomotor:Stop()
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
    local f = S.facts(inst)
    -- (fleeing into the night kills: once it is out of the light it turns back for the nearest fire by itself -
    --  seen in game: Woodie ran from two spiders 34 units into the dark and died there)
    if v.flee and f.dark then
        local fire = T.firePlace(inst, {skip = {}}, true)
        if fire then
            v.flee = nil
            T.start(inst, {kind = "go", ent = fire, where = "the fire", near = 3.2, label = "running back to the fire", max = 60})
            M.told(inst, "You ran out into the dark and turned back for the fire", false, false)
        end
    end
    local focus = S.focus(f)
    if focus ~= v.focus then
        local was = v.focus
        v.focus = focus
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
    if h < C.STARVING and not v.said.starving then v.said.starving = true; M.told(inst, "You are starving", true)
    elseif h < C.HUNGRY and not v.said.hungry then v.said.hungry = true; M.told(inst, "You are getting hungry", false)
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
                        T.start(inst, {kind = "go", ent = fire, where = "the fire", near = 3, label = "running to the fire's light", max = 60, dark = true})
                    end
                    did = "You are running for the fire's light by reflex"
                elseif not R.missing(inst, AllRecipes.torch) then
                    if not (v.task and v.task.dark) then
                        T.start(inst, {kind = "craft", recipe = R.find("torch"), want = 1, label = "making: torch", dark = true})
                    end
                    did = "You are making a torch in a hurry (equip it)"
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
    -- the fire they sit by is dying (at dusk and at night): whoever is near is told while there is time to feed it
    if not TheWorld.state.isday and (not v.fireT or t - v.fireT > 5) then
        v.fireT = t
        local x, y, z = inst.Transform:GetWorldPosition()
        local state
        for _, e in ipairs(TheSim:FindEntities(x, y, z, 14, {"campfire"}, {"INLIMBO"})) do
            local fs = S.fireState(e)
            if fs == "burning" then state = "burning" break end
            if fs then state = (state == "low" or fs == "low") and "low" or fs end
        end
        if state == "low" or state == "out" then
            if not v.said.fire then
                v.said.fire = true
                M.told(inst, state == "low" and "The fire is burning low: feed it (fuel_fire: logs, twigs, grass, pine cones) or it goes out and the dark comes"
                    or "The fire has gone out: it will be dark - feed it again if it is a fire pit, or light a new campfire, or light a torch", true, false)
            end
        elseif state == "burning" then
            v.said.fire = nil
        end
    end
    if f.freezing and not v.said.cold then v.said.cold = true; M.told(inst, "You are freezing", true)
    elseif not f.freezing then v.said.cold = nil end
    local phase = TheWorld.state.isdusk and "dusk" or (TheWorld.state.isnight and "night" or "day")
    if phase ~= v.phase then
        if v.phase and phase == "dusk" then M.told(inst, "Dusk has come: night is near, you need light for it", false, false) end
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
        if v.pending and t - v.pending > M.PENDING then v.pending = nil end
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
            elseif not v.task and not inst.components.follower:GetLeader() and v.focus ~= "combat" and since >= 10 then want = true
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
        M.nextThink = t + 60 / pace.perMinute * 0.5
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
    -- (the others' personas name who lives here: once all are there, and again when one comes or goes)
    inst:DoTaskInTime(2, function()
        for _, o in ipairs(Village.list()) do M.define(o) end
    end)
    inst.aivdefine = inst:DoPeriodicTask(15, function() M.define(inst) end, 5 + math.random() * 5)
    M.tag(inst)
end

return M
