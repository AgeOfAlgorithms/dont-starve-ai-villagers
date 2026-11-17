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
