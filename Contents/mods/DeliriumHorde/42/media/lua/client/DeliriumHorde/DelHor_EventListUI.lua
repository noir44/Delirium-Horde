--***********************************************************
--**  Delirium Horde - event list / manage window          **
--***********************************************************

require "ISUI/ISPanelJoypad"

DelHor_EventListUI = ISCollapsableWindow:derive("DelHor_EventListUI")

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local UI_BORDER_SPACING = 10
local BUTTON_HGT = FONT_HGT_SMALL + 6
local SEARCH_WID = 260
local ROW_GAP = 4
local BUTTON_BOTTOM_GAP = 4

-- Only one of these is worth having open; a second copy would just show the
-- same list and fight over the selection.
DelHor_EventListUI.instance = nil

function DelHor_EventListUI.open(playerObj)
    if DelHor_EventListUI.instance then
        DelHor_EventListUI.instance:close()
    end

    local ui = DelHor_EventListUI:new(0, 0, playerObj)
    ui:initialise()
    ui:addToUIManager()
    DelHor_EventListUI.instance = ui
    return ui
end

function DelHor_EventListUI:createChildren()
    ISCollapsableWindow.createChildren(self)

    local x = UI_BORDER_SPACING + 1
    local y = self:titleBarHeight() + UI_BORDER_SPACING

    self.search = ISTextEntryBox:new("", x, y, SEARCH_WID, BUTTON_HGT)
    self.search:initialise()
    self.search:instantiate()
    self.search:setPlaceholderText(getText("IGUI_DelHor_Search"))
    self.search.onTextChangeFunction = DelHor_EventListUI.onSearchChange
    self.search.target = self
    self:addChild(self.search)

    self.countX = self.search:getRight() + UI_BORDER_SPACING
    self.countY = y + (BUTTON_HGT - FONT_HGT_SMALL) / 2

    -- Event centres on the map, top right of the search line. The window is
    -- admin-only (context menu), the button is hidden for anyone else anyway.
    local mapButtonWid = UI_BORDER_SPACING * 2 + math.max(
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_ShowMap")),
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_HideMap")))
    self.mapButton = ISButton:new(self:getWidth() - mapButtonWid - x, y, mapButtonWid, BUTTON_HGT,
            getText("IGUI_DelHor_ShowMap"), self, DelHor_EventListUI.onToggleMap)
    self.mapButton.anchorLeft = false
    self.mapButton.anchorRight = true
    self.mapButton:initialise()
    self.mapButton:instantiate()
    self.mapButton.borderColor = {r=1, g=1, b=1, a=0.1}
    self:addChild(self.mapButton)
    y = y + BUTTON_HGT + ROW_GAP

    -- The hint gets a line of its own: next to the counter it ran past the
    -- right edge of anything narrower than a full-HD window.
    self.hintX = x
    self.hintY = y
    y = y + FONT_HGT_SMALL + UI_BORDER_SPACING

    -- The bottom strip of the window is its resize handle; keep the buttons
    -- clear of it, or they sit under the frame and lose clicks to it.
    local buttonY = self:getHeight() - self:resizeWidgetHeight() - BUTTON_BOTTOM_GAP - BUTTON_HGT
    local listBottom = buttonY - UI_BORDER_SPACING

    self.list = ISScrollingListBox:new(x, y, self:getWidth() - x * 2, listBottom - y)
    self.list:initialise()
    -- Anchors are copied to the Java object in instantiate(); set after it
    -- they do nothing, and the list kept its width while the window shrank,
    -- taking the scroll bar out past the window's right edge.
    self.list.anchorTop = true
    self.list.anchorBottom = true
    self.list.anchorLeft = true
    self.list.anchorRight = true
    self.list:instantiate()
    self.list.itemheight = BUTTON_HGT
    self.list.selected = 0
    self.list.joypadParent = self
    self.list.font = UIFont.Small
    self.list.drawBorder = true
    self.list.ownerWindow = self
    self.list.doDrawItem = DelHor_EventListUI.drawListItem
    self.list.onMouseDown = DelHor_EventListUI.onListMouseDown
    self.list:setOnMouseDoubleClick(self, DelHor_EventListUI.onListDoubleClick)
    self:addChild(self.list)

    local buttonWid = UI_BORDER_SPACING * 2 + math.max(
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_Edit")),
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_Delete")),
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_SelectAll")),
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_Teleport")),
            getTextManager():MeasureStringX(UIFont.Small, getText("ContextMenu_DelHor_NewEvent")),
            getTextManager():MeasureStringX(UIFont.Small, getText("UI_Close")))

    y = buttonY

    self.newButton = self:addBottomButton(x, y, buttonWid,
            getText("ContextMenu_DelHor_NewEvent"), DelHor_EventListUI.onNew)
    self.editButton = self:addBottomButton(self.newButton:getRight() + UI_BORDER_SPACING, y, buttonWid,
            getText("IGUI_DelHor_Edit"), DelHor_EventListUI.onEdit)
    self.deleteButton = self:addBottomButton(self.editButton:getRight() + UI_BORDER_SPACING, y, buttonWid,
            getText("IGUI_DelHor_Delete"), DelHor_EventListUI.onDelete)
    self.deleteButton:enableCancelColor()
    self.selectAllButton = self:addBottomButton(self.deleteButton:getRight() + UI_BORDER_SPACING, y, buttonWid,
            getText("IGUI_DelHor_SelectAll"), DelHor_EventListUI.onSelectAll)
    self.teleportButton = self:addBottomButton(self.selectAllButton:getRight() + UI_BORDER_SPACING, y, buttonWid,
            getText("IGUI_DelHor_Teleport"), DelHor_EventListUI.onTeleport)

    self.closeButton2 = self:addBottomButton(self:getWidth() - buttonWid - x, y, buttonWid,
            getText("UI_Close"), DelHor_EventListUI.close, true)

    -- Never narrower than the button row or the search line, never shorter
    -- than a few rows of list.
    local countWid = getTextManager():MeasureStringX(UIFont.Small,
            getText("IGUI_DelHor_SelectedCount", 999, 999, 999))
    self.minimumWidth = math.max(
            self.teleportButton:getRight() + UI_BORDER_SPACING * 2 + buttonWid + x,
            self.countX + countWid + UI_BORDER_SPACING * 2 + mapButtonWid + x,
            self.hintX + getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_MultiSelectHint")) + x)
    self.minimumHeight = self.list:getY() + BUTTON_HGT * 5 +
            (self:getHeight() - listBottom)

    if self:getWidth() < self.minimumWidth then
        self:setWidth(self.minimumWidth)
    end

    self:refresh()
end

function DelHor_EventListUI:addBottomButton(x, y, width, title, onClick, anchorRight)
    local button = ISButton:new(x, y, width, BUTTON_HGT, title, self, onClick)
    button.anchorTop = false
    button.anchorBottom = true
    if anchorRight then
        button.anchorLeft = false
        button.anchorRight = true
    end
    button:initialise()
    button:instantiate()
    button.borderColor = {r=1, g=1, b=1, a=0.1}
    self:addChild(button)
    return button
end

-- Cheap stand-in for "has the list changed". Covers adds, deletes, renames and
-- the fields shown in a row, so an in-place change (SP mutates the same table)
-- is noticed as well as a replaced one.
function DelHor_EventListUI:listSignature()
    if not DelHorEvents.eventList then return "" end

    local parts = {}
    for i, event in ipairs(DelHorEvents.eventList) do
        parts[#parts + 1] = tostring(event.index) .. ":" .. tostring(event.name) .. ":" ..
                tostring(event.description) .. ":" .. tostring(event.zNumber) .. ":" ..
                tostring(event.loopCycles) .. ":" .. tostring(event.spent)
    end
    return table.concat(parts, ";")
end

function DelHor_EventListUI:getSearchText()
    if not self.search then return "" end
    local text = self.search:getInternalText() or ""
    text = string.gsub(text, "^%s*(.-)%s*$", "%1")
    return string.lower(text)
end

function DelHor_EventListUI:matchesSearch(event, query)
    if query == "" then return true end
    return string.find(string.lower(DelHorEvents.eventLabel(event)), query, 1, true) ~= nil
end

function DelHor_EventListUI:refresh(resetScroll)
    -- The server answers every change by replacing the whole list, and the
    -- client sees it empty for a moment before the new copy arrives. Remember
    -- the scroll position only while there is something to scroll, so that
    -- empty moment cannot throw the admin back to the top of 200 events.
    if self.list:size() > 0 then
        self.savedScroll = self.list:getYScroll()
    end
    if resetScroll then
        self.savedScroll = 0
    end

    self.list:clear()
    self.list.selected = 0
    self.signature = self:listSignature()

    if not DelHorEvents.eventList then return end

    -- Selection is by event.index, which survives the list being replaced.
    -- Drop what no longer exists, but not during the empty moment above.
    if #DelHorEvents.eventList > 0 then
        local alive = {}
        for i, event in ipairs(DelHorEvents.eventList) do
            alive[event.index] = true
        end
        for index, _ in pairs(self.selectedSet) do
            if not alive[index] then self.selectedSet[index] = nil end
        end
    end

    local query = self:getSearchText()

    for i, event in ipairs(DelHorEvents.eventList) do
        if self:matchesSearch(event, query) then
            local square = event.centralSquare or {}
            local text = DelHorEvents.eventLabel(event) ..
                    "   [" .. tostring(square.x) .. ", " .. tostring(square.y) .. ", " .. tostring(square.z) .. "]" ..
                    "   " .. getText("IGUI_DelHor_ZombiesNumber") .. ": " .. tostring(event.zNumber) ..
                    "   " .. getText("IGUI_DelHor_LoopCycles") .. ": " .. tostring(event.loopCycles)

            if event.spent then
                text = text .. "   (" .. getText("IGUI_DelHor_Spent") .. ")"
            end

            local description = event.description
            if description == "" then description = nil end

            local item = self.list:addItem(text, event, description)
            item.description = description
            item.textWid = getTextManager():MeasureStringX(UIFont.Small, text)
        end
    end

    local total = self.list:size() * self.list.itemheight
    self.list:setScrollHeight(total)
    self.list.smoothScrollTargetY = nil
    self.list.smoothScrollY = nil

    if self.list:size() > 0 then
        local scroll = self.savedScroll or 0
        local minScroll = -math.max(0, total - self.list:getHeight())
        if scroll < minScroll then scroll = minScroll end
        if scroll > 0 then scroll = 0 end
        self.list:setYScroll(scroll)
    end
end

function DelHor_EventListUI:onSearchChange()
    self:refresh(true)
end

-- Events that are both selected and visible under the current search. What
-- the admin cannot see is never edited or deleted.
function DelHor_EventListUI:getSelectedEvents()
    local events = {}
    if not self.list then return events end
    for i, item in ipairs(self.list.items) do
        if self.selectedSet[item.item.index] then
            table.insert(events, item.item)
        end
    end
    return events
end

function DelHor_EventListUI:rowOfIndex(index)
    for i, item in ipairs(self.list.items) do
        if item.item.index == index then return i end
    end
    return nil
end

-- Replaces the list's own handler: plain click picks one row, Ctrl+click
-- toggles a row, Shift+click selects the range from the last clicked row.
function DelHor_EventListUI.onListMouseDown(list, x, y)
    local self = list.ownerWindow
    if #list.items == 0 then return end

    local row = list:rowAt(x, y)
    if row > #list.items then row = #list.items end
    if row < 1 then return end

    getSoundManager():playUISound("UISelectListItem")
    list.selected = row

    local index = list.items[row].item.index
    local anchorRow = self.anchorIndex and self:rowOfIndex(self.anchorIndex)

    if isShiftKeyDown() and anchorRow then
        if not isCtrlKeyDown() then
            self.selectedSet = {}
        end
        local first = math.min(anchorRow, row)
        local last = math.max(anchorRow, row)
        for r = first, last do
            self.selectedSet[list.items[r].item.index] = true
        end
        return
    end

    if isCtrlKeyDown() then
        if self.selectedSet[index] then
            self.selectedSet[index] = nil
        else
            self.selectedSet[index] = true
        end
    else
        self.selectedSet = {}
        self.selectedSet[index] = true
    end
    self.anchorIndex = index
end

function DelHor_EventListUI.drawListItem(list, y, item, alt)
    local height = list.itemheight
    item.height = height

    if (y + list:getYScroll() + height < 0) or (y + list:getYScroll() >= list.height) then
        return y + height
    end

    local self = list.ownerWindow
    local event = item.item

    if self.selectedSet[event.index] then
        list:drawSelection(0, y, list:getWidth(), height - 1)
    elseif (list.mouseoverselected == item.index) and list:isMouseOver() and not list:isMouseOverScrollBar() then
        list:drawMouseOverHighlight(0, y, list:getWidth(), height - 1)
    end
    list:drawRectBorder(0, y, list:getWidth(), height, 0.5, list.borderColor.r, list.borderColor.g, list.borderColor.b)

    local textY = y + (height - FONT_HGT_SMALL) / 2
    local c = list.textColor
    if event.spent then
        list:drawText(item.text, 15, textY, 0.6, 0.6, 0.6, 1, UIFont.Small)
    else
        list:drawText(item.text, 15, textY, c.r, c.g, c.b, c.a, UIFont.Small)
    end

    if item.description then
        list:drawText("-  " .. item.description, 15 + item.textWid + 20, textY, 0.6, 0.6, 0.6, 1, UIFont.Small)
    end

    return y + height
end

function DelHor_EventListUI:onToggleMap()
    DelHorEvents.toggleMap()
end

-- To the centre of the one selected event; the server checks the role.
function DelHor_EventListUI:onTeleport()
    local events = self:getSelectedEvents()
    if #events ~= 1 then return end
    DelHorEvents.teleportToEvent(getSpecificPlayer(self.playerNum), events[1].index)
end

function DelHor_EventListUI:openEditor(event)
    local square = nil
    if event.centralSquare then
        square = getCell():getGridSquare(event.centralSquare.x, event.centralSquare.y, event.centralSquare.z)
    end

    local ui = DelHor_SpawnHordeUI:new(0, 0, self.chr, square, event)
    ui:initialise()
    ui:addToUIManager()
end

function DelHor_EventListUI:onListDoubleClick(event)
    if not event then return end
    self.selectedSet = {}
    self.selectedSet[event.index] = true
    self.anchorIndex = event.index
    self:openEditor(event)
end

function DelHor_EventListUI:onNew()
    local square = getCell():getGridSquare(math.floor(self.chr:getX()), math.floor(self.chr:getY()),
            math.floor(self.chr:getZ()))

    local ui = DelHor_SpawnHordeUI:new(0, 0, self.chr, square)
    ui:initialise()
    ui:addToUIManager()
end

function DelHor_EventListUI:onEdit()
    local events = self:getSelectedEvents()
    if #events == 0 then return end

    if #events == 1 then
        self:openEditor(events[1])
        return
    end

    local ui = DelHor_SpawnHordeUI:new(0, 0, self.chr, nil, nil, events)
    ui:initialise()
    ui:addToUIManager()
end

function DelHor_EventListUI:sendDelete(events)
    if #events == 1 then
        sendClientCommand(self.chr, DelHorEvents.MODULE, "DeleteEvent", { index = events[1].index })
    else
        local indexes = {}
        for i, event in ipairs(events) do
            indexes[i] = event.index
        end
        sendClientCommand(self.chr, DelHorEvents.MODULE, "DeleteEvents", { indexes = indexes })
    end

    for i, event in ipairs(events) do
        self.selectedSet[event.index] = nil
    end
end

-- ISModalDialog calls back as onclick(target, button, param1, param2).
function DelHor_EventListUI:onDeleteConfirmed(button, events)
    if button.internal ~= "YES" then return end
    self:sendDelete(events)
end

function DelHor_EventListUI:onDelete()
    local events = self:getSelectedEvents()
    if #events == 0 then return end

    if #events == 1 then
        self:sendDelete(events)
        return
    end

    -- A Shift+click too many should not cost a hundred events.
    local width = 300
    local height = 120
    local modal = ISModalDialog:new(
            getPlayerScreenLeft(self.playerNum) + (getPlayerScreenWidth(self.playerNum) - width) / 2,
            getPlayerScreenTop(self.playerNum) + (getPlayerScreenHeight(self.playerNum) - height) / 2,
            width, height, getText("IGUI_DelHor_DeleteConfirm", #events), true,
            self, DelHor_EventListUI.onDeleteConfirmed, self.playerNum, events)
    modal:initialise()
    modal:addToUIManager()
end

function DelHor_EventListUI:onSelectAll()
    local events = {}
    for i, item in ipairs(self.list.items) do
        table.insert(events, item.item)
    end

    -- Second press on a fully selected list clears it.
    local allSelected = #events > 0
    for i, event in ipairs(events) do
        if not self.selectedSet[event.index] then
            allSelected = false
            break
        end
    end

    for i, event in ipairs(events) do
        if allSelected then
            self.selectedSet[event.index] = nil
        else
            self.selectedSet[event.index] = true
        end
    end
end

function DelHor_EventListUI:prerender()
    ISCollapsableWindow.prerender(self)

    -- The server pushes the whole list back on every change, so rather than
    -- wiring this window into that path, notice the change here.
    if self.signature ~= self:listSignature() then
        self:refresh()
    end

    local selectedCount = #self:getSelectedEvents()
    self.selectedCount = selectedCount
    self.editButton:setEnable(selectedCount > 0)
    self.deleteButton:setEnable(selectedCount > 0)
    self.selectAllButton:setEnable(self.list:size() > 0)
    self.teleportButton:setEnable(selectedCount == 1)

    local admin = DelHorEvents.canManageEvents and DelHorEvents.canManageEvents()
    self.mapButton:setVisible(admin == true)
    self.teleportButton:setVisible(admin == true)
    self.mapButton:setTitle(getText(DelHorEvents.isMapEnabled() and "IGUI_DelHor_HideMap" or "IGUI_DelHor_ShowMap"))
end

function DelHor_EventListUI:render()
    ISCollapsableWindow.render(self)

    if self.isCollapsed then return end

    local total = DelHorEvents.eventList and #DelHorEvents.eventList or 0
    self:drawText(getText("IGUI_DelHor_SelectedCount", self.selectedCount or 0, self.list:size(), total),
            self.countX, self.countY, 0.7, 0.7, 0.7, 1, UIFont.Small)
    self:drawText(getText("IGUI_DelHor_MultiSelectHint"),
            self.hintX, self.hintY, 0.55, 0.55, 0.55, 1, UIFont.Small)

    if self.list and self.list:size() == 0 then
        local text = getText("IGUI_DelHor_NoEvents")
        if total > 0 then
            text = getText("IGUI_DelHor_NothingFound")
        end
        self:drawText(text, self.list.x + UI_BORDER_SPACING, self.list.y + UI_BORDER_SPACING,
                0.7, 0.7, 0.7, 1, UIFont.Small)
    end
end

function DelHor_EventListUI:close()
    if DelHor_EventListUI.instance == self then
        DelHor_EventListUI.instance = nil
    end

    self:setVisible(false)
    self:removeFromUIManager()
end

function DelHor_EventListUI:new(x, y, character)
    local width = 900
    local height = 480

    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = character:getPlayerNum()
    o.width = width
    o.height = height
    o.chr = character
    o.title = getText("IGUI_DelHor_ListTitle")
    o.moveWithMouse = true
    o.anchorLeft = true
    o.anchorRight = true
    o.anchorTop = true
    o.anchorBottom = true
    -- event.index -> true. Survives the list being refreshed or replaced.
    o.selectedSet = {}

    if x == 0 then
        o:setX(getPlayerScreenLeft(o.playerNum) + (getPlayerScreenWidth(o.playerNum) - width) / 2)
    end
    if y == 0 then
        o:setY(getPlayerScreenTop(o.playerNum) + (getPlayerScreenHeight(o.playerNum) - height) / 2)
    end

    return o
end
