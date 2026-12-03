-- AI Villagers: every tunable. modmain.lua fills the host's options in (count, pace, chatter, tags, respawn_days, kit).
local C = {}

C.count = 4                 -- villagers in the world
C.pace = "lively"           -- quiet / calm / lively / bustling: how often they decide for themselves (C.PACE)
C.chatter = 2               -- villagers hear each other: this many lines in a row (0: off)
C.tags = true               -- name and activity over their heads
C.respawn_days = 0          -- a dead villager comes back after this many days (0: never - the user, 2026-11-19:
                            -- "remove reviving them automatically, but they can use in-game methods to revive")
C.kit = false               -- start with an axe, a torch and some food
C.rounds = 10               -- the most requests in one turn (calls that take no time - journal, pin_place, set_goals, the book - each cost one)
C.hears = "engaged"         -- without a scoring Koetama: "engaged" (their name first) or "near"

-- decisions a minute for the whole village, and seconds between one villager's own decisions at the latest
C.PACE = {
    quiet    = {perMinute = 0,  every = 0},
    calm     = {perMinute = 4,  every = 240},
    lively   = {perMinute = 9,  every = 150},
    bustling = {perMinute = 15, every = 90},
}

-- FOCUS: how far a villager looks and what it is told, by how much trouble it is in (the user, 2026-11-16: "the
-- agents' area of focus reduces when they are battling something or in danger"). Distances in DST units (a tile is 4).
-- (things: the bytes the list of what is around may take; 0: no list. Everything within the radius is listed, nearest
--  first, C.THINGS_MAX kinds at most; over these bytes the furthest go - the state's 2 KB is Proximity Comms' cut)
C.THINGS_MAX = 50            -- entries in the list of things around
C.LIVING_MAX = 20            -- entries in the list of the living around (people, animals, what is hostile)
C.FOCUS = {
    calm   = {radius = 28, things = 1300, places = 5, players = 40, goals = true,  idle = true},
    alert  = {radius = 16, things = 700, places = 2, players = 20, goals = false, idle = false},
    combat = {radius = 9,  things = 0,  places = 0, players = 9,  goals = false, idle = false},
}
C.STATUS_NEAR = 15          -- within this, a being's health, hunger and sanity are seen (those it has)
C.THREAT_NEAR = 18          -- a hostile thing within this (and not fighting us yet): alert
C.COMBAT_FOR = 6            -- s after the last blow given or taken that it is still "combat"
C.COMBAT_THINK = 5          -- s between a villager's decisions while in combat (they are urgent)
C.ALERT_THINK = 12

-- needs
C.HEALTH = 150              -- (before a villager is somebody: then the character's own - aivneeds:Setup)
C.HUNGRY, C.STARVING = 0.5, 0.2     -- shares of hunger: told to eat / urgent
C.HURT, C.BADLY_HURT = 0.6, 0.3
C.SANITY_LOW = 0.3          -- share of sanity under which it is told its sanity is low
C.SOAKED = 75               -- wetness (of 100) from which it is told it is soaked
C.INSANE = 0.15             -- share of sanity under which the game calls them crazy (told as INSANE)
C.DAMAGE = 10               -- bare hands (a weapon in hand: its own)
C.ATTACK_PERIOD = 0.4       -- a player's own (TUNING.WILSON_ATTACK_PERIOD); with the 13-frame swing below: a blow every 0.43 s at most, as a player's
C.WALK, C.RUN = 4, 6

-- tasks
C.TASK_MAX = 240            -- s a task may take before it ends by itself (and they decide again)
C.SEARCH = 40               -- units a task looks for its targets within
C.CAMP_RADIUS = 14          -- structures are built within this of the camp
C.EXPLORE_FOR = 300          -- units an explore that looks for something walks at most
C.EXPLORE = 60              -- units an explore walks

C.MEET_LINE_EVERY = 25      -- s between its own lines while it has nothing in hand and others are in earshot: a meeting
C.OWN_LINE_EVERY = 60       -- s between lines a villager says of its own accord (answers are not counted)
C.EARSHOT = 40              -- units within which the prompts count someone as "in earshot" (Speak carries further)
C.TALK_AT = 6               -- units: close enough to talk (talk_to walks there)
C.LISTEN_FOR = 7            -- s a villager stops and faces whoever said its name
C.WITNESS = 30              -- units within which villagers notice one of them being attacked
C.EVENT_EVERY = 6           -- s between gathered (non urgent) event lines
C.GREET_EVERY = 900
C.MEMORY_EVENTS = 14        -- diary lines kept
C.MEMORY_PLACES = 16
C.MEMORY_NOTES = 40          -- journal entries: none is ever dropped by itself; full, one must be erased to write another
C.MEMORY_PINS = 12          -- places it pinned itself, each with what to remember about it

return C
