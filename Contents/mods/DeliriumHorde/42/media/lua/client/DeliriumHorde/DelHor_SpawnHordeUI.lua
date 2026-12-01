--**************************************************************************************
--**  Delirium Horde - event setup window                                             **
--**  Based on "Horde Event" by BitBraven (Build 41), which in turn derives a         **
--**  considerable portion of its code from TIS base game code, by Robert Johnson     **
--**************************************************************************************

require "ISUI/ISPanelJoypad"

DelHor_SpawnHordeUI = ISCollapsableWindow:derive("DelHor_SpawnHordeUI")

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local UI_BORDER_SPACING = 10
local BUTTON_HGT = FONT_HGT_SMALL + 6
local ROW_GAP = 4
local ENTRY_WID = 90
local NAME_WID = 220
local DESCRIPTION_WID = 360
local COMBO_WID = 240
local SLIDER_WID = 200
local VALUE_WID = 40
-- ISTickBox spaces its rows by itemHgt plus its own internal constant of 10.
local TICK_ROW_GAP = 10
-- Column of "change this field" ticks in front of every row in bulk mode.
local APPLY_WID = FONT_HGT_SMALL + 10

function DelHor_SpawnHordeUI:isEditing()
    return self.editIndex ~= nil
end

function DelHor_SpawnHordeUI:isBulk()
    return self.bulkEvents ~= nil
end

function DelHor_SpawnHordeUI:getPickedSquareText()
    return getText("IGUI_DelHor_PickedSquare") .. ": " ..
            tostring(self.selectX) .. ", " .. tostring(self.selectY) .. ", " .. tostring(self.selectZ)
end

function DelHor_SpawnHordeUI:addTextField(labelText, defaultValue, x, y, labelWidth, entryWidth, onlyNumbers)
    local label = ISLabel:new(x, y, BUTTON_HGT, labelText .. ": ", 1, 1, 1, 1, UIFont.Small, true)
    self:addChild(label)

    local entry = ISTextEntryBox:new(defaultValue, x + labelWidth + UI_BORDER_SPACING, y, entryWidth, BUTTON_HGT)
    entry:initialise()
    entry:instantiate()
    if onlyNumbers then
        entry:setOnlyNumbers(true)
    end
    self:addChild(entry)

    return label, entry
end

-- Bulk mode only: a tick in front of a row that says "write this field into
-- every selected event". Rows left unticked are not sent to the server at all.
function DelHor_SpawnHordeUI:addApplyTick(key, y, readValue)
    if not self:isBulk() then return end

    local tick = ISTickBox:new(UI_BORDER_SPACING + 1, y, APPLY_WID, BUTTON_HGT, "", nil, nil)
    tick:initialise()
    -- addChild before addOption, see the note on boolOptions below.
    self:addChild(tick)
    tick:addOption("")
    -- addOption() sized it to exactly one row; ISTickBox hit-tests rows from
    -- its top edge, so centre the widget on the row rather than stretching it.
    tick:setY(y + math.floor((BUTTON_HGT - tick:getHeight()) / 2))

    self.applyTicks[key] = { tick = tick, read = readValue }
end

function DelHor_SpawnHordeUI:isApplied(key)
    local entry = self.applyTicks and self.applyTicks[key]
    return entry ~= nil and entry.tick.selected[1] == true
end

function DelHor_SpawnHordeUI:anyApplied()
    if not self.applyTicks then return false end
    for key, entry in pairs(self.applyTicks) do
        if entry.tick.selected[1] == true then return true end
    end
    return false
end

-- Changing a field ticks its row by itself. The admin can untick it again,
-- and it stays unticked until the value changes once more.
function DelHor_SpawnHordeUI:updateApplyTicks()
    if not self.applyTicks then return end
    for key, entry in pairs(self.applyTicks) do
        local value = entry.read()
        if entry.last == nil then
            entry.last = value
        elseif value ~= entry.last then
            entry.last = value
            entry.tick.selected[1] = true
        end
    end
end

function DelHor_SpawnHordeUI:flagsSignature()
    local parts = {}
    for i = 1, 6 do
        parts[i] = self.boolOptions.selected[i] == true and "1" or "0"
    end
    return table.concat(parts)
end

function DelHor_SpawnHordeUI:createChildren()
    ISCollapsableWindow.createChildren(self)

    local bulk = self:isBulk()
    local event = self.editEvent
    local x = UI_BORDER_SPACING + 1
    if bulk then
        x = x + APPLY_WID
        self.applyTicks = {}
    end
    local y = self:titleBarHeight() + UI_BORDER_SPACING
    local farX = x

    -- Laid out off titleBarHeight() and the measured font height, because B42
    -- sizes both from the player's UI scale. Rows sit ROW_GAP apart; only the
    -- gaps between groups use the wider UI_BORDER_SPACING.
    local labelColW = 0
    local labelTexts = {
        getText("IGUI_DelHor_Name"),
        getText("IGUI_DelHor_Description"),
        getText("IGUI_DelHor_ZombiesNumber"),
        getText("IGUI_DelHor_Radius"),
        getText("IGUI_DelHor_TriggerDistance"),
        getText("IGUI_DelHor_SpawnDelay"),
        getText("IGUI_DelHor_LoopCycles"),
        getText("IGUI_DelHor_LoopCooldown"),
        getText("IGUI_DelHor_ZombiesOutfit"),
        getText("IGUI_XP_Health"),
    }
    for i, text in ipairs(labelTexts) do
        labelColW = math.max(labelColW, getTextManager():MeasureStringX(UIFont.Small, text .. ": "))
    end

    if bulk then
        -- Many events have many squares and names; neither is edited in bulk.
        self.bulkHint = ISLabel:new(UI_BORDER_SPACING + 1, y, BUTTON_HGT,
                getText("IGUI_DelHor_BulkHint"), 0.8, 0.8, 0.8, 1, UIFont.Small, true)
        self:addChild(self.bulkHint)
        farX = math.max(farX, self.bulkHint:getRight())
        y = y + BUTTON_HGT + UI_BORDER_SPACING
    else
        -- Row: pick square button, then the current coordinates next to it. The
        -- button goes first so the label can grow without pushing anything around.
        local pickWid = UI_BORDER_SPACING * 2 +
                getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_PickNewSquare"))

        self.pickNewSq = ISButton:new(x, y, pickWid, BUTTON_HGT, getText("IGUI_DelHor_PickNewSquare"),
                self, DelHor_SpawnHordeUI.onSelectNewSquare)
        self.pickNewSq:initialise()
        self.pickNewSq:instantiate()
        self.pickNewSq.borderColor = {r=1, g=1, b=1, a=0.1}
        self:addChild(self.pickNewSq)

        self.pickedSquareLabel = ISLabel:new(self.pickNewSq:getRight() + UI_BORDER_SPACING, y, BUTTON_HGT,
                self:getPickedSquareText(), 1, 1, 1, 1, UIFont.Small, true)
        self:addChild(self.pickedSquareLabel)
        farX = math.max(farX, self.pickedSquareLabel:getRight())
        y = y + BUTTON_HGT + UI_BORDER_SPACING

        self.nameLbl, self.name = self:addTextField(getText("IGUI_DelHor_Name"),
                event and event.name or "", x, y, labelColW, NAME_WID, false)
        farX = math.max(farX, self.name:getRight())
        y = y + BUTTON_HGT + ROW_GAP
    end

    self.descriptionLbl, self.description = self:addTextField(getText("IGUI_DelHor_Description"),
            event and event.description or "", x, y, labelColW, DESCRIPTION_WID, false)
    self:addApplyTick("description", y, function() return self.description:getInternalText() end)
    farX = math.max(farX, self.description:getRight())
    y = y + BUTTON_HGT + UI_BORDER_SPACING

    self.zombiesNbrLabel, self.zombiesNbr = self:addTextField(getText("IGUI_DelHor_ZombiesNumber"),
            tostring(event and event.zNumber or 1), x, y, labelColW, ENTRY_WID, true)
    self:addApplyTick("zNumber", y, function() return self.zombiesNbr:getInternalText() end)
    farX = math.max(farX, self.zombiesNbr:getRight())
    y = y + BUTTON_HGT + ROW_GAP

    -- The field is a size in squares; the stored radius is that size minus one.
    self.radiusLbl, self.radius = self:addTextField(getText("IGUI_DelHor_Radius"),
            tostring(event and ((event.radius or 0) + 1) or 1), x, y, labelColW, ENTRY_WID, true)
    self:addApplyTick("radius", y, function() return self.radius:getInternalText() end)
    y = y + BUTTON_HGT + ROW_GAP

    self.triggerDistanceLabel, self.triggerDistance = self:addTextField(getText("IGUI_DelHor_TriggerDistance"),
            tostring(event and event.triggerDistance or 20), x, y, labelColW, ENTRY_WID, true)
    self:addApplyTick("triggerDistance", y, function() return self.triggerDistance:getInternalText() end)
    y = y + BUTTON_HGT + ROW_GAP

    self.spawnDelayLabel, self.spawnDelay = self:addTextField(getText("IGUI_DelHor_SpawnDelay"),
            tostring(event and event.delay or 0), x, y, labelColW, ENTRY_WID, true)
    self:addApplyTick("delay", y, function() return self.spawnDelay:getInternalText() end)
    y = y + BUTTON_HGT + ROW_GAP

    -- In bulk the usual job is "give all of these N more repeats", so the
    -- field starts at 0 in add mode instead of copying one event's count.
    local loopDefault = event and event.loopCycles or 0
    if bulk then loopDefault = 0 end
    self.loopForLabel, self.loopCycles = self:addTextField(getText("IGUI_DelHor_LoopCycles"),
            tostring(loopDefault), x, y, labelColW, ENTRY_WID, true)
    farX = math.max(farX, self.loopCycles:getRight())

    if bulk then
        local modeWid = UI_BORDER_SPACING * 3 + BUTTON_HGT + math.max(
                getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_LoopAdd")),
                getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_LoopSet")))
        self.loopMode = ISComboBox:new(self.loopCycles:getRight() + UI_BORDER_SPACING, y, modeWid, BUTTON_HGT)
        self.loopMode:initialise()
        self:addChild(self.loopMode)
        self.loopMode:addOptionWithData(getText("IGUI_DelHor_LoopAdd"), "add")
        self.loopMode:addOptionWithData(getText("IGUI_DelHor_LoopSet"), "set")
        self.loopMode.selected = 1
        farX = math.max(farX, self.loopMode:getRight())
    end
    self:addApplyTick("loopCycles", y, function()
        return self.loopCycles:getInternalText() .. "|" .. tostring(self.loopMode and self.loopMode.selected)
    end)
    y = y + BUTTON_HGT + ROW_GAP

    self.loopDelayLabel, self.loopCooldown = self:addTextField(getText("IGUI_DelHor_LoopCooldown"),
            tostring(event and event.loopCooldown or 0), x, y, labelColW, ENTRY_WID, true)
    self:addApplyTick("loopCooldown", y, function() return self.loopCooldown:getInternalText() end)
    y = y + BUTTON_HGT + UI_BORDER_SPACING

    self.outfitLbl = ISLabel:new(x, y, BUTTON_HGT, getText("IGUI_DelHor_ZombiesOutfit") .. ": ",
            1, 1, 1, 1, UIFont.Small, true)
    self:addChild(self.outfitLbl)

    self.outfit = ISComboBox:new(x + labelColW + UI_BORDER_SPACING, y, COMBO_WID, BUTTON_HGT)
    self.outfit:initialise()
    self:addChild(self.outfit)
    self.outfit:setEditable(true)

    self.maleOutfits = getAllOutfits(false)
    self.femaleOutfits = getAllOutfits(true)
    self.outfit:addOptionWithData(getText("IGUI_None"), nil)

    for i = 0, self.maleOutfits:size() - 1 do
        local text = ""
        if not self.femaleOutfits:contains(self.maleOutfits:get(i)) then
            text = " - " .. getText("IGUI_SpawnHorde_MaleOnly")
        end
        self.outfit:addOptionWithData(self.maleOutfits:get(i) .. text, self.maleOutfits:get(i))
    end

    for i = 0, self.femaleOutfits:size() - 1 do
        if not self.maleOutfits:contains(self.femaleOutfits:get(i)) then
            self.outfit:addOptionWithData(self.femaleOutfits:get(i) .. " - " .. getText("IGUI_SpawnHorde_FemaleOnly"),
                    self.femaleOutfits:get(i))
        end
    end

    if event and event.zOutfit then
        self:selectOutfit(event.zOutfit)
    end
    self:addApplyTick("outfit", y, function() return tostring(self.outfit.selected) end)

    farX = math.max(farX, self.outfit:getRight())
    y = y + BUTTON_HGT + ROW_GAP

    self.healthSliderTitle = ISDebugUtils.addLabelNoReturnOffset(self, "Health", x, y,
            getText("IGUI_XP_Health") .. ": ", UIFont.Small, true)
    self.healthSliderLabel = ISDebugUtils.addLabelNoReturnOffset(self, "Health",
            x + labelColW + UI_BORDER_SPACING, y, "1.0", UIFont.Small, true)
    self.healthSlider = ISDebugUtils.addSliderNoReturnOffset(self, "health",
            x + labelColW + UI_BORDER_SPACING + VALUE_WID, y, SLIDER_WID, BUTTON_HGT,
            DelHor_SpawnHordeUI.onSliderChange)
    self.healthSlider.pretext = getText("IGUI_XP_Health") .. ": "
    self.healthSlider.valueLabel = self.healthSliderLabel
    self.healthSlider:setValues(0, 2, 0.1, 0.1, true)
    self.healthSlider.currentValue = event and event.zHealth or 1.0
    self.healthSliderLabel:setName(ISDebugUtils.printval(self.healthSlider.currentValue, 3))
    self:addApplyTick("zHealth", y, function() return tostring(self.healthSlider:getCurrentValue()) end)

    farX = math.max(farX, self.healthSlider:getRight())
    y = y + BUTTON_HGT + UI_BORDER_SPACING

    if bulk then
        -- The flags depend on each other (a crawler is also knocked down, ...),
        -- so they are written as one group or not at all.
        self.flagsLbl = ISLabel:new(x, y, BUTTON_HGT, getText("IGUI_DelHor_ZombieFlags") .. ":",
                1, 1, 1, 1, UIFont.Small, true)
        self:addChild(self.flagsLbl)
        self:addApplyTick("flags", y, function() return self:flagsSignature() end)
        y = y + BUTTON_HGT + ROW_GAP
    end

    local tickTop = y
    self.boolOptions = ISTickBox:new(x, tickTop, 200, FONT_HGT_SMALL, "", self, DelHor_SpawnHordeUI.onBoolOptionsChange)
    self.boolOptions:initialise()
    -- Must addChild *before* addOption() or ISUIElement:getKeepOnScreen()
    -- will restrict the y-position to the screen height.
    self:addChild(self.boolOptions)
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_KnockedDown"))
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_Crawler"))
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_FakeDead"))
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_FallOnFront"))
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_Invulnerable"))
    self.boolOptions:addOption(getText("IGUI_SpawnHorde_Sitting"))

    if event then
        self.boolOptions.selected[1] = event.isKnockedDown == true
        self.boolOptions.selected[2] = event.isCrawler == true
        self.boolOptions.selected[3] = event.isFakeDead == true
        self.boolOptions.selected[4] = event.isFallOnFront == true
        self.boolOptions.selected[5] = event.isInvulnerable == true
        self.boolOptions.selected[6] = event.isSitting == true
    end

    farX = math.max(farX, self.boolOptions:getRight())
    -- ISTickBox:render() lays its rows out as
    --     rowsTop = (self.height - totalHgt) / 2
    -- so the rows drift down whenever the widget is taller than they need and
    -- spill out of both ends when it is shorter. Either way getBottom() is not
    -- where the last row lands, which is how the buttons ended up on top of it.
    -- Compute the lowest pixel a row can reach and clear it.
    local totalHgt = #self.boolOptions.options * (self.boolOptions.itemHgt + TICK_ROW_GAP) - TICK_ROW_GAP
    self.boolOptions:setHeight(totalHgt)

    local rowsBottom = math.max(totalHgt, (self.boolOptions:getHeight() + totalHgt) / 2)
    y = tickTop + rowsBottom + UI_BORDER_SPACING * 2

    local confirmText = getText("IGUI_DelHor_Spawn")
    if self:isEditing() or bulk then
        confirmText = getText("IGUI_DelHor_Save")
    end

    local buttonWid = UI_BORDER_SPACING * 2 + math.max(
            getTextManager():MeasureStringX(UIFont.Small, confirmText),
            getTextManager():MeasureStringX(UIFont.Small, getText("IGUI_DelHor_Delete")),
            getTextManager():MeasureStringX(UIFont.Small, getText("UI_Close")))

    local width = math.max(farX + UI_BORDER_SPACING + 1, buttonWid * 3 + UI_BORDER_SPACING * 4)
    self:setWidth(width)
    self:setHeight(y + BUTTON_HGT + UI_BORDER_SPACING + 1)

    self.add = ISButton:new(x, y, buttonWid, BUTTON_HGT, confirmText, self, DelHor_SpawnHordeUI.onConfirm)
    self.add.anchorTop = false
    self.add.anchorBottom = true
    self.add:initialise()
    self.add:instantiate()
    self.add.borderColor = {r=1, g=1, b=1, a=0.1}
    self:addChild(self.add)

    -- Delete sits next to Save, so an event can be dropped without going back
    -- out to the context menu to find it again.
    if self:isEditing() then
        self.deleteButton = ISButton:new(self.add:getRight() + UI_BORDER_SPACING, y, buttonWid, BUTTON_HGT,
                getText("IGUI_DelHor_Delete"), self, DelHor_SpawnHordeUI.onDelete)
        self.deleteButton.anchorTop = false
        self.deleteButton.anchorBottom = true
        self.deleteButton:initialise()
        self.deleteButton:instantiate()
        self.deleteButton:enableCancelColor()
        self.deleteButton.borderColor = {r=1, g=1, b=1, a=0.1}
        self:addChild(self.deleteButton)
    end

    self.closeButton2 = ISButton:new(width - buttonWid - x, y, buttonWid, BUTTON_HGT, getText("UI_Close"),
            self, DelHor_SpawnHordeUI.close)
    self.closeButton2.anchorTop = false
    self.closeButton2.anchorBottom = true
    self.closeButton2:initialise()
    self.closeButton2:instantiate()
    self.closeButton2.borderColor = {r=1, g=1, b=1, a=0.1}
    self:addChild(self.closeButton2)

    -- Remember what every field started at, so only real edits tick a row.
    self:updateApplyTicks()

    if self.centerOnCreate then
        self:centerOnPlayerScreen()
    end
end

function DelHor_SpawnHordeUI:selectOutfit(outfitName)
    for i, option in ipairs(self.outfit.options) do
        if option.data == outfitName then
            self.outfit.selected = i
            return
        end
    end
end

function DelHor_SpawnHordeUI:centerOnPlayerScreen()
    local playerNum = self.playerNum or 0
    self:setX(getPlayerScreenLeft(playerNum) + (getPlayerScreenWidth(playerNum) - self:getWidth()) / 2)
    self:setY(getPlayerScreenTop(playerNum) + (getPlayerScreenHeight(playerNum) - self:getHeight()) / 2)
end

function DelHor_SpawnHordeUI:onBoolOptionsChange(index, selected)
    if index == 1 then
        if not selected then
            self.boolOptions.selected[2] = false
            self.boolOptions.selected[3] = false
        end
    end
    if index == 2 then
        self.boolOptions.selected[1] = selected
        if selected then
            self.boolOptions.selected[4] = true
        end
    end
    if index == 3 then
        self.boolOptions.selected[1] = selected
    end
    if index == 4 then
        if not selected then
            self.boolOptions.selected[2] = false
        end
    end
end

function DelHor_SpawnHordeUI:onSliderChange(_newval, _slider)
    if _slider.valueLabel then
        _slider.valueLabel:setName(ISDebugUtils.printval(_newval, 3))
    end
end

function DelHor_SpawnHordeUI:getName()
    local name = self.name:getInternalText() or ""
    if string.len(name) > DelHorEvents.MAX_NAME_LENGTH then
        name = string.sub(name, 1, DelHorEvents.MAX_NAME_LENGTH)
    end
    return name
end

function DelHor_SpawnHordeUI:getDescription()
    local text = self.description:getInternalText() or ""
    if string.len(text) > DelHorEvents.MAX_DESCRIPTION_LENGTH then
        text = string.sub(text, 1, DelHorEvents.MAX_DESCRIPTION_LENGTH)
    end
    return text
end

function DelHor_SpawnHordeUI:getLoopMode()
    if not self.loopMode then return "set" end
    local option = self.loopMode.options[self.loopMode.selected]
    return option and option.data or "add"
end

function DelHor_SpawnHordeUI:getZombiesNumber()
    local nbr = tonumber(self.zombiesNbr:getInternalText()) or 1
    if nbr < 1 then nbr = 1 end
    if nbr > DelHorEvents.MAX_ZOMBIES then nbr = DelHorEvents.MAX_ZOMBIES end
    return math.floor(nbr)
end

-- The field is a size in squares (1 = a single square); the stored radius is
-- that size minus one, which is what the ZombRand() spawn box expects.
function DelHor_SpawnHordeUI:getRadius()
    local size = tonumber(self.radius:getInternalText()) or 1
    if size < 1 then size = 1 end
    if size > DelHorEvents.MAX_RADIUS then size = DelHorEvents.MAX_RADIUS end
    return math.floor(size) - 1
end

function DelHor_SpawnHordeUI:getTriggerDistance()
    local nbr = tonumber(self.triggerDistance:getInternalText()) or 20
    if nbr < 1 then nbr = 1 end
    if nbr > DelHorEvents.MAX_TRIGGER_DISTANCE then nbr = DelHorEvents.MAX_TRIGGER_DISTANCE end
    return math.floor(nbr)
end

function DelHor_SpawnHordeUI:getSpawnDelay()
    local nbr = tonumber(self.spawnDelay:getInternalText()) or 0
    if nbr < 0 then nbr = 0 end
    return nbr
end

function DelHor_SpawnHordeUI:getLoopCyles()
    local nbr = tonumber(self.loopCycles:getInternalText()) or 0
    if nbr < 0 then nbr = 0 end
    return math.floor(nbr)
end

function DelHor_SpawnHordeUI:getLoopCooldown()
    local nbr = tonumber(self.loopCooldown:getInternalText()) or 0
    if nbr < 0 then nbr = 0 end
    return math.floor(nbr)
end

function DelHor_SpawnHordeUI:getOutfit()
    local option = self.outfit.options[self.outfit.selected]
    if not option then return nil end
    return option.data
end

-- Force female or male chance if you've selected a outfit that's only for male or female.
function DelHor_SpawnHordeUI:getFemaleChance(outfit)
    if not outfit then return nil end
    if self.maleOutfits:contains(outfit) and not self.femaleOutfits:contains(outfit) then
        return 0
    end
    if self.femaleOutfits:contains(outfit) and not self.maleOutfits:contains(outfit) then
        return 100
    end
    return nil
end

function DelHor_SpawnHordeUI:getFlags()
    return {
        isKnockedDown = self.boolOptions.selected[1] == true,
        isCrawler = self.boolOptions.selected[2] == true,
        isFakeDead = self.boolOptions.selected[3] == true,
        isFallOnFront = self.boolOptions.selected[4] == true,
        isInvulnerable = self.boolOptions.selected[5] == true,
        isSitting = self.boolOptions.selected[6] == true,
    }
end

-- Only the ticked rows go out; the server leaves everything else as it was.
function DelHor_SpawnHordeUI:buildBulkFields()
    local fields = {}

    if self:isApplied("description") then fields.description = self:getDescription() end
    if self:isApplied("zNumber") then fields.zNumber = self:getZombiesNumber() end
    if self:isApplied("radius") then fields.radius = self:getRadius() end
    if self:isApplied("triggerDistance") then fields.triggerDistance = self:getTriggerDistance() end
    if self:isApplied("delay") then fields.delay = self:getSpawnDelay() end
    if self:isApplied("loopCycles") then
        fields.loopCycles = self:getLoopCyles()
        fields.loopMode = self:getLoopMode()
    end
    if self:isApplied("loopCooldown") then fields.loopCooldown = self:getLoopCooldown() end
    if self:isApplied("outfit") then
        local outfit = self:getOutfit()
        fields.outfit = { set = true, zOutfit = outfit, femChance = self:getFemaleChance(outfit) }
    end
    if self:isApplied("zHealth") then fields.zHealth = self.healthSlider:getCurrentValue() end
    if self:isApplied("flags") then fields.flags = self:getFlags() end

    return fields
end

function DelHor_SpawnHordeUI:buildArgs()
    local outfit = self:getOutfit()
    local femaleChance = self:getFemaleChance(outfit)

    return {
        name = self:getName(),
        description = self:getDescription(),
        zNumber = self:getZombiesNumber(),
        radius = self:getRadius(),
        delay = self:getSpawnDelay(),
        loopCycles = self:getLoopCyles(),
        triggerDistance = self:getTriggerDistance(),
        currCooldown = 0,
        loopCooldown = self:getLoopCooldown(),
        zOutfit = outfit,
        femChance = femaleChance,
        isKnockedDown = self.boolOptions.selected[1] == true,
        isCrawler = self.boolOptions.selected[2] == true,
        isFakeDead = self.boolOptions.selected[3] == true,
        isFallOnFront = self.boolOptions.selected[4] == true,
        isInvulnerable = self.boolOptions.selected[5] == true,
        isSitting = self.boolOptions.selected[6] == true,
        zHealth = self.healthSlider:getCurrentValue(),
        centralSquare = { x = self.selectX, y = self.selectY, z = self.selectZ },
    }
end

function DelHor_SpawnHordeUI:onConfirm()
    if self:isBulk() then
        if not self:anyApplied() then return end
        sendClientCommand(self.chr, DelHorEvents.MODULE, "BulkUpdateEvents",
                { indexes = self.bulkIndexes, fields = self:buildBulkFields() })
        self:close()
        return
    end

    local args = self:buildArgs()

    if self:isEditing() then
        args.index = self.editIndex
        sendClientCommand(self.chr, DelHorEvents.MODULE, "UpdateEvent", args)
        self:close()
        return
    end

    sendClientCommand(self.chr, DelHorEvents.MODULE, "AddEvent", args)
end

function DelHor_SpawnHordeUI:onDelete()
    if not self:isEditing() then return end

    sendClientCommand(self.chr, DelHorEvents.MODULE, "DeleteEvent", { index = self.editIndex })
    self:close()
end

function DelHor_SpawnHordeUI:onSelectNewSquare()
    self.cursor = ISSelectCursor:new(self.chr, self, self.onSquareSelected)
    getCell():setDrag(self.cursor, self.chr:getPlayerNum())
end

function DelHor_SpawnHordeUI:onSquareSelected(square)
    self.cursor = nil
    self:removeMarkers()
    self.selectX = square:getX()
    self.selectY = square:getY()
    self.selectZ = square:getZ()
    self:addMarkers(square, self:getRadius() + 1, self:getRadius() + self:getTriggerDistance())
end

function DelHor_SpawnHordeUI:prerender()
    ISCollapsableWindow.prerender(self)

    if self.pickedSquareLabel then
        self.pickedSquareLabel:setNameWithoutMoving(self:getPickedSquareText())
    end

    if self:isBulk() then
        self:updateApplyTicks()
        if self.add then
            self.add:setEnable(self:anyApplied())
        end
    end

    local spawnSize = self:getRadius() + 1
    if self.spawnMarker and (self.spawnMarker:getSize() ~= spawnSize) then
        self.spawnMarker:setSize(spawnSize)
    end

    local triggerSize = self:getRadius() + self:getTriggerDistance()
    if self.triggerMarker and (self.triggerMarker:getSize() ~= triggerSize) then
        self.triggerMarker:setSize(triggerSize)
    end
end

function DelHor_SpawnHordeUI:addMarkers(square, spawnSize, triggerSize)
    -- An event being edited can sit in an unloaded chunk, so there may be no
    -- square to hang the markers on.
    if not square then return end

    self.triggerMarker = getWorldMarkers():addGridSquareMarker(square, 0.8, 0.8, 0.0, true, triggerSize)
    self.triggerMarker:setScaleCircleTexture(true)

    self.spawnMarker = getWorldMarkers():addGridSquareMarker(square, 1.0, 0.1, 0.0, true, spawnSize)
    self.spawnMarker:setScaleCircleTexture(true)

    local texName = nil -- use default
    self.spawnArrow = getWorldMarkers():addDirectionArrow(self.chr, self.selectX, self.selectY, self.selectZ,
            texName, 1.0, 1.0, 1.0, 1.0)
end

function DelHor_SpawnHordeUI:removeMarkers()
    if self.triggerMarker then
        self.triggerMarker:remove()
        self.triggerMarker = nil
    end
    if self.spawnMarker then
        self.spawnMarker:remove()
        self.spawnMarker = nil
    end
    if self.spawnArrow then
        self.spawnArrow:remove()
        self.spawnArrow = nil
    end
end

function DelHor_SpawnHordeUI:close()
    self:removeMarkers()
    self:setVisible(false)
    self:removeFromUIManager()
end

-- `event` opens the window on an existing event instead of a blank one; the
-- square may then be nil, because the admin can be editing a zone nowhere near
-- them, whose chunk is not loaded.
--
-- `bulkEvents` (two or more events) opens it in bulk mode instead: no name or
-- square, a tick in front of every row, and Save writes only the ticked rows
-- into all of them. The first event only pre-fills the fields.
function DelHor_SpawnHordeUI:new(x, y, character, square, event, bulkEvents)
    if bulkEvents then
        event = nil
    end

    -- Provisional size; createChildren() measures the real one and re-centres.
    local width = 520
    local height = 560

    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.playerNum = character:getPlayerNum()
    o.centerOnCreate = (x == 0 and y == 0)
    o.width = width
    o.height = height
    o.chr = character
    o.editEvent = event or (bulkEvents and bulkEvents[1])
    o.editIndex = event and event.index
    o.moveWithMouse = true
    o.anchorLeft = true
    o.anchorRight = true
    o.anchorTop = true
    o.anchorBottom = true

    if bulkEvents then
        o.bulkEvents = bulkEvents
        o.bulkIndexes = {}
        for i, bulkEvent in ipairs(bulkEvents) do
            o.bulkIndexes[i] = bulkEvent.index
        end
        o.title = getText("IGUI_DelHor_BulkEditTitle", #bulkEvents)
        -- Many events, many places: no square, no markers.
        return o
    end

    if event then
        o.title = getText("IGUI_DelHor_EditTitle")
    else
        o.title = getText("IGUI_DelHor_Title")
    end

    if event and event.centralSquare then
        o.selectX = event.centralSquare.x
        o.selectY = event.centralSquare.y
        o.selectZ = event.centralSquare.z
    elseif square then
        o.selectX = square:getX()
        o.selectY = square:getY()
        o.selectZ = square:getZ()
    else
        o.selectX = math.floor(character:getX())
        o.selectY = math.floor(character:getY())
        o.selectZ = math.floor(character:getZ())
    end

    local markerSquare = square
    if not markerSquare then
        markerSquare = getCell():getGridSquare(o.selectX, o.selectY, o.selectZ)
    end

    if event then
        o:addMarkers(markerSquare, (event.radius or 0) + 1, (event.radius or 0) + (event.triggerDistance or 20))
    else
        o:addMarkers(markerSquare, 1, 20)
    end

    return o
end
