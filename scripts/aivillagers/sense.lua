-- AI Villagers: PERCEPTION AS TEXT, and FOCUS.
-- A villager has no eyes: what it knows goes to its language model as a short text with every line it hears
-- (Proximity Comms' agent state, 2 KB at most). How much of the world is in that text depends on its FOCUS
-- (the user, 2026-11-16: "the agents' area of focus reduces when they are battling something or in danger"):
--   calm    it looks far (28 units), sees resources, structures, people, remembered places, its goals;
--   alert   a threat is near, it is hurt, starving, freezing or in the dark: 16 units, the threats first, a few
--           resources, no goals, no remembered places but the camp;
--   combat  it fights, flees or was just hit: 9 units, ONLY the threats, allies at hand, its own body, what it holds
--           that helps (weapon, armour, food that heals) and the way to safety.
-- S.focus and S.describe are pure (tables in, text out: tools/test_aivillagers.lua); S.gather reads the game.
local C = require "aivillagers/config"

local S = {}

local DIRS = {"E", "SE", "S", "SW", "W", "NW", "N", "NE"}
-- (north is -z, east is +x: only consistency matters, the villagers have no map)
function S.dir(dx, dz)
    if dx * dx + dz * dz < 1 then return "here" end
    local a = math.atan2(dz, dx)
    local i = math.floor(a / (math.pi / 4) + 0.5) % 8
    return DIRS[i + 1]
end
function S.dirVec(word)
    local w = tostring(word or ""):upper()
    w = ({NORTH = "N", SOUTH = "S", EAST = "E", WEST = "W", NORTHEAST = "NE", NORTHWEST = "NW", SOUTHEAST = "SE",
        SOUTHWEST = "SW"})[w:gsub("[%s%-]", "")] or w
    for i, d in ipairs(DIRS) do
        if d == w then
            local a = (i - 1) * math.pi / 4
            return math.cos(a), math.sin(a)
        end
    end
end

local function pct(x) return math.floor(x * 100 + 0.5) end
local function m(d) return math.floor(d + 0.5) end

-- FOCUS from the facts of the moment. f: fighting (has a target or one has it), fleeing, sinceHit (s since a blow
-- given or taken, nil: never), threats (hostile things within C.THREAT_NEAR), health, hunger (shares 0-1), dark,
-- freezing, overheating, onFire.
function S.focus(f)
    if f.fighting or f.fleeing or f.onFire or (f.sinceHit and f.sinceHit < C.COMBAT_FOR) then return "combat" end
    if (f.threats or 0) > 0 or (f.health or 1) < C.BADLY_HURT or (f.hunger or 1) < C.STARVING or f.dark
        or f.freezing or f.overheating then
        return "alert"
    end
    return "calm"
end

local function needWord(share, words)
    for _, w in ipairs(words) do if share <= w[1] then return w[2] end end
    return nil
end
local HUNGER_WORDS = {{0, "STARVING - you are losing health"}, {C.STARVING, "starving"}, {C.HUNGRY, "hungry"}}
local SANITY_WORDS = {{0.15, "INSANE (shadow creatures hunt you)"}, {0.3, "sanity low"}}

local function listItems(inv, max)
    local out = {}
    for i, it in ipairs(inv or {}) do
        if i > max then out[#out + 1] = ("+%d more"):format(#inv - max) break end
        out[#out + 1] = it.n > 1 and ("%s x%d"):format(it.name, it.n) or it.name
    end
    return table.concat(out, ", ")
end

-- what is seen of a person: their state, what they hold and wear, how they moved and what they did in the last
-- seconds (the user, 2026-11-16: "see each other's equipment as well as the players'", "the movements made ... in the
-- last 4 seconds (direction of movement, speed, turns, actions being taken)") - only for those in sensed range (the
-- People list is cut at the focus's range); in a fight: what is in their hands and how they move, no more; the
-- first five in full, the rest by name
function S.personNote(p, focus, i)
    local parts = {}
    if p.note then parts[#parts + 1] = p.note end
    if i <= 5 then
        if p.holding then parts[#parts + 1] = "holding " .. p.holding end
        if focus ~= "combat" and p.wearing and #p.wearing > 0 then parts[#parts + 1] = "wearing " .. table.concat(p.wearing, " and ") end
        if p.move then parts[#parts + 1] = p.move end
    end
    return #parts > 0 and (" (" .. table.concat(parts, "; ") .. ")") or ""
end

-- the last seconds of someone's movement, from a trail of samples a second apart (oldest first: {x, z, act}), as the
-- observer at ox, oz sees it: "standing" / "walking W" / "running NE fast, toward you", a turn, what they did
function S.motion(trail, ox, oz)
    local n = #trail
    if n < 2 then return nil end
    local a, b = trail[1], trail[n]
    local dx, dz = b.x - a.x, b.z - a.z
    local speed = math.sqrt(dx * dx + dz * dz) / (n - 1)
    local parts = {}
    if speed < 0.6 then
        parts[1] = "standing"
    else
        local s = (speed >= 7 and "running fast " or speed >= 3.5 and "running " or "walking ") .. S.dir(dx * 10, dz * 10)
        local d0 = math.sqrt((a.x - ox) ^ 2 + (a.z - oz) ^ 2)
        local d1 = math.sqrt((b.x - ox) ^ 2 + (b.z - oz) ^ 2)
        if d1 < d0 - 1.5 then s = s .. " toward you" elseif d1 > d0 + 1.5 then s = s .. " away from you" end
        parts[1] = s
        -- a turn: the first half of the trail went another way than the second (by 90 degrees or more)
        if n >= 4 then
            local mid = trail[math.floor((n + 1) / 2)]
            local ax, az, bx, bz = mid.x - a.x, mid.z - a.z, b.x - mid.x, b.z - mid.z
            local la, lb = math.sqrt(ax * ax + az * az), math.sqrt(bx * bx + bz * bz)
            if la > 1.2 and lb > 1.2 and (ax * bx + az * bz) / (la * lb) < 0.1 then
                parts[1] = s .. " (just turned from " .. S.dir(ax * 10, az * 10) .. ")"
            end
        end
    end
    -- what they did: the newest first, two at most
    local seen, acts = {}, {}
    for i = n, 1, -1 do
        local act = trail[i].act
        if act and not seen[act] and #acts < 2 then seen[act] = true; acts[#acts + 1] = (i == n and "" or "just ") .. act end
    end
    if #acts > 0 then parts[#parts + 1] = table.concat(acts, ", ") end
    return table.concat(parts, ", ")
end

local function who(t)
    return ("%s %d m %s"):format(t.name, m(t.d), t.dir)
end

-- P (from S.gather, or a test):
--  focus, name, day, phase, phaseLeft (s to the next phase, nil), season, rain, temp ("freezing"/"cold"/"hot"/
--  "overheating"/nil), light ("dark"/"dim"/nil), health, hunger, sanity (0-1), doing (text), following (name),
--  hands, body, head (names), inv = {{name, n, tag = "food"/"heal"/"fuel"/"tool"/"weapon"/nil}},
--  threats = {{name, d, dir, hp (0-1), on = "you"/name/nil}}, people = {{name, d, dir, kind = "player"/"villager",
--  note}}, things = {{name, n, d, dir, note}}, camp = {d, dir, fire = "burning"/"low"/"out"/nil, has = {names}},
--  light = {d, dir} (the nearest light when dark), places = {{name, d, dir}}, goals = {texts}, craft = {names},
--  notes = {texts}, events = {texts}
function S.describe(P)
    local F = C.FOCUS[P.focus] or C.FOCUS.calm
    local o = {}
    local function add(s) if s and s ~= "" then o[#o + 1] = s end end

    if P.focus == "combat" then
        add("IN DANGER - think of nothing else.")
    elseif P.focus == "alert" then
        add("On your guard.")
    end

    -- your body (always)
    local body = {("health %d%%"):format(pct(P.health or 1))}
    local hw = needWord(P.hunger or 1, HUNGER_WORDS)
    if hw then body[#body + 1] = hw elseif P.focus ~= "combat" then body[#body + 1] = ("hunger %d%%"):format(pct(P.hunger or 1)) end
    local sw = needWord(P.sanity or 1, SANITY_WORDS)
    if sw then body[#body + 1] = sw elseif P.focus == "calm" then body[#body + 1] = ("sanity %d%%"):format(pct(P.sanity or 1)) end
    if P.temp then body[#body + 1] = P.temp end
    if P.light == "dark" then body[#body + 1] = "IN THE DARK (Charlie strikes within seconds: two blows kill)" end
    if P.onFire then body[#body + 1] = "ON FIRE" end
    add("You: " .. table.concat(body, ", ") .. ".")

    -- threats (always, nearest first)
    if P.threats and #P.threats > 0 then
        local t = {}
        for i, th in ipairs(P.threats) do
            if i > (P.focus == "calm" and 3 or 5) then break end
            t[#t + 1] = ("%s%s%s"):format(who(th), th.hp and (", its health %d%%"):format(pct(th.hp)) or "",
                th.on and (", attacking " .. th.on) or "")
        end
        add("Threats: " .. table.concat(t, "; ") .. ".")
    end

    -- what you hold
    local gear = {}
    gear[#gear + 1] = "in hand " .. (P.hands or "nothing")
    if P.body then gear[#gear + 1] = "wearing " .. P.body end
    if P.head then gear[#gear + 1] = "on head " .. P.head end
    add("Gear: " .. table.concat(gear, ", ") .. ".")
    if P.focus == "combat" then
        -- only what helps in a fight
        local use = {}
        for _, it in ipairs(P.inv or {}) do
            if it.tag == "weapon" or it.tag == "heal" or it.tag == "armour" or it.tag == "light" then use[#use + 1] = it end
        end
        if #use > 0 then add("Useful in your pack: " .. listItems(use, 6) .. ".") end
    else
        add("Pack: " .. ((P.inv and #P.inv > 0) and listItems(P.inv, P.focus == "calm" and 18 or 10) or "empty") .. ".")
    end

    if P.doing then add("You are " .. P.doing .. ".") end
    if P.following then add("You are following " .. P.following .. ".") end

    -- people
    if P.people and #P.people > 0 then
        local t = {}
        for _, p in ipairs(P.people) do
            if p.d <= F.players and #t < (P.focus == "combat" and 4 or 8) then
                t[#t + 1] = who(p) .. S.personNote(p, P.focus, #t + 1)
            end
        end
        if #t > 0 then add((P.focus == "combat" and "With you: " or "People: ") .. table.concat(t, "; ") .. ".") end
    end

    -- the way to safety (danger), the camp
    if P.focus ~= "calm" and P.lightAt then add(("Nearest light: %d m %s."):format(m(P.lightAt.d), P.lightAt.dir)) end
    if P.camp then
        local c = ("Camp: %d m %s"):format(m(P.camp.d), P.camp.dir)
        if P.focus ~= "combat" then
            if P.camp.fire then c = c .. ", fire " .. P.camp.fire else c = c .. ", NO FIRE PLACE" end
            if P.focus == "calm" and P.camp.has and #P.camp.has > 0 then c = c .. ", has " .. table.concat(P.camp.has, ", ") end
            if P.focus == "calm" and P.camp.chest then
                c = c .. "; in the chest: " .. (#P.camp.chest > 0 and table.concat(P.camp.chest, ", ") or "nothing")
            end
        end
        add(c .. ".")
    elseif P.focus ~= "combat" and P.campUnknown then
        add("The others have a camp somewhere, but you don't know where: find one of them, or follow someone there.")
    elseif P.focus ~= "combat" then
        add("No camp yet: the first camp fire or fire pit anyone builds makes it.")
    end

    if P.focus ~= "combat" then
        -- the time (in a fight nobody looks at the sky - but night is a danger of its own, said above)
        local tm = ("Day %d, %s"):format(P.day or 1, P.phase or "day")
        if P.phaseLeft and P.phaseLeft < 90 then tm = tm .. (" (%s in %d s)"):format(P.nextPhase or "next", m(P.phaseLeft)) end
        tm = tm .. ", " .. (P.season or "autumn") .. (P.rain and ", raining" or "")
        add(tm .. ".")

        -- things around (F.things of them; the list comes sorted by usefulness, then distance)
        if P.things and #P.things > 0 and F.things > 0 then
            local t = {}
            for i, th in ipairs(P.things) do
                if i > F.things then break end
                t[#t + 1] = ("%s%s %d m %s%s"):format(th.name, th.n > 1 and (" x" .. th.n) or "", m(th.d), th.dir,
                    th.note and (" (" .. th.note .. ")") or "")
            end
            add(("Around you (within %d m): %s."):format(F.radius, table.concat(t, "; ")))
        elseif F.things > 0 then
            add(("Around you (within %d m): nothing of use."):format(F.radius))
        end

        if P.craft and #P.craft > 0 and P.focus == "calm" then add("You can craft now: " .. table.concat(P.craft, ", ") .. ".") end
        if P.lightPlan then add("Light for the night - you have NONE yet. " .. P.lightPlan .. ". If something for it is not near, go and look for it well before dusk, or ask who has it.") end

        if P.places and F.places > 0 then
            local t = {}
            for i, pl in ipairs(P.places) do
                if i > F.places then break end
                t[#t + 1] = who(pl)
            end
            if #t > 0 then add("You remember: " .. table.concat(t, "; ") .. ".") end
        end
        if F.goals then
            if P.goals and #P.goals > 0 then add("Your goals: " .. table.concat(P.goals, "; ") .. ".") end
            if P.notes and #P.notes > 0 then add("Notes to yourself: " .. table.concat(P.notes, "; ") .. ".") end
            if P.events and #P.events > 0 then add("Lately: " .. table.concat(P.events, " ") ) end
        end
    end

    local s = table.concat(o, " ")
    if #s > 1990 then s = s:sub(1, 1987) .. "..." end
    return s
end

-- ============================================================================================ reading the game

local function nameOf(e)
    if e:HasTag("player") then return e.name or "someone" end
    if e.aiv then return e.aiv.name end
    local n = e.GetDisplayName and e:GetDisplayName()
    if n and n ~= "" and not n:find("MISSING NAME") then return n end
    return e.prefab or "something"
end
S.nameOf = nameOf

local function isDead(e) return e.components.health ~= nil and e.components.health:IsDead() end

-- is it a threat to this villager: it goes for it or for a friend, or it is the kind that does
function S.hostile(inst, e)
    if e == inst or not e:IsValid() or isDead(e) or e:HasTag("INLIMBO") then return false end
    local cb = e.components.combat
    if not cb then return false end
    local t = cb.target
    if t and t:IsValid() and (t == inst or t.aiv or t:HasTag("player")) then
        if e:HasTag("player") or e.aiv then return t == inst end           -- (a person fighting one of us: only me)
        return true, t
    end
    if e:HasTag("player") or e.aiv or e:HasTag("companion") then return false end
    if e:HasTag("monster") or e:HasTag("hostile") then
        if inst.aiv and inst.aiv.person.id == "webber" and e:HasTag("spider") then return false end
        return true
    end
    return false
end

-- what someone is doing this instant, in a word or two (their action in hand, or their stategraph's tags)
local ACT_WORDS = {CHOP = "chopping", MINE = "mining", DIG = "digging", PICK = "picking", PICKUP = "picking up", EAT = "eating",
    COOK = "cooking", ADDFUEL = "feeding the fire", ATTACK = "attacking", BUILD = "building", GIVE = "giving", DROP = "dropping",
    HARVEST = "harvesting", LIGHT = "lighting", EQUIP = "equipping", STORE = "storing", RUMMAGE = "looking into", HAMMER = "hammering",
    FISH = "fishing", SLEEPIN = "going to sleep", DEPLOY = "placing", PLANT = "planting", HEAL = "healing", NET = "netting"}
function S.actionOf(e)
    local ba = e.bufferedaction
    if ba and ba.action and ba.action.id and ba.action ~= ACTIONS.WALKTO then
        local w = ACT_WORDS[ba.action.id] or ba.action.id:lower():gsub("_", " ")
        local t = ba.target or ba.invobject
        if ba.action.id == "EAT" or ba.action.id == "COOK" or ba.action.id == "ADDFUEL" or ba.action.id == "GIVE" then t = ba.invobject or t end
        return (t and t:IsValid()) and (w .. " " .. nameOf(t)) or w
    end
    local sg = e.sg
    if not sg then return nil end
    if sg:HasStateTag("attack") then
        local t = e.components.combat and e.components.combat.target
        return (t and t:IsValid()) and ("attacking " .. nameOf(t)) or "attacking"
    end
    if sg:HasStateTag("chopping") or sg:HasStateTag("prechop") then return "chopping" end
    if sg:HasStateTag("mining") or sg:HasStateTag("premine") then return "mining" end
    if sg:HasStateTag("digging") or sg:HasStateTag("predig") then return "digging" end
    if sg:HasStateTag("sleeping") or sg:HasStateTag("resting") then return "resting" end
    if sg:HasStateTag("talking") then return "talking" end
    if sg:HasStateTag("doing") then return "working at something" end
    return nil
end

-- (once a second, from the mind's tick) where every player and villager is and what they do: four seconds kept
S.trails = setmetatable({}, {__mode = "k"})
S.TRAIL = 5
function S.track(list)
    for _, e in ipairs(list) do
        if e:IsValid() then
            local tr = S.trails[e]
            if not tr then tr = {}; S.trails[e] = tr end
            local x, _, z = e.Transform:GetWorldPosition()
            tr[#tr + 1] = {x = x, z = z, act = S.actionOf(e)}
            while #tr > S.TRAIL do table.remove(tr, 1) end
        end
    end
end

-- what someone holds and wears, as others see it
function S.gear(e)
    local I = e.components.inventory
    if not I then return nil, nil end
    local hands = I:GetEquippedItem(EQUIPSLOTS.HANDS)
    local wearing = {}
    for _, slot in ipairs({EQUIPSLOTS.BODY, EQUIPSLOTS.HEAD}) do
        local it = I:GetEquippedItem(slot)
        if it then wearing[#wearing + 1] = nameOf(it) end
    end
    return hands and nameOf(hands) or "nothing", wearing
end

local THING_NOT = {"INLIMBO", "FX", "NOCLICK", "DECOR", "player", "aivillager", "playerghost"}

-- how useful a thing is to list first (lower first)
local function rank(th) return th.rank * 1000 + th.d end

function S.itemTag(it)
    if it.components.weapon and not it.components.tool then return "weapon" end
    if it.components.armor then return "armour" end
    if it.components.tool then return "tool" end
    if it.components.edible then
        local h = it.components.edible.healthvalue or 0
        return h >= 3 and "heal" or "food"
    end
    if it.components.healer then return "heal" end
    if it.prefab == "torch" or it.prefab == "lantern" then return "light" end
    if it.components.fuel then return "fuel" end
end

function S.inventory(inst)
    local inv, byName = {}, {}
    local I = inst.components.inventory
    if not I then return inv end
    for k = 1, I.maxslots do
        local it = I.itemslots[k]
        if it then
            local n = nameOf(it)
            local pr = it.components.perishable
            if pr and pr:IsSpoiled() then n = n .. " (spoiled)" elseif pr and pr:IsStale() then n = n .. " (going stale)" end
            local fu = it.components.finiteuses
            if fu and fu:GetPercent() < 0.25 then n = n .. " (nearly broken)" end
            local cnt = it.components.stackable and it.components.stackable:StackSize() or 1
            if byName[n] then byName[n].n = byName[n].n + cnt
            else
                byName[n] = {name = n, n = cnt, tag = S.itemTag(it), prefab = it.prefab}
                inv[#inv + 1] = byName[n]
            end
        end
    end
    return inv
end

local function fireState(e)
    local f = e.components.fueled
    if not f then return nil end
    if f:IsEmpty() then return "out" end
    local p = f:GetPercent()
    return p < 0.3 and "low" or "burning"
end
S.fireState = fireState

function S.isFireRecipe(r) return r[2] == "campfire" or r[2] == "firepit" end
function S.isFirePlace(e) return e:HasTag("campfire") and e.components.fueled ~= nil end

-- the facts of the moment (S.focus's f)
function S.facts(inst)
    local v = inst.aiv
    local x, y, z = inst.Transform:GetWorldPosition()
    local now = GetTime()
    local cb = inst.components.combat
    local threats, hunted = 0, false
    for _, e in ipairs(TheSim:FindEntities(x, y, z, C.THREAT_NEAR, {"_combat"}, {"INLIMBO"})) do
        local h, victim = S.hostile(inst, e)
        if h then
            threats = threats + 1
            if victim == inst then hunted = true end
        end
    end
    local N = inst.components.aivneeds
    return {
        fighting = (cb.target ~= nil and cb.target:IsValid()) or hunted,
        fleeing = v.flee ~= nil,
        sinceHit = v.hitT and (now - v.hitT) or nil,
        threats = threats,
        health = inst.components.health:GetPercent(),
        hunger = N:HungerPercent(),
        dark = N:InDark(),
        freezing = N:Temp() == "freezing",
        overheating = N:Temp() == "overheating",
        onFire = inst.components.burnable ~= nil and inst.components.burnable:IsBurning(),
    }
end

function S.gather(inst)
    local v = inst.aiv
    local W = TheWorld.state
    local x, y, z = inst.Transform:GetWorldPosition()
    local focus = v.focus or "calm"
    local F = C.FOCUS[focus]
    local N = inst.components.aivneeds
    local I = inst.components.inventory
    local function rel(e)
        local ex, _, ez = e.Transform:GetWorldPosition()
        local dx, dz = ex - x, ez - z
        return math.sqrt(dx * dx + dz * dz), S.dir(dx, dz)
    end
    local function relPt(pt)
        local dx, dz = pt.x - x, pt.z - z
        return math.sqrt(dx * dx + dz * dz), S.dir(dx, dz)
    end

    local P = {focus = focus, name = v.name}
    P.day = (W.cycles or 0) + 1
    P.phase = (W.isday and "day") or (W.isdusk and "dusk") or "night"
    P.nextPhase = (W.isday and "dusk") or (W.isdusk and "night") or "day"
    P.phaseLeft = W.timeinphase and TheWorld.net and TheWorld.net.components.clock
        and TheWorld.net.components.clock.GetTimeUntilPhase and TheWorld.net.components.clock:GetTimeUntilPhase(P.nextPhase) or nil
    P.season, P.rain = W.season, W.israining
    P.health = inst.components.health:GetPercent()
    P.hunger, P.sanity = N:HungerPercent(), N:SanityPercent()
    P.temp = N:Temp()
    P.light = N:InDark() and "dark" or nil
    P.onFire = inst.components.burnable ~= nil and inst.components.burnable:IsBurning()

    local function eq(slot)
        local it = I:GetEquippedItem(slot)
        if not it then return nil end
        local n = nameOf(it)
        local fin = it.components.finiteuses
        if fin and fin:GetPercent() < 0.25 then n = n .. " (nearly broken)" end
        return n
    end
    P.hands, P.body, P.head = eq(EQUIPSLOTS.HANDS), eq(EQUIPSLOTS.BODY), eq(EQUIPSLOTS.HEAD)
    P.inv = S.inventory(inst)

    local Tasks = require "aivillagers/tasks"
    P.doing = Tasks.doing(inst)
    local leader = inst.components.follower:GetLeader()
    P.following = leader and nameOf(leader) or nil

    -- threats, people
    P.threats, P.people = {}, {}
    for _, e in ipairs(TheSim:FindEntities(x, y, z, math.max(F.radius, C.THREAT_NEAR), {"_combat"}, {"INLIMBO"})) do
        local h, victim = S.hostile(inst, e)
        if h then
            local d, dir = rel(e)
            if d <= math.min(F.radius, C.THREAT_NEAR) or victim then
                P.threats[#P.threats + 1] = {name = nameOf(e), d = d, dir = dir,
                    hp = e.components.health and e.components.health:GetPercent() or nil,
                    on = victim and (victim == inst and "you" or nameOf(victim)) or nil}
            end
        end
    end
    table.sort(P.threats, function(a, b) return a.d < b.d end)
    for _, p in ipairs(AllPlayers) do
        if p:IsValid() and not p:HasTag("aivobserver") then      -- (an observer - the Observer mod - is not there for them)
            local d, dir = rel(p)
            if d <= F.players then
                local note = p:HasTag("playerghost") and "a ghost" or
                    (p.components.health and p.components.health:GetPercent() < 0.4 and "badly hurt") or nil
                local holding, wearing = S.gear(p)
                local px, _, pz = p.Transform:GetWorldPosition()
                P.people[#P.people + 1] = {name = p.name or "someone", d = d, dir = dir, kind = "player", note = note, x = px, z = pz,
                    holding = holding, wearing = wearing, move = S.trails[p] and S.motion(S.trails[p], x, z) or nil}
            end
        end
    end
    for _, e in ipairs(TheSim:FindEntities(x, y, z, F.players, {"aivillager"})) do
        if e ~= inst and e.aiv and not isDead(e) then
            local d, dir = rel(e)
            local note = e.components.health:GetPercent() < 0.4 and "badly hurt" or (e.aiv.frozen and "standing still")
                or (e.components.aivneeds:HungerPercent() < C.STARVING and "starving") or nil
            local holding, wearing = S.gear(e)
            local px, _, pz = e.Transform:GetWorldPosition()
            P.people[#P.people + 1] = {name = e.aiv.name, d = d, dir = dir, kind = "villager", note = note, x = px, z = pz,
                holding = holding, wearing = wearing, move = S.trails[e] and S.motion(S.trails[e], x, z) or nil}
        end
    end
    table.sort(P.people, function(a, b) return a.d < b.d end)
    do
        local Memory = require "aivillagers/memory"
        for _, p in ipairs(P.people) do Memory.sawPerson(inst, p.name, p.x or x, p.z or z) end
    end

    -- the camp, the nearest light
    local Village = require "aivillagers/village"
    local camp = Village.camp()
    if camp and not v.mem.knowsCamp then
        P.campUnknown = true               -- (there is one, but it has not seen it and nobody told it)
        camp = nil
    end
    if camp then
        local d, dir = relPt(camp)
        P.camp = {d = d, dir = dir, has = {}}
        local seen = {}
        for _, e in ipairs(TheSim:FindEntities(camp.x, 0, camp.z, C.CAMP_RADIUS + 4, {"structure"}, {"INLIMBO", "burnt"})) do
            if S.isFirePlace(e) then
                local fs = fireState(e)
                if P.camp.fire ~= "burning" then P.camp.fire = fs end
            else
                local n = nameOf(e)
                if not seen[n] and #P.camp.has < 8 then seen[n] = true; P.camp.has[#P.camp.has + 1] = n end
            end
        end
        -- what the village has put by (the chests' contents, the most of each first)
        local store, order = {}, {}
        for _, e in ipairs(TheSim:FindEntities(camp.x, 0, camp.z, C.CAMP_RADIUS + 4, {"chest"}, {"INLIMBO", "burnt"})) do
            local ct = e.components.container
            if ct then
                for k = 1, ct.numslots do
                    local it = ct.slots[k]
                    if it then
                        local n = nameOf(it)
                        if not store[n] then store[n] = 0; order[#order + 1] = n end
                        store[n] = store[n] + (it.components.stackable and it.components.stackable:StackSize() or 1)
                    end
                end
                P.camp.chest = P.camp.chest or {}
            end
        end
        table.sort(order, function(a, b) return store[a] > store[b] end)
        for i = 1, math.min(8, #order) do P.camp.chest[i] = ("%s x%d"):format(order[i], store[order[i]]) end
        if not P.camp.fire then
            for _, e in ipairs(TheSim:FindEntities(camp.x, 0, camp.z, C.CAMP_RADIUS + 4, {"campfire"}, {"INLIMBO"})) do
                P.camp.fire = fireState(e) or P.camp.fire
            end
        end
    end
    if focus ~= "calm" then
        local best
        for _, e in ipairs(TheSim:FindEntities(x, y, z, 60, {"campfire"}, {"INLIMBO"})) do
            if fireState(e) and fireState(e) ~= "out" then
                local d, dir = rel(e)
                if not best or d < best.d then best = {d = d, dir = dir} end
            end
        end
        P.lightAt = best
    end

    -- things (not in combat: nobody counts berry bushes with a spider on them)
    if F.things > 0 then
        local groups, list = {}, {}
        for _, e in ipairs(TheSim:FindEntities(x, y, z, F.radius, nil, THING_NOT)) do
            local name, note, rk
            if e.components.writeable then
                -- (a sign: what is written on it - each sign by itself)
                local txt = e.components.writeable.text
                name, rk = "Sign", 0
                note = (txt and txt ~= "") and ('it says: "' .. txt:gsub("%s+", " "):sub(1, 110) .. '"') or "blank: nothing written on it"
            elseif e.components.pickable then
                if e.components.pickable:CanBePicked() then name, rk = nameOf(e), 1; note = "to pick" end
            elseif e.components.inventoryitem then
                if not e.components.inventoryitem:IsHeld() and e.components.inventoryitem.canbepickedup then
                    name, rk = nameOf(e), 1
                    note = (e.components.edible and inst.components.eater:CanEat(e)) and "food on the ground" or "on the ground"
                end
            elseif e.components.workable and e.components.workable:CanBeWorked() then
                local a = e.components.workable:GetWorkAction()
                if a == ACTIONS.CHOP then name, rk, note = nameOf(e), 2, "tree: chop"
                elseif a == ACTIONS.MINE then name, rk, note = nameOf(e), 2, "rock: mine" end
                if e:HasTag("structure") and not name then
                    name, rk = nameOf(e), 3
                    if S.isFirePlace(e) then note = "fire " .. (fireState(e) or "out") end
                end
            elseif S.isFirePlace(e) then
                name, rk, note = nameOf(e), 0, "fire " .. (fireState(e) or "out")
            elseif e:HasTag("structure") then
                name, rk = nameOf(e), 3
            elseif e.components.combat and e.components.health and not isDead(e) and not S.hostile(inst, e) then
                name, rk = nameOf(e), 4
                note = (e:HasTag("prey") or e:HasTag("smallcreature")) and "small animal" or "animal"
            end
            if name then
                local d, dir = rel(e)
                local key = name .. "|" .. (note or "")
                local g = groups[key]
                local ex, _, ez = e.Transform:GetWorldPosition()
                if not g then
                    g = {name = name, n = 0, d = d, dir = dir, note = note, rank = rk, x = ex, z = ez}
                    groups[key] = g
                    list[#list + 1] = g
                end
                g.n = g.n + 1
                if d < g.d then g.d, g.dir, g.x, g.z = d, dir, ex, ez end
            end
        end
        table.sort(list, function(a, b) return rank(a) < rank(b) end)
        P.things = list
        -- (what is seen is remembered: a kind of thing in numbers, somewhere - the places memory)
        local Memory = require "aivillagers/memory"
        Memory.see(inst, list, x, z)
    end

    if focus ~= "combat" then
        local Memory = require "aivillagers/memory"
        P.places = Memory.places(inst, x, z)
        P.goals, P.notes, P.events = v.mem.goals, v.mem.notes, Memory.recent(inst, 4)
        if focus == "calm" then P.craft = require("aivillagers/recipes").craftable(inst) end
        -- LIGHT FOR THE NIGHT: with no torch and no fire burning that it knows of, what each way to light still lacks
        -- (the real model, live run 7: 22 logs, 19 twigs and no cut grass between three of them - no campfire, no
        -- torch, and they only found out at dusk, shouting for grass; all three died)
        local R = require "aivillagers/recipes"
        local hasTorch = false
        for _, it in ipairs(P.inv) do if it.prefab == "torch" or it.prefab == "lantern" then hasTorch = true end end
        local held = I:GetEquippedItem(EQUIPSLOTS.HANDS)
        if held and (held.prefab == "torch" or held.prefab == "lantern") then hasTorch = true end
        local fireOk = P.camp and (P.camp.fire == "burning" or P.camp.fire == "low")
        if not hasTorch and not fireOk then
            local parts = {}
            for _, name in ipairs({"torch", "campfire", "fire pit"}) do
                local r = R.find(name)
                local miss = R.missing(inst, AllRecipes[r[2]])
                parts[#parts + 1] = name .. (miss and (": you lack " .. table.concat(miss, ", ")) or ": you have all it takes")
            end
            P.lightPlan = table.concat(parts, "; ")
        end
    end
    return P
end

function S.state(inst)
    if not inst:IsValid() or not inst.aiv then return nil end
    local ok, r = pcall(function() return S.describe(S.gather(inst)) end)
    if not ok then print("[AI Villagers] state: " .. tostring(r)) return "You can't make out your surroundings." end
    return r
end

return S
