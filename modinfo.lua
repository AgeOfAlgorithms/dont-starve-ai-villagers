name = "AI Villagers"
author = "McPuppetFace"
version = "0.1.0"
api_version = 10
dst_compatible = true
all_clients_require_mod = true
client_only_mod = false
priority = -10
icon_atlas = "modicon.xml"
icon = "modicon.tex"
server_filter_tags = {"ai", "villagers", "npc"}

description = [[Survivors with minds of their own. Wilson, Willow, Wolfgang and the others live in your world as villagers: they get hungry, fear the dark, gather, chop, mine, craft tools, build a camp, cook, keep the fire, fight or flee - and decide all of it themselves, each by their own nature. Talk to them and they answer; ask for help and they may give it, or not.

They think through Proximity Comms (needed) and an admin's free Koetama app with a large language model (an AI service the admin chooses). Without it they stand still, and say so over their heads.

Tell your players: what is said near a villager goes to that AI service.]]

mod_dependencies = {
    {workshop = "workshop-3819346216", ["proxcomms"] = false},
}

configuration_options =
{
    {
        name = "count", label = "Villagers", hover = "How many survivors live in the world. Each one costs AI requests.",
        options = {
            {description = "0", data = 0}, {description = "1", data = 1}, {description = "2", data = 2},
            {description = "3", data = 3}, {description = "4", data = 4}, {description = "6", data = 6},
            {description = "8", data = 8}, {description = "12", data = 12},
        },
        default = 4,
    },
    {
        name = "pace", label = "Pace", hover = "How often villagers decide what to do next. Danger is always answered at once.",
        options = {
            {description = "Quiet", data = "quiet", hover = "Only when spoken to or in danger."},
            {description = "Calm", data = "calm", hover = "About 3 decisions a minute."},
            {description = "Lively", data = "lively", hover = "About 6 decisions a minute."},
            {description = "Bustling", data = "bustling", hover = "About 12 decisions a minute."},
        },
        default = "lively",
    },
    {
        name = "hears", label = "They listen to",
        hover = "Which lines said near them villagers answer. Only matters with a Koetama older than 0.5.14.",
        options = {
            {description = "Their name", data = "engaged"}, {description = "Everything near", data = "near"},
        },
        default = "engaged",
    },
    {
        name = "chatter", label = "Talk among themselves",
        hover = "Villagers hear each other, up to this many lines in a row. Each line is an AI request.",
        options = {
            {description = "Off", data = 0}, {description = "2 lines", data = 2}, {description = "4 lines", data = 4},
            {description = "8 lines", data = 8},
        },
        default = 2,
    },
    {
        name = "rounds", label = "Calls in one turn",
        hover = "The most AI requests a villager's single turn may take (writing in its journal, pinning a place, setting goals and reading the book each take one before the task it chooses).",
        options = {
            {description = "3", data = 3}, {description = "5", data = 5}, {description = "10", data = 10},
            {description = "16", data = 16},
        },
        default = 10,
    },
    {
        name = "tags", label = "Name tags", hover = "Each villager's name and what they are doing, over their head.",
        options = {{description = "On", data = true}, {description = "Off", data = false}},
        default = true,
    },
    {
        name = "kit", label = "Starting kit", hover = "Villagers start with an axe, a torch and some berries (off: with nothing, like players).",
        options = {{description = "On", data = true}, {description = "Off", data = false}},
        default = false,
    },
    {
        name = "respawn_days", label = "Come back after",
        hover = "Never: a dead villager stays dead until another one brings them back with a Telltale Heart given to their remains. Otherwise they also come back through the portal after this many days.",
        options = {
            {description = "Never", data = 0}, {description = "1 day", data = 1}, {description = "3 days", data = 3},
            {description = "10 days", data = 10},
        },
        default = 0,
    },
}
