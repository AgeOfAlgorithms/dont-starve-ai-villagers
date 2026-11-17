name = "AI Villagers Observer"
author = "McPuppetFace"
version = "0.1.3"
api_version = 10
dst_compatible = true
all_clients_require_mod = true
client_only_mod = false
priority = -11
server_filter_tags = {"ai", "villagers", "observer"}

description = [[For watching the AI Villagers live (admins only).

F5: observer mode on / off. You become unseen and untouchable (no hunger, no harm; the villagers don't see you), the camera zooms out much further with no clouds, and the map shows what the VILLAGERS have explored, with each of them on it.
[ and ]: the previous / next villager - the camera follows them.
\ : free camera (walk about unseen, fast).
Night stays night to look at, but nothing in it is hidden from you (only on your screen).
Click a sign: what is written on it shows on your screen.
While observing, your own status, pack and crafting menu are put away (the clock stays), and the villager you follow shows their health, hunger and sanity where yours were.

Keys can be changed in the mod's settings.]]

local KEYS = {"F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "LEFTBRACKET", "RIGHTBRACKET",
    "BACKSLASH", "MINUS", "EQUALS", "SEMICOLON", "PERIOD", "SLASH", "TILDE", "INSERT", "HOME", "END", "PAGEUP", "PAGEDOWN",
    "Z", "X", "C", "V", "B", "N", "M", "G", "H", "J", "K", "L", "O", "P"}
local function keys()
    local t = {}
    for i = 1, #KEYS do t[i] = {description = KEYS[i], data = "KEY_" .. KEYS[i]} end
    return t
end

configuration_options =
{
    {name = "key_mode", label = "Observer mode", hover = "Turns observer mode on and off.", options = keys(), default = "KEY_F5"},
    {name = "key_prev", label = "Previous villager", options = keys(), default = "KEY_LEFTBRACKET"},
    {name = "key_next", label = "Next villager", options = keys(), default = "KEY_RIGHTBRACKET"},
    {name = "key_free", label = "Free camera", hover = "Stop following: walk about unseen.", options = keys(), default = "KEY_BACKSLASH"},
    {
        name = "zoom", label = "Furthest zoom", hover = "How far the camera can pull back in observer mode (the game's own is 50).",
        options = {
            {description = "80", data = 80}, {description = "120", data = 120}, {description = "160", data = 160},
            {description = "220", data = 220}, {description = "300", data = 300},
        },
        default = 160,
    },
    {
        name = "night", label = "Night brightness", hover = "How much you see at night while observing. Night stays dark and blue; this is how dark.",
        options = {
            {description = "Very dark", data = 45}, {description = "Dark", data = 80}, {description = "Dim", data = 120},
            {description = "Clear", data = 200},
        },
        default = 80,
    },
    {
        name = "map", label = "Villagers' map", hover = "In observer mode your map grows by what the villagers see, not by where you are.",
        options = {{description = "On", data = true}, {description = "Off", data = false}},
        default = true,
    },
}
