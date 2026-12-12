-- Lore Replay: MCT options page. Keys must match DEFAULTS in campaign/mod/lore_replay.lua.
if not get_mct then
    return
end

local mod = get_mct():register_mod("lore_replay")
mod:set_title("Lore Replay")
mod:set_author("Kevin")
mod:set_description(
    "Companion to the Lore mod: a book button in the unit information panel replays the Lore event "
        .. "for the unit, lord or hero shown there."
)

local debug_opt = mod:add_new_option("debug_log", "checkbox")
debug_opt:set_text("Debug log")
debug_opt:set_tooltip_text("Write a log to lore_replay_log.txt in the game folder.")
debug_opt:set_default_value(false)
