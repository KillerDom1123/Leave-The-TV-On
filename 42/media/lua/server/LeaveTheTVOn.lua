-- Every in-game minute, starts the tape in any television that is
-- switched on, is not already playing a tape or showing a broadcast, and has
-- a living player within its range, on the same floor. The range is the
-- distance at which the game shows the television's on-screen text. It grows
-- with the volume: 5 squares at volume 0, 15 to 20 at full volume for the
-- vanilla televisions.
--
-- Two settings control this:
--
--   "Auto-play tape" tick box in the television window (per television,
--   off by default; added in client/LeaveTheTVOn_UI.lua).
--     Off: this mod never touches the television. Nothing is played and no
--          tapes are moved, whatever the sandbox option says.
--     On:  the television plays, and replays, the tape that is in it.
--     It is off by default because about a third of the televisions placed
--     in the world start switched on, and zombies hear the tapes they play.
--     On by default, a television in a house the player is only searching
--     could take a tape from the shelf, start it and draw zombies.
--
--   "Take tapes from nearby storage" sandbox option (whole world, on by
--   default).
--     Only affects televisions with the tick box on.
--     Off: storage is never touched.
--     On:  a television that is not playing swaps its tape for the next
--          one from the closest container that holds a tape, then plays
--          that. Its own square and the eight squares around it are
--          searched. If no container there holds a tape, it replays the
--          tape that is in it.
--     This is a sandbox option rather than a mod option (Options > Mods)
--     because a television and its storage are shared by everyone on a
--     server, so the setting has to be one value for the whole world. Mod
--     options are stored per player on the client and a dedicated server
--     cannot read them. Driving this from them would mean players disagreeing
--     about what the same television does, and only some of them getting the
--     boredom relief and skill gains from the tapes it plays.
--
-- The check runs on a timer because the game has no event for a tape
-- finishing. It does not search the map: the game keeps a list of every
-- loaded radio and television, and the check walks that list.
--
-- On a server, a television must have been idle for WIND_DOWN_MS before it is
-- started. When a tape stops, the game runs a 2.5-second wind-down on the
-- television and then marks it as not playing. ("Wind-down" is this mod's
-- name for it. The game does not document it; it is the isStoppingMedia flag
-- and stopMediaCounter timer in the Java class DeviceData, set in
-- postPlayingMedia() and counted down in updateMediaPlaying().) On a server
-- the television already reports "not playing" during the wind-down, and a
-- tape started in that time is cut off when the wind-down ends. In
-- single-player the television reports "playing" until the wind-down is
-- over, so no wait is needed.
--
-- In multiplayer only the server does this; the DeviceData calls sync the
-- result to clients.
--
-- Inspired by "Auto Play VHS" (Workshop 3168386448).

LeaveTheTVOn = LeaveTheTVOn or {}

--- How far from a television to look for storage, in squares. 1 covers the
--- television's own square and the eight around it.
LeaveTheTVOn.StorageRadius = 1

--- Mod data key for a television's "Auto-play tape" tick box: `true` when
--- the box is ticked, `nil` when it is unticked or has never been changed.
LeaveTheTVOn.EnabledKey = "LeaveTheTVOn_Enabled"

--- How long a television must have been idle before a server starts a tape in
--- it, in real milliseconds. See the file header. 3000 is the game's 2.5-second
--- wind-down plus a margin.
local WIND_DOWN_MS = isServer() and 3000 or 0

--- When each idle television was first seen idle, as a getTimestampMs() value.
--- Rebuilt on every check, so televisions that have started playing or have
--- been unloaded drop out of it.
---@type table<IsoTelevision, number>
local idleSince = {}

--- Whether the "Take tapes from nearby storage" sandbox option is on.
---@return boolean
local function usesNearbyStorage()
    return SandboxVars.LeaveTheTVOn ~= nil and SandboxVars.LeaveTheTVOn.UseNearbyStorage == true
end

--- Whether the device is a television this mod may start a tape in: its
--- "Auto-play tape" box is ticked, it is switched on, and it is neither
--- playing a tape nor receiving a broadcast.
---@param device WaveSignalDevice
---@return boolean
local function isIdleAutoPlayTelevision(device)
    -- IsoTelevision is the game's class for a television placed in the world.
    if not instanceof(device, "IsoTelevision") then
        return false
    end
    if not device:getModData()[LeaveTheTVOn.EnabledKey] then
        return false
    end
    local deviceData = device:getDeviceData()
    return deviceData ~= nil
        and deviceData:getIsTurnedOn()
        and not deviceData:isPlayingMedia()
        and not deviceData:isReceivingSignal()
end

--- Whether any of the players is on the television's floor and within its
--- getDeviceVolumeRange(), the distance at which the game shows its on-screen
--- text.
---
--- A tape's effects (boredom, skill XP and so on) reach less far than this:
--- ISRadioInteractions.playerInRange() only applies them within 5 squares.
---@param television IsoTelevision
---@param players IsoPlayer[]
---@return boolean
local function isAnyPlayerInRange(television, players)
    local square = television:getSquare()
    if not square then
        return false
    end
    local range = television:getDeviceData():getDeviceVolumeRange()
    for _, player in ipairs(players) do
        local playerSquare = player:getCurrentSquare()
        if playerSquare and playerSquare:getZ() == square:getZ() then
            local dx = playerSquare:getX() - square:getX()
            local dy = playerSquare:getY() - square:getY()
            if dx * dx + dy * dy <= range * range then
                return true
            end
        end
    end
    return false
end

--- Predicate for ItemContainer:getFirstEvalArg().
---@param item InventoryItem
---@param mediaType integer
---@return boolean
local function isTapeOfType(item, mediaType)
    return item:isRecordedMedia() and item:getMediaType() == mediaType
end

--- Finds the first tape of the given media type in the containers on a square.
---@param square IsoGridSquare
---@param mediaType integer
---@return InventoryItem|nil tape
---@return ItemContainer|nil container the container the tape is in
local function findTapeOnSquare(square, mediaType)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        -- One object can have several containers, such as a fridge and its freezer.
        for c = 0, object:getContainerCount() - 1 do
            local container = object:getContainerByIndex(c)
            local tape = container:getFirstEvalArg(isTapeOfType, mediaType)
            if tape then
                return tape, container
            end
        end
    end
    return nil, nil
end

--- Lists the squares to search for storage, as offsets from the television,
--- closest first: its own square, the four sharing an edge with it, then the
--- four corners. Squares at the same distance are ordered by x, then y, so
--- the order is always the same.
---@param radius integer
---@return { x: integer, y: integer }[]
local function getOffsetsByDistance(radius)
    local offsets = {}
    for x = -radius, radius do
        for y = -radius, radius do
            table.insert(offsets, { x = x, y = y })
        end
    end
    table.sort(offsets, function(a, b)
        local distanceA = a.x * a.x + a.y * a.y
        local distanceB = b.x * b.x + b.y * b.y
        if distanceA ~= distanceB then
            return distanceA < distanceB
        end
        if a.x ~= b.x then
            return a.x < b.x
        end
        return a.y < b.y
    end)
    return offsets
end

local STORAGE_OFFSETS = getOffsetsByDistance(LeaveTheTVOn.StorageRadius)

--- Finds a tape the television can play in the closest container that holds
--- one. If two containers are equally close, the same one is used every time.
---@param television IsoTelevision
---@return InventoryItem|nil tape
---@return ItemContainer|nil container the container the tape is in
local function findTapeInStorage(television)
    local square = television:getSquare()
    if not square then
        return nil, nil
    end
    local mediaType = television:getDeviceData():getMediaType()
    for _, offset in ipairs(STORAGE_OFFSETS) do
        local nearby = getCell():getGridSquare(square:getX() + offset.x, square:getY() + offset.y, square:getZ())
        if nearby then
            local tape, container = findTapeOnSquare(nearby, mediaType)
            if tape then
                return tape, container
            end
        end
    end
    return nil, nil
end

--- Loads the next tape from storage. The tape already in the television goes
--- to the end of the container the new one came from, which is what makes
--- repeated swaps play every tape in that container in turn. Does nothing if
--- findTapeInStorage() finds no tape.
---@param television IsoTelevision
local function swapTape(television)
    local tape, container = findTapeInStorage(television)
    if not tape then
        return
    end
    local deviceData = television:getDeviceData()
    if deviceData:hasMedia() then
        deviceData:removeMediaItem(container)
    end
    deviceData:addMediaItem(tape)
end

--- Starts a tape in a television that is not playing one. With the sandbox
--- option on, first swaps in the next tape from storage. Does nothing if the
--- television ends up with no tape.
---@param television IsoTelevision
local function playNextTape(television)
    if usesNearbyStorage() then
        swapTape(television)
    end
    local deviceData = television:getDeviceData()
    if deviceData:hasMedia() then
        deviceData:StartPlayMedia()
    end
end

--- Returns the living players.
---@return IsoPlayer[]
local function getLivingPlayers()
    local result = {}
    if isServer() then
        local players = getOnlinePlayers()
        for i = 0, players:size() - 1 do
            table.insert(result, players:get(i))
        end
    else
        -- getOnlinePlayers() is empty in single-player.
        for i = 0, getNumActivePlayers() - 1 do
            table.insert(result, getSpecificPlayer(i))
        end
    end
    for i = #result, 1, -1 do
        if result[i]:isDead() then
            table.remove(result, i)
        end
    end
    return result
end

--- EveryOneMinute handler. Does nothing on a multiplayer client.
function LeaveTheTVOn.CheckTelevisions()
    if isClient() then
        return
    end
    local radio = getZomboidRadio()
    if not radio then
        return
    end
    local players = getLivingPlayers()
    local now = getTimestampMs()
    local stillIdle = {}
    -- Every radio and television in the loaded part of the world.
    local devices = radio:getDevices()
    for i = 0, devices:size() - 1 do
        local device = devices:get(i)
        if isIdleAutoPlayTelevision(device) then
            local since = idleSince[device] or now
            if now - since >= WIND_DOWN_MS and isAnyPlayerInRange(device, players) then
                playNextTape(device)
            else
                stillIdle[device] = since
            end
        end
    end
    idleSince = stillIdle
end

--- OnClientCommand handler for "setEnabled", sent when a player changes the
--- "Auto-play tape" tick box. Stores the new state in the television's mod
--- data and, on a server, sends it to all clients.
---@param module string
---@param command string
---@param player IsoPlayer
---@param args { x: integer, y: integer, z: integer, index: integer, enabled: boolean }
function LeaveTheTVOn.OnClientCommand(module, command, player, args)
    if module ~= "LeaveTheTVOn" or command ~= "setEnabled" or not args then
        return
    end
    local square = getCell():getGridSquare(args.x, args.y, args.z)
    if not square or not args.index or args.index < 0 or args.index >= square:getObjects():size() then
        return
    end
    local object = square:getObjects():get(args.index)
    if not instanceof(object, "IsoTelevision") then
        return
    end
    object:getModData()[LeaveTheTVOn.EnabledKey] = args.enabled or nil
    if isServer() then
        object:transmitModData()
    end
end

Events.EveryOneMinute.Add(LeaveTheTVOn.CheckTelevisions)
Events.OnClientCommand.Add(LeaveTheTVOn.OnClientCommand)
