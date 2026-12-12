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
- Button lives in `unit_info_panel_holder > unit_information` (the visible panel), left of the round
  stats/description button in its header. A 250 ms real-time poll creates/updates it and reads the
  panel target from `GetContextObjectId("CcoCampaignUnit")` / `("CcoCampaignCharacter")` on the holder
  or its `unit_information` / `info_panel` / `agent_details` / `agent_panel` children.
- Lord/hero unit cards: `unit:has_unit_commander()` -> agent lore by subtype, falling back to unit lore.
- Click -> `CampaignUI.TriggerCampaignScriptEvent` -> `UITrigger` `lore_replay:u:<cqi>` / `lore_replay:c:<cqi>`;
  the model side re-resolves and only accepts the triggering faction's own units/characters.

## Targets
- Panel contexts are read from unit_information first, the holder last: the holder (and sometimes the
  panel) keeps the last selected army unit's CcoCampaignUnit while showing e.g. an allied recruitment
  card. If a component has both a unit and a CcoMainUnitRecord that disagree, the record wins.
  (Assumption, not yet seen in a dump: pool cards carry CcoMainUnitRecord = unit key.)
- Debug log: MCT also stores settings in the save, so editing mct_registry.lua is overwritten on load;
  toggle it in the in-game MCT menu. Log: lore_replay_log.txt; dumps: lore_replay_ui_dump.txt (game folder).
- Trigger payloads: `u:<cqi>`, `c:<cqi>`, `r:<unit key>`. Units of any faction (own faction searched
  first); agent lore uses the character's own culture. Resolve runs only when the target changes.

## In-game status
Layout (dump 2026-12-12): visible panel is hud_campaign > unit_info_panel_adopter > unit_information_parent >
unit_info_panel_holder_parent > unit_info_panel_holder > unit_information; the CcoCampaignUnit id sits on
unit_information. Its button_holder (vanilla pin) is hidden, and Visible(true) returned false for everything,
so the script does not gate on visibility. The round_small_button template docks bottom-left (MoveTo left it
under the panel's bottom-left corner), so the button uses SetDockingPoint(3) + SetDockOffset instead.
Docked as a child of unit_information it vanished: it is drawn behind the background, which belongs to
info_parent > info_panel (or agent_details for lone heroes). Now parented there and priority-raised.
SetDockingPoint(3) put it bottom-centre, not top-right. A feedback loop on the dock offset then ran away
(a hidden panel's positions don't update; one button reached 20294,-14792). Now each poll, while the
parent is visible, MoveTo's the button left of `button_description_toggle` (the round header button,
260,483 30x30 at 2560x1440). GetContextObjectId returns *no value* (not nil) when absent: wrap it
(`context_id`) before tonumber. Lord/hero cards carry both unit and character contexts: character wins.
MCT keeps debug_log=false from earlier sessions, so the DEFAULTS value is ignored once MCT has saved it.
Verified 2026-12-12: clicking it replayed the Skeleton Warriors lore event. Top-right placement not yet seen.
