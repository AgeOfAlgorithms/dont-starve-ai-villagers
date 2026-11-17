-- AI Villagers: every tunable. modmain.lua fills the host's options in (count, pace, chatter, tags, respawn_days, kit).
local C = {}

C.count = 4                 -- villagers in the world
C.pace = "lively"           -- quiet / calm / lively / bustling: how often they decide for themselves (C.PACE)
C.chatter = 2               -- villagers hear each other: this many lines in a row (0: off)
C.tags = true               -- name and activity over their heads
C.respawn_days = 3          -- a dead villager comes back after this many days (0: never)
C.kit = false               -- start with an axe, a torch and some food
C.hears = "engaged"         -- without a scoring Koetama: "engaged" (their name first) or "near"

-- decisions a minute for the whole village, and seconds between one villager's own decisions at the latest
C.PACE = {
    quiet    = {perMinute = 0,  every = 0},
    calm     = {perMinute = 3,  every = 240},
    lively   = {perMinute = 6,  every = 150},
    bustling = {perMinute = 12, every = 90},
}

-- FOCUS: how far a villager looks and what it is told, by how much trouble it is in (the user, 2026-11-16: "the
-- agents' area of focus reduces when they are battling something or in danger"). Distances in DST units (a tile is 4).
C.FOCUS = {
    calm   = {radius = 28, things = 12, places = 5, players = 40, goals = true,  idle = true},
    alert  = {radius = 16, things = 6,  places = 2, players = 20, goals = false, idle = false},
    combat = {radius = 9,  things = 0,  places = 0, players = 9,  goals = false, idle = false},
}
C.THREAT_NEAR = 18          -- a hostile thing within this (and not fighting us yet): alert
C.COMBAT_FOR = 6            -- s after the last blow given or taken that it is still "combat"
C.COMBAT_THINK = 5          -- s between a villager's decisions while in combat (they are urgent)
C.ALERT_THINK = 12

-- needs
C.HEALTH = 150              -- (before a villager is somebody: then the character's own - aivneeds:Setup)
C.HUNGRY, C.STARVING = 0.5, 0.2     -- shares of hunger: told to eat / urgent
C.HURT, C.BADLY_HURT = 0.6, 0.3
C.INSANE = 0.15             -- share of sanity under which the game calls them crazy (told as INSANE)
C.DAMAGE = 10               -- bare hands (a weapon in hand: its own)
C.ATTACK_PERIOD = 0.5
C.WALK, C.RUN = 4, 6

-- tasks
C.TASK_MAX = 240            -- s a task may take before it ends by itself (and they decide again)
C.SEARCH = 40               -- units a task looks for its targets within
C.CAMP_RADIUS = 14          -- structures are built within this of the camp
C.EXPLORE = 60              -- units an explore walks

C.OWN_LINE_EVERY = 60       -- s between lines a villager says of its own accord (answers are not counted)
C.EARSHOT = 40              -- units within which the prompts count someone as "in earshot" (Speak carries further)
C.TALK_AT = 6               -- units: close enough to talk (talk_to walks there)
C.LISTEN_FOR = 7            -- s a villager stops and faces whoever said its name
C.WITNESS = 30              -- units within which villagers notice one of them being attacked
C.EVENT_EVERY = 6           -- s between gathered (non urgent) event lines
C.GREET_EVERY = 900
C.MEMORY_EVENTS = 14        -- diary lines kept
C.MEMORY_PLACES = 16
C.MEMORY_NOTES = 8

return C
