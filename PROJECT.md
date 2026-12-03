# AI Villagers (Don't Starve Together)

DST's survivors as villagers who live by their own choices, asked for by the user on 2026-11-16: "a mod similar to
teardown-mods/villagers which uses Koetama. DST is a better game for these AI villagers because there's a clear
objective (survival, food, warmth) that agents can focus on, and a lot of discrete actions... pathfinding is a lot
less costly. Use player characters if you can. Make sure that the agents' area of focus reduces when they are battling
something or in danger."

They are Proximity Comms agents (`GLOBAL.ProxComms`, `../proxcomms/scripts/proxcomms/agents.lua`), played by the
language model of an admin's Koetama - the same stack as the chatty creatures and the Teardown villagers.

## Layout

| path | what |
|---|---|
| `modinfo.lua`, `modmain.lua` | the host's options (count, pace, hearing, chatter, tags, kit, respawn), the world's spawner |
| `scripts/aivillagers/config.lua` | every tunable; `C.FOCUS` (what each focus level sees) |
| `scripts/aivillagers/people.lua` | the twelve villagers: DST characters whose builds are in `data/anim` (persona, role, brave, chatty) |
| `scripts/aivillagers/sense.lua` | perception as text and FOCUS: `S.focus(facts)`, `S.describe(P)` (pure), `S.gather(inst)` (reads the game) |
| `scripts/aivillagers/tasks.lua` | tasks: one call -> minutes of DST's own actions (BufferedActions through the stategraph) |
| `scripts/aivillagers/mind.lua` | the agent: persona, 22 functions, calls, events, the decision loop (`M.tick`), reflexes, frozen, name tags |
| `scripts/aivillagers/memory.lua` | diary, remembered places, notes, goals (in the villager's save) |
| `scripts/aivillagers/recipes.lua` | what they can craft: the game's `AllRecipes` under plain names; the sheet for the persona |
| `scripts/aivillagers/village.lua` | the shared camp, finding villagers / players by name |
| `scripts/prefabs/aivillager.lua` | the entity: bank `wilson` + the character's build, inventory, combat, temperature, trader |
| `scripts/components/aivneeds.lua` | hunger, sanity, Charlie in the dark (DST keeps those for players) |
| `scripts/components/aivillagerspawner.lua` | (world) who lives, the camp, the once-a-second tick, respawns |
| `scripts/brains/aivillagerbrain.lua` | frozen > flee > fight > the task > follow > wander near home |
| `scripts/stategraphs/SGaivillager.lua` | the player rig's animations (after `SGshadowwaxwell`) |
| `tools/test_aivillagers.lua` | offline checks of the pure parts (63) |
| `tools/devtest/` | the in-game run: `run.sh`, the scene `villagers.lua`, the scripted model `fake_llm.py` |

```bash
L=/c/Users/seann/miniconda3/envs/teardown/Library/bin/luajit.exe
$L -joff tools/test_aivillagers.lua                 # from aivillagers/
sh tools/install.sh                                 # into DST's mods/aivillagers ("... (local dev)")
KOETAMA=/c/Users/seann/Projects/koetama/app/target/debug/koetama.exe python ../../teardown-mods/tools/turn.py run \
  --what "aivillagers: devtest" --minutes 8 -- sh tools/devtest/run.sh <scratch> > <scratch>/run.txt 2>&1
```
The dev harness is Proximity Comms' (`../proxcomms/tools/devtest`): this mod added the scene name `villagers` to its
whitelist and `FAKE_LLM_PY` to its `run.sh` (uncommitted there). After a run remove DST's `mods/aivillagers`.

## Design

- **Looks: the player characters.** Klei's own precedent is Maxwell's shadow workers: a non-player entity on the
  player rig (bank `wilson`). Ours take a character's build (`wilson`, `willow`, `wolfgang`, `wendy`, `woodie`,
  `wickerbottom`, `waxwell`, `wathgrithr`, `webber`, `winona`, `wes`, `wx78` - the twelve whose builds are plain zips
  in `data/anim`; Warly, Wortox, Wormwood, Wurt, Walter and Wanda are not). They are the characters themselves, with
  their natures (not all nice: Maxwell delegates, WX-78 despises everyone, Willow would burn things). The build goes to
  clients in a net string.
- **Real items.** A villager has DST's `inventory`: an axe in hand chops like a player's, a spear and a log suit work
  in a fight, a torch lights the night, tools wear out. Crafting uses the game's `AllRecipes` (ingredients paid from
  the pack; Science Machine recipes need one within reach); structures go down at the camp.
- **Survival is real.** Health and temperature are the game's components; hunger, sanity and the dark
  (`aivneeds`: Charlie hits after 6 s without light at night) are ours, since DST's are tied to players.
- **One call, minutes of work.** The AI calls `gather(twigs, 4)` or `chop(2)`; `tasks.lua` then issues DST actions
  (walk, pick, chop, pick up the logs...) until done or stuck, and only then is the AI asked again. Requests are paced
  for the whole village (`config.PACE`: Quiet 0 / Calm 3 / Lively 6 / Bustling 12 a minute); danger is never paced.
- **Focus narrows with danger** (`sense.lua`, `config.FOCUS`; the user's requirement):

  | focus | when | looks | told |
  |---|---|---|---|
  | calm | nothing wrong | 28 units | resources (12 kinds), people to 40, the camp and what it has, remembered places, goals, notes, the diary, what it can craft |
  | alert | a hostile thing within 18, badly hurt, starving, freezing, in the dark | 16 | threats first, 6 kinds of resources, people to 20, the nearest light; no goals, no diary |
  | combat | fighting, fleeing, hit in the last 6 s, on fire | 9 | ONLY: threats (health, whom they attack), allies within 9, its body, the weapon / armour / healing food in its pack, the nearest light, the camp's direction |

  In combat the question is "[DANGER - decide now] fight, flee or heal", decisions come every 5 s instead of by the
  pace, chatter is scored down, and calls that are not about the danger (gather, chop, mine, cook, build, explore,
  rest, store...) are refused: "not now - you are in danger".
- **Fight or flee is theirs.** A blow is an urgent event; the AI calls `attack` or `flee`. No answer in 6 s: the
  brave (>= 0.5, not badly hurt) hit back, the others run. They fight a person (player or villager) only when that
  person hit them in the last 40 s.
- **Without the AI they freeze** (as the Teardown villagers; the user, 2026-11-15): no brain, needs paused,
  invincible, hearing off, "Koetama not detected" / "Koetama's AI budget ran out" over their heads (a budget error
  freezes the village for 10 minutes).
- **Talk.** Players talk to them through Proximity Comms (with a scoring Koetama they hear everything near and
  `M.judge` picks what concerns them; else their name first). They hear each other `chatter` lines deep. On their own
  time with nobody in earshot the prompt asks for no words, only the call.
- **Memory** (kept in the save): a diary (14 lines), remembered places (kinds of resources seen three or more
  together), notes (`remember`), goals (`set_goals`). No nightly consolidation yet (the Teardown mod has a scribe).
- **The camp** is where the first fire place is built; it is the village's (saved by the world). Dead villagers drop
  everything, leave a skeleton, and come back through the portal after `respawn_days` with their memory.

## Since the first build (2026-11-16, the user's follow-ups)

- **Talking and cooperating** ("I need them to talk to each other and cooperate using prox comms"): `talk_to(who, about)`
  (walk there, then asked to say it), `shout(message)` (a yell-mode line), a villager whose name is said stops and
  faces the speaker (`M.onSaid`, the world's `proxcomms_said`), witnesses (`M.witness`: villagers within 30 units are
  told when one is attacked or hunted), promises (a task started for someone who asked is not interrupted by its own
  time), the camp chest's contents in the state. They hear each other `chatter` lines deep (default 2).
- **Seeing people** ("see each other's equipment as well as the players'", "the movements ... in the last 4 seconds",
  "within sensed range"): `S.track` samples every player and villager once a second (5 samples); the People line
  gives, for those in the focus's range, what is in hand, what is worn (not in a fight) and `S.motion`: standing /
  walking / running + direction, toward / away, a turn, the last actions (`S.actionOf`).
- **The players' own statuses** ("damaged in the dark just like players ... same statuses as players, including
  sanity"): the game's `hunger`, `sanity`, `grue`, `temperature`, `health` components with TUNING's per-character
  numbers (`aivneeds:Setup`); a LightWatcher with the players' thresholds; `aivneeds` only wraps them, pauses them
  while frozen, and sends shadow creatures after the insane (the world's spawner knows players only). Not wetness.
- **Thrift** ("conserving resources should be a pretty high priority depending on their personalities"):
  `person.thrift` words the persona and sets how full they feed the fire and themselves.
- **Lore** ("the personalities need to be lore-accurate"): people.lua rewritten from the game's lore, with `ties`
  (Maxwell is Wendy's uncle, Winona and Charlie...). Written from memory - not checked against the wiki.
- `entity:SetCanSleep(false)`: they live when no player is near.
- **One task a turn** (the real model called gather, craft, explore... every 2 s, each undoing the last): a second
  task call in a turn is refused; a task that can't start fails at the call; the result says the turn is over.
  With Koetama 0.5.16 ("agent_final", commit 8eb51d6) and a Proximity Comms that passes it on, `def.onCall` returns
  `text, true` for a started task (no follow-up request) and `max_rounds = 3`.
- **Silence**: prompts ask for an empty reply; `M.onSay` (Proximity Comms agent API 4's `onSay`) drops "NO" /
  "(NO words)" lines and a villager's own name as a label.

- **Whereabouts** (the user through koetama-f0: villagers must not know where each other are when far apart): a person
  is found only within the caller's sensed range (`locate` in mind.lua); else at the place it last saw or heard them
  (`Memory.sawPerson` / `lastSeen`, a voice counts: `M.onSaid`), else "you don't know where X is". The camp is known
  only to those in earshot when it was founded, who saw it, or who met someone who knows (`mem.knowsCamp`); a death is
  news only to those near (`M.tellNear`). In game (scene `signs`): all four person calls refused for a villager never
  seen; go_to walked to where she was last seen; talk_to there: "not where you last saw them".
- **Signs** (the same day): recipe `sign` (homesign, put up where they stand), `write_sign` / `add_to_sign` /
  `erase_sign` (task `sign`: the nearest writeable in sight, the game's length limit, signed "- Name"), signs in
  sensed range listed with their text. In game: written, appended, read in another villager's state, erased.
- **The dark reflex and the dying fire** (after live5, where all three died in half a minute): in the dark a villager
  lights a torch from its pack, else runs for the nearest burning fire, else makes a torch - at once, in code; near a
  fire burning low or out at dusk / night they are told urgently. NOT yet seen with the real model.
- A call that cannot start no longer cancels the task in hand; idle villagers with no (known) camp stay where they are.

## The real model (deepseek-flash through tools/devtest/real_llm.py, capped; three villagers, 3-minute day)

| run | change | calls | requests | tokens in | outcome |
|---|---|---|---|---|---|
| live1 | - | 95 in 3 min | 143 | 703k (91 % cached) | in character, planning and asking each other; every task undone by the next call; cap hit, all died in the dark |
| live2 | one task a turn, speech once a minute | 33 | 96 | 503k (87 %) | axe made, 4 logs, 14 grass, "bring those logs to me"; "NO WORDS." said aloud after every call; cap hit before dusk |
| live3 | silence filter, places | - | 61 in 3.5 min | 319k | spoiled: I stopped the proxy mid-run |
| live4 | the players' needs | 40 in 7 min | 70 (+52 rejected) | 396k | ALL THREE LIVED: flint asked for and given, an axe, the camp fire, "get to the fire before the dark gets you"; two of three stuck after an empty reply (Koetama kept it without content: 400s; fixed in b584296 / 0.5.16) |
| live5 | final results (Koetama 8eb51d6, Proximity Comms API 5) | 64 | 104 | 707k (81 %) | the best talk yet, torches crafted, the camp built together; the fire burnt out unfed, a torch burnt down, all three dead to Charlie in 30 s |

| live6 | the dark reflex, the dying-fire warning | 77 | 105 | 683k | reflexes fired; the campfire burnt out unfed, torches burnt down; the user saw Wickerbottom "gathering carrot" standing still 40 s (not reproduced: scene `carrot`; a watchdog now re-pushes / gives up a still action and logs "[AI Villagers] stuck") |
| live7 | watchdog, day 4.5 / dusk 1.5 / night 2 min | 103 | 129 | 798k | 22 logs and 19 twigs but no grass anywhere near: no campfire, no torch; found out at dusk, shouted for grass, all died |
| live8 | "Light for the night - you have NONE yet: torch: you lack ..." in the state | 77 | 93 | 641k | ALL THREE LIVED through the night into day 2: a torch each by day, Willow's camp fire, Woodie fed it, "fire's lit at my camp ... get over here before Charlie does"; they overheated resting 3.4 units from the fire (now 5.5, further when hot) |

About 5-7k tokens a request; with final results about 1.6 requests a call (nearly 3 before).

## The scored runs of 2026-11-19 (four villagers - Wilson, Willow, Wendy, Wolfgang - `sh tools/devtest/liverun.sh <out>`)

Each run: the real model, nothing in their packs, a day of 4.5 min, dusk 1.5, night 2; then `tools/devtest/scorecard.py`
on the run's log - who lived and what killed the rest, when each milestone came, every refusal counted by its text,
calls refused three times over, the share of their time with something in hand, the first 45 s of night a villager a
line every 2 s (hand, burning, lit), speech, tokens. A change is judged by what it did to those numbers in the next run.

| run | alive at dawn | calls (refused) | tokens in (requests) | what the scorecard showed | what was changed for the next |
|---|---|---|---|---|---|
| s1 | 1 of 4 | 98 (29) | 1.08 M (136) | three dead in the first 20 s of night, torches in two packs; no task at half the reports; 80 requests spent by the mod's own villagers while the world loaded | the light it has for the dark as numbers in the state; a tool does not take the only light out of the hand; the pace grows with the village; the test spawns no villagers of the mod's own |
| s2 | 4 of 4 | 146 (42) | 1.4 M | nobody in the dark; three lost half their health to the camp fire's heat; 14 calls refused "you agreed to something else" because a VILLAGER had spoken; 15-35 s of waiting after each task | where to stand by a fire; the heat reflex; that guard for players only; pace 6 -> 9 a minute for three |
| s3 | 0 of 4 | 153 (40) | 1.57 M (190) | all dead with torches BURNING: "inlight false" | (found with tools/devtest/torchlight.lua: 220 m from the player a burning torch gives light value 0.00 - the engine reckons light only near players) the villager's own reckoning of light: aivneeds Lit / OwnLight / SyncLight |
| s4 | 2 of 4 | 197 (56) | 2.08 M (254) | the two by the fire lived; one fought frogs into the night (no word of the hour in a fight), one's torch had burnt since the afternoon | the light line in a fight too; a torch goes back in the pack by day; one more task queued a turn |
| s5 | 3 of 4 | 208 (21) | 2.49 M (301) | busy 64-75 %; every villager's line scored by the model for each listener (8.5 k tokens a time); 28 requests lost in the test's proxy (cp1252) | villagers hear villagers through the mod (M.onSaid: "said to you" / "overheard"); the queued task named in the same reply; the dark reflex runs for someone's light or the camp; the proxy |
| s6 | 1 of 4 | 188 (22) | 1.31 M (155) | nobody in the dark; a second camp fire beside the first, "go_to camp" to 1 m from both, tasks kept on while they overheated, a dead man's pack ablaze under the others; a fight with torches | T.heatAt (the game's own sum of heaters); the reflexes against heat and flames, over any task; the weapon that is not a torch |
| s7 | 4 of 4 | 250 (31) | 1.71 M (197) | all at 92 % health or more, a fire pit, nobody in the dark; much talk at the test's silent player | the book's chapter 'raw materials'; the test's player 300 m off |
| s8 | 3 of 4 | 187 (37) | 1.52 M (180) | (player far) one, running for another's light by reflex, had the run replaced by her model's "gather grass" | in the dark only what brings light is taken; the last of the dusk told at once with the numbers |
| s9 | 4 of 4 | 193 (23) | 1.52 M (177) | (player far) nobody in the dark, nobody under 71 % health; busy 44-66 %: the decisions a minute are the limit | "every..." for everything; set_goals takes what a model sends |
| s10 | 4 of 4 | 193 (20) | about 1.5 M | (player far) nobody in the dark, nobody under 95 % health; busy 55-65 % | - |

Per decision about 12 k tokens in (three quarters cached); the pace option is what trades tokens for idle time.


## In-game scenes (tools/devtest; `SCENE_SRC=<name> [LLM=real] sh tools/devtest/run.sh <out>`)

`villagers` (one villager: gather, craft, chop, campfire, a spider, follow, frozen), `coop` (ask for flint, give,
help against a spider), `night` (dusk, campfire, rest, two spiders, a death, out in the dark), `live` (three with
the real model, nothing staged). The Bash tool call that starts a run returns early (exit 255) while the broker's
turn goes on: start it detached and wait for "output: " in run.txt - and never stop real_llm.py before that.
A scene must not leave the camera on a villager that can die (followcamera crashes on a removed target).

## Not done

- Farming, fishing, traps, digging, hunting small animals on purpose (they can attack a rabbit by name), boats, caves
  (the spawner is added there but nothing is tested), sleeping in tents, sanity's effects (it is only a number told).
- Villager-to-villager conversations are plain `hearagents`, not the Teardown mod's director / turn limits.
- Per-villager on/off options, a mod icon, the Workshop page.
- Wigfrid's meat-only diet, Webber's spider peace beyond not counting them as threats, WX-78 and rain.

## The two long runs of 2026-11-19 (`SCENE=survive RUN_SECONDS=1080 MINUTES=20 sh tools/devtest/liverun.sh <out>`)

Four villagers with nothing, the real model, the world's own autumn clock (day about 4 min, dusk 3, night 1), nobody coming
back by itself, 16.5 minutes of play = two days and the dawn of the third (a session's most: the harness makes a new world
every run and cannot save one).

| run | alive at the end | made (in order) | hunger at the end | calls (refused) | tokens in (cached) |
|---|---|---|---|---|---|
| sv1 | 2 of 4 - Willow starved at dusk of day 2, Wendy at dawn of day 3 | axe, campfire, torch, trap, grass suit | Wilson 13 %, Wolfgang 9 % | 393 (93) | 3.71 M (2.86 M) |
| sv2 | 4 of 4 | axe, trap, campfire, torch, pickaxe | Wilson 0 %, Wolfgang 5 %, Willow 13 %, Wendy 73 % | 424 (75) | 4.08 M (3.16 M) |
| sv3 (with the fixes below) | 4 of 4 | axe, torch, campfire, trap, science machine (day 3) | Wilson 30 %, Wolfgang 14 %, Willow 75 %, Wendy 73 % | 417 (61) | 4.45 M (3.46 M) |

Fixed after sv2, in sv3 (tools/devtest/fixes.lua): "camp" is its own pin when it knows no other, and whoever hears one of the
camp learns where it is (1 refusal, from 17 and 10); the food line (what the pack holds in hunger, what a day takes, when it is
at 0); eat refuses what is no food at once; a fed fire says how long it burns against the night, the book gives fuel in seconds
(no fire fed before dusk in sv3); the fighting chapter's numbers and that rope needs a Science Machine; the mandrake.
After sv3, not yet in a run: one with nothing in hand is told to consider discussing plans and sharing knowledge, or
reviewing its goals.

Found in sv1 and sv2: (1) FOOD - some 17 and 22 things to eat picked in two days by four who need about 60, while one ended
with 27 logs in the pack at 0 % hunger; (2) "go_to camp" means the village's camp and is refused to whoever was not in earshot
when it was founded - also when that villager has a pin of its own called "camp" (13x and 8x Wolfgang, 5x Wilson); the village
splits and builds two or three camp fires; (3) no rocks -> no fire pit, no Science Machine in either run (flint for the pickaxe
came late or never; a spear needs rope, rope a Science Machine); (4) fires are still fed all through the day and the dusk
(23 and 28 fuel_fire calls a run); (5) eat accepts what is no food ("nothing", a pine cone) and fails afterwards; a mandrake
"gathered" is not in the pack; (6) hot (60-66 degrees) most of the time near the fire, the step-back reflex running often.
Nobody was in the dark in either run; no Lua errors; a trap's catch was taken and eaten in both.
