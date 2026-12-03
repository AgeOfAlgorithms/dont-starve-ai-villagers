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

-- THE GAME'S OWN COMPASS (widgets/hudcompass.lua: the needle points up at the camera's heading of 45, the one a
-- player starts with): north is (-x, -z), east (-x, +z), south (+x, +z), west (+x, -z). By the angle atan2(dz, dx)
-- in steps of 45 degrees from 0. (Until 2026-11-19 north was -z and east +x: east and west were mirrored against
-- what a player sees, whichever way the camera was turned - the user: "they talk about something in the East when
-- it's actually in the West")
local DIRS = {"SW", "S", "SE", "E", "NE", "N", "NW", "W"}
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
-- A SPAN OF TIME beside every status that runs out or comes by itself (the user, 2026-11-19: "any item statuses that
-- is time dependent, show the number of seconds/minutes left as well as the percentages"): seconds to the nearest 10
-- under two minutes (to the second under 20), minutes above
function S.span(sec)
    sec = math.max(0, tonumber(sec) or 0)
    if sec < 20 then return ("%d seconds"):format(math.floor(sec + 0.5)) end
    if sec < 120 then return ("%d seconds"):format(math.floor(sec / 10 + 0.5) * 10) end
    return ("%d minutes"):format(math.floor(sec / 60 + 0.5))
end
-- (the seconds a task of the game's still has to run, or nil)
local function taskLeft(task)
    if not task or not GetTaskRemaining then return nil end
    local ok, t = pcall(GetTaskRemaining, task)
    return ok and tonumber(t) and t >= 0 and t or nil
end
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

-- THE STATE OF A THING THAT WEARS (the audit, 2026-11-18: a torch's fuel was not told at all, a tool's wear only as
-- "nearly broken" under a quarter, food's freshness only as a word): the number, and the word beside it
function S.wear(it)
    local c, t = it.components, {}
    if c.finiteuses then
        local p = c.finiteuses:GetPercent()
        t[#t + 1] = ("%d%% of its uses left%s"):format(pct(p), p < 0.25 and " - nearly broken" or "")
    end
    if c.fueled and not c.finiteuses then
        local p = c.fueled:GetPercent()
        -- (clothes wear out by the same count as a torch burns: "USAGE")
        local worn = FUELTYPE and c.fueled.fueltype == FUELTYPE.USAGE
        t[#t + 1] = ("%d%% of its %s left%s"):format(pct(p), worn and "wear" or "fuel", p < 0.25 and (worn and " - nearly worn out" or " - nearly out") or "")
        -- (and in time: what a light still burns, to set against the seconds of night; what clothes still take)
        local left = S.burnLeft and S.burnLeft(it)
        if left and p > 0 then
            t[#t] = t[#t] .. (worn and (": %s of wearing"):format(S.span(left)) or (": burns %s"):format(S.span(left)))
        end
    end
    if c.armor and c.armor.GetPercent then
        local p = c.armor:GetPercent()
        t[#t + 1] = ("%d%% of its strength left%s"):format(pct(p), p < 0.25 and " - nearly broken" or "")
    end
    if c.perishable then
        local p = c.perishable:GetPercent()
        t[#t + 1] = ("freshness %d%%%s"):format(pct(p), c.perishable:IsSpoiled() and " - spoiled" or (c.perishable:IsStale() and " - going stale" or ""))
        -- (at the pace of a pack in mild weather: the game's own count)
        local left = tonumber(c.perishable.perishremainingtime)
        if left and left > 0 and not c.perishable:IsSpoiled() then t[#t] = t[#t] .. (": spoils in about %s"):format(S.span(left)) end
    end
    return #t > 0 and (" (" .. table.concat(t, ", ") .. ")") or ""
end

local function listItems(inv, max)
    local out = {}
    for i, it in ipairs(inv or {}) do
        if i > max then out[#out + 1] = ("+%d more"):format(#inv - max) break end
        out[#out + 1] = (it.n > 1 and ("%s x%d"):format(it.name, it.n) or it.name) .. (it.food and ((it.n > 1 and " (each: " or " (") .. it.food .. ")") or "")
            .. (it.use and (" (" .. it.use .. ")") or "")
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
    if p.vitals then parts[#parts + 1] = p.vitals end
    if i <= 5 then
        if p.holding then parts[#parts + 1] = "holding " .. p.holding end
        if focus ~= "combat" and p.wearing and #p.wearing > 0 then parts[#parts + 1] = "wearing " .. table.concat(p.wearing, " and ") end
        if p.move then parts[#parts + 1] = p.move end
    end
    return #parts > 0 and (" (" .. table.concat(parts, "; ") .. ")") or ""
end

-- A BEING SEEN FROM CLOSE (C.STATUS_NEAR): its health, hunger and sanity, those it has, as numbers (the user,
-- 2026-11-17: "if they are close to another player, villager, or creature, they should be able to see the status of
-- the being (health, hunger, sanity, whichever exists)"); nil: nothing to tell (a ghost, a thing)
function S.vitals(e)
    local c = e.components
    local t = {}
    local function r(x) return math.floor(x + 0.5) end
    if c.health and not c.health:IsDead() then
        t[#t + 1] = ("health %d of %d"):format(r(c.health.currenthealth), r(c.health.GetMaxWithPenalty and c.health:GetMaxWithPenalty() or c.health.maxhealth))
    end
    if c.hunger then t[#t + 1] = ("hunger %d of %d"):format(r(c.hunger.current), r(c.hunger.max)) end
    if c.sanity then
        t[#t + 1] = ("sanity %d of %d"):format(r(c.sanity.current), r(c.sanity.GetMaxWithPenalty and c.sanity:GetMaxWithPenalty() or c.sanity.max))
    end
    return #t > 0 and table.concat(t, ", ") or nil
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
S.STATE_MAX = 1990
-- the bytes a state may take: Koetama's own limit (2048 today; it drops a longer state whole, so Proximity Comms cuts
-- at it). A Proximity Comms that says its limit (ProxComms.statemax(), agent API 7 - asked for 2026-11-18, with
-- a Koetama that takes 8 KB) gives the list of what is around the room it needs for its fifty entries
function S.stateMax()
    local P = rawget(_G, "ProxComms")
    -- (read each time: it changes with the admin's Koetama - 2048, or 8192 from Koetama 0.5.18)
    local f = type(P) == "table" and (tonumber(P.version) or 0) >= 7 and (P.statemax or P.stateMax)
    local n = type(f) == "function" and tonumber(f()) or nil
    return n and n > 2048 and (n - 58) or S.STATE_MAX
end
S.HEARD_FOR = 45             -- s a voice heard stays in the state, with where it came from
function S.describe(P)
    local F = C.FOCUS[P.focus] or C.FOCUS.calm
    local o = {}
    -- (drop: when the whole text is too long for a line's state - Proximity Comms cuts it at 2 KB - the parts with
    --  the highest drop go first, whole, instead of whatever happens to be at the end)
    local drops = {}
    local function add(s, drop) if s and s ~= "" then o[#o + 1] = s drops[#o] = drop or 0 end end

    if P.focus == "combat" then
        add("IN DANGER - think of nothing else.")
    elseif P.focus == "alert" then
        add("On your guard.")
    end

    -- your body (always)
    local function of(k)                                         -- (" (93 of 150)": the numbers themselves)
        local st = P.stats and P.stats[k]
        return st and (" (%d of %d)"):format(math.floor(st[1] + 0.5), math.floor(st[2] + 0.5)) or ""
    end
    local body = {("health %d%%"):format(pct(P.health or 1)) .. of("health")}
    local hw = needWord(P.hunger or 1, HUNGER_WORDS)
    if hw then body[#body + 1] = ("hunger %d%%"):format(pct(P.hunger or 1)) .. of("hunger") .. " - " .. hw
    elseif P.focus ~= "combat" then body[#body + 1] = ("hunger %d%%"):format(pct(P.hunger or 1)) .. of("hunger") end
    local sw = needWord(P.sanity or 1, SANITY_WORDS)
    if sw then body[#body + 1] = ("sanity %d%%"):format(pct(P.sanity or 1)) .. of("sanity") .. " - " .. sw
    elseif P.focus == "calm" then body[#body + 1] = ("sanity %d%%"):format(pct(P.sanity or 1)) .. of("sanity") end
    -- (the value itself and the word for it - the user, 2026-11-18: "give them both values and descriptions")
    if P.degrees then
        body[#body + 1] = ("temperature %d degrees (freezing below %d, overheating above %d)%s"):format(
            math.floor(P.degrees + 0.5), P.freezeAt or 0, P.overheatAt or 70, P.temp and (" - " .. P.temp) or "")
    elseif P.temp then body[#body + 1] = P.temp end
    if P.wet then
        local word = P.wet >= C.SOAKED and "soaked" or (P.isWet and "wet" or (P.wet >= 1 and "damp" or nil))
        body[#body + 1] = ("wetness %d of 100 (wet from %d)%s"):format(P.wet, TUNING and TUNING.MOISTURE_WET_THRESHOLD or 35, word and (" - " .. word) or "")
    end
    if P.light == "dark" then body[#body + 1] = "IN THE DARK (Charlie strikes within seconds: two blows kill)" end
    if P.onFire then body[#body + 1] = "ON FIRE" end
    add("You: " .. table.concat(body, ", ") .. ".")
    if P.rates then
        local now10, before = {}, {}
        for _, k in ipairs({"health", "hunger", "sanity"}) do
            local r = P.rates[k]
            now10[#now10 + 1] = k .. " " .. S.num(r[1])
            -- (a change of pace: this 10 s differs from the 10 s before by more than a little)
            if r[2] and math.abs(r[1] - r[2]) > math.max(0.4, 0.25 * math.max(math.abs(r[1]), math.abs(r[2]))) then
                before[#before + 1] = k .. " " .. S.num(r[2])
            end
        end
        add("Change in the last 10 seconds: " .. table.concat(now10, ", ")
            .. (#before > 0 and (" - the pace changed: in the 10 seconds before it was " .. table.concat(before, ", ")) or "") .. ".")
    end

    -- ONE LIST of all that is around, nearest first (the user, 2026-11-18: "when I say items, I mean everything,
    -- including creatures, players with status, berry bushes with status"): people, threats and things together,
    -- when there is a list at all (in a fight there is none: the threats and who is with it have their own lines)
    local oneList = F.things > 0
    local function threatText(th)
        return ("%s%s%s"):format(who(th), th.vitals and (", its " .. th.vitals) or (th.hp and (", its health %d%%"):format(pct(th.hp)) or ""),
            th.on and (", attacking " .. th.on) or "") .. (th.water and ", on the water: out of reach on foot" or "")
    end
    -- threats (in a fight: nearest first)
    if not oneList and P.threats and #P.threats > 0 then
        local t = {}
        for i, th in ipairs(P.threats) do
            if i > 5 then break end
            t[#t + 1] = threatText(th)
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
        add("Pack: " .. ((P.inv and #P.inv > 0) and listItems(P.inv, P.focus == "calm" and 18 or 10) or "empty") .. "."
            .. (P.packFull and (" It is full: every slot holds something." .. P.packFull) or ""))
        if P.food then
            local f = P.food
            -- (and in DAYS - the user, 2026-11-20: "they should be told to plan ahead for food (full hunger) for at
            --  least 2 days into the future": what the pack holds against what a day takes, and what two take)
            local days = f.perDay > 0 and ((": food for %.1f days"):format(math.max(f.raw, f.cooked) / f.perDay)) or ""
            add(("Food: your pack holds %d hunger as it is%s%s. A day of %d minutes takes %d hunger from you, 2 days %d%s; at 0 you lose %d health a minute."):format(
                math.floor(f.raw + 0.5), f.cooked > f.raw + 0.5 and (", %d with all of it cooked"):format(math.floor(f.cooked + 0.5)) or "", days,
                math.floor(f.day / 60 + 0.5), math.floor(f.perDay + 0.5), math.floor(f.perDay * 2 + 0.5),
                f.zeroIn and (f.zeroIn > 0 and ("; your hunger is at 0 in %s at this pace"):format(S.span(f.zeroIn)) or "; your hunger is at 0 now") or "",
                math.floor(f.starve + 0.5)))
        end
    end

    if P.doing then add("You are " .. P.doing .. ".") end
    if P.following then add("You are following " .. P.following .. ".") end

    -- people
    if not oneList and P.people and #P.people > 0 then
        local t = {}
        for _, p in ipairs(P.people) do
            if p.d <= F.players and #t < (P.focus == "combat" and 4 or 8) then
                t[#t + 1] = who(p) .. S.personNote(p, P.focus, #t + 1)
            end
        end
        if #t > 0 then add((P.focus == "combat" and "With you: " or "People: ") .. table.concat(t, "; ") .. ".") end
    end

    -- voices heard lately, with where each came from (those listed under People are seen: no need)
    if P.heard and #P.heard > 0 then
        local t = {}
        for _, h in ipairs(P.heard) do
            t[#t + 1] = ("%s's voice came from %s, %d s ago"):format(h.name, h.d < 3 and "right here" or ("%d m %s"):format(m(h.d), h.dir), h.ago)
        end
        add("Heard: " .. table.concat(t, "; ") .. ".")
    end

    -- the way to safety (danger), the camp
    if P.focus ~= "calm" and P.lightAt then add(("Nearest light: %d m %s."):format(m(P.lightAt.d), P.lightAt.dir)) end
    if P.camp then
        local c = ("Camp: %d m %s"):format(m(P.camp.d), P.camp.dir)
        if P.focus ~= "combat" then
            if P.camp.fire then c = c .. ", fire " .. (P.camp.fireNote or P.camp.fire) else c = c .. ", NO FIRE PLACE" end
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

    -- (its light for the dark: said in a fight too - live run 4: Wendy fought frogs into the night with no light)
    if P.nightIn and (P.nightIn <= (P.focus == "combat" and 90 or 180) or P.phase ~= "day") then
        local have = (P.lights and #P.lights > 0) and table.concat(P.lights, ", ") or "nothing that gives light"
        local fire = P.fireNear and ("%s %d m %s, %s"):format(P.fireNear.name, m(P.fireNear.d), P.fireNear.dir, P.fireNear.note)
            or "none within 60 m"
        add(("Light for the dark: %s. You carry: %s. Burning fire: %s."):format(
            P.nightIn > 0 and ("night falls in %d seconds%s"):format(P.nightIn,
                (P.hours and P.hours.night) and (" and lasts %d"):format(P.hours.night * (TUNING and TUNING.SEG_TIME or 30)) or "")
                or ("it is night for %d more seconds"):format(-P.nightIn), have, fire))
    end
    if P.focus ~= "combat" then
        -- the time (in a fight nobody looks at the sky - but night is a danger of its own, said above)
        -- (the user, 2026-11-17: "tell them what hours are day, what hours are dusk, what hours are night ... and then
        --  tell them what time it is right now. That's it" - the game's clock: 16 hours a day, split anew each season)
        local tm = ("Day %d"):format(P.day or 1)
        if P.hour then tm = tm .. (", hour %d of 16 (%s)"):format(P.hour, P.phase or "day") else tm = tm .. ", " .. (P.phase or "day") end
        tm = tm .. ", " .. (P.season or "autumn") .. (P.rain and ", raining" or "")
        -- (the user, 2026-11-19: "timescale is throwing them off too. When they have 5 minutes until dark, it's a long
        --  time in the game ... explicitly tell them they are working at a different clock where 1 day is X minutes long")
        local seg = TUNING and TUNING.SEG_TIME or 30
        local dayLen = TUNING and TUNING.TOTAL_DAY_TIME or 480
        add(("%s. The clock here is not the one you knew: a whole day, morning to morning, is %d minutes long and an hour is %d seconds. Every time you are told is in these seconds and minutes: %d seconds is an hour, %d minutes is half a day."):format(
            tm, math.floor(dayLen / 60 + 0.5), seg, seg, math.floor(dayLen / 120 + 0.5)))
        if P.hours then
            local parts, from = {}, 1
            for _, ph in ipairs({"day", "dusk", "night"}) do
                local n = P.hours[ph] or 0
                if n > 0 then
                    parts[#parts + 1] = (n == 1 and "%s is hour %d" or "%s is hours %d to %d"):format(ph, from, from + n - 1)
                    from = from + n
                else
                    parts[#parts + 1] = "there is no " .. ph
                end
            end
            add("Today " .. table.concat(parts, ", ") .. " (an hour lasts 30 seconds).")
        end

        -- ALL THAT IS AROUND, nearest first, C.THINGS_MAX entries at most (the user, 2026-11-18: "sort all the
        -- items from closest to farthest and limit the list to 50 max"). F.things bytes is the backstop under it:
        -- Proximity Comms cuts a state at 2048 bytes, so a list longer than that loses its furthest - and says so
        -- TWO LISTS, each nearest first (the user, 2026-11-18: "maybe anything living should go into a separate
        -- list with max 20 cap"): the living - people, animals, what is hostile - C.LIVING_MAX at most, then the
        -- things, C.THINGS_MAX at most. The bytes (F.things, more with a Proximity Comms that takes a longer state)
        -- are shared: the living may take half, the things what is left
        if oneList then
            local room = F.things + (S.stateMax() - S.STATE_MAX)
            local function list(near, max, bytesMax, text)
                table.sort(near, function(a, b) return a.d < b.d end)
                local t, bytes = {}, 0
                for i, e in ipairs(near) do
                    if i > max then break end
                    local tx = text(e, i)
                    if bytes + #tx + 2 > bytesMax and i > 1 then break end
                    bytes = bytes + #tx + 2
                    t[i] = tx
                end
                return t, bytes
            end
            local function thingText(th)
                return ("%s%s %d m %s%s"):format(th.name, th.n > 1 and (" x" .. th.n) or "", m(th.d), th.dir, th.note and (" (" .. th.note .. ")") or "")
            end
            local living, things = {}, {}
            for _, th in ipairs(P.threats or {}) do living[#living + 1] = {d = th.d, threat = th} end
            for _, p in ipairs(P.people or {}) do if p.d <= F.players then living[#living + 1] = {d = p.d, person = p} end end
            for _, th in ipairs(P.things or {}) do
                if th.living then living[#living + 1] = {d = th.d, thing = th} else things[#things + 1] = th end
            end
            local people = 0
            local lt, used = list(living, C.LIVING_MAX, room * 0.5, function(e)
                if e.threat then return "THREAT: " .. threatText(e.threat) end
                if e.person then
                    people = people + 1
                    return who(e.person) .. S.personNote(e.person, P.focus, people)
                end
                return thingText(e.thing)
            end)
            local tt = list(things, C.THINGS_MAX, room - used, thingText)
            local function cutNote(t, all) return #t < #all and ("; the %d nearest of %d"):format(#t, #all) or "" end
            if #living == 0 then add("Living around you: nobody and nothing.")
            else
                add(("Living around you, nearest first (creatures within %d m, people within %d m%s): %s."):format(
                    F.radius, F.players, cutNote(lt, living), table.concat(lt, "; ")))
            end
            if #things == 0 then add(("Things around you (within %d m): nothing."):format(F.radius))
            else
                add(("Things around you, nearest first (within %d m%s): %s."):format(F.radius, cutNote(tt, things), table.concat(tt, "; ")))
            end
        end

        if P.coast and P.focus ~= "combat" then add(S.coastText(P.coast), 2) end

        if P.craft and #P.craft > 0 and P.focus == "calm" then add("You can craft now: " .. table.concat(P.craft, ", ") .. ".", 2) end

        if P.pins and #P.pins > 0 then
            local t = {}
            for _, p in ipairs(P.pins) do
                local where = p.d < 6 and "here" or ("%d m %s"):format(math.floor(p.d / 5 + 0.5) * 5, p.dir)
                t[#t + 1] = ('"%s" (%s)%s'):format(p.name, where, p.note ~= "" and (": " .. p.note) or "")
            end
            -- (the user, 2026-11-19: "they should be told that they can't see each other's pins")
            add("Places you pinned (only you see your pins: the others see none of them, and you none of theirs): " .. table.concat(t, "; ") .. ".", 3)
        end
        if F.goals then
            if P.goals and #P.goals > 0 then
                -- (each goal with its steps, the subgoals it wrote: the user, 2026-11-18)
                local Memory = require "aivillagers/memory"
                local t = {}
                for i, g in ipairs(P.goals) do t[i] = Memory.goalText(g) end
                -- (the user, 2026-11-20: "you should tell them to methodically go through goals by checking off each
                --  subgoal when done")
                add("Your goals: " .. table.concat(t, "; ") .. ". Go through them methodically, one step at a time, in order: when a step is done, check it off (set_goals again, with ✓ before that step) and take the next. Steps with ✓ are done; a goal whose steps are all done is left out.")
            end
            if P.notes and #P.notes > 0 then
                -- (the journal: its newest entries here, as many as fit in some 450 bytes; all of it with the
                --  journal function)
                local t, bytes, first = {}, 0, #P.notes + 1
                for i = #P.notes, 1, -1 do
                    local e = ("%d. %s"):format(i, P.notes[i])
                    if bytes + #e > 450 and #t > 0 then break end
                    table.insert(t, 1, e)
                    bytes, first = bytes + #e + 2, i
                end
                add(("Your journal (%d entr%s%s): %s."):format(#P.notes, #P.notes == 1 and "y" or "ies",
                    first > 1 and (", the newest " .. #t .. " here - journal reads all") or "", table.concat(t, "; ")), 4)
            end
            if P.events and #P.events > 0 then add("Lately: " .. table.concat(P.events, " "), 6) end
        end
        -- its last actions and why (the user, 2026-11-18: "know their 2 previous actions and a brief description of
        -- why they were doing their previous actions"): the one in hand, if any, and the two before it
        if P.actions and #P.actions > 0 then
            local t = {}
            for i, a in ipairs(P.actions) do
                if i > 3 then break end
                t[#t + 1] = ("%d. %s%s - %s"):format(i, a.what, a.why ~= "" and (" - why: " .. a.why) or "",
                    a.state == "going" and "still going" or a.state)
            end
            add("Your last actions, newest first: " .. table.concat(t, "; ") .. ".", 5)
        end
    end

    local s = table.concat(o, " ")
    local MAX = S.stateMax()
    while #s > MAX do
        local worst
        for i = 1, #o do if drops[i] > 0 and (not worst or drops[i] > drops[worst]) then worst = i end end
        if not worst then break end
        table.remove(o, worst)
        table.remove(drops, worst)
        s = table.concat(o, " ")
    end
    if #s > MAX then s = s:sub(1, MAX - 3) .. "..." end
    return s
end

-- ============================================================================================ reading the game

-- ONE NAME IN THE GAME, DIFFERENT THINGS (the user, 2026-11-19: "theres 2 different types of boulders, one with gold
-- veins and one without. Are you distinguishing them to the villagers?" - they were not: a player tells them apart by
-- eye, a villager has only the name, and the game calls them all "Boulder"). Each gets a name of its own, which also
-- keeps them apart in what is remembered and in what is asked for (mine: what)
local OWN_NAMES = {
    rock2 = "Gold Vein Boulder", rock_flintless = "Flintless Boulder", rock_flintless_med = "Flintless Boulder",
    rock_flintless_low = "Flintless Boulder", rock_moon = "Moon Rock Boulder", rock_moon_shell = "Moon Rock Boulder",
    pond_mos = "Mosquito Pond", pond_cave = "Cave Pond", antlion_sinkhole = "Collapsed Ground",
    stalagmite_tall = "Tall Stalagmite", deciduous_root = "Birchnut Root", tentacle_pillar = "Big Tentacle",
}
-- (asked for by its own name - "gold vein boulder", "burnt evergreen" - it is that one and no plain "boulder")
S.OWN_WORDS = {"burnt "}
for _, n in pairs(OWN_NAMES) do S.OWN_WORDS[#S.OWN_WORDS + 1] = n:lower() end
local function nameOf(e)
    if e:HasTag("player") then return e.name or "someone" end
    if e.aiv then return e.aiv.name end
    local n = OWN_NAMES[e.prefab] or (e.GetDisplayName and e:GetDisplayName())
    if n and n ~= "" and not n:find("MISSING NAME") then
        -- (burnt: the same name in the game, and another thing - a burnt tree gives charcoal, a burnt machine nothing)
        if e:HasTag("burnt") and not n:find("Burnt", 1, true) then n = "Burnt " .. n end
        return n
    end
    return e.prefab or "something"
end
S.nameOf = nameOf

-- WHAT FALLS OUT OF IT when it is mined or felled, from the game's own loot (a small tree and a tall one, a boulder
-- with flint and one without: the same name, not the same yield): "3 rocks, 1 gold nugget, 1 flint"; what only
-- sometimes falls is not counted. nil: nothing known
function S.yields(e)
    local ld = e.components.lootdropper
    if not ld then return nil end
    if e:HasTag("burnt") and e.components.workable and e.components.workable:GetWorkAction() == ACTIONS.CHOP then return "1 charcoal", {charcoal = 1} end
    local n, order = {}, {}
    local function add(p, chance)
        if type(p) ~= "string" or (chance or 1) < 1 then return end
        if not n[p] then order[#order + 1] = p end
        n[p] = (n[p] or 0) + 1
    end
    for _, p in ipairs(ld.loot or {}) do add(p, 1) end
    for _, l in ipairs(ld.chanceloottable and LootTables and LootTables[ld.chanceloottable] or {}) do add(l[1], l[2]) end
    for _, l in ipairs(ld.chanceloot or {}) do add(l.prefab, l.chance) end
    if #order == 0 then return nil end
    local t = {}
    for _, p in ipairs(order) do
        t[#t + 1] = ("%d %s"):format(n[p], (STRINGS.NAMES[p:upper()] or p):lower())
    end
    return table.concat(t, ", "), n
end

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

-- is a thing where feet can't go: afloat, or on ground that can't be walked
-- NO WAY TO IT FROM HERE (the user, 2026-11-19, with a picture of two villagers at the edge of a channel, "gathering
-- twigs" that grew on the far bank: "they're repeating it and getting stuck"). The thing stands on land, so it was
-- "in reach"; the walk to it ended at the water, that task gave it up after 4 s - and the next call picked the same
-- one again, for nothing was kept. Now: 1. a thing with water (or a wall) on the straight line to it is taken only
-- when a way round is found, by one bend up to 16 m to either side; 2. one a walk failed at is remembered, for 4
-- minutes and while the villager is within 25 m of where it gave up; 3. the list of things says so, and so does the
-- answer to asking for it.
function S.clearLine(inst, ax, az, bx, bz)
    local PF = TheWorld.Pathfinder
    if not PF then return true end
    local ok, free = pcall(PF.IsClear, PF, ax, 0, az, bx, 0, bz, inst.components.locomotor and inst.components.locomotor.pathcaps or nil)
    if not ok or free then return true end
    -- (the pathfinder says no: a wall, water - or only the corner of a jagged coast clipped. Land under every metre
    --  of the line, and half a metre to both sides of it, is a line that can be walked)
    local dx, dz = bx - ax, bz - az
    local l = math.sqrt(dx * dx + dz * dz)
    if l < 0.5 then return true end
    if l > 40 then return false end
    local nx, nz = -dz / l * 0.5, dx / l * 0.5
    local Map = TheWorld.Map
    for d = 0, l, 1 do
        local px, pz = ax + dx / l * d, az + dz / l * d
        if not (Map:IsPassableAtPoint(px, 0, pz, false, true) and Map:IsPassableAtPoint(px + nx, 0, pz + nz, false, true)
            and Map:IsPassableAtPoint(px - nx, 0, pz - nz, false, true)) then return false end
    end
    return Map:IsPassableAtPoint(bx, 0, bz, false, true)
end
-- THE WAY ON FOOT ROUND WATER (the user, 2026-11-19: "can you implement a pathfinding algorithm for those kinds of
-- situations? also, can you measure the distances to objects via pathfinding (just the water part)?"). The game's own
-- search (the locomotor's) gives up on a long way round, and then walks straight at the water. This one: the ground
-- in tiles of 4 m, every tile within S.FLOOD_TILES of the villager that can be walked to over land, each with how far
-- that is on foot and the tile before it (Dijkstra; a diagonal only between two land tiles, so no corner is cut
-- through water). One flood answers for everything around: how far a thing is on foot, whether there is a way at
-- all, and the way itself. Kept 8 s, while the villager is within 2 m of where it was made. Boats are not land here:
-- a villager cannot sail one.
local TILE = 4
S.FLOOD_TILES = 30                                              -- (120 m to every side)
local function tkey(i, j) return (i + 128) * 512 + (j + 128) end
function S.flood(inst)
    local v = inst.aiv
    if not v then return nil end
    local x, _, z = inst.Transform:GetWorldPosition()
    local f = v.flood
    if f and GetTime() - f.t < 8 and (x - f.x) ^ 2 + (z - f.z) ^ 2 < 4 then return f end
    local Map = TheWorld.Map
    local cx, _, cz = Map:GetTileCenterPoint(x, 0, z)
    if not cx then return nil end
    f = {t = GetTime(), x = x, z = z, cx = cx, cz = cz, dist = {}, prev = {}}
    local pass = {[tkey(0, 0)] = true}
    local function ok(i, j)
        if i > S.FLOOD_TILES or i < -S.FLOOD_TILES or j > S.FLOOD_TILES or j < -S.FLOOD_TILES then return false end
        local k = tkey(i, j)
        local p = pass[k]
        if p == nil then
            p = Map:IsPassableAtPoint(cx + i * TILE, 0, cz + j * TILE, false, true) and true or false
            pass[k] = p
        end
        return p
    end
    local heap, n = {}, 0
    local function push(d, i, j)
        n = n + 1
        local at = n
        heap[at] = {d, i, j}
        while at > 1 do
            local up = math.floor(at / 2)
            if heap[up][1] <= heap[at][1] then break end
            heap[up], heap[at] = heap[at], heap[up]
            at = up
        end
    end
    local function pop()
        local top = heap[1]
        heap[1] = heap[n]
        heap[n] = nil
        n = n - 1
        local at = 1
        while true do
            local l, r, m = at * 2, at * 2 + 1, at
            if l <= n and heap[l][1] < heap[m][1] then m = l end
            if r <= n and heap[r][1] < heap[m][1] then m = r end
            if m == at then break end
            heap[m], heap[at] = heap[at], heap[m]
            at = m
        end
        return top
    end
    local dist, prev = f.dist, f.prev
    dist[tkey(0, 0)] = 0
    push(0, 0, 0)
    local DIAG = TILE * 1.4142
    while n > 0 do
        local top = pop()
        local d, i, j = top[1], top[2], top[3]
        if d <= dist[tkey(i, j)] then
            for di = -1, 1 do
                for dj = -1, 1 do
                    if (di ~= 0 or dj ~= 0) and ok(i + di, j + dj) and (di == 0 or dj == 0 or (ok(i + di, j) and ok(i, j + dj))) then
                        local nd = d + ((di ~= 0 and dj ~= 0) and DIAG or TILE)
                        local k = tkey(i + di, j + dj)
                        if not dist[k] or nd < dist[k] then
                            dist[k], prev[k] = nd, {i, j}
                            push(nd, i + di, j + dj)
                        end
                    end
                end
            end
        end
    end
    v.flood = f
    return f
end
-- the tile of a spot in a flood: its own, or (a thing on a shore, its tile's middle in the water) the nearest of
-- those around it that the flood reached
local function floodTile(f, ex, ez)
    local i, j = math.floor((ex - f.cx) / TILE + 0.5), math.floor((ez - f.cz) / TILE + 0.5)
    if f.dist[tkey(i, j)] then return i, j end
    local bi, bj, bd
    for di = -1, 1 do
        for dj = -1, 1 do
            local d = f.dist[tkey(i + di, j + dj)]
            if d and (not bd or d < bd) then bi, bj, bd = i + di, j + dj, d end
        end
    end
    return bi, bj
end
-- HOW FAR ON FOOT: the straight line when nothing is between; else by the flood; nil: no way within its reach
function S.walkDist(inst, ex, ez)
    local x, _, z = inst.Transform:GetWorldPosition()
    local straight = math.sqrt((ex - x) ^ 2 + (ez - z) ^ 2)
    if S.clearLine(inst, x, z, ex, ez) then return straight, true end
    local f = S.flood(inst)
    if not f then return straight, true end
    local i, j = floodTile(f, ex, ez)
    if not i then return nil end
    return math.max(straight, f.dist[tkey(i, j)]), false
end
-- THE WAY: the middles of the tiles from here to there, the spot itself last; nil: none
function S.route(inst, ex, ez)
    local f = S.flood(inst)
    if not f then return nil end
    local i, j = floodTile(f, ex, ez)
    if not i then return nil end
    local pts = {{x = ex, z = ez}}
    while not (i == 0 and j == 0) do
        table.insert(pts, 1, {x = f.cx + i * TILE, z = f.cz + j * TILE})
        local p = f.prev[tkey(i, j)]
        if not p then break end
        i, j = p[1], p[2]
    end
    return {pts = pts, tx = ex, tz = ez, t = GetTime(), len = f.dist[tkey(floodTile(f, ex, ez))]}
end
-- THE COAST NEAR IT, as markers (the user, 2026-11-19: "Can you just give the positions of the coast line? say coast
-- line is drawn with these markers xxx yyy ... and the direction of the water"). The last land before water, within
-- S.COAST_M of the villager: up to 8 spots at least 10 m from one another, the nearest first chosen, then put in
-- order round the villager so that they read as a line; each with how far and which way it is, and on which side of
-- it the water lies. nil: no water that near. (Kept 8 s, as the flood is.)
S.COAST_M = 40
function S.coast(inst)
    local v = inst.aiv
    local x, _, z = inst.Transform:GetWorldPosition()
    local c = v and v.coast
    if c and GetTime() - c.t < 8 and (x - c.x) ^ 2 + (z - c.z) ^ 2 < 4 then return c.marks end
    local Map = TheWorld.Map
    local cx, _, cz = Map:GetTileCenterPoint(x, 0, z)
    if not cx then return nil end
    local R = math.floor(S.COAST_M / TILE)
    local land = {}
    local function ok(i, j)
        local k = tkey(i, j)
        if land[k] == nil then land[k] = Map:IsPassableAtPoint(cx + i * TILE, 0, cz + j * TILE, false, true) and true or false end
        return land[k]
    end
    local shore = {}
    for i = -R, R do
        for j = -R, R do
            if i * i + j * j <= R * R and ok(i, j) then
                local wx, wz, n = 0, 0, 0
                for _, o in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do
                    if not ok(i + o[1], j + o[2]) then wx, wz, n = wx + o[1], wz + o[2], n + 1 end
                end
                if n > 0 and (wx ~= 0 or wz ~= 0) then
                    local px, pz = cx + i * TILE, cz + j * TILE
                    shore[#shore + 1] = {x = px, z = pz, d = math.sqrt((px - x) ^ 2 + (pz - z) ^ 2), water = S.dir(wx * 10, wz * 10)}
                end
            end
        end
    end
    local marks
    if #shore > 0 then
        table.sort(shore, function(a, b) return a.d < b.d end)
        marks = {}
        for _, s in ipairs(shore) do
            local far = true
            for _, m in ipairs(marks) do
                if (m.x - s.x) ^ 2 + (m.z - s.z) ^ 2 < 100 then far = false break end
            end
            if far then
                s.dir = S.dir(s.x - x, s.z - z)
                s.a = math.atan2(s.z - z, s.x - x)
                marks[#marks + 1] = s
                if #marks >= 8 then break end
            end
        end
        table.sort(marks, function(a, b) return a.a < b.a end)
    end
    if v then v.coast = {t = GetTime(), x = x, z = z, marks = marks} end
    return marks
end
-- (pure: the markers as a line of text)
function S.coastText(marks)
    if not marks or #marks == 0 then return nil end
    -- (a stretch of shore for each side the water lies on: the two banks of a channel are two lines, not one)
    local sides, order = {}, {}
    for _, m in ipairs(marks) do
        if not sides[m.water] then sides[m.water] = {} order[#order + 1] = m.water end
        local t = sides[m.water]
        t[#t + 1] = m.d < 3 and "where you stand" or ("%d m %s"):format(math.floor(m.d + 0.5), m.dir)
    end
    local parts = {}
    for _, w in ipairs(order) do
        parts[#parts + 1] = ("%s - the water is on the %s side of %s"):format(table.concat(sides[w], ", "), w, #sides[w] == 1 and "it" or "these")
    end
    return ("Coast: the shore within %d m of you, as spots on the last land before the water: %s."):format(S.COAST_M, table.concat(parts, "; "))
end

function S.wayTo(inst, ex, ez)
    return S.walkDist(inst, ex, ez) ~= nil
end
function S.markNoWay(inst, e)
    local v = inst.aiv
    if not (v and e) then return end
    v.noWay = v.noWay or setmetatable({}, {__mode = "k"})
    local x, _, z = inst.Transform:GetWorldPosition()
    v.noWay[e] = {t = GetTime(), x = x, z = z}
end
function S.noWay(inst, e)
    local m = inst.aiv and inst.aiv.noWay and inst.aiv.noWay[e]
    if not m then return false end
    if GetTime() - m.t > 240 or inst:GetDistanceSqToPoint(m.x, 0, m.z) > 625 then inst.aiv.noWay[e] = nil return false end
    return true
end
-- (marked by a walk that failed, or no way on foot by the flood)
-- is this (a trap) right on a rabbit hole?
function S.onRabbitHole(e)
    local x, _, z = e.Transform:GetWorldPosition()
    for _, o in ipairs(TheSim:FindEntities(x, 0, z, 2)) do if o.prefab == "rabbithole" then return true end end
    return false
end

function S.cutOff(inst, e)
    if S.noWay(inst, e) then return true end
    local ex, _, ez = e.Transform:GetWorldPosition()
    return not S.wayTo(inst, ex, ez)
end

function S.outOfReach(e)
    if e.components.floater and e.components.floater:IsFloating() then return true end
    local x, _, z = e.Transform:GetWorldPosition()
    return not TheWorld.Map:IsPassableAtPoint(x, 0, z)
end

-- WORTH TAKING BEFORE SOMETHING ELSE DOES: meat (animals take it, and it spoils), gold and gems, and what is held or
-- worn - a tool, a weapon, armour
local PRECIOUS = {goldnugget = true, gears = true, redgem = true, bluegem = true, purplegem = true, nightmarefuel = true}
function S.important(e)
    local it = e.components.inventoryitem
    if not it or it:IsHeld() or not it.canbepickedup then return false end
    local ed = e.components.edible
    if ed and FOODTYPE and ed.foodtype == FOODTYPE.MEAT then return true end
    return PRECIOUS[e.prefab] == true or e.components.equippable ~= nil or e.components.tool ~= nil
end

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

-- what eating it gives THIS eater, as it is now (stale and spoiled food gives less): "hunger +12.5, health +1,
-- sanity -10" (the user, 2026-11-17: "they need to know all the stat values for food"); nil: not food for it
local function num(x)
    local s = ("%+.1f"):format(x):gsub("%.0$", "")
    return (s == "+0" or s == "-0") and "0" or s
end
S.num = num
function S.foodNote(inst, it)
    local ed = it.components.edible
    if not (ed and inst.components.eater and inst.components.eater:CanEat(it)) then return nil end
    local ok, h, hp, sn = pcall(function() return ed:GetHunger(inst), ed:GetHealth(inst), ed:GetSanity(inst) end)
    if not ok then return nil end
    return ("hunger %s, health %s, sanity %s"):format(num(h or 0), num(hp or 0), num(sn or 0))
end

-- WHAT A FIRE MAKES OF IT (the user, 2026-11-18: "I don't think they realize they can cook things in fire" - seen:
-- eleven tries to eat a raw birchnut, which is no food until it is roasted): the cooked thing's name and what it
-- gives, read off the thing itself once a kind; nil: it can't be cooked on a fire
local COOKED = {}
function S.cookedNote(inst, it)
    local ck = it.components.cookable
    if not ck then return nil end
    local key = it.prefab
    if COOKED[key] == nil then
        COOKED[key] = false
        local ok, product = pcall(function()
            return type(ck.product) == "function" and ck.product(it, nil, inst) or ck.product
        end)
        if ok and type(product) == "string" then
            local made = SpawnPrefab(product)
            if made then
                local ed = made.components.edible
                if ed then
                    COOKED[key] = {name = nameOf(made), hunger = ed.hungervalue or 0, health = ed.healthvalue or 0, sanity = ed.sanityvalue or 0}
                end
                made:Remove()
            end
        end
    end
    local c = COOKED[key]
    return c and ("cooked on a fire it is %s: hunger %s, health %s, sanity %s"):format(c.name, num(c.hunger), num(c.health), num(c.sanity)) or nil
end

-- what a thing in the pack is as food: what it gives raw (or that it can't be eaten raw), and cooked
function S.packFoodNote(inst, it)
    local raw, cooked = S.foodNote(inst, it), S.cookedNote(inst, it)
    if raw and cooked then return raw .. "; " .. cooked end
    if cooked then return "not food while raw; " .. cooked end
    return raw
end

-- HOW FAST ITS BODY CHANGES (the user, 2026-11-17: "see how fast their stats are changing in the last 10 seconds (if
-- there's a change in the pace, they need to know that too)"): health, hunger and sanity are sampled once a second
-- (S.sample, from the mind's tick); S.rates gives each one's change over the last 10 s and over the 10 s before
S.SAMPLES = 21
function S.sample(inst)
    local v = inst.aiv
    if not v then return end
    local sm = v.samples
    if not sm then sm = {}; v.samples = sm end
    sm[#sm + 1] = {inst.components.health.currenthealth, inst.components.hunger.current, inst.components.sanity.current}
    while #sm > S.SAMPLES do table.remove(sm, 1) end
end
function S.rates(inst)
    local sm = inst.aiv and inst.aiv.samples
    if not sm or #sm < 11 then return nil end
    local n = #sm
    local out = {}
    for i, k in ipairs({"health", "hunger", "sanity"}) do
        out[k] = {sm[n][i] - sm[n - 10][i], n >= 21 and (sm[n - 10][i] - sm[n - 20][i]) or nil}
    end
    return out
end

-- a crock pot or a drying rack, as it stands: empty, at work (and for how long), or done (and with what)
function S.cookNote(e)
    local function name(p) return p and (STRINGS.NAMES[string.upper(p)] or p) or "something" end
    local st, dr = e.components.stewer, e.components.dryingrack and e.components.container
    if st then
        -- (the dish with what it is worth, from the game's own table)
        local function worth(p)
            local ok, pf = pcall(require, "preparedfoods")
            local f = ok and type(pf) == "table" and p and pf[p]
            return f and (" (hunger %s, health %s, sanity %s)"):format(S.num(f.hunger or 0), S.num(f.health or 0), S.num(f.sanity or 0)) or ""
        end
        if st:IsDone() then return "done: " .. name(st.product) .. worth(st.product) .. " inside - take it (gather)" end
        if st:IsCooking() then return ("cooking %s%s, ready in %s"):format(name(st.product), worth(st.product), S.span(st:GetTimeToCook() or 0)) end
        return "empty"
    elseif dr then
        local done, drying, free = {}, 0, 0
        local dryLeft, dryPaused
        for slot = 1, dr:GetNumSlots() do
            local it = dr:GetItemInSlot(slot)
            if not it then free = free + 1
            elseif it.components.dryable then
                drying = drying + 1
                local info = e.components.dryingrack.dryinginfo and e.components.dryingrack.dryinginfo[it]
                local left = info and (taskLeft(info.task) or tonumber(info.drytime))
                if left and (not dryLeft or left > dryLeft) then dryLeft = left end
                if info and not info.task then dryPaused = true end
            else done[#done + 1] = name(it.prefab) end
        end
        local t = {}
        if #done > 0 then t[#t + 1] = "done: " .. table.concat(done, ", ") .. " - take it (gather)" end
        if drying > 0 then
            t[#t + 1] = drying .. " drying" .. (dryLeft and (" (done in %s%s)"):format(S.span(dryLeft), dryPaused and ", not drying now: rain" or "") or "")
        end
        if free > 0 then t[#t + 1] = free .. " free" end
        return table.concat(t, ", ")
    end
end

-- ALL IT CARRIES LOOSE: its pack's slots, then those of a backpack it wears (the game's "overflow": what does not fit
-- the pack goes there by itself). Until 2026-11-19 only the pack was looked at: a backpack could be made and held
-- nothing a villager knew of.
function S.slots(inst)
    local I = inst.components.inventory
    local t = {}
    if not I then return t end
    for k = 1, I.maxslots do if I.itemslots[k] then t[#t + 1] = I.itemslots[k] end end
    local over = I:GetOverflowContainer()
    if over then
        for k = 1, over.numslots do if over.slots[k] then t[#t + 1] = over.slots[k] end end
    end
    return t
end
-- no room for one more thing (of this kind: a stack of it that is not full is room)
function S.packFull(inst, forPrefab)
    local I = inst.components.inventory
    local over = I:GetOverflowContainer()
    if not I:IsFull() or (over and not over:IsFull()) then return false end
    if forPrefab then
        for _, it in ipairs(S.slots(inst)) do
            if it.prefab == forPrefab and it.components.stackable and not it.components.stackable:IsFull() then return false end
        end
    end
    return true
end
-- WHAT A FULL PACK CAN DO ABOUT IT (the user, 2026-11-19: "when their inventory is full, they should get a suggestion
-- to make a chest or backpack"): only what it has not got
function S.fullNote(inst)
    local I = inst.components.inventory
    local worn = I:GetOverflowContainer() ~= nil
    local x, _, z = inst.Transform:GetWorldPosition()
    local chest = #TheSim:FindEntities(x, 0, z, 40, {"chest"}) > 0
    local t = {}
    if not worn then t[#t + 1] = "a backpack (worn on the body, in place of armour: 8 more slots)" end
    if not chest then t[#t + 1] = "a chest at the camp (9 slots, for all)" end
    if #t == 0 then return "" end
    return " Consider making " .. table.concat(t, " or ") .. " to hold more."
end

function S.inventory(inst)
    local inv, byName = {}, {}
    local I = inst.components.inventory
    if not I then return inv end
    for _, it in ipairs(S.slots(inst)) do
        if it then
            local n = nameOf(it)
            n = n .. S.wear(it)
            local cnt = it.components.stackable and it.components.stackable:StackSize() or 1
            if byName[n] then byName[n].n = byName[n].n + cnt
            else
                byName[n] = {name = n, n = cnt, tag = S.itemTag(it), prefab = it.prefab, food = S.packFoodNote(inst, it),
                    use = (it.components.deployable and it:HasTag("deployedplant") and "to plant") or (it.components.fertilizer and "fertilizer") or nil}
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
-- how a fire reads to a villager: its fuel as a number (the user, 2026-11-17: "can you just show them a % number?")
-- (and the seconds it still burns at the pace it burns now - the user, 2026-11-19: "they still get a fire going
--  right at dusk": they knew when night came, not that a new campfire is burnt out before it does)
local function burnLeft(e)
    local f = e and e.components and e.components.fueled
    if not f or not f.currentfuel then return nil end
    local rate = (tonumber(f.rate) or 1) * (f.rate_modifiers and f.rate_modifiers.Get and f.rate_modifiers:Get() or 1)
    if rate <= 0 then return nil end
    return math.floor(f.currentfuel / rate + 0.5)
end
S.burnLeft = burnLeft
-- A FIRE THAT SETS ALIGHT WHAT IS NEAR IT (the user, 2026-11-19: "put a warning that if the fire is too big, it will
-- burn things around it. find out where that threshold is and tell them a number"). The game's campfire
-- (prefabs/campfire.lua) spreads by its fuel, in four steps: within 1 m under 25%, 2 m under 50%, 3 m under 75% and
-- 4 m from 75% up - where it also heats what is there twice as fast. A fire pit has no such thing in it: it never
-- spreads. Read from the fire itself. `big`: only said from the top step.
function S.fireSpread(e, big)
    local p, f = e.components.propagator, e.components.fueled
    if not (p and f) or f:IsEmpty() or not p.propagaterange then return "" end
    if big and f:GetCurrentSection() < f.sections then return "" end
    -- (and what lies or stands within that now - the user, 2026-11-19: "put a warning beside fireplace that things
    --  laying around it will burn": by name, the things that can catch fire and have not yet)
    local x, _, z = e.Transform:GetWorldPosition()
    local names, count, kinds = {}, {}, 0
    for _, o in ipairs(TheSim:FindEntities(x, 0, z, p.propagaterange, nil, {"INLIMBO", "FX", "DECOR", "fireimmune", "burnt", "player", "aivillager"})) do
        if o ~= e and o.components.burnable and o.components.propagator and not o.components.burnable:IsBurning() then
            local n = S.nameOf(o)
            if not count[n] then
                kinds = kinds + 1
                if #names < 4 then names[#names + 1] = n end
            end
            count[n] = (count[n] or 0) + (o.components.stackable and o.components.stackable:StackSize() or 1)
        end
    end
    for i, n in ipairs(names) do names[i] = count[n] > 1 and ("%d %s"):format(count[n], n) or n end
    local near = kinds == 0 and "nothing that burns is within that now"
        or ("WITHIN THAT NOW AND WILL CATCH FIRE: %s%s"):format(table.concat(names, ", "), kinds > #names and (" and %d more kinds"):format(kinds - #names) or "")
    return ("; at this size it sets alight what burns within %d m of it%s - %s"):format(p.propagaterange,
        f:GetCurrentSection() >= f.sections and " (a campfire at 75% fuel or over: its widest and fastest)" or "", near)
end
local function fireNote(e)
    local f = e.components.fueled
    if not f or f:IsEmpty() then return "out" end
    local left = burnLeft(e)
    return ("burning, %d%% fuel%s%s"):format(math.max(1, math.floor(f:GetPercent() * 100 + 0.5)),
        left and (" - burns %s more"):format(S.span(left)) or "", S.fireSpread(e))
end
S.fireNote = fireNote

function S.isFireRecipe(r) return r[2] == "campfire" or r[2] == "firepit" end
function S.isFirePlace(e) return e:HasTag("campfire") and e.components.fueled ~= nil end

-- the game's clock: the hour now (1 to 16) and how many hours today's day, dusk and night have (they change with the
-- season). The clock tells how long until each other phase; the phase we are in is measured by how far through it is.
local lastHours
function S.clock()
    local W = TheWorld.state
    local hour = W.time and math.max(1, math.min(16, math.floor(W.time * 16) + 1)) or nil
    local clock = TheWorld.net and TheWorld.net.components.clock
    if clock and clock.GetTimeUntilPhase and W.timeinphase and W.timeinphase < 0.95 then
        local order = {"day", "dusk", "night"}
        local cur = (W.isday and 1) or (W.isdusk and 2) or 3
        local n1, n2 = order[cur % 3 + 1], order[(cur + 1) % 3 + 1]
        local seg = TUNING.SEG_TIME or 30
        local u1, u2 = clock:GetTimeUntilPhase(n1), clock:GetTimeUntilPhase(n2)
        local h = {}
        h[order[cur]] = math.floor(u1 / (1 - W.timeinphase) / seg + 0.5)
        h[n1] = math.floor((u2 - u1) / seg + 0.5)
        h[n2] = 16 - h[order[cur]] - h[n1]
        if h.day >= 0 and h.dusk >= 0 and h.night >= 0 then lastHours = h end
    end
    return hour, lastHours
end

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
    P.hour, P.hours = S.clock()
    do
        -- (seconds to night, or - at night - minus the seconds it still lasts; what it carries that gives light; the
        --  nearest fire that burns)
        local clock = TheWorld.net and TheWorld.net.components.clock
        if clock and clock.GetTimeUntilPhase then
            if W.isnight then P.nightIn = -math.floor(clock:GetTimeUntilPhase("day") + 0.5)
            else P.nightIn = math.floor(clock:GetTimeUntilPhase("night") + 0.5) end
        end
        P.lights = {}
        local I = inst.components.inventory
        local function light(it)
            if it and (it.prefab == "torch" or it.prefab == "lantern" or it.prefab == "minerhat") then
                P.lights[#P.lights + 1] = nameOf(it) .. S.wear(it)
            end
        end
        for _, it in ipairs(S.slots(inst)) do light(it) end
        for _, it in pairs(I.equipslots) do light(it) end
        local best, bd
        for _, e in ipairs(TheSim:FindEntities(x, y, z, 60, {"campfire"}, {"INLIMBO"})) do
            local f = e.components.fueled
            if f and not f:IsEmpty() then
                local d = math.sqrt(inst:GetDistanceSqToInst(e))
                if not bd or d < bd then best, bd = e, d end
            end
        end
        if best then
            local d, dir = rel(best)
            P.fireNear = {name = nameOf(best), d = d, dir = dir, note = ("%d%% fuel"):format(math.max(1, math.floor(best.components.fueled:GetPercent() * 100 + 0.5)))}
        end
    end
    P.season, P.rain = W.season, W.israining
    P.health = inst.components.health:GetPercent()
    P.hunger, P.sanity = N:HungerPercent(), N:SanityPercent()
    local H, Hu, Sa = inst.components.health, inst.components.hunger, inst.components.sanity
    P.stats = {health = {H.currenthealth, H:GetMaxWithPenalty()}, hunger = {Hu.current, Hu.max}, sanity = {Sa.current, Sa:GetMaxWithPenalty()}}
    P.rates = S.rates(inst)
    P.temp = N:Temp()
    P.wet, P.isWet = N:Wetness()
    P.degrees, P.freezeAt, P.overheatAt = N:Degrees()
    P.light = N:InDark() and "dark" or nil
    P.onFire = inst.components.burnable ~= nil and inst.components.burnable:IsBurning()

    local function eq(slot)
        local it = I:GetEquippedItem(slot)
        if not it then return nil end
        local n = nameOf(it)
        return n .. S.wear(it)
    end
    P.hands, P.body, P.head = eq(EQUIPSLOTS.HANDS), eq(EQUIPSLOTS.BODY), eq(EQUIPSLOTS.HEAD)
    P.inv = S.inventory(inst)
    P.packFull = S.packFull(inst) and S.fullNote(inst) or nil
    -- FOOD AGAINST HUNGER, in numbers (the long runs of 2026-11-19: four who need some 60 things to eat in two days
    -- picked 17 and 22, and one starved with 27 logs in its pack): what the pack holds in hunger, as it is and
    -- cooked; what a day takes; when hunger is at 0 at this pace; what 0 costs
    do
        local h, I, eater = inst.components.hunger, inst.components.inventory, inst.components.eater
        if h and I and eater then
            local raw, best = 0, 0
            local function count(it)
                if not it then return end
                local n = it.components.stackable and it.components.stackable:StackSize() or 1
                local r = (it.components.edible and eater:CanEat(it)) and math.max(0, it.components.edible:GetHunger(inst) or 0) or 0
                local c = r
                -- (what a fire makes of it: S.cookedNote's own table, a kind looked up once)
                if it.components.cookable then
                    S.cookedNote(inst, it)
                    local ck = COOKED[it.prefab]
                    if ck then c = math.max(c, ck.hunger or 0) end
                end
                raw, best = raw + r * n, best + c * n
            end
            for _, it in ipairs(S.slots(inst)) do count(it) end
            local rate = (h.hungerrate or 0) * (h.burnrate or 1) * (h.burnratemodifiers and h.burnratemodifiers.Get and h.burnratemodifiers:Get() or 1)
            local day = TUNING.TOTAL_DAY_TIME or 480
            P.food = {raw = raw, cooked = best, perDay = rate * day, day = day, zeroIn = rate > 0 and h.current / rate or nil,
                starve = (h.hurtrate or 0) * 60, max = h.max}
        end
    end

    local Tasks = require "aivillagers/tasks"
    P.doing = Tasks.doing(inst)
    local leader = inst.components.follower:GetLeader()
    local chase = inst.aiv and inst.aiv.chase
    P.following = (leader and nameOf(leader)) or (chase and chase:IsValid() and nameOf(chase)) or nil

    -- threats, people
    P.threats, P.people = {}, {}
    P.heardRaw = v.heard
    for _, e in ipairs(TheSim:FindEntities(x, y, z, math.max(F.radius, C.THREAT_NEAR), {"_combat"}, {"INLIMBO"})) do
        local h, victim = S.hostile(inst, e)
        if h then
            local d, dir = rel(e)
            if d <= math.min(F.radius, C.THREAT_NEAR) or victim then
                P.threats[#P.threats + 1] = {name = nameOf(e), d = d, dir = dir,
                    hp = e.components.health and e.components.health:GetPercent() or nil,
                    vitals = d <= C.STATUS_NEAR and S.vitals(e) or nil,
                    on = victim and (victim == inst and "you" or nameOf(victim)) or nil,
                    water = S.outOfReach(e) or nil}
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
                    vitals = d <= C.STATUS_NEAR and not p:HasTag("playerghost") and S.vitals(p) or nil,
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
                vitals = d <= C.STATUS_NEAR and S.vitals(e) or nil,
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
                if P.camp.fire ~= "burning" then P.camp.fire = fs P.camp.fireNote = fireNote(e) end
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
                if fireState(e) then P.camp.fire = fireState(e) P.camp.fireNote = fireNote(e) end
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
            local name, note, rk, living
            if e.aivremains then
                -- (a dead villager's remains, and the way back the game has)
                local sp = TheWorld.components.aivillagerspawner
                local days = sp and sp.deaths[e.aivremains] and (TheWorld.state.cycles - sp.deaths[e.aivremains]) or 0
                name, rk = nameOf(e), 0
                -- (what they are, no more: how the dead come back is in the book - the user, 2026-11-19: "the
                --  villagers have access to those information ... don't build an ad hoc prescriptive command")
                note = ("dead for %d day%s"):format(days, days == 1 and "" or "s")
            elseif e.components.writeable then
                -- (a sign: what is written on it - each sign by itself)
                local txt = e.components.writeable.text
                name, rk = nameOf(e), 0
                note = (txt and txt ~= "") and ('it says: "' .. txt:gsub("%s+", " "):sub(1, 110) .. '"') or "blank: nothing written on it"
            elseif e.components.trap then
                -- (a trap lying set, or sprung with or without a catch)
                local tr = e.components.trap
                name, rk = nameOf(e), 1
                note = tr.issprung and (tr:HasLoot() and "sprung: something is caught in it - take it (gather trap)" or "sprung, empty (gather trap sets it again)")
                    or (tr.isset and ((S.onRabbitHole(e) and "set on a rabbit hole" or "set in the open, on no rabbit hole") .. ", nothing caught yet" .. (tr.bait and ", baited" or "")) or "lying there, not set")
            elseif e.components.pickable then
                local pk = e.components.pickable
                if pk:CanBePicked() and pk.caninteractwith ~= false then name, rk = nameOf(e), 1; note = "to pick"
                    if e.prefab == "mandrake_planted" then note = "to pick by day; pulled at dusk or night it wakes and follows, and is not in the pack" end
                elseif pk:CanBePicked() then
                    -- (there, and not to be picked now: a mushroom shut in the ground outside its own time of day -
                    --  the user, 2026-11-18: "closed blue mushrooms can't be picked up")
                    local open = type(e.data) == "table" and e.data.open_time
                    name, rk = nameOf(e), 5
                    local clock = TheWorld.net and TheWorld.net.components.clock
                    local till = open and clock and clock.GetTimeUntilPhase and tonumber(clock:GetTimeUntilPhase(open))
                    note = open and ("closed in the ground: it opens only at %s%s and can be picked only then"):format(open,
                        till and till > 0 and (", in " .. S.span(till)) or "")
                        or "cannot be picked now"
                else
                    name, rk = nameOf(e), 5
                    local left = not pk.paused and pk.targettime and (pk.targettime - GetTime()) or nil
                    note = (pk.IsBarren and pk:IsBarren()) and "barren: it grows nothing until it is fertilized (fertilize: manure or rot)"
                        or (left and left > 0) and ("picked bare: grown back in " .. S.span(left))
                        or (pk.paused and "picked bare: not growing now")
                        or "picked bare: nothing on it now"
                end
            elseif e.components.inventoryitem then
                if not e.components.inventoryitem:IsHeld() and e.components.inventoryitem.canbepickedup then
                    name, rk = nameOf(e), 1
                    local food = S.foodNote(inst, e)
                    note = food and ("food on the ground: " .. food) or "on the ground"
                end
            elseif e.components.workable and e.components.workable:CanBeWorked() then
                local a = e.components.workable:GetWorkAction()
                local gives = (a == ACTIONS.CHOP or a == ACTIONS.MINE) and S.yields(e)
                gives = gives and (" - gives " .. gives) or ""
                if a == ACTIONS.CHOP then name, rk, note = nameOf(e), 2, "tree: chop" .. gives
                elseif a == ACTIONS.MINE then name, rk, note = nameOf(e), 2, "rock: mine" .. gives
                elseif a == ACTIONS.DIG and not e:HasTag("structure") then
                    name, rk = nameOf(e), 5
                    note = e:HasTag("stump") and "a felled tree's stump: a shovel digs it up"
                        or (e.prefab == "rabbithole" and "rabbits live in it and come out by day: a trap set on it catches one (set_trap)")
                        or (e.prefab:find("_sapling", 1, true) and "a young tree: bears nothing, grows into a tree to chop")
                        or "can be dug up with a shovel"
                end
                if e:HasTag("structure") and not name then
                    name, rk = nameOf(e), 3
                    if S.isFirePlace(e) then note = "fire " .. fireNote(e) else note = S.cookNote(e) end
                end
                -- (worked some other way - a skeleton, hammered - it is still there to be seen: the audit run,
                --  2026-11-18, where go_to found a Skeleton the list had not shown)
                if not name and e.components.inspectable then name, rk = nameOf(e), 5 end
            elseif S.isFirePlace(e) then
                name, rk, note = nameOf(e), 0, "fire " .. fireNote(e)
            elseif e:HasTag("structure") then
                name, rk = nameOf(e), 3
                note = S.cookNote(e)
            elseif e.components.health and not isDead(e) and not S.hostile(inst, e) then
                -- (birds and butterflies too: they have health and no fight in them)
                name, rk = nameOf(e), 4
                living = true
                note = (e:HasTag("prey") or e:HasTag("smallcreature") or e:HasTag("bird") or not e.components.combat) and "small animal" or "animal"
            elseif e.components.fishable then
                name, rk, note = nameOf(e), 5, "fish in it: a fishing rod takes them"
            elseif e.components.inspectable then
                -- (anything else that is something: a pond, a sinkhole, a grave, bones, a wormhole ...)
                name, rk = nameOf(e), 5
                if e.prefab == "rabbithole" then note = "rabbits live in it and come out by day: a trap set on it catches one (set_trap)" end
            end
            if name and S.outOfReach(e) then
                note = (note and (note .. "; ") or "") .. (living and "on the water: out of reach on foot" or "in the water: out of reach on foot")
                if not living then rk = 6 end
            elseif name and not living and inst.aiv and inst:GetDistanceSqToInst(e) <= 3600 then
                -- (water between: how far it is on foot round it, or that there is no way)
                local ex, _, ez = e.Transform:GetWorldPosition()
                local x0, _, z0 = inst.Transform:GetWorldPosition()
                if S.noWay(inst, e) then
                    note = (note and (note .. "; ") or "") .. "you found no way to it from here"
                    rk = 6
                elseif not S.clearLine(inst, x0, z0, ex, ez) then
                    local wd = S.walkDist(inst, ex, ez)
                    if not wd then
                        note = (note and (note .. "; ") or "") .. ("across water: no way to it on foot within %d m"):format(S.FLOOD_TILES * 4)
                        rk = 6
                    elseif wd > math.sqrt(inst:GetDistanceSqToInst(e)) * 1.3 + 4 then
                        note = (note and (note .. "; ") or "") .. ("across water: %d m on foot round it"):format(math.floor(wd / 5 + 0.5) * 5)
                    end
                end
            end
            -- (what is hostile is among the threats already: not twice - a frog was, seen in game)
            if name and e.components.combat and S.hostile(inst, e) then name = nil end
            if name and e.components.workable and not note and e.components.workable:CanBeWorked() and e.components.workable:GetWorkAction() == ACTIONS.DIG then
                note = e.prefab:find("_sapling", 1, true) and "a young tree: bears nothing, grows into a tree to chop" or "can be dug up with a shovel"
            end
            -- (burning, or smoldering before it catches: a fire place's own fire is not this)
            if name and e.components.burnable and not S.isFirePlace(e) then
                local bn = e.components.burnable
                local gone = bn:IsBurning() and taskLeft(bn.task)
                local fire = (bn:IsBurning() and (gone and ("ON FIRE: burnt away in " .. S.span(gone)) or "ON FIRE: it burns away in seconds"))
                    or (bn.IsSmoldering and bn:IsSmoldering() and "SMOLDERING: it catches fire in seconds unless it is taken away from the heat")
                if fire then note = fire .. (note and ("; " .. note) or "") rk = 0 end
            end
            -- (from close, anything with health shows it - an animal, a wall, a den, any building that has it: the
            --  user, 2026-11-17, "that includes buildings with health")
            if name and e.components.health and e:IsNear(inst, C.STATUS_NEAR) then
                local vt = S.vitals(e)
                if vt then note = note and (note .. ", " .. vt) or vt end
            end
            if name then
                local d, dir = rel(e)
                local key = name .. "|" .. (note or "")
                local g = groups[key]
                local ex, _, ez = e.Transform:GetWorldPosition()
                if not g then
                    g = {name = name, n = 0, d = d, dir = dir, note = note, rank = rk, x = ex, z = ez, living = living}
                    groups[key] = g
                    list[#list + 1] = g
                end
                g.n = g.n + 1
                g.ds = g.ds or {}
                g.ds[#g.ds + 1] = d
                if d < g.d then g.d, g.dir, g.x, g.z = d, dir, ex, ez end
            end
        end
        table.sort(list, function(a, b) return rank(a) < rank(b) end)
        P.things = list
    end

    if focus ~= "combat" then
        local Memory = require "aivillagers/memory"
        P.pins = Memory.pins(inst, x, z)
        do local okc, marks = pcall(S.coast, inst) P.coast = okc and marks or nil end
        P.goals, P.notes, P.events = v.mem.goals, v.mem.notes, Memory.recent(inst, 4)
        P.actions = v.mem.actions
        if focus == "calm" then P.craft = require("aivillagers/recipes").craftable(inst) end
        -- (no "light for the night" hints any more - the user, 2026-11-17: "don't give prescriptive hints like that in
        --  general, let them figure it out")
    end
    -- the voices it heard in the last S.HEARD_FOR s, from those it does not see now
    if P.heardRaw then
        local seen = {}
        for _, pe in ipairs(P.people or {}) do seen[pe.name] = true end
        P.heard = {}
        for name, h in pairs(P.heardRaw) do
            local ago = GetTime() - h.t
            if ago > S.HEARD_FOR then P.heardRaw[name] = nil
            elseif not seen[name] then
                local d, dir = relPt(h)
                P.heard[#P.heard + 1] = {name = name, d = d, dir = dir, ago = math.floor(ago + 0.5)}
            end
        end
        table.sort(P.heard, function(a, b) return a.ago < b.ago end)
        P.heardRaw = nil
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
