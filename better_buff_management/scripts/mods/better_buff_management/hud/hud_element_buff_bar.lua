require('scripts/ui/hud/elements/player_buffs/hud_element_player_buffs_polling')

local mod = get_mod('better_buff_management')
mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/utilities/table')
local BuffBarDefinitions = mod:io_dofile(
'better_buff_management/scripts/mods/better_buff_management/hud/hud_element_buff_bar_definitions')

-- Cache vanilla definitions for the temporary swap trick
local VanillaDefinitions = require(
    'scripts/ui/hud/elements/player_buffs/hud_element_player_buffs_definitions'
)


local function _resolve_recent_buff_name(buff_instance)
    if buff_instance == nil then
        return nil
    end

    local buff_template = nil
    if type(buff_instance.template) == 'function' then
        buff_template = buff_instance:template()
    end

    local template_name = buff_template and buff_template.name or nil

    if type(template_name) ~= 'string' or template_name == '' then
        template_name = buff_instance._template_name
    end

    if (type(template_name) ~= 'string' or template_name == '') and type(buff_instance.template_name) == 'function' then
        template_name = buff_instance:template_name()
    end

    if type(template_name) ~= 'string' or template_name == '' then
        return nil
    end

    return template_name
end

local function _filter_matches_buff(filter, buff_instance)
    if filter == nil or buff_instance == nil then
        return false
    end

    local template_name = _resolve_recent_buff_name(buff_instance)
    if type(template_name) == 'string' and filter[template_name] then
        return true
    end

    local raw_template_name = buff_instance._template_name
    if type(raw_template_name) == 'string' and filter[raw_template_name] then
        return true
    end

    if type(buff_instance.template_name) == 'function' then
        local fn_template_name = buff_instance:template_name()
        if type(fn_template_name) == 'string' and filter[fn_template_name] then
            return true
        end
    end

    return false
end

local function _record_buff_instance(buff_instance)
    if buff_instance == nil or buff_instance._bbm_recent_recorded then
        return
    end

    local template_name = _resolve_recent_buff_name(buff_instance)
    if template_name then
        mod:record_recent_buff(template_name)
        buff_instance._bbm_recent_recorded = true
    end
end

local function _clear_array(tbl)
    if table.clear then
        table.clear(tbl)
        return
    end

    for i = #tbl, 1, -1 do
        tbl[i] = nil
    end
end

-- -------------------------------
-- --------- Constructor ---------
-- -------------------------------
local HudElementBuffBar = class('HudElementBuffBar', 'HudElementPlayerBuffs')
function HudElementBuffBar:init(parent, draw_layer, start_scale, filter)
    -- The parent class re-requires vanilla definitions internally.
    -- Temporarily swap the vanilla scenegraph so the engine builds
    -- the live scenegraph from our values.
    local orig_scenegraph = VanillaDefinitions.scenegraph_definition
    local orig_widget_defs = VanillaDefinitions.widget_definitions
    local orig_buff_def = VanillaDefinitions.buff_widget_definition

    VanillaDefinitions.scenegraph_definition = BuffBarDefinitions.scenegraph_definition
    VanillaDefinitions.widget_definitions = BuffBarDefinitions.widget_definitions
    VanillaDefinitions.buff_widget_definition = BuffBarDefinitions.buff_widget_definition

    HudElementBuffBar.super.init(self, parent, draw_layer, start_scale, BuffBarDefinitions)

    -- Restore vanilla definitions immediately
    VanillaDefinitions.scenegraph_definition = orig_scenegraph
    VanillaDefinitions.widget_definitions = orig_widget_defs
    VanillaDefinitions.buff_widget_definition = orig_buff_def

    self._definitions = BuffBarDefinitions
    self._filter = filter
    self._filtered_buffs_cache = {}
end

-- -------------------------------
-- ------- Event Functions -------
-- -------------------------------

function HudElementBuffBar:event_player_buff_added(player, buff_instance)
    _record_buff_instance(buff_instance)

    if _filter_matches_buff(self._filter, buff_instance) then
        HudElementBuffBar.super.event_player_buff_added(self, player, buff_instance)
    end
end

function HudElementBuffBar:event_player_buff_stack_added(player, buff_instance)
    _record_buff_instance(buff_instance)

    if _filter_matches_buff(self._filter, buff_instance) then
        HudElementBuffBar.super.event_player_buff_stack_added(self, player, buff_instance)
    end
end

-- -------------------------------
-- ------ Private Functions ------
-- -------------------------------

function HudElementBuffBar:_sync_current_active_buffs(buffs)
    if not buffs then
        return
    end

    local filter = self._filter
    local filtered_buffs = self._filtered_buffs_cache
    _clear_array(filtered_buffs)

    local count = 0
    for i = 1, #buffs do
        local buff = buffs[i]
        _record_buff_instance(buff)

        if filter and _filter_matches_buff(filter, buff) then
            count = count + 1
            filtered_buffs[count] = buff
        end
    end

    if not filter or count == 0 then
        return
    end

    HudElementBuffBar.super._sync_current_active_buffs(self, filtered_buffs)
end

-- -------------------------------
-- ------- Public Functions ------
-- -------------------------------

function HudElementBuffBar:draw(dt, t, ui_renderer, render_settings, input_service)
    if self._is_hidden then
        return
    end

    if mod:is_in_hub() then
        return
    end

    HudElementBuffBar.super.draw(self, dt, t, ui_renderer, render_settings, input_service)
end

return HudElementBuffBar
