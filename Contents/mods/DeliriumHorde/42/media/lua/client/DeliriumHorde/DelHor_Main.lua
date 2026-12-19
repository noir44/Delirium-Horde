--***********************************************************
--**  Delirium Horde - admin context menu                  **
--**  Based on "Horde Event" by BitBraven (Build 41)       **
--***********************************************************

if isServer() then return end

DelHorEvents = DelHorEvents or {}

-- isAdmin() came back false for a player the server had logged in with
-- role="admin" (vanilla's own AdminContextMenu, gated the same way, was
-- missing from that client's menu too). getAccessLevel() is the value the
-- server actually enforces, so gate on that and keep isAdmin() as a fast path.
--
-- "Is this single player?" is asked with isClient(), like vanilla's own admin
-- menus do. The old getGameMode() ~= "Multiplayer" test let every ordinary
-- player on the server see the menu.
local function canManageEvents()
    if not isClient() then return true end
    if isAdmin() then return true end

    local level = getAccessLevel()
    if not level then return false end
    level = string.lower(level)

    return level == "admin" or level == "moderator" or level == "overseer" or level == "gm"
end

-- Horde dots on the world map and minimap. Off at login; the server answers
-- RequestMap only to an admin sender. Polling runs only while one of the maps
-- has actually drawn recently, and by wall clock, not frames (fps varies).
local POLL_MS = 2000
local enabled = false
local points = {}
local lastRequest = 0
local lastDrawn = 0

local function clearMap()
    enabled = false
    points = {}
    lastRequest = 0
    lastDrawn = 0
end

local function requestMap(player)
    if not player or not canManageEvents() then
        clearMap()
        return
    end
    lastRequest = getTimestampMs()
    if isClient() then
        sendClientCommand(player, DelHorEvents.MODULE, "RequestMap", {})
    elseif DelHorEvents.localMapPoints then
        points = DelHorEvents.localMapPoints()
    end
end

local function toggleMap(player)
    if enabled then
        clearMap()
    else
        enabled = true
        requestMap(player)
    end
end

Events.OnInitGlobalModData.Add(clearMap)
Events.OnTick.Add(function()
    if not enabled then return end
    local now = getTimestampMs()
    if now - lastDrawn > POLL_MS then return end
    if now - lastRequest >= POLL_MS then
        requestMap(getPlayer())
    end
end)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= DelHorEvents.MODULE or command ~= "MapPoints" then return end
    if enabled and canManageEvents() then
        points = args and args.points or {}
    end
end)

local function installOverlay(panel)
    local render = panel.render
    panel.render = function(self)
        if render then render(self) end
        if not enabled or not self.mapAPI or not canManageEvents() then return end
        lastDrawn = getTimestampMs()
        for _, point in pairs(points) do
            local x = math.floor(self.mapAPI:worldToUIX(point.x, point.y))
            local y = math.floor(self.mapAPI:worldToUIY(point.x, point.y))
            if x >= 4 and y >= 4 and x + 4 < self.width and y + 4 < self.height then
                self:drawRect(x - 3, y - 3, 7, 7, 1, 0.15, 0, 0)
                self:drawRect(x - 2, y - 2, 5, 5, 1, 1, 0.15, 0.1)
            end
        end
    end
end

Events.OnGameStart.Add(function()
    if DelHorEvents.overlayInstalled then return end
    installOverlay(ISWorldMap)
    if ISMiniMapInner then installOverlay(ISMiniMapInner) end
    DelHorEvents.overlayInstalled = true
end)

local onManageEvents = function(playerObj)
    DelHor_EventListUI.open(playerObj)
end

local onNewEventWindow = function(square, playerObj)
    local ui = DelHor_SpawnHordeUI:new(0, 0, playerObj, square)
    ui:initialise()
    ui:addToUIManager()
end

local onDeleteEvent = function(eventIndex, playerObj)
    sendClientCommand(playerObj, DelHorEvents.MODULE, "DeleteEvent", { index = eventIndex })
end

local onWorldContextMenu = function(player, context, worldobjects, test)
    if not canManageEvents() then return true end
    if test and ISWorldObjectContextMenu.Test then return true end

    local playerObj = getSpecificPlayer(player)
    if not playerObj then return end

    local square = nil
    for i, v in ipairs(worldobjects) do
        square = v:getSquare()
        break
    end
    -- No square under the cursor means nothing to anchor an event to.
    if not square then return end

    local hordeEventOption = context:addOption(getText("ContextMenu_DelHor_Event"), worldobjects, nil)
    local subMenu = ISContextMenu:getNew(context)
    context:addSubMenu(hordeEventOption, subMenu)

    subMenu:addOption(getText("ContextMenu_DelHor_NewEvent"), square, onNewEventWindow, playerObj)

    subMenu:addOption(getText("ContextMenu_DelHor_EditEvent"), playerObj, onManageEvents)
    local mapLabel = enabled and "ContextMenu_DelHor_HideMap" or "ContextMenu_DelHor_ShowMap"
    subMenu:addOption(getText(mapLabel), playerObj, toggleMap)

    local deleteEventOption = subMenu:addOption(getText("ContextMenu_DelHor_DeleteEvent"), nil, nil)
    local delEventSubmenu = ISContextMenu:getNew(subMenu)
    subMenu:addSubMenu(deleteEventOption, delEventSubmenu)
    delEventSubmenu:addOption(getText("ContextMenu_DelHor_DeleteAllEvents"), -1, onDeleteEvent, playerObj)

    if not DelHorEvents.eventList then return end
    for i, event in ipairs(DelHorEvents.eventList) do
        delEventSubmenu:addOptionOnTop(DelHorEvents.eventLabel(event),
                event.index, onDeleteEvent, playerObj)
    end
end

Events.OnFillWorldObjectContextMenu.Add(onWorldContextMenu)
