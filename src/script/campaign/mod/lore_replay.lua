-- Lore Replay (campaign) - companion to "Lore" (Workshop 2789857945, ll_lore_3.pack)
--
-- The Lore mod shows a lore event the first time you recruit each unit or lord/hero type, then
-- never again. This mod adds a book button to the unit information panel (next to the vanilla
-- pin toggle). Clicking it replays the Lore event for the unit, lord or hero the panel is showing.
--
-- The lore data comes from the Lore mod's own global libraries, so units it adds in later
-- updates work without changes here:
--   unit_lore_lib.get_lore()                       event key -> { unit keys }
--   agent_lore_lib.get_lore_from_culture(culture)  event key -> { character subtype keys }
--   *.get_image_from_culture(culture)              event picture index
-- The event is shown with the same call and keys the Lore mod uses. Its "already fired" flags
-- are not touched, so replaying never changes what the Lore mod does on its own.
--
-- The click goes through CampaignUI.TriggerCampaignScriptEvent -> UITrigger, so the event is
-- created in a synchronised model event (multiplayer safe).

local MOD_KEY = "lore_replay"
local VERSION = "@VERSION@"
local LOG_PATH = "lore_replay_log.txt"
local BUTTON_ID = "lore_replay_button"
local TRIGGER_PREFIX = "lore_replay:"
local ICON = "ui/skins/default/icon_encyclopedia.png"
local POLL_MS = 250
local FALLBACK_IMAGE = 6763

local DEFAULTS = {
    debug_log = false,
}

---------------------------------------------------------------------------
-- settings / logging
---------------------------------------------------------------------------

local function read_setting(key)
    if get_mct then
        local ok, val = pcall(function()
            local mod = get_mct():get_mod_by_key(MOD_KEY)
            local opt = mod and mod:get_option_by_key(key)
            return opt and opt:get_finalized_setting()
        end)
        if ok and val ~= nil then
            return val
        end
    end
    return DEFAULTS[key]
end

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then
        msg = tostring(fmt)
    end
    out("[lore_replay] " .. msg)
    if not read_setting("debug_log") then
        return
    end
    local f = io.open(LOG_PATH, "a")
    if f then
        f:write(os.date("%Y-%m-%d %H:%M:%S "), msg, "\n")
        f:close()
    end
end

---------------------------------------------------------------------------
-- lore lookup (via the Lore mod's libraries)
---------------------------------------------------------------------------

local function lore_mod_loaded()
    return type(unit_lore_lib) == "table" and type(agent_lore_lib) == "table"
end

local unit_index -- unit key -> event key, built on first use

local function unit_event(unit_key)
    if not unit_index then
        unit_index = {}
        local ok, lore = pcall(unit_lore_lib.get_lore)
        if ok and type(lore) == "table" then
            for event_key, keys in pairs(lore) do
                for _, k in ipairs(keys) do
                    -- A unit listed under several events: prefer the event named after the unit.
                    if not unit_index[k] or event_key == k then
                        unit_index[k] = event_key
                    end
                end
            end
        end
    end
    return unit_index[unit_key]
end

local function agent_event(culture, subtype)
    local ok, lore = pcall(agent_lore_lib.get_lore_from_culture, culture)
    if not ok or type(lore) ~= "table" then
        return nil
    end
    local found
    for event_key, subtypes in pairs(lore) do
        for _, s in ipairs(subtypes) do
            if s == subtype then
                if event_key == subtype then
                    return event_key
                end
                found = found or event_key
            end
        end
    end
    return found
end

local function image_for(lib, culture)
    local ok, img = pcall(lib.get_image_from_culture, culture)
    if ok and type(img) == "number" then
        return img
    end
    ok, img = pcall(unit_lore_lib.get_image_from_culture, culture)
    if ok and type(img) == "number" then
        return img
    end
    return FALLBACK_IMAGE
end

---------------------------------------------------------------------------
-- model lookups
---------------------------------------------------------------------------

local function find_unit_in(faction, cqi)
    local forces = faction:military_force_list()
    for i = 0, forces:num_items() - 1 do
        local units = forces:item_at(i):unit_list()
        for j = 0, units:num_items() - 1 do
            local u = units:item_at(j)
            if u:command_queue_index() == cqi then
                return u
            end
        end
    end
    return nil
end

-- Own faction first (cheap, the common case), then everyone else: allies, enemies, rebels.
local function find_unit(own_faction, cqi)
    local u = find_unit_in(own_faction, cqi)
    if u then
        return u
    end
    local factions = cm:model():world():faction_list()
    for i = 0, factions:num_items() - 1 do
        local f = factions:item_at(i)
        if f:name() ~= own_faction:name() then
            u = find_unit_in(f, cqi)
            if u then
                return u
            end
        end
    end
    return nil
end

local function valid(obj)
    return obj and not obj:is_null_interface()
end

local function position_of(obj)
    if valid(obj) then
        return obj:logical_position_x(), obj:logical_position_y()
    end
    return 0, 0
end

-- What a panel target resolves to: { event, lib, culture, x, y, what } or nil, reason.
-- faction is the faction asking (the event is shown to it). kind/id is one of
--   "u", cqi       a unit on the map (CcoCampaignUnit), any faction
--   "c", cqi       a character (CcoCampaignCharacter), any faction
--   "r", unit key  a unit type, e.g. a recruitment or allied recruitment card (CcoUnitDetails)
local function resolve(faction, kind, id)
    if not lore_mod_loaded() then
        return nil, "The Lore mod isn't enabled."
    end
    local leader = faction:has_faction_leader() and faction:faction_leader() or nil

    if kind == "r" then
        local ev = unit_event(id)
        if not ev then
            return nil, "The Lore mod has no entry for this unit."
        end
        local x, y = position_of(leader)
        return { event = ev, lib = unit_lore_lib, culture = faction:culture(), x = x, y = y, what = id }
    end

    local character, unit
    if kind == "c" then
        character = cm:get_character_by_cqi(id)
        if not valid(character) then
            return nil, "Character not found."
        end
    else
        unit = find_unit(faction, id)
        if not unit then
            return nil, "Unit not found."
        end
        if unit:has_unit_commander() then
            character = unit:unit_commander()
        end
    end

    if valid(character) then
        -- Agent lore is listed per culture: use the character's own culture, so allied and
        -- enemy lords and heroes find their entries too.
        local culture = character:faction():culture()
        local subtype = character:character_subtype_key()
        local ev = agent_event(culture, subtype)
        if ev then
            local x, y = position_of(character)
            return { event = ev, lib = agent_lore_lib, culture = culture, x = x, y = y, what = subtype }
        end
        if not unit then
            return nil, "The Lore mod has no entry for this character."
        end
    end

    local key = unit:unit_key()
    local ev = unit_event(key)
    if not ev then
        return nil, "The Lore mod has no entry for this unit."
    end
    local pos = unit:force_commander()
    if not valid(pos) then
        pos = valid(character) and character or leader
    end
    local x, y = position_of(pos)
    return { event = ev, lib = unit_lore_lib, culture = unit:faction():culture(), x = x, y = y, what = key }
end

-- A component's context object id of one type, or nil. GetContextObjectId returns *no value* (not
-- nil) when the component has no such context, and tonumber() with no argument throws, which broke
-- every refresh in game. Assigning to a local turns "no value" into nil.
local function context_id(c, cco_type)
    local id = c:GetContextObjectId(cco_type)
    if id == nil or id == "" then
        return nil
    end
    return id
end

-- The unit type key in a component's CcoUnitDetails context, or nil. The game's panel layout draws
-- every card (army unit, recruitment, allied recruitment...) from this context.
local function details_key(c)
    local ok, key = pcall(function()
        local details = c:GetContextObject("CcoUnitDetails")
        return details and details:Call("UnitRecordContext.Key")
    end)
    return ok and type(key) == "string" and key ~= "" and key or nil
end

---------------------------------------------------------------------------
-- diagnostics (debug log on): dump the real UI layout around the unit info panel
---------------------------------------------------------------------------

local DUMP_PATH = "lore_replay_ui_dump.txt"
local DUMP_IDS = {
    unit_info_panel_holder = true,
    unit_information = true,
    button_holder = true,
    info_toggle_holder = true,
    button_info_toggle = true,
    stats_toggle = true,
    info_panel = true,
    agent_details = true,
    [BUTTON_ID] = true,
}
local dumps_left = 3

local function describe_uic(c)
    local x, y = c:Position()
    local w, h = c:Dimensions()
    local unit = context_id(c, "CcoCampaignUnit")
    local char = context_id(c, "CcoCampaignCharacter")
    local record = context_id(c, "CcoMainUnitRecord")
    return string.format(
        "%s vis=%s/%s pos=%d,%d size=%dx%d prio=%s unit=%s char=%s record=%s details=%s",
        c:Id(),
        tostring(c:Visible()),
        tostring(c:Visible(true)),
        x,
        y,
        w,
        h,
        tostring(c.Priority and c:Priority()),
        tostring(unit),
        tostring(char),
        tostring(record),
        tostring(details_key(c))
    )
end

local function walk(c, path, depth, visit)
    visit(c, path, depth)
    for i = 0, c:ChildCount() - 1 do
        local child = UIComponent(c:Find(i))
        walk(child, path .. " > " .. child:Id(), depth + 1, visit)
    end
end

local function dump_ui(reason)
    if dumps_left <= 0 or not read_setting("debug_log") then
        return
    end
    dumps_left = dumps_left - 1
    local f = io.open(DUMP_PATH, "a")
    if not f then
        return
    end
    f:write("==== ", os.date("%Y-%m-%d %H:%M:%S "), "v", VERSION, " dump: ", reason, "\n")
    local subtree_root
    walk(core:get_ui_root(), "root", 0, function(c, path)
        if DUMP_IDS[c:Id()] then
            f:write(path, "\n    ", describe_uic(c), "\n")
            if c:Id() == "unit_information" and c:Visible() and not subtree_root then
                subtree_root = c
            end
        end
    end)
    if subtree_root then
        f:write("-- visible unit_information subtree (depth <= 4):\n")
        walk(subtree_root, "unit_information", 0, function(c, _, depth)
            if depth <= 4 then
                f:write(string.rep("  ", depth), describe_uic(c), "\n")
            end
        end)
    end
    f:close()
end

local function safe_dump(reason)
    local ok, err = pcall(dump_ui, reason)
    if not ok then
        log("ui dump failed: %s", tostring(err))
    end
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

local function panel_holder()
    return find_uicomponent(core:get_ui_root(), "unit_info_panel_holder")
end

-- The unit key behind a CcoCampaignUnit id, read from the UI context (works for any faction).
local function unit_record_key(cqi)
    local ok, key = pcall(function()
        return cco("CcoCampaignUnit", cqi):Call("UnitRecordContext.Key")
    end)
    return ok and type(key) == "string" and key or nil
end

-- The unit type the visible panel is drawn from. unit_information passes CcoUnitDetails down to its
-- children, so ask the ones that use it: custom_name_display shows the unit's category text.
local function shown_unit_key(holder)
    local info = find_uicomponent(holder, "info_panel")
    if not info or not info:Visible(true) then
        return nil
    end
    for _, name in ipairs({ "custom_name_display", "unit_category_icon", "short_description" }) do
        local c = find_uicomponent(info, name)
        local key = c and details_key(c)
        if key then
            return key
        end
    end
    return details_key(info)
end

-- What the unit info panel is showing: kind, id (see resolve).
--   1. A character or unit on the panel itself. Lord and hero cards carry both; the character is
--      the one with lore (a hero's unit has no unit commander, so the unit route found nothing).
--   2. Otherwise the unit type the panel is drawn from: recruitment and allied recruitment cards
--      aren't units yet, so they have neither.
--   3. The holder comes last: it can keep the last selected army unit while the panel shows
--      something else (a Gyrocopters card once replayed the Varghulfs event that way).
-- A unit whose type isn't the one being shown is a leftover too, and is ignored.
local function panel_target(holder)
    local shown = shown_unit_key(holder)
    local function from(c)
        if not c then
            return nil
        end
        local char = tonumber(context_id(c, "CcoCampaignCharacter"))
        if char then
            return "c", char
        end
        local unit = tonumber(context_id(c, "CcoCampaignUnit"))
        if unit and (not shown or unit_record_key(unit) == shown) then
            return "u", unit
        end
        return nil
    end

    for _, name in ipairs({ "unit_information", "info_panel", "agent_details", "agent_panel" }) do
        local kind, id = from(find_uicomponent(holder, name))
        if kind then
            return kind, id
        end
    end
    if shown then
        return "r", shown
    end
    return from(holder)
end

local last_shown -- "kind:id" of the target the button was last set up for
local current -- { kind, id } of the panel target while the button is active

-- Fallback placement when the header button isn't found, measured in game at 2560x1440: the round
-- stats/description button's right edge is 21 px in from the panel's right edge and its centre 57 px
-- below the top of info_panel. Ours sits just left of it.
local BUTTON_SIZE = 28
local FROM_RIGHT = 21 + 26 + 6 -- vanilla button's inset + its width + gap
local CENTRE_Y = 57

-- The button must be a child of the layer that draws the panel's background (info_panel for units
-- and lords, agent_details for heroes on their own). As a child of unit_information it was drawn
-- behind that background and only showed when it sat outside the panel.
local function button_parent(holder)
    local info = find_uicomponent(holder, "unit_information", "info_parent", "info_panel")
    local agent = find_uicomponent(holder, "unit_information", "info_parent", "agent_details")
        or find_uicomponent(holder, "agent_details")
    if info and info:Visible() then
        return info
    end
    if agent and agent:Visible() then
        return agent
    end
    return info or agent or find_uicomponent(holder, "unit_information") or holder
end

local function get_or_create_button(holder)
    local parent = button_parent(holder)
    local button = find_uicomponent(parent, BUTTON_ID)
    if button then
        return button
    end
    button = UIComponent(parent:CreateComponent(BUTTON_ID, "ui/templates/round_small_button"))
    button:SetImagePath(ICON)
    pcall(function()
        button:SetCanResizeWidth(true)
        button:SetCanResizeHeight(true)
        button:Resize(BUTTON_SIZE, BUTTON_SIZE)
    end)
    log("created button under %s", parent:Id())
    pcall(function()
        button:PropagatePriority(parent:Priority() + 1)
    end)
    last_shown = nil
    return button
end

-- Keep the button just left of the panel's round header button (button_description_toggle, the
-- stats/description switch). The game re-lays the panel out for every unit (its height changes), and
-- docking points don't map the way you'd expect, so each poll moves the button next to that anchor
-- with an absolute MoveTo. Only while the panel is visible: a hidden panel's layout doesn't update,
-- and correcting against stale positions once sent a button to 20294,-14792.
local function place_button(button)
    local parent = UIComponent(button:Parent())
    if not parent:Visible(true) then
        return
    end
    local bw, bh = button:Dimensions()
    local tx, ty
    local anchor = find_uicomponent(parent, "button_description_toggle")
    if anchor and anchor:Visible(true) then
        local ax, ay = anchor:Position()
        local _, ah = anchor:Dimensions()
        tx, ty = ax - bw - 4, ay + math.floor((ah - bh) / 2)
    else
        local px, py = parent:Position()
        local pw = parent:Dimensions()
        tx, ty = px + pw - FROM_RIGHT - bw, py + CENTRE_Y - math.floor(bh / 2)
    end
    local bx, by = button:Position()
    if math.abs(tx - bx) > 1 or math.abs(ty - by) > 1 then
        button:MoveTo(tx, ty)
    end
end

local function refresh()
    -- No visibility check: the holder reports itself hidden even while the panel shows.
    -- The button is a child of the panel, so it shows and hides with it.
    local holder = panel_holder()
    if not holder then
        return
    end
    local button = get_or_create_button(holder)
    if not button then
        return
    end
    local placed, perr = pcall(place_button, button)
    if not placed then
        log("placing button failed: %s", tostring(perr))
    end
    local kind, id = panel_target(holder)
    -- Resolving can scan every faction's armies, so only do it when the target changes.
    local key = tostring(kind) .. ":" .. tostring(id)
    if key == last_shown then
        return
    end
    last_shown = key
    local faction = cm:get_local_faction(true)
    local info, reason
    if not kind then
        reason = "Select a unit, lord or hero."
    elseif not valid(faction) then
        reason = "No local faction."
    else
        info, reason = resolve(faction, kind, id)
    end
    log("panel shows %s -> %s", key, tostring(info and info.event or reason))
    if not kind and holder:Visible(true) then
        safe_dump("panel visible but not identified") -- few dumps, so keep them for real misses
    end

    local tt = "[[col:yellow]]Replay lore[[/col]]\nShow the Lore event for this unit again."
    if info then
        current = { kind = kind, id = id }
        button:SetVisible(true)
        button:SetState("active")
        button:SetTooltipText(tt, true)
    else
        current = nil
        button:SetVisible(true)
        button:SetState("inactive")
        button:SetTooltipText(tt .. "\n\n[[col:red]]" .. reason .. "[[/col]]", true)
    end
end

---------------------------------------------------------------------------
-- listeners
---------------------------------------------------------------------------

local function on_trigger(context)
    local kind, id = string.match(string.sub(context:trigger(), #TRIGGER_PREFIX + 1), "^([ucr]):(.+)$")
    if kind == "u" or kind == "c" then
        id = tonumber(id)
    end
    if not kind or not id then
        log("bad trigger %s", context:trigger())
        return
    end
    local faction
    local factions = cm:model():world():faction_list()
    for i = 0, factions:num_items() - 1 do
        local f = factions:item_at(i)
        if f:command_queue_index() == context:faction_cqi() then
            faction = f
            break
        end
    end
    if not faction then
        log("trigger from unknown faction %s", tostring(context:faction_cqi()))
        return
    end
    local info, reason = resolve(faction, kind, id)
    if not info then
        log("replay refused for %s %s: %s", kind, tostring(id), tostring(reason))
        return
    end
    log("replaying %s for %s (%s %s)", info.event, info.what, kind, tostring(id))
    cm:show_message_event_located(
        faction:name(),
        info.event .. "_title",
        info.event .. "_subtitle",
        info.event .. "_description",
        info.x,
        info.y,
        true,
        image_for(info.lib, info.culture)
    )
end

local function init()
    log("v%s loaded (Lore mod %s)", VERSION, lore_mod_loaded() and "found" or "NOT FOUND")

    cm:repeat_real_callback(function()
        local ok, err = pcall(refresh)
        if not ok then
            log("refresh failed: %s", tostring(err))
        end
    end, POLL_MS, "lore_replay_poll")

    core:add_listener("lore_replay_click", "ComponentLClickUp", function(context)
        return context.string == BUTTON_ID
    end, function()
        if not current then
            return
        end
        local faction = cm:get_local_faction(true)
        log("clicked: %s %s", current.kind, tostring(current.id))
        CampaignUI.TriggerCampaignScriptEvent(
            faction:command_queue_index(),
            TRIGGER_PREFIX .. current.kind .. ":" .. tostring(current.id)
        )
    end, true)

    core:add_listener("lore_replay_trigger", "UITrigger", function(context)
        return string.sub(context:trigger(), 1, #TRIGGER_PREFIX) == TRIGGER_PREFIX
    end, function(context)
        local ok, err = pcall(on_trigger, context)
        if not ok then
            log("replay failed: %s", tostring(err))
        end
    end, true)
end

cm:add_first_tick_callback(init)
