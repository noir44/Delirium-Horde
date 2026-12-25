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

-- Event centres on the world map and minimap, so an admin can see where the
-- spawn points are thick and where they are missing. Red: the event can still
-- fire (not spent, cooldown included); grey: its triggers are used up. Every
-- client already holds the event list (the proximity check needs it), so the
-- dots need no request of their own. The switch lives in the manage window,
-- is off at login and is per admin.
local TELEPORT_WAIT_MS = 10000
local HOVER_PX = 8
local mapEnabled = false
local teleportAsked = 0

local function resetMap()
    mapEnabled = false
    teleportAsked = 0
end

function DelHorEvents.isMapEnabled()
    return mapEnabled
end

function DelHorEvents.toggleMap()
    mapEnabled = not mapEnabled
end

-- Triggers left: the first one plus loopCycles repeats. TriggerEvent takes
-- one per firing and marks the event spent when loopCycles drops below 0.
function DelHorEvents.chargesLeft(event)
    if not event or event.spent then return 0 end
    return math.max(0, math.floor(tonumber(event.loopCycles) or 0)) + 1
end

function DelHorEvents.eventMapText(event)
    local charges = DelHorEvents.chargesLeft(event)
    local text = DelHorEvents.eventLabel(event) .. "   "
    if charges == 0 then
        return text .. getText("IGUI_DelHor_NoChargesLeft")
    end
    text = text .. getText("IGUI_DelHor_ChargesLeft", tostring(charges))
    local cooldown = tonumber(event.currCooldown)
    if cooldown and cooldown > 0 then
        text = text .. ", " .. getText("IGUI_DelHor_CooldownLeft", tostring(math.floor(cooldown)))
    end
    return text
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

-- The server checks the role and answers with the centre (TeleportTo).
function DelHorEvents.teleportToEvent(player, index)
    if not player or not index or not canManageEvents() then return end
    if isClient() then
        teleportAsked = getTimestampMs()
        sendClientCommand(player, DelHorEvents.MODULE, "TeleportEvent", { index = index })
    elseif DelHorEvents.localEventCentre then
        local x, y, z = DelHorEvents.localEventCentre(index)
        if x then teleportTo(player, x, y, z) end
    end
end

Events.OnInitGlobalModData.Add(resetMap)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= DelHorEvents.MODULE or command ~= "TeleportTo" then return end
    if not canManageEvents() then return end
    -- Only an answer to this client's own recent request.
    if teleportAsked == 0 or getTimestampMs() - teleportAsked > TELEPORT_WAIT_MS then return end
    teleportAsked = 0
    local player = getPlayer()
    local x, y, z = tonumber(args and args.x), tonumber(args and args.y), tonumber(args and args.z)
    if player and x and y and z then teleportTo(player, x, y, z) end
end)

local function drawEvents(panel)
    if not mapEnabled or not panel.mapAPI or not DelHorEvents.eventList then return end
    if not canManageEvents() then return end

    local mouseX, mouseY = nil, nil
    if panel:isMouseOver() then
        mouseX, mouseY = panel:getMouseX(), panel:getMouseY()
    end
    local hovered, hoveredX, hoveredY = nil, nil, nil
    local best = HOVER_PX * HOVER_PX + 1

    for _, event in ipairs(DelHorEvents.eventList) do
        local square = event.centralSquare
        if square and square.x and square.y then
            local wx, wy = square.x + 0.5, square.y + 0.5
            local x = math.floor(panel.mapAPI:worldToUIX(wx, wy))
            local y = math.floor(panel.mapAPI:worldToUIY(wx, wy))
            if x >= 4 and y >= 4 and x + 4 < panel.width and y + 4 < panel.height then
                panel:drawRect(x - 3, y - 3, 7, 7, 1, 0.1, 0, 0)
                if DelHorEvents.chargesLeft(event) > 0 then
                    panel:drawRect(x - 2, y - 2, 5, 5, 1, 1, 0.15, 0.1)
                else
                    panel:drawRect(x - 2, y - 2, 5, 5, 1, 0.65, 0.65, 0.65)
                end
                if mouseX then
                    local dx, dy = mouseX - x, mouseY - y
                    local d = dx * dx + dy * dy
                    if d < best then
                        best = d
                        hovered, hoveredX, hoveredY = event, x, y
                    end
                end
            end
        end
    end

    if hovered then
        local font = UIFont.Small
        local text = DelHorEvents.eventMapText(hovered)
        local wid = getTextManager():MeasureStringX(font, text) + 8
        local hgt = getTextManager():getFontHeight(font) + 4
        local lx = hoveredX + 8
        if lx + wid > panel.width then lx = hoveredX - 8 - wid end
        local ly = math.max(0, math.min(hoveredY - hgt / 2, panel.height - hgt))
        panel:drawRect(lx, ly, wid, hgt, 0.8, 0, 0, 0)
        panel:drawText(text, lx + 4, ly + 2, 1, 0.9, 0.85, 1, font)
    end
end

-- Dots first, then the rest of the chain: several mods wrap these renders,
-- and an error in any of them must not take the dots with it.
local function installOverlay(panel)
    local render = panel.render
    panel.render = function(self)
        drawEvents(self)
        if render then render(self) end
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
