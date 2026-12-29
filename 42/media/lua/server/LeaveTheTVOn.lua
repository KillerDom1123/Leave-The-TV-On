-- Every in-game minute, starts the tape in any television that is
-- switched on, is not already playing a tape or showing a broadcast, and has
-- a living player within its range, on the same floor. The range is the
-- distance at which the game shows the television's on-screen text. It grows
-- with the volume: 5 squares at volume 0, 15 to 20 at full volume for the
-- vanilla televisions.
--
-- One setting controls this:
--
--   "Auto-play tape" tick box in the television window (per television,
--   on by default; added in client/LeaveTheTVOn_UI.lua).
--     Off: this mod never touches the television.
--     On:  the television plays, and replays, the tape that is in it.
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

--- Mod data key for a television's "Auto-play tape" tick box: `true` when
--- the box is unticked, `nil` when it is ticked or has never been changed.
LeaveTheTVOn.DisabledKey = "LeaveTheTVOn_Disabled"

--- How long a television must have been idle before a server starts a tape in
--- it, in real milliseconds. See the file header. 3000 is the game's 2.5-second
--- wind-down plus a margin.
local WIND_DOWN_MS = isServer() and 3000 or 0

--- When each idle television was first seen idle, as a getTimestampMs() value.
--- Rebuilt on every check, so televisions that have started playing or have
--- been unloaded drop out of it.
---@type table<IsoTelevision, number>
local idleSince = {}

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
    if device:getModData()[LeaveTheTVOn.DisabledKey] then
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

--- Starts the tape in a television that is not playing one. Does nothing if
--- the television is empty.
---@param television IsoTelevision
local function playNextTape(television)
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
    object:getModData()[LeaveTheTVOn.DisabledKey] = (not args.enabled) or nil
    if isServer() then
        object:transmitModData()
    end
end

Events.EveryOneMinute.Add(LeaveTheTVOn.CheckTelevisions)
Events.OnClientCommand.Add(LeaveTheTVOn.OnClientCommand)
