local mod = get_mod('better_buff_management')
mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/ui/components/base_component')

-- Source Code requires
local BUFF_TEMPLATES = require('scripts/settings/buff/buff_templates')
local MASTER_ITEMS = require('scripts/backend/master_items')

local BuffData = mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/models/buff_data')

local SettingsComponent = mod:io_dofile(
    'better_buff_management/scripts/mods/better_buff_management/ui/components/settings_component')
local BuffBarsComponent = mod:io_dofile(
    'better_buff_management/scripts/mods/better_buff_management/ui/components/buff_bars_component')
local SearchComponent = mod:io_dofile(
    'better_buff_management/scripts/mods/better_buff_management/ui/components/search_component')

local MOD_NAME = mod:localize('mod_name')
local CLASS_NAME = 'ManagementWindow'

local ERROR_PREFIX = ('[%s][%s]'):format(MOD_NAME, CLASS_NAME)
local ERRORS = {
}

local BUFFS_DATA_SETTING_ID = 'buffs_data'
local BUFFS_CATALOG_SETTING_ID = 'buffs_catalog'

-- -------------------------------
-- ------- Local Functions -------
-- -------------------------------

local function _add_unique_name(candidate_names, value)
    if not value or value == '' then
        return
    end

    for _, existing_value in ipairs(candidate_names) do
        if existing_value == value then
            return
        end
    end

    table.insert(candidate_names, value)
end

local function _get_buff_name_candidates(buff_name)
    local candidate_names = {}

    _add_unique_name(candidate_names, buff_name)
    _add_unique_name(candidate_names, buff_name:gsub('_parent$', ''))
    _add_unique_name(candidate_names, buff_name:gsub('_child$', ''))
    _add_unique_name(candidate_names, buff_name:gsub('_proc$', ''))

    return candidate_names
end

local function _item_has_trait_name(item, candidate_names)
    if type(item) ~= 'table' then
        return false
    end

    for _, candidate_name in ipairs(candidate_names) do
        if item.trait == candidate_name or item.trait_name == candidate_name then
            return true
        end

        if type(item.traits) == 'table' then
            for _, trait in pairs(item.traits) do
                if trait == candidate_name then
                    return true
                end

                if type(trait) == 'table' then
                    if trait.name == candidate_name or trait.id == candidate_name or trait.trait == candidate_name or
                        trait.trait_name == candidate_name then
                        return true
                    end
                end
            end
        end
    end

    return false
end

local function _clone_buffs_data(source_buffs_data)
    local cloned_buffs_data = {}

    if table.is_nil_or_empty(source_buffs_data) then
        return cloned_buffs_data
    end

    for name, buff_data in pairs(source_buffs_data) do
        if type(buff_data) == 'table' and not string.is_nil_or_whitespace(buff_data.name or name) then
            cloned_buffs_data[name] = BuffData:new({
                name = buff_data.name or name,
                icon = buff_data.icon,
                is_hidden = buff_data.is_hidden,
                bar_name = buff_data.bar_name
            })
        end
    end

    return cloned_buffs_data
end

local function _create_catalog_entry(buff_data)
    if type(buff_data) ~= 'table' then
        return nil
    end

    if string.is_nil_or_whitespace(buff_data.name) then
        return nil
    end

    if string.is_nil_or_whitespace(buff_data.icon) then
        return nil
    end

    return {
        name = buff_data.name,
        icon = buff_data.icon
    }
end

local function _read_catalog(raw_catalog)
    local catalog = {}

    if table.is_nil_or_empty(raw_catalog) then
        return catalog
    end

    for key, data in pairs(raw_catalog) do
        if type(data) == 'table' then
            local name = data.name or key
            local template = BUFF_TEMPLATES[name]

            if template and not string.is_nil_or_whitespace(data.icon) then
                catalog[name] = BuffData:new({
                    name = name,
                    icon = data.icon
                })
            end
        end
    end

    return catalog
end

local function _overlay_saved_assignments(buffs_data, raw_buffs_data)
    if table.is_nil_or_empty(raw_buffs_data) then
        return
    end

    for key, data in pairs(raw_buffs_data) do
        if type(data) == 'table' and not string.is_nil_or_whitespace(data.name) then
            local template = BUFF_TEMPLATES[data.name]

            if template then
                if buffs_data[data.name] == nil then
                    buffs_data[data.name] = BuffData:new({
                        name = data.name,
                        icon = data.icon
                    })
                end

                buffs_data[data.name].is_hidden = data.is_hidden or false
                buffs_data[data.name].bar_name = data.bar_name
            end
        end
    end
end

local function get_icon(buff_template, cached_items)
    if buff_template.hide_icon_in_hud then
        return nil
    end

    if buff_template.hud_icon then
        return buff_template.hud_icon
    end

    local candidate_names = _get_buff_name_candidates(buff_template.name)

    for _, candidate_name in ipairs(candidate_names) do
        local parent = table.find_by_key(BUFF_TEMPLATES, 'child_buff_template', candidate_name)
        if parent and BUFF_TEMPLATES[parent] and BUFF_TEMPLATES[parent].hud_icon then
            return BUFF_TEMPLATES[parent].hud_icon
        end
    end

    if buff_template.child_buff_template then
        local child_template = table.find_by_key(BUFF_TEMPLATES, 'name', buff_template.child_buff_template)
        if child_template and child_template.hud_icon then
            return child_template.hud_icon
        end
    end

    if type(cached_items) ~= 'table' then
        cached_items = {}
    end

    for _, item in pairs(cached_items) do
        if _item_has_trait_name(item, candidate_names) then
            if item.icon and item.icon ~= '' then
                return item.icon
            end

            if item.hud_icon and item.hud_icon ~= '' then
                return item.hud_icon
            end
        end
    end

    return nil
end


-- -------------------------------
-- --------- Constructor ---------
-- -------------------------------
local ManagementWindow = class(CLASS_NAME, 'BaseComponent')
function ManagementWindow:init()
    ManagementWindow.super.init(self)

    self.is_open = false
    self._first_open = true
    self._buffs_data = nil
    self._buffs_data_cache_ready = false
    self._catalog_cache = nil
    self._catalog_cache_ready = false

    self._settings_component = nil
    self._buff_bars_component = nil
    self._search_component = nil
end

-- -------------------------------
-- ------ Private Functions ------
-- -------------------------------

function ManagementWindow:_reindex_catalog_data()
    local catalog = {}
    local cached_items = MASTER_ITEMS.get_cached()

    for buff_category, template in pairs(BUFF_TEMPLATES) do
        if not (buff_category == 'PREDICTED' or buff_category == 'NON_PREDICTED') then
            local icon = get_icon(template, cached_items)

            if not string.is_nil_or_whitespace(icon) then
                catalog[template.name] = BuffData:new({
                    name = template.name,
                    icon = icon
                })
            end
        end
    end

    self._catalog_cache = catalog
    self._catalog_cache_ready = true

    local save_catalog = {}
    for name, buff_data in pairs(catalog) do
        local catalog_entry = _create_catalog_entry(buff_data)
        if catalog_entry then
            save_catalog[name] = catalog_entry
        end
    end

    mod:set(BUFFS_CATALOG_SETTING_ID, save_catalog)

    return catalog
end

function ManagementWindow:_load_catalog_data()
    if self._catalog_cache_ready and self._catalog_cache ~= nil then
        return self._catalog_cache
    end

    local raw_catalog = mod:get(BUFFS_CATALOG_SETTING_ID)
    local catalog = _read_catalog(raw_catalog)

    if table.is_nil_or_empty(catalog) then
        catalog = self:_reindex_catalog_data()
    else
        self._catalog_cache = catalog
        self._catalog_cache_ready = true
    end

    return self._catalog_cache or {}
end

function ManagementWindow:_load_buffs_data()
    if self._buffs_data_cache_ready and self._buffs_data ~= nil then
        return
    end

    local buffs_data = _clone_buffs_data(self:_load_catalog_data())
    local raw_buffs_data = mod:get(BUFFS_DATA_SETTING_ID)

    _overlay_saved_assignments(buffs_data, raw_buffs_data)

    self._buffs_data = buffs_data
    self._buffs_data_cache_ready = true
end

function ManagementWindow:_save_buffs_data()
    local save_data = {}

    if table.is_nil_or_empty(self._buffs_data) then
        mod:set(BUFFS_DATA_SETTING_ID, save_data)
        return
    end

    for _, data in pairs(self._buffs_data) do
        if not string.is_nil_or_whitespace(data.bar_name) then
            save_data[data.name] = data:save_data()
        end
    end

    mod:set(BUFFS_DATA_SETTING_ID, save_data)
end

function ManagementWindow:_create_ui_components()
    local settings_widgets = mod:get_internal_data('options').widgets
    self._settings_component = SettingsComponent:new(settings_widgets)
    self._buff_bars_component = BuffBarsComponent:new(self._buffs_data)
    self._search_component = SearchComponent:new(self._buffs_data)
end

function ManagementWindow:_destroy_ui_components()
    self._settings_component = nil
    self._buff_bars_component = nil
    self._search_component = nil
end

-- -------------------------------
-- ------- Public Functions ------
-- -------------------------------

function ManagementWindow:open()
    local input_manager = Managers.input
    local name = self.__class_name

    if not input_manager:cursor_active() then
        input_manager:push_cursor(name)
    end

    self:_load_buffs_data()
    self:_create_ui_components()

    self.is_open = true
    Imgui.open_imgui()
end

function ManagementWindow:close()
    local input_manager = Managers.input
    local name = self.__class_name

    if input_manager:cursor_active() then
        input_manager:pop_cursor(name)
    end

    self:_save_buffs_data()
    self:_destroy_ui_components()

    self.is_open = false
    Imgui.close_imgui()
end

function ManagementWindow:invalidate_catalog_cache()
    self._catalog_cache = nil
    self._catalog_cache_ready = false
    self._buffs_data = nil
    self._buffs_data_cache_ready = false
end

function ManagementWindow:reindex_catalog()
    self:invalidate_catalog_cache()

    local buffs_data = self:_reindex_catalog_data()
    local raw_buffs_data = mod:get(BUFFS_DATA_SETTING_ID)

    buffs_data = _clone_buffs_data(buffs_data)
    _overlay_saved_assignments(buffs_data, raw_buffs_data)

    self._buffs_data = buffs_data
    self._buffs_data_cache_ready = true

    if self.is_open then
        self:_destroy_ui_components()
        self:_create_ui_components()
    end
end

function ManagementWindow:update()
    if self.is_open then
        if self._first_open then
            self._first_open = false
            Imgui.set_next_window_size(800, 500)
        end

        local _, closed = Imgui.begin_window(mod:localize('mod_name'))
        if closed then
            self:close()
        else
            self._settings_component:update()

            Imgui.separator()

            self._buff_bars_component:update()

            Imgui.separator()

            self._search_component:update()
        end
        Imgui.end_window()
    end
end

return ManagementWindow
