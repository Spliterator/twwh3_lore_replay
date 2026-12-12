"""Run the campaign script against a mocked game (LuaJIT via lupa) and check the replay flow.

usage: mock_test.py
Exits non-zero on failure.
"""

import os
import sys

from lupa import luajit21

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SCRIPT = os.path.join(ROOT, "src", "script", "campaign", "mod", "lore_replay.lua")

MOCK = r"""
out = function(s) end
get_mct = function() return { get_mod_by_key = function() return { get_option_by_key = function(_, k)
  return { get_finalized_setting = function() return k == "debug_log" end } end } end } end
dump_text = {}
io.open = function(path)
  if path ~= "lore_replay_ui_dump.txt" then return nil end
  return { write = function(_, ...) for _, v in ipairs({ ... }) do table.insert(dump_text, tostring(v)) end end, close = function() end }
end
os.date = function() return "now " end

-- listeners / timers -------------------------------------------------------
local listeners = {}
core = {}
function core:add_listener(name, event, cond, cb, persist)
  table.insert(listeners, { event = event, cond = cond, cb = cb })
end
function fire(event, context)
  for _, l in ipairs(listeners) do
    if l.event == event and (l.cond == true or l.cond(context)) then l.cb(context) end
  end
end

-- the Lore mod's libraries ---------------------------------------------------
unit_lore_lib = {}
function unit_lore_lib.get_lore() return {
  ogres_event = { "ogres_0", "ogres_1" },
  ironguts_0 = { "ironguts_0" },
  gyro_event = { "gyrocopter_0" },
} end
function unit_lore_lib.get_image_from_culture(c) return 1111 end
agent_lore_lib = {}
function agent_lore_lib.get_lore_from_culture(c)
  if c == "dwf_culture" then return { thane_event = { "thane" } } end
  assert(c == "ogr_culture")
  return { tyrant_event = { "tyrant", "tyrant_camp" }, firebelly = { "firebelly" } }
end
function agent_lore_lib.get_image_from_culture(c) return 2222 end

-- model ----------------------------------------------------------------------
local function obj(t) t.is_null_interface = function() return false end return t end
faction = obj{}
function faction:name() return "ogr_faction" end
function faction:culture() return "ogr_culture" end
function faction:command_queue_index() return 7 end
function faction:has_faction_leader() return true end

-- a second faction (allied/enemy dwarfs)
dwarfs = obj{}
function dwarfs:name() return "dwf_faction" end
function dwarfs:culture() return "dwf_culture" end
function dwarfs:command_queue_index() return 8 end
function dwarfs:has_faction_leader() return false end

local function char(cqi, subtype, x, y, owner)
  local c = obj{}
  function c:command_queue_index() return cqi end
  function c:character_subtype_key() return subtype end
  function c:faction() return owner or faction end
  function c:logical_position_x() return x end
  function c:logical_position_y() return y end
  return c
end
local tyrant = char(42, "tyrant", 10, 20)
local firebelly = char(43, "firebelly", 30, 40)
local nobody = char(44, "no_lore_hero", 1, 1)
local thane = char(50, "thane", 70, 80, dwarfs)
function faction:faction_leader() return tyrant end

all_units = {}
local function unit(cqi, key, commander, owner, general)
  local u = obj{}
  all_units[cqi] = u
  function u:faction() return owner or faction end
  function u:command_queue_index() return cqi end
  function u:unit_key() return key end
  function u:has_unit_commander() return commander ~= nil end
  function u:unit_commander() return commander end
  function u:force_commander() return general or tyrant end
  return u
end
make_unit = unit
units = { unit(100, "tyrant_unit", tyrant), unit(101, "ogres_1"), unit(102, "ironguts_0"), unit(103, "gnoblars") }
local function list(items)
  return { num_items = function() return #items end, item_at = function(_, i) return items[i + 1] end }
end
local force = { unit_list = function() return list(units) end }
function faction:military_force_list() return list({ force }) end
local dwarf_units = { unit(200, "gyrocopter_0", nil, dwarfs, thane), unit(201, "thane_unit", thane, dwarfs, thane) }
function dwarfs:military_force_list() return list({ { unit_list = function() return list(dwarf_units) end } }) end
cco = function(typ, id)
  assert(typ == "CcoCampaignUnit")
  return { Call = function(_, expr)
    assert(expr == "UnitRecordContext.Key")
    local u = all_units[tonumber(id)]
    return u and u:unit_key()
  end }
end

shown = {}
cm = {}
function cm:add_first_tick_callback(f) self.first_tick = f end
function cm:repeat_real_callback(f) self.poll = f end
function cm:callback(f) f() end
function cm:get_local_faction() return faction end
function cm:get_character_by_cqi(c)
  for _, ch in ipairs({ tyrant, firebelly, nobody, thane }) do if ch:command_queue_index() == c then return ch end end
end
function cm:model() return { world = function() return { faction_list = function() return list({ faction, dwarfs }) end } end } end
function cm:show_message_event_located(f, t, s, d, x, y, p, img)
  table.insert(shown, { faction = f, title = t, x = x, y = y, img = img })
end

-- UI ---------------------------------------------------------------------------
local Uic = {}; Uic.__index = Uic
local function new(id, parent)
  local u = setmetatable({ id = id, kids = {}, parent = parent, state = "active", visible = true, x = 0, y = 0 }, Uic)
  if parent then table.insert(parent.kids, u) end
  return u
end
function Uic:Id() return self.id end
function Uic:CreateComponent(id)
  local u = new(id, self)
  u.dock_x, u.dock_y = 5, 3 -- templates come docked (bottom-centre here) with some offset
  return u
end
function Uic:SetImagePath(p) self.image = p end
function Uic:SetState(s) self.state = s end
function Uic:SetTooltipText(t) self.tooltip = t end
function Uic:SetVisible(v) self.visible = v end
function Uic:Visible() return self.visible end
function Uic:Position()
  if self.dock_x then -- behave like the game: anchored bottom-centre of the parent
    local p = self.parent
    local w, h = self:Dimensions()
    return p.x + p.w / 2 - w / 2 + self.dock_x, p.y + p.h + self.dock_y
  end
  return self.x, self.y
end
function Uic:Priority() return 100 end
function Uic:PropagatePriority(p) self.prio = p end
function Uic:Dimensions() return self.w or 30, self.h or 30 end
function Uic:SetDockingPoint(d) self.dock = d end
function Uic:SetDockOffset(x, y) self.dock_x, self.dock_y = x, y end
function Uic:Parent() return self.parent end
function Uic:GetDockOffset() return self.dock_x, self.dock_y end
function Uic:Address() return self end
function Uic:SetCanResizeWidth() end
function Uic:SetCanResizeHeight() end
function Uic:Resize(w, h) self.w, self.h = w, h end
function Uic:MoveTo(x, y) self.x, self.y = x, y; self.dock_x = nil end
-- like the game: *no value* (not nil) when the component has no such context
function Uic:GetContextObjectId(t) if self.ctx and self.ctx[t] then return self.ctx[t] end end
function Uic:GetContextObject(t)
  assert(t == "CcoUnitDetails")
  local key = self.details
  if key then return { Call = function(_, e) assert(e == "UnitRecordContext.Key"); return key end } end
end
function Uic:ChildCount() return #self.kids end
function Uic:Find(i) return self.kids[i + 1] end
UIComponent = function(u) return u end
local root = new("root")
holder = new("unit_info_panel_holder", root)
local bh = new("button_holder", holder)
local th = new("info_toggle_holder", bh)
local tog = new("button_info_toggle", th); tog.x, tog.y = 400, 100
info = new("unit_information", holder); info.x, info.y, info.w, info.h = 8, 435, 290, 592
local ip = new("info_parent", info)
info_panel = new("info_panel", ip); info_panel.x, info_panel.y, info_panel.w, info_panel.h = 8, 440, 290, 541
-- the component the game draws the unit's category text in; carries CcoUnitDetails for any card
name_display = new("custom_name_display", new("subheader", info_panel))
local descr = new("descr_holder", info_panel)
anchor = new("button_description_toggle", descr); anchor.x, anchor.y, anchor.w, anchor.h = 260, 483, 30, 30
agent_details = new("agent_details", ip); agent_details.visible = false
function core:get_ui_root() return root end
function find_uicomponent(start, ...)
  local cur = start
  for _, id in ipairs({ ... }) do
    local found
    local function dfs(n) for _, k in ipairs(n.kids) do if k.id == id then found = k return end dfs(k) if found then return end end end
    dfs(cur)
    if not found then return nil end
    cur = found
  end
  return cur
end
function button() return find_uicomponent(root, "lore_replay_button") end
function show(kind, cqi)
  info.ctx = cqi and { [kind] = tostring(cqi) } or nil
  local u = kind == "CcoCampaignUnit" and all_units[cqi]
  name_display.details = u and u:unit_key() or nil
  cm.poll()
end
function click() fire("ComponentLClickUp", { string = "lore_replay_button" }) end

CampaignUI = {}
function CampaignUI.TriggerCampaignScriptEvent(fcqi, str)
  fire("UITrigger", { trigger = function() return str end, faction_cqi = function() return fcqi end })
end
"""

CHECKS = r"""
cm.first_tick()
local function expect(cond, msg) if not cond then error(msg, 2) end end
local function last() return shown[#shown] end

-- regular unit, listed under a shared event
show("CcoCampaignUnit", 101)
expect(button() and button().state == "active", "button active for ogres_1")
local bx, by = button():Position()
expect(bx == 260 - 28 - 4 and by == 484, "placed left of the header button: " .. bx .. "," .. by)
-- the game re-lays the panel out (button snaps back to its dock); next poll puts it back
button().dock_x, button().dock_y = 0, 0
info_panel.h = 420
cm.poll()
bx, by = button():Position()
expect(bx == 228 and by == 484, "back in place after a relayout: " .. bx .. "," .. by)
-- while the panel is hidden, positions are stale: don't touch the button
info_panel.visible = false
anchor.x = 9999
cm.poll()
bx = button():Position()
expect(bx == 228, "not moved while the panel is hidden")
info_panel.visible = true
anchor.x = 260
cm.poll()
expect(find_uicomponent(info_panel, "lore_replay_button"), "button lives in info_panel (drawn over its background)")
expect(button().prio == 101, "button raised above its parent")
click()
expect(#shown == 1 and last().title == "ogres_event_title" and last().img == 1111, "ogres event shown")
expect(last().x == 10 and last().y == 20, "located at the army's general")
click()
expect(#shown == 2, "replays again (unlimited)")

-- unit with its own event
show("CcoCampaignUnit", 102)
click()
expect(last().title == "ironguts_0_title", "ironguts event")

-- unit without lore: greyed, click does nothing
show("CcoCampaignUnit", 103)
expect(button().state == "inactive", "inactive for unit without lore")
expect(button().tooltip:find("no entry"), "tooltip says why")
click()
expect(#shown == 3, "no event for unit without lore")

-- lord card (unit with a unit commander) -> agent lore
show("CcoCampaignUnit", 100)
expect(button().state == "active", "active for lord card")
click()
expect(last().title == "tyrant_event_title" and last().img == 2222, "lord shows agent event")

-- hero card in an army: both a unit (no unit commander) and a character context -> character lore
units[#units + 1] = make_unit(104, "firebelly_unit")
show("CcoCampaignUnit", 104)
info.ctx.CcoCampaignCharacter = "43"
cm.poll()
click()
expect(last().title == "firebelly_title", "hero card with unit+character contexts uses the character")

-- hero shown as a character
show("CcoCampaignCharacter", 43)
click()
expect(last().title == "firebelly_title" and last().x == 30, "hero event at the hero")

show("CcoCampaignCharacter", 44)
expect(button().state == "inactive", "inactive for hero without lore")

-- nothing selected
show(nil, nil)
expect(button().state == "inactive", "inactive with nothing shown")

-- allied recruitment card: the panel shows a unit type while the holder (and the panel) still
-- carry the last selected army unit. Must replay the card's unit, not the stale one.
holder.ctx = { CcoCampaignUnit = "101" }
info.ctx = { CcoCampaignUnit = "101" }
name_display.details = "gyrocopter_0"
cm.poll()
expect(button().state == "active", "active for allied recruitment card")
click()
expect(last().title == "gyro_event_title", "replays the card's unit, not the stale one: " .. tostring(last().title))
-- as logged in game: the panel itself has no unit, character or record context at all
info.ctx = nil
name_display.details = "ironguts_0"
cm.poll()
expect(button().state == "active", "active when only CcoUnitDetails identifies the card")
click()
expect(last().title == "ironguts_0_title", "replays from CcoUnitDetails, not the stale holder")
holder.ctx = nil

-- a card with only a unit type (recruitment pool), no lore
name_display.details = "some_unit_without_lore"
cm.poll()
expect(button().state == "inactive", "inactive for unit type without lore")

-- enemy unit on the map, and an enemy lord (agent lore of *their* culture)
show("CcoCampaignUnit", 200)
click()
expect(last().title == "gyro_event_title" and last().x == 70, "enemy unit, located at their general")
show("CcoCampaignUnit", 201)
click()
expect(last().title == "thane_event_title", "enemy lord uses their culture's agent lore")

-- a forged trigger for a unit that doesn't exist is refused on the model side
local before = #shown
CampaignUI.TriggerCampaignScriptEvent(7, "lore_replay:u:999")
expect(#shown == before, "unknown unit refused")

-- the UI dump runs only when a visible panel can't be identified, and lists the button
local dump = table.concat(dump_text)
expect(dump:find("panel visible but not identified"), "dump written")
expect(dump:find("root > unit_info_panel_holder > unit_information > info_parent > info_panel > lore_replay_button"), "dump lists the button path")
expect(dump:find("details="), "dump shows the unit details context")

-- Lore mod missing
unit_lore_lib = nil
show("CcoCampaignUnit", 102)
expect(button().state == "inactive" and button().tooltip:find("isn't enabled"), "inactive without Lore mod")
return "ok"
"""


def main() -> int:
    lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(MOCK)
    with open(SCRIPT, encoding="utf-8") as f:
        lua.execute(f.read())
    try:
        print(lua.execute(CHECKS))
    except Exception as e:  # lupa.LuaError
        print("FAIL:", e)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
