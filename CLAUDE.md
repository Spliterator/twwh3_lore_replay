# Lore Replay (Total War: Warhammer III mod)

Companion to "Lore" (Workshop 2789857945, `ll_lore_3.pack`, not ours). The Lore mod fires each
unit/agent lore event only on first recruitment; this adds a button to replay it.

## Layout
- `src/` is the pack contents: `script/campaign/mod/lore_replay.lua` (the mod) and
  `script/mct/settings/lore_replay.lua` (MCT page, debug log only).
- `tools/deploy.py` builds `dist/lore_replay.pack` and copies it to the game's data folder
  (`--build-only` skips the copy). `tools/mock_test.py` runs the script against a mocked game (lupa).
  `tools/packls.py` lists/extracts game and mod packs.

## How it works
- Reads the Lore mod's globals: `unit_lore_lib.get_lore()` (event -> unit keys),
  `agent_lore_lib.get_lore_from_culture(culture)` (event -> subtypes), `*.get_image_from_culture`.
  Shows the event with `cm:show_message_event_located(faction, ev.."_title", ev.."_subtitle",
  ev.."_description", x, y, true, image)`, same as the Lore mod. Its fired flags are untouched.
- Button lives in `unit_info_panel_holder > button_holder`, left of `info_toggle_holder >
  button_info_toggle` (the vanilla pin). A 250 ms real-time poll creates/updates it and reads the
  panel target from `GetContextObjectId("CcoCampaignUnit")` / `("CcoCampaignCharacter")` on the holder
  or its `unit_information` / `info_panel` / `agent_details` / `agent_panel` children.
- Lord/hero unit cards: `unit:has_unit_commander()` -> agent lore by subtype, falling back to unit lore.
- Click -> `CampaignUI.TriggerCampaignScriptEvent` -> `UITrigger` `lore_replay:u:<cqi>` / `lore_replay:c:<cqi>`;
  the model side re-resolves and only accepts the triggering faction's own units/characters.

## In-game status
Not yet verified in-game (as of 0.1.0). Unknowns: whether the context ids sit on those components,
and that the panel stays up while moving to the button (may need the pin toggle on).
