# AI Villagers for Don't Starve Together

Survivors with minds of their own. Wilson, Willow, Wolfgang and the others live in your world as villagers: they get
hungry, lose their minds, fear the dark (Charlie hits them as hard as she hits you), gather, chop, mine, craft tools,
build a camp, cook, keep the fire, fight or flee, talk to each other and to you, ask for what they lack, leave
messages on signs - and decide all of it themselves, each by their own nature.

They think through [Proximity Comms](https://github.com/AgeOfAlgorithms/dst-proximity-comms) (0.3.4 or later) and an
admin's [Koetama](https://github.com/AgeOfAlgorithms/koetama) (0.5.16 or later) with a large language model of the
admin's choice. Without it they stand still, and say so over their heads. What is said near a villager goes to that
AI service.

| folder | what |
|---|---|
| `modinfo.lua`, `modmain.lua`, `scripts/` | **AI Villagers**, the mod |
| `observer/` | **AI Villagers Observer**, a second mod for watching them: follow any villager, a far zoom without clouds, the villagers' own map with everyone on it, seeing in the dark |
| `tools/` | the offline checks (`test_aivillagers.lua`), the installer (`install.sh`), the in-game test scenes (`devtest/`) |
| `PROJECT.md` | the design, what was asked for and why, what has been seen in game and with a real model |

## Trying it

`sh tools/install.sh` copies both mods into the game's `mods` folder (as "... (local dev)"). Enable Proximity Comms,
AI Villagers and, to watch, AI Villagers Observer; run Koetama with a language model set up for Don't Starve Together.

Observer keys (changeable in its settings; admins only): **F5** observer mode, **[** / **]** previous / next
villager, **\** free camera. While observing, the dark hides nothing (night still looks like night) and the zoom stays where you put it.

## Cost

Every decision is a request to the model. Three villagers at the default pace use roughly 10-13 requests and
70 thousand input tokens a minute (most of them cache hits). The host's "Pace" and "Villagers" options set it.

MIT License (`LICENSE`).
