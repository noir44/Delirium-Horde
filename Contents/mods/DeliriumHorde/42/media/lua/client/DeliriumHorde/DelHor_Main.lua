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

DelHorEvents.canManageEvents = canManageEvents

-- Live hordes: dots on the world map and minimap, and the list in the manage
-- window. The map switch lives in that window, is off at login and is per
-- admin. The server answers RequestHordes only to an admin sender. Polling
-- runs only while a map with the dots on has drawn recently or the manage
-- window is open, by wall clock, not frames (fps varies).
local POLL_MS = 2000
local TELEPORT_WAIT_MS = 10000
local mapEnabled = false
local hordes = {}
local hordesVersion = 0
local lastRequest = 0
local lastDrawn = 0
local lastWanted = 0
local teleportAsked = 0

local function resetHordes()
    mapEnabled = false
    hordes = {}
    hordesVersion = hordesVersion + 1
    lastRequest = 0
    lastDrawn = 0
    lastWanted = 0
    teleportAsked = 0
end

local function setHordes(list)
    hordes = list or {}
    hordesVersion = hordesVersion + 1
end

local function requestHordes(player)
    if not player or not canManageEvents() then
        resetHordes()
        return
    end
    lastRequest = getTimestampMs()
    if isClient() then
        sendClientCommand(player, DelHorEvents.MODULE, "RequestHordes", {})
    elseif DelHorEvents.localHordes then
        setHordes(DelHorEvents.localHordes())
    end
end

function DelHorEvents.isMapEnabled()
    return mapEnabled
end

function DelHorEvents.toggleMap(player)
    mapEnabled = not mapEnabled
    if mapEnabled then requestHordes(player) end
end

-- What the manage window shows; the version changes with every new list.
function DelHorEvents.getHordes()
    return hordes, hordesVersion
end

-- Called every frame by the open manage window to keep the list fresh.
function DelHorEvents.wantHordes()
    lastWanted = getTimestampMs()
end

local function teleportTo(player, x, y, z)
    -- The vanilla admin teleport (ISWorldMap:onTeleport, ISAdminMessage):
    -- on a server the command, which checks the role itself; in SP directly.
    if isClient() then
        SendCommandToServer("/teleportto " .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(z))
    else
        player:teleportTo(x, y, z)
    end
end

function DelHorEvents.teleportToHorde(player, id)
    if not player or not id or not canManageEvents() then return end
    if isClient() then
        teleportAsked = getTimestampMs()
        sendClientCommand(player, DelHorEvents.MODULE, "TeleportHorde", { id = id })
    elseif DelHorEvents.localHordeCentre then
        local x, y, z = DelHorEvents.localHordeCentre(id)
        if x then teleportTo(player, x, y, z) end
        requestHordes(player)
    end
end

-- Event name if the event still exists, else the name it had at the spawn.
function DelHorEvents.hordeLabel(horde)
    local _, event = DelHorEvents.findByIndex(horde.event)
    if event then return DelHorEvents.eventLabel(event) end
    return DelHorEvents.eventLabel({ name = horde.name, index = horde.event })
end

Events.OnInitGlobalModData.Add(resetHordes)
Events.OnTick.Add(function()
    local now = getTimestampMs()
    local mapWanted = mapEnabled and now - lastDrawn <= POLL_MS
    if not mapWanted and now - lastWanted > POLL_MS then return end
    if now - lastRequest >= POLL_MS then
        requestHordes(getPlayer())
    end
end)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= DelHorEvents.MODULE then return end
    if not canManageEvents() then return end
    if command == "Hordes" then
        setHordes(args and args.hordes)
    elseif command == "TeleportTo" then
        -- Only an answer to this client's own recent request.
        if teleportAsked == 0 or getTimestampMs() - teleportAsked > TELEPORT_WAIT_MS then return end
        teleportAsked = 0
        local player = getPlayer()
        local x, y, z = tonumber(args and args.x), tonumber(args and args.y), tonumber(args and args.z)
        if player and x and y and z then teleportTo(player, x, y, z) end
    end
end)

local function drawHordes(panel, labels)
    if not mapEnabled or not panel.mapAPI or not canManageEvents() then return end
    lastDrawn = getTimestampMs()
    local font = UIFont.Small
    local fontHgt = getTextManager():getFontHeight(font)
    for _, horde in ipairs(hordes) do
        if horde.x and horde.y then
            local x = math.floor(panel.mapAPI:worldToUIX(horde.x, horde.y))
            local y = math.floor(panel.mapAPI:worldToUIY(horde.x, horde.y))
            if x >= 4 and y >= 4 and x + 4 < panel.width and y + 4 < panel.height then
                -- Red: zombies seen now. Grey: not loaded, where it was last seen.
                panel:drawRect(x - 3, y - 3, 7, 7, 1, 0.1, 0, 0)
                if horde.live then
                    panel:drawRect(x - 2, y - 2, 5, 5, 1, 1, 0.15, 0.1)
                else
                    panel:drawRect(x - 2, y - 2, 5, 5, 1, 0.65, 0.65, 0.65)
                end
                if labels then
                    local count = horde.live and horde.count or horde.alive
                    panel:drawText(tostring(count), x + 6, y - fontHgt / 2, 1, 0.9, 0.85, 1, font)
                end
            end
        end
    end
end

-- Dots first, then the rest of the chain: several mods wrap these renders,
-- and an error in any of them must not take the dots with it.
local function installOverlay(panel, labels)
    local render = panel.render
    panel.render = function(self)
        drawHordes(self, labels)
        if render then render(self) end
    end
end

Events.OnGameStart.Add(function()
    if DelHorEvents.overlayInstalled then return end
    installOverlay(ISWorldMap, true)
    if ISMiniMapInner then installOverlay(ISMiniMapInner, false) end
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
