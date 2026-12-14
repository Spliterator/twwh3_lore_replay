-- A fake campaign with two factions, the Lore mod and the unit info panel. Listeners, find_uicomponent
-- and UITrigger come from the shared mock_core.lua (twwh3_tools).
--
-- What this assumes about the game, and how we know:
--   * GetContextObjectId returns *no value* when there is none: logged in-game ("bad argument #1 to
--     'tonumber' (value expected)").
--   * Recruitment cards have no unit or character context, only CcoUnitDetails: logged in-game (nil:nil),
--     replaying an allied one verified 2026-12-12.
--   * The holder keeps the last selected army unit: inferred from the wrong event it once caused.
--   * A component's position follows its dock until MoveTo, and is stale while hidden: seen in UI dumps.
--   * Lord and hero cards have both a unit and a character context: verified 2026-12-12.
--   * The 250 ms poll is a plain call here; tests run it with cm.poll().

out = function(s) end
get_mct = function() return { get_mod_by_key = function() return { get_option_by_key = function(_, k)
  return { get_finalized_setting = function() return k == "debug_log" end } end } end } end
dump_text = {}
io.open = function(path)
  if path ~= "lore_replay_ui_dump.txt" then return nil end
  return { write = function(_, ...) for _, v in ipairs({ ... }) do table.insert(dump_text, tostring(v)) end end, close = function() end }
end
os.date = function() return "now " end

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
  return false -- like the game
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
function button() return find_uicomponent(root, "lore_replay_button") end
function show(kind, cqi)
  info.ctx = cqi and { [kind] = tostring(cqi) } or nil
  local u = kind == "CcoCampaignUnit" and all_units[cqi]
  name_display.details = u and u:unit_key() or nil
  cm.poll()
end
function click() fire("ComponentLClickUp", { string = "lore_replay_button" }) end
