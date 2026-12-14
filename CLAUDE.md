# Lore Replay (Total War: Warhammer III mod)

Companion to "Lore" (Workshop 2789857945, `ll_lore_3.pack`, not ours). The Lore mod fires each
unit/agent lore event only on first recruitment; this adds a button to replay it.

Engine findings that hold for any mod are in `../twwh3_tools/skill/twwh3-modding/references/`
(`engine-findings.md`, `live-testing.md`); only what is about this mod is here.

## Layout
- `src/` is the pack contents: `script/campaign/mod/lore_replay.lua` (the mod) and
  `script/mct/settings/lore_replay.lua` (MCT page, debug log only).
- `tools/wh3.py deploy` builds `dist/lore_replay.pack` and copies it to the game's data folder
  (`--build-only` skips the copy). `tools/wh3.py list` and `extract` look inside packs. The code is in
  `../twwh3_tools`, shared by all WH3 mods.
- `python -m pytest` runs the script against a mocked game (lupa).

## How it works
- Reads the Lore mod's globals: `unit_lore_lib.get_lore()` (event -> unit keys),
  `agent_lore_lib.get_lore_from_culture(culture)` (event -> subtypes), `*.get_image_from_culture`.
  Shows the event with `cm:show_message_event_located(faction, ev.."_title", ev.."_subtitle",
  ev.."_description", x, y, true, image)`, same as the Lore mod. Its fired flags are untouched.
- Button lives in `unit_info_panel_holder > unit_information` (the visible panel), left of the round
  stats/description button in its header. A 250 ms real-time poll creates/updates it and reads the
  panel target from `GetContextObjectId("CcoCampaignUnit")` / `("CcoCampaignCharacter")` on the holder
  or its `unit_information` / `info_panel` / `agent_details` / `agent_panel` children.
- Lord/hero unit cards: `unit:has_unit_commander()` -> agent lore by subtype, falling back to unit lore.
- Click -> `CampaignUI.TriggerCampaignScriptEvent` -> `UITrigger` `lore_replay:u:<cqi>` / `lore_replay:c:<cqi>`;
  the model side re-resolves (units and characters of any faction).

## Targets
- `panel_target`: character, then unit on unit_information and its panels; else the unit type from
  `CcoUnitDetails.UnitRecordContext.Key` on info_panel > subheader > custom_name_display; the holder last,
  since it can keep the last selected army unit. A unit whose type differs from the shown one is ignored.
- Recruitment/allied recruitment cards have no unit, character or CcoMainUnitRecord id on the panel (logged
  `nil:nil` in game). unit_information.twui.xml propagates everything to its children as CcoUnitDetails.
- Trigger payloads: `u:<cqi>`, `c:<cqi>`, `r:<unit key>`. Units of any faction (own faction searched
  first); agent lore uses the character's own culture. Resolve runs only when the target changes.

## UI findings (2560x1440, dumps of 2026-12-12)
- Visible panel: hud_campaign > unit_info_panel_adopter > unit_information_parent >
  unit_info_panel_holder_parent > unit_info_panel_holder > unit_information > info_parent > info_panel
  (agent_details for lone heroes). The button is a child of info_panel/agent_details.
- Placement: each poll, while the parent is visible, MoveTo's the button left of `button_description_toggle`
  (the round header button, 260,483 30x30). Docking or moving it while hidden went wrong (it once ran off to
  20294,-14792). Read context ids through `context_id`, which handles the missing ones.

## In-game status
Verified 2026-12-12 (0.1.1): placement, own units, enemy units, an allied/foreign hero, and an allied
recruitment card (Longbeards). Not tried: multiplayer, other resolutions or UI scales.
