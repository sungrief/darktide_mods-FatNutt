local mod = get_mod('better_buff_management')
mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/utilities/table')
mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/utilities/imgui')
mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/ui/components/base_buff_component')
local UiSettings = mod:io_dofile('better_buff_management/scripts/mods/better_buff_management/ui/settings')

local MOD_NAME = mod:localize('mod_name')
local CLASS_NAME = 'BuffBarsComponent'

local ERROR_PREFIX = ('[%s][%s]'):format(MOD_NAME, CLASS_NAME)
local ERRORS = {
}

local BARS_SETTING_ID = 'bars'
local CREATE_BUFF_BAR_BUTTON_LOC_ID = 'create_buff_bar_button'
local SELECT_BUFF_BAR_LABEL_LOC_ID = 'select_buff_bar_label'
local CLEAR_BUFF_BAR_BUTTON_LOC_ID = 'clear_buff_bar_button'
local DELETE_BUFF_BAR_BUTTON_LOC_ID = 'delete_buff_bar_button'
local REMOVE_BUFF_FROM_BUFF_BAR_LOC_ID = 'remove_buff_from_buff_bar'

local function _clear_table(tbl)
    if table.clear then
        table.clear(tbl)
        return
    end

    for key in pairs(tbl) do
        tbl[key] = nil
    end
end

-- -------------------------------
-- ------- Local Functions -------
-- -------------------------------

local function _update_buffs(window_id, buffs)
    local same_line_flag = false
    for i = 1, #buffs do
        local buff = buffs[i]
        if buff then
            if same_line_flag then
                Imgui.same_line()
            end

            buff._bbm_ui_id = buff._bbm_ui_id or string.to_pascal_case(buff.name or 'unknown', '_')
            local buff_window_id = ('%s_%s'):format(window_id, buff._bbm_ui_id)
            Imgui.begin_child_window(buff_window_id, UiSettings.BUFF_WINDOW_SIZE[1], UiSettings.BUFF_WINDOW_SIZE[2], false)

            if buff.icon and buff.icon ~= '' then
                Imgui.image_button(buff.icon, UiSettings.BUFF_IMAGE_SIZE[1], UiSettings.BUFF_IMAGE_SIZE[2], 255, 255, 255, 1)
            else
                Imgui.text(buff.name or '???')
            end

            local remove = Imgui.button(mod:localize(REMOVE_BUFF_FROM_BUFF_BAR_LOC_ID))

            Imgui.end_child_window()

            if Imgui.is_item_hovered() then
                Imgui.begin_tool_tip()
                Imgui.text(buff.name)
                Imgui.end_tool_tip()
            end

            if remove then
                buff.bar_name = ''
                mod:bump_buffs_data_revision()
            end

            same_line_flag = true
        end
    end
end

-- -------------------------------
-- --------- Constructor ---------
-- -------------------------------
local BuffBarsComponent = class(CLASS_NAME, 'BaseBuffComponent')
function BuffBarsComponent:init(buffs_data)
    BuffBarsComponent.super.init(self, buffs_data)

    self._bars = mod:get(BARS_SETTING_ID)
    self._new_bar_name = ''
    self._selected_bar_index = nil
    self._cached_bar_data = {}
    self._data_is_dirty = true
    self._last_buffs_data_revision = mod:get_buffs_data_revision()
end

-- -------------------------------
-- ------ Private Functions ------
-- -------------------------------

function BuffBarsComponent:_mark_dirty()
    self._data_is_dirty = true
end

function BuffBarsComponent:_sync_dirty_state()
    local revision = mod:get_buffs_data_revision()
    if revision ~= self._last_buffs_data_revision then
        self._last_buffs_data_revision = revision
        self._data_is_dirty = true
    end
end

function BuffBarsComponent:_rebuild_cache()
    _clear_table(self._cached_bar_data)

    if self._bars == nil or #self._bars == 0 or table.is_nil_or_empty(self._buffs_data) then
        self._data_is_dirty = false
        return
    end

    for _, bar in ipairs(self._bars) do
        local bar_data = {}
        local count = 0

        for _, data in pairs(self._buffs_data) do
            if data.bar_name == bar then
                count = count + 1
                bar_data[count] = data
            end
        end

        if count > 0 then
            table.sort(bar_data, function(data_a, data_b)
                return (data_a.name or '') < (data_b.name or '')
            end)
        end

        self._cached_bar_data[bar] = bar_data
    end

    self._data_is_dirty = false
end

function BuffBarsComponent:_update_create_bar()
    local create_bar = Imgui.button(mod:localize(CREATE_BUFF_BAR_BUTTON_LOC_ID))
    Imgui.same_line()
    self._new_bar_name = Imgui.ided_input_text(self.__class_name .. '_BAR_NAME_INPUT', self._new_bar_name)

    if not string.is_nil_or_whitespace(self._new_bar_name) and create_bar then
        local bar_added = false

        if self._bars == nil or #self._bars == 0 then
            self._bars = { self._new_bar_name }
            bar_added = true
        elseif not table.contains(self._bars, self._new_bar_name) then
            table.insert(self._bars, self._new_bar_name)
            bar_added = true
        end

        if bar_added then
            mod:set(BARS_SETTING_ID, self._bars)
            self:_mark_dirty()
        end

        self._new_bar_name = ''
    end
end

function BuffBarsComponent:_update_clear_or_delete_bar()
    self._selected_bar_index = Imgui.combo(self.__class_name .. '_SELECT_BAR_INPUT',
        mod:localize(SELECT_BUFF_BAR_LABEL_LOC_ID), self._bars, self._selected_bar_index)
    Imgui.same_line()
    Imgui.push_id(self.__class_name .. '_' .. CLEAR_BUFF_BAR_BUTTON_LOC_ID:upper())
    local clear_bar = Imgui.button(mod:localize(CLEAR_BUFF_BAR_BUTTON_LOC_ID))
    Imgui.pop_id()

    Imgui.same_line()
    local delete_bar = Imgui.button(mod:localize(DELETE_BUFF_BAR_BUTTON_LOC_ID))

    if self._selected_bar_index then
        local assignments_changed = false

        if not table.is_nil_or_empty(self._buffs_data) and (clear_bar or delete_bar) then
            local selected_bar = self._bars[self._selected_bar_index]
            for _, data in pairs(self._buffs_data) do
                if data.bar_name == selected_bar then
                    data.bar_name = ''
                    assignments_changed = true
                end
            end

            if clear_bar then
                self._selected_bar_index = nil
            end
        end

        if assignments_changed then
            mod:bump_buffs_data_revision()
        end

        if delete_bar then
            table.remove(self._bars, self._selected_bar_index)
            mod:set(BARS_SETTING_ID, self._bars)
            self._selected_bar_index = nil
            self:_mark_dirty()
        elseif assignments_changed then
            self:_mark_dirty()
        end
    end
end

function BuffBarsComponent:_update_bar_windows()
    if self._bars == nil or #self._bars == 0 then
        return
    end

    self:_sync_dirty_state()
    if self._data_is_dirty then
        self:_rebuild_cache()
    end

    for _, bar in ipairs(self._bars) do
        local bar_ui_id = string.to_pascal_case(bar, ' ')
        Imgui.push_id(('%s_%s'):format(self.__class_name, bar_ui_id))
        if Imgui.collapsing_header(bar) then
            local sorted_data = self._cached_bar_data[bar]
            local window_id = ('%s_%s'):format(self.__class_name, bar_ui_id:upper())
            Imgui.begin_child_window(window_id, UiSettings.BAR_WINDOW_SIZE[1], UiSettings.BAR_WINDOW_SIZE[2], true,
                'always_auto_resize', 'horizontal_scrollbar')

            if sorted_data and #sorted_data > 0 then
                _update_buffs(window_id, sorted_data)
            end

            Imgui.end_child_window()
        end
        Imgui.pop_id()
    end
end

-- -------------------------------
-- ------- Public Functions ------
-- -------------------------------

function BuffBarsComponent:update()
    self:_update_create_bar()
    self:_update_clear_or_delete_bar()
    self:_update_bar_windows()
end

return BuffBarsComponent
