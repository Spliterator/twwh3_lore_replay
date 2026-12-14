"""What the replay button does for each thing the unit info panel can show, in the fake campaign of mock_game.lua.

Expected event keys follow the Lore mod's own naming: <event>_title for the event that lists the unit.
"""

import pytest
from wh3 import ROOT, testing

MOD = ROOT / "src" / "script" / "campaign" / "mod" / "lore_replay.lua"
UNIT_IMAGE, AGENT_IMAGE = 1111, 2222


class Game:
    def __init__(self):
        self.lua = testing.new_lua(ROOT / "tests" / "mock_game.lua")
        testing.run_file(self.lua, MOD)
        self.g = self.lua.globals()
        self.run("cm.first_tick()")

    def run(self, code):
        return self.lua.execute(code)

    def show_unit(self, cqi):
        self.run(f"show('CcoCampaignUnit', {cqi})")

    def show_character(self, cqi):
        self.run(f"show('CcoCampaignCharacter', {cqi})")

    def show_card(self, unit_key):
        """A recruitment card: the panel only knows the unit type."""
        self.run(f"info.ctx = nil; name_display.details = '{unit_key}'; cm.poll()")

    @property
    def button(self):
        return self.lua.eval("button()")

    def position(self):
        return self.lua.eval("{ button():Position() }")[1], self.lua.eval(
            "{ button():Position() }"
        )[2]

    def click(self):
        """Click the button; returns the titles of the events this showed."""
        before = len(self.g.shown)
        self.run("click()")
        return [event["title"] for event in list(self.g.shown.values())[before:]]


@pytest.fixture
def game():
    return Game()


# Which event ------------------------------------------------------------------


def test_unit_listed_under_a_shared_event_replays_it_every_time(game):
    game.show_unit(101)
    assert game.button.state == "active"
    assert game.click() == ["ogres_event_title"]
    assert game.click() == ["ogres_event_title"]
    event = game.g.shown[1]
    assert (event.faction, event.img) == ("ogr_faction", UNIT_IMAGE)
    assert (event.x, event.y) == (10, 20), "at the army's general"


def test_unit_with_its_own_event(game):
    game.show_unit(102)
    assert game.click() == ["ironguts_0_title"]


def test_own_event_wins_over_a_shared_one_that_lists_the_unit_too(game):
    # Eight units, because the order in which Lua goes through the events is arbitrary.
    units = [f"unit_{n}" for n in range(8)]
    events = {unit: game.lua.table_from([unit]) for unit in units}
    events["shared_event"] = game.lua.table_from(units)
    game.g.lore = game.lua.table_from(events)
    game.run("function unit_lore_lib.get_lore() return lore end")
    for unit in units:
        game.show_card(unit)
        assert game.click() == [f"{unit}_title"]


def test_unit_without_lore_is_greyed_out_and_says_why(game):
    game.show_unit(102)  # has lore, and must not be what a click replays afterwards
    game.show_unit(103)
    assert game.button.state == "inactive"
    assert "no entry" in game.button.tooltip
    assert game.click() == []


def test_lord_card_replays_the_lords_event(game):
    game.show_unit(100)
    assert game.button.state == "active"
    assert game.click() == ["tyrant_event_title"]
    assert game.g.shown[1].img == AGENT_IMAGE


def test_hero_card_in_an_army_replays_the_hero_not_the_unit(game):
    # The hero's unit has no unit commander; only the card's character context leads to the hero.
    game.run("units[#units + 1] = make_unit(104, 'firebelly_unit')")
    game.show_unit(104)
    game.run("info.ctx.CcoCampaignCharacter = '43'; cm.poll()")
    assert game.click() == ["firebelly_title"]


def test_hero_on_the_map(game):
    game.show_character(43)
    assert game.click() == ["firebelly_title"]
    assert (game.g.shown[1].x, game.g.shown[1].y) == (30, 40), "at the hero"


def test_hero_without_lore_is_greyed_out(game):
    game.show_character(44)
    assert game.button.state == "inactive"


def test_nothing_selected(game):
    game.run("show(nil, nil)")
    assert game.button.state == "inactive"


# Recruitment cards and other factions -------------------------------------------


def test_allied_recruitment_card_replays_the_card_not_the_last_selected_unit(game):
    game.run("holder.ctx = { CcoCampaignUnit = '101' }")
    game.show_card("gyrocopter_0")
    assert game.button.state == "active"
    assert game.click() == ["gyro_event_title"]
    # The panel itself can keep the old unit as well.
    game.run(
        "info.ctx = { CcoCampaignUnit = '101' }; name_display.details = 'ironguts_0'; cm.poll()"
    )
    assert game.click() == ["ironguts_0_title"]


def test_recruitment_card_without_lore_is_greyed_out(game):
    game.show_card("some_unit_without_lore")
    assert game.button.state == "inactive"


def test_unit_of_another_faction(game):
    game.show_unit(200)
    assert game.click() == ["gyro_event_title"]
    event = game.g.shown[1]
    assert (event.x, event.faction) == (70, "ogr_faction"), "at their general, shown to the player"


def test_lord_of_another_faction_uses_their_own_cultures_lore(game):
    game.show_unit(201)
    assert game.click() == ["thane_event_title"]


# Robustness ----------------------------------------------------------------------


def test_button_works_when_the_panel_has_no_unit_or_character(game):
    # GetContextObjectId returns no value then, and tonumber() of that stopped every refresh.
    game.show_card("ironguts_0")
    assert game.click() == ["ironguts_0_title"]


def test_trigger_for_a_unit_that_does_not_exist_shows_nothing(game):
    game.run("CampaignUI.TriggerCampaignScriptEvent(7, 'lore_replay:u:999')")
    assert len(game.g.shown) == 0


def test_without_the_lore_mod_the_button_says_so(game):
    game.run("unit_lore_lib = nil")
    game.show_unit(102)
    assert game.button.state == "inactive"
    assert "isn't enabled" in game.button.tooltip


# Placement -------------------------------------------------------------------------


def test_button_sits_left_of_the_header_button_on_top_of_the_panel(game):
    game.show_unit(101)
    # Header button: 30x30 at 260,483. Ours is 28x28, 4 px to its left and centred on it.
    assert game.position() == (260 - 4 - 28, 483 + 1)
    # As a child of unit_information it was drawn behind the panel's background.
    assert game.lua.eval("button():Parent() == info_panel")
    assert game.button.prio == 101


def test_button_is_put_back_after_the_panel_is_laid_out_again(game):
    game.show_unit(101)
    game.run("button().dock_x, button().dock_y = 0, 0; info_panel.h = 420; cm.poll()")
    assert game.position() == (228, 484)


def test_button_is_not_moved_while_the_panel_is_hidden(game):
    # Positions are stale then; following them once sent the button to 20294,-14792.
    game.show_unit(101)
    game.run("info_panel.visible = false; anchor.x = 9999; cm.poll()")
    assert game.position() == (228, 484)


# Debug log ----------------------------------------------------------------------------


def test_panel_that_cannot_be_identified_is_dumped_for_diagnosis(game):
    game.show_unit(101)
    assert len(game.g.dump_text) == 0
    game.run("show(nil, nil)")
    dump = "".join(game.g.dump_text.values())
    assert "panel visible but not identified" in dump
    path = "root > unit_info_panel_holder > unit_information > info_parent > info_panel"
    assert f"{path} > lore_replay_button" in dump
    assert "details=" in dump


def test_settings_page_registers_its_debug_log_option():
    lua = testing.new_lua()
    lua.execute("""
        defaults = {}
        local ignore = { __index = function() return function() end end }
        local mod = setmetatable({}, ignore)
        function mod:add_new_option(key)
            return setmetatable({ set_default_value = function(_, v) defaults[key] = v end }, ignore)
        end
        get_mct = function() return { register_mod = function() return mod end } end
    """)
    testing.run_file(lua, ROOT / "src" / "script" / "mct" / "settings" / "lore_replay.lua")
    assert dict(lua.globals().defaults.items()) == {"debug_log": False}
