--***********************************************************
--**  Delirium Horde - server side                         **
--**  Based on "Horde Event" by BitBraven (Build 41)       **
--***********************************************************

-- media/lua/server is loaded by connected clients too; this file is the
-- authority for the event list and must only ever run on the server / in SP.
if isClient() then return end

DelHorEvents = DelHorEvents or {}

-- Snapshot of what a client was promised when it reported entering a zone.
-- The spawn is driven off this, never off the payload that arrives with
-- SpawnHorde, so a crafted packet cannot spawn anything an admin did not set up.
local pendingSpawns = {}

local function isAdminPlayer(playerObj)
    if not isServer() then return true end
    if not playerObj then return false end
    local level = playerObj:getAccessLevel()
    if not level then return false end
    level = string.lower(level)

    -- Must match the client-side gate in DelHor_Main.lua, or the menu shows
    -- for someone whose AddEvent the server then silently drops.
    return level == "admin" or level == "moderator" or level == "overseer" or level == "gm"
end

local function clampNumber(value, min, max, default)
    local n = tonumber(value)
    if not n then return default end
    if n < min then return min end
    if n > max then return max end
    return n
end

local function sanitizeText(value, maxLength)
    if type(value) ~= "string" then return "" end

    local text = string.gsub(value, "^%s*(.-)%s*$", "%1")
    if string.len(text) > maxLength then
        text = string.sub(text, 1, maxLength)
    end

    return text
end

local function sanitizeName(value)
    return sanitizeText(value, DelHorEvents.MAX_NAME_LENGTH)
end

local function sanitizeDescription(value)
    return sanitizeText(value, DelHorEvents.MAX_DESCRIPTION_LENGTH)
end

DelHorEvents.UpdateClients = function()
    if isServer() then
        local onlinePlayers = getOnlinePlayers()
        if not onlinePlayers then return end

        for i = 1, onlinePlayers:size() do
            local player = onlinePlayers:get(i - 1)
            if player then
                sendServerCommand(player, DelHorEvents.MODULE, "UpdateEvents", {})
            end
        end
    else
        local player = getPlayer()
        if player then
            sendServerCommand(player, DelHorEvents.MODULE, "UpdateEvents", {})
        end
    end
end

-- The client picks the numbers, the server decides what is acceptable.
local function sanitize(values)
    if not values then return nil end

    local square = values.centralSquare
    if not square then return nil end
    if not square.x or not square.y or not square.z then return nil end

    return {
        name = sanitizeName(values.name),
        description = sanitizeDescription(values.description),
        zNumber = clampNumber(values.zNumber, 1, DelHorEvents.MAX_ZOMBIES, 1),
        radius = clampNumber(values.radius, 0, DelHorEvents.MAX_RADIUS, 0),
        triggerDistance = clampNumber(values.triggerDistance, 1, DelHorEvents.MAX_TRIGGER_DISTANCE, 20),
        delay = clampNumber(values.delay, 0, 3600, 0),
        loopCycles = clampNumber(values.loopCycles, 0, DelHorEvents.MAX_LOOP_CYCLES, 0),
        loopCooldown = clampNumber(values.loopCooldown, 0, 9999, 0),
        currCooldown = 0,
        zOutfit = values.zOutfit,
        femChance = values.femChance,
        isKnockedDown = values.isKnockedDown == true,
        isCrawler = values.isCrawler == true,
        isFakeDead = values.isFakeDead == true,
        isFallOnFront = values.isFallOnFront == true,
        isInvulnerable = values.isInvulnerable == true,
        isSitting = values.isSitting == true,
        zHealth = clampNumber(values.zHealth, 0, 2, 1),
        centralSquare = { x = math.floor(square.x), y = math.floor(square.y), z = math.floor(square.z) },
    }
end

DelHorEvents.AddEvent = function(values, playerObj)
    if not isAdminPlayer(playerObj) then return end
    if not DelHorEvents.eventList then return end

    local event = sanitize(values)
    if not event then return end

    local last = DelHorEvents.eventList[#DelHorEvents.eventList]
    if last and last.index then
        event.index = last.index + 1
    else
        event.index = 1
    end

    table.insert(DelHorEvents.eventList, event)
    DelHorEvents.UpdateClients()
end

-- No permission check: also called when an event runs out of loop cycles.
DelHorEvents.RemoveEvent = function(index)
    if not DelHorEvents.eventList then return end

    if index == -1 then
        for i = #DelHorEvents.eventList, 1, -1 do
            table.remove(DelHorEvents.eventList, i)
        end
        return
    end

    local pos = DelHorEvents.findByIndex(index)
    if pos then
        table.remove(DelHorEvents.eventList, pos)
    end
end

DelHorEvents.UpdateEvent = function(index, values, playerObj)
    if not isAdminPlayer(playerObj) then return end
    if not DelHorEvents.eventList then return end
    if not index then return end

    local pos, existing = DelHorEvents.findByIndex(index)
    if not existing then return end

    local event = sanitize(values)
    if not event then return end

    -- Keep the identity the admin selected; everything else is what they just
    -- typed, including a cooldown reset from sanitize().
    event.index = existing.index

    DelHorEvents.eventList[pos] = event
    DelHorEvents.UpdateClients()
end

-- Applies only the fields present in `fields` to every listed event, so one
-- packet can re-arm a hundred events without flattening their names, places
-- and other settings into copies of each other.
local function applyBulkFields(event, fields)
    local rearm = false

    if fields.description ~= nil then
        event.description = sanitizeDescription(fields.description)
    end
    if fields.zNumber ~= nil then
        event.zNumber = clampNumber(fields.zNumber, 1, DelHorEvents.MAX_ZOMBIES, event.zNumber or 1)
    end
    if fields.radius ~= nil then
        event.radius = clampNumber(fields.radius, 0, DelHorEvents.MAX_RADIUS, event.radius or 0)
    end
    if fields.triggerDistance ~= nil then
        event.triggerDistance = clampNumber(fields.triggerDistance, 1, DelHorEvents.MAX_TRIGGER_DISTANCE,
                event.triggerDistance or 20)
    end
    if fields.delay ~= nil then
        event.delay = clampNumber(fields.delay, 0, 3600, event.delay or 0)
    end

    if fields.loopCycles ~= nil then
        local value = math.floor(clampNumber(fields.loopCycles, 0, DelHorEvents.MAX_LOOP_CYCLES, 0))
        if fields.loopMode == "add" then
            -- Adding nothing must not quietly re-arm a spent event.
            if value > 0 then
                event.loopCycles = math.min((event.loopCycles or 0) + value, DelHorEvents.MAX_LOOP_CYCLES)
                rearm = true
            end
        else
            event.loopCycles = value
            rearm = true
        end
    end

    if fields.loopCooldown ~= nil then
        event.loopCooldown = clampNumber(fields.loopCooldown, 0, 9999, event.loopCooldown or 0)
        if event.currCooldown and event.currCooldown > event.loopCooldown then
            event.currCooldown = event.loopCooldown
        end
    end

    -- nil is a real choice here ("no outfit"), so the outfit travels in a
    -- table whose presence says "change it".
    if type(fields.outfit) == "table" and fields.outfit.set then
        event.zOutfit = fields.outfit.zOutfit
        event.femChance = fields.outfit.femChance
    end

    if fields.zHealth ~= nil then
        event.zHealth = clampNumber(fields.zHealth, 0, 2, event.zHealth or 1)
    end

    if type(fields.flags) == "table" then
        event.isKnockedDown = fields.flags.isKnockedDown == true
        event.isCrawler = fields.flags.isCrawler == true
        event.isFakeDead = fields.flags.isFakeDead == true
        event.isFallOnFront = fields.flags.isFallOnFront == true
        event.isInvulnerable = fields.flags.isInvulnerable == true
        event.isSitting = fields.flags.isSitting == true
    end

    -- Same as saving a single event: new repeats re-arm it from scratch.
    if rearm then
        event.spent = nil
        event.currCooldown = 0
    end
end

DelHorEvents.BulkUpdateEvents = function(args, playerObj)
    if not isAdminPlayer(playerObj) then return end
    if not DelHorEvents.eventList then return end
    if not args or type(args.indexes) ~= "table" or type(args.fields) ~= "table" then return end

    local changed = false
    for _, index in pairs(args.indexes) do
        local _, event = DelHorEvents.findByIndex(tonumber(index))
        if event then
            applyBulkFields(event, args.fields)
            changed = true
        end
    end

    if changed then
        DelHorEvents.UpdateClients()
    end
end

DelHorEvents.DeleteEvent = function(index, playerObj)
    if not isAdminPlayer(playerObj) then return end
    if not index then return end

    DelHorEvents.RemoveEvent(index)
    DelHorEvents.UpdateClients()
end

DelHorEvents.DeleteEvents = function(indexes, playerObj)
    if not isAdminPlayer(playerObj) then return end
    if type(indexes) ~= "table" then return end

    for _, index in pairs(indexes) do
        index = tonumber(index)
        -- -1 means "everything" to RemoveEvent; a list delete never asks for that.
        if index and index ~= -1 then
            DelHorEvents.RemoveEvent(index)
        end
    end
    DelHorEvents.UpdateClients()
end

local function isPlayerNearEvent(playerObj, event)
    if not playerObj then return false end

    local square = event.centralSquare
    if not square then return false end
    if playerObj:getZ() ~= square.z then return false end

    -- Generous slack: the server's copy of the position lags the client's.
    local reach = (event.triggerDistance or 20) + (event.radius or 0) + 10
    local dx = playerObj:getX() - square.x
    local dy = playerObj:getY() - square.y

    return (dx * dx + dy * dy) < (reach * reach)
end

DelHorEvents.TriggerEvent = function(index, playerObj)
    if not DelHorEvents.eventList then return end

    local _, event = DelHorEvents.findByIndex(index)
    if not event then return end
    if event.spent then return end
    if event.currCooldown and event.currCooldown > 0 then return end
    if not isPlayerNearEvent(playerObj, event) then return end

    -- Snapshot now, because the horde this trigger promised has to spawn when
    -- the client's delay runs out, whatever the event looks like by then.
    if playerObj then
        pendingSpawns[playerObj:getUsername()] = { index = index, event = event, age = 0 }
    end

    if event.loopCycles then
        event.loopCycles = event.loopCycles - 1
        event.currCooldown = event.loopCooldown or 0
    end

    -- Out of repeats. The event stays in the list so it can still be renamed,
    -- moved or re-armed from the editor; it just stops firing. Deleting it here
    -- threw away the whole configuration on its last trigger.
    if not event.loopCycles or event.loopCycles < 0 then
        event.loopCycles = 0
        event.spent = true
    end

    DelHorEvents.UpdateClients()
end

-- Live hordes for the map and the manage window. One wave per actual spawn,
-- repeats included. The wave's zombies carry its id in modData, and the
-- server finds them by scanning the cell's zombie list: zombies go away with
-- their chunk and come back with it (modData kept, new onlineID), so a
-- reference kept from the spawn is lost for good the first time nobody is
-- near the horde. Waves live in global ModData (server only, never sent), so
-- ids do not repeat after a restart and the last seen centre survives it.
local WAVE_MARK = "DelHorHorde"
local WAVES_KEY = "DelHor.waves"
local SCAN_MS = 1000
-- Not seen for this long (game hours) and the wave is forgotten.
local STALE_HOURS = 168
-- Its centre is loaded, none of its zombies are: gone after this long.
local GONE_HOURS = 6

local waveStore = nil
local lastScan = 0

local function waves()
    if not waveStore then
        waveStore = ModData.getOrCreate(WAVES_KEY)
        if type(waveStore.list) ~= "table" then waveStore.list = {} end
        waveStore.nextId = tonumber(waveStore.nextId) or 1
    end
    return waveStore
end

local function worldHours()
    return getGameTime():getWorldAgeHours()
end

local function scanWaves(force)
    local store = waves()
    local now = getTimestampMs()
    if not force and now - lastScan < SCAN_MS then return store end
    lastScan = now

    local sums = {}
    local cell = getCell()
    local zombies = cell and cell:getZombieList()
    if zombies then
        for i = 0, zombies:size() - 1 do
            local z = zombies:get(i)
            if z and z:hasModData() and not z:isDead() then
                local id = tonumber(z:getModData()[WAVE_MARK])
                if id and store.list[id] then
                    local sum = sums[id]
                    if not sum then
                        sum = { x = 0, y = 0, z = 0, n = 0 }
                        sums[id] = sum
                    end
                    sum.x = sum.x + z:getX()
                    sum.y = sum.y + z:getY()
                    sum.z = sum.z + z:getZ()
                    sum.n = sum.n + 1
                end
            end
        end
    end

    local hours = worldHours()
    local drop = {}
    for id, wave in pairs(store.list) do
        local sum = sums[id]
        if sum then
            wave.x = sum.x / sum.n
            wave.y = sum.y / sum.n
            wave.z = math.floor(sum.z / sum.n + 0.5)
            wave.count = sum.n
            wave.live = true
            wave.seen = hours
            wave.goneSince = nil
        else
            wave.count = 0
            wave.live = false
            local alive = (wave.spawned or 0) - (wave.killed or 0)
            if alive <= 0 or hours - (tonumber(wave.seen) or hours) > STALE_HOURS then
                drop[#drop + 1] = id
            elseif cell and wave.x and cell:getGridSquare(math.floor(wave.x), math.floor(wave.y),
                    wave.z or 0) then
                -- Where it was last seen is loaded again and nobody is there.
                wave.goneSince = wave.goneSince or hours
                if hours - wave.goneSince >= GONE_HOURS then
                    drop[#drop + 1] = id
                end
            else
                wave.goneSince = nil
            end
        end
    end
    for _, id in ipairs(drop) do
        store.list[id] = nil
    end
    return store
end

local function hordeList()
    local store = scanWaves(false)
    local list = {}
    for id, wave in pairs(store.list) do
        if wave.x and wave.y then
            list[#list + 1] = {
                id = id,
                event = wave.event,
                name = wave.name,
                count = wave.count or 0,
                alive = math.max(0, (wave.spawned or 0) - (wave.killed or 0)),
                x = wave.x,
                y = wave.y,
                z = wave.z or 0,
                live = wave.live == true,
            }
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- The square to put an admin on: the middle of the zombies seen right now,
-- or where the horde was last seen if its chunk is not loaded.
local function hordeCentre(id)
    local store = scanWaves(true)
    local wave = store.list[tonumber(id)]
    if not wave or not wave.x or not wave.y then return nil end
    return math.floor(wave.x) + 0.5, math.floor(wave.y) + 0.5, wave.z or 0
end

local function onZombieDead(zombie)
    if not zombie or not zombie:hasModData() then return end
    local modData = zombie:getModData()
    local id = tonumber(modData[WAVE_MARK])
    if not id then return end
    -- Counted once: the body keeps nothing that could count it again.
    modData[WAVE_MARK] = nil
    local wave = waves().list[id]
    if wave then
        wave.killed = (wave.killed or 0) + 1
    end
end

if not isServer() then
    function DelHorEvents.localHordes()
        return hordeList()
    end

    function DelHorEvents.localHordeCentre(id)
        return hordeCentre(id)
    end
end

DelHorEvents.SpawnHorde = function(index, playerObj)
    if not playerObj then return end

    local username = playerObj:getUsername()
    local pending = pendingSpawns[username]
    if not pending then return end
    if pending.index ~= index then return end
    pendingSpawns[username] = nil

    local event = pending.event
    local square = event.centralSquare
    local radius = event.radius

    local store = waves()
    local id = store.nextId
    local marked = 0
    for i = 1, event.zNumber do
        local x = ZombRand(square.x - radius, square.x + radius + 1)
        local y = ZombRand(square.y - radius, square.y + radius + 1)

        -- B42 signature. B41 took 11 arguments and ended on health; B42 has no
        -- such overload - isInvulnerable and isSitting sit between knockedDown
        -- and health. See vanilla client/DebugUIs/ISSpawnHordeUI.lua.
        local spawned = addZombiesInOutfit(x, y, square.z, 1,
            event.zOutfit, event.femChance,
            event.isCrawler, event.isFallOnFront, event.isFakeDead, event.isKnockedDown,
            event.isInvulnerable, event.isSitting, event.zHealth)
        if spawned then
            for j = 0, spawned:size() - 1 do
                local z = spawned:get(j)
                if z then
                    z:getModData()[WAVE_MARK] = id
                    marked = marked + 1
                end
            end
        end
    end
    if marked > 0 then
        store.nextId = id + 1
        store.list[id] = {
            event = event.index,
            name = event.name,
            spawned = marked,
            killed = 0,
            count = marked,
            x = square.x + 0.5,
            y = square.y + 0.5,
            z = square.z,
            live = true,
            seen = worldHours(),
        }
    end
end

local function everyMinute()
    scanWaves(true)
    if not DelHorEvents.eventList then return end

    for i, event in ipairs(DelHorEvents.eventList) do
        -- currCooldown can be nil, and comparing nil with > throws in Kahlua
        -- ("__lt not defined for operand") on every call that reaches it.
        if event.currCooldown and event.currCooldown > 0 then
            event.currCooldown = event.currCooldown - 1
        end
    end

    -- Drop spawn promises whose client never came back for them.
    local stale = {}
    for username, pending in pairs(pendingSpawns) do
        pending.age = (pending.age or 0) + 1
        if pending.age > 10 then
            table.insert(stale, username)
        end
    end
    for i, username in ipairs(stale) do
        pendingSpawns[username] = nil
    end
end

local function onClientCommand(module, command, playerObj, args)
    if module ~= DelHorEvents.MODULE then return end

    if command == "RequestHordes" then
        if not playerObj or not isAdminPlayer(playerObj) then return end
        sendServerCommand(playerObj, DelHorEvents.MODULE, "Hordes", { hordes = hordeList() })
    elseif command == "TeleportHorde" then
        -- The server only says where; the admin's client moves itself with
        -- vanilla /teleportto, which checks the role once more.
        if not playerObj or not isAdminPlayer(playerObj) then return end
        local x, y, z = hordeCentre(args and args.id)
        if x then
            sendServerCommand(playerObj, DelHorEvents.MODULE, "TeleportTo", { x = x, y = y, z = z })
        end
        sendServerCommand(playerObj, DelHorEvents.MODULE, "Hordes", { hordes = hordeList() })
    elseif command == "AddEvent" then
        DelHorEvents.AddEvent(args, playerObj)
    elseif command == "UpdateEvent" then
        DelHorEvents.UpdateEvent(args and args.index, args, playerObj)
    elseif command == "BulkUpdateEvents" then
        DelHorEvents.BulkUpdateEvents(args, playerObj)
    elseif command == "DeleteEvent" then
        DelHorEvents.DeleteEvent(args and args.index, playerObj)
    elseif command == "DeleteEvents" then
        DelHorEvents.DeleteEvents(args and args.indexes, playerObj)
    elseif command == "TriggerEvent" then
        DelHorEvents.TriggerEvent(args and args.index, playerObj)
    elseif command == "SpawnHorde" then
        DelHorEvents.SpawnHorde(args and args.index, playerObj)
    end
end

local function onInitGlobalModData()
    waveStore = nil
    lastScan = 0
    DelHorEvents.eventList = ModData.getOrCreate(DelHorEvents.MODDATA_KEY)
end

Events.EveryOneMinute.Add(everyMinute)
Events.OnClientCommand.Add(onClientCommand)
Events.OnInitGlobalModData.Add(onInitGlobalModData)
Events.OnZombieDead.Add(onZombieDead)
