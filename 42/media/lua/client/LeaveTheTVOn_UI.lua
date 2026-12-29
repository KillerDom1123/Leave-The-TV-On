-- Adds an "Auto-play tape" tick box to the Media section of the television
-- window. The box is ticked by default. While it is unticked, this mod
-- neither plays nor swaps tapes in that television. Whether tapes are taken
-- from nearby storage is a separate, world-wide sandbox option; see
-- server/LeaveTheTVOn.lua for how the two combine.
--
-- The state is stored in the television's mod data, so it is per television
-- and is saved with the world. Changing the box sends a "setEnabled" client
-- command, handled in server/LeaveTheTVOn.lua.

require "RadioCom/RadioWindowModules/RWMMedia"

local UI_BORDER_SPACING = 10
local DISABLED_KEY = "LeaveTheTVOn_Disabled" -- must match LeaveTheTVOn.DisabledKey
local LABEL = "Auto-play tape"
local TOOLTIP = "Ticked: this television starts its tape by itself when a player is in range. Unticked: it only plays when someone presses Play."

--- RWMMedia is also used for radios and CD players; the tick box is only for televisions.
---@param panel RWMMedia
---@return boolean
local function isTelevision(panel)
    return panel.deviceType == "IsoObject" and instanceof(panel.device, "IsoTelevision")
end

local original_createChildren = RWMMedia.createChildren
function RWMMedia:createChildren()
    original_createChildren(self)

    -- Vanilla leaves the panel height just below the play button.
    self.autoPlayBaseHeight = self:getHeight()

    local boxSize = getTextManager():getFontHeight(UIFont.Small) + 6
    local tickBox = ISTickBox:new(UI_BORDER_SPACING + 1, self.autoPlayBaseHeight, boxSize, boxSize, "", self, RWMMedia.onAutoPlayTicked)
    tickBox:initialise()
    tickBox:addOption(LABEL)
    tickBox:setWidthToFit()
    tickBox.tooltip = TOOLTIP
    tickBox:setSelected(1, true)
    tickBox:setVisible(false)
    self:addChild(tickBox)
    self.autoPlayTickBox = tickBox
    self.autoPlayFullHeight = tickBox:getBottom() + UI_BORDER_SPACING + 1
end

local original_readFromObject = RWMMedia.readFromObject
function RWMMedia:readFromObject(_player, _deviceObject, _deviceData, _deviceType)
    local read = original_readFromObject(self, _player, _deviceObject, _deviceData, _deviceType)
    if self.autoPlayTickBox then
        local show = read and isTelevision(self)
        self.autoPlayTickBox:setVisible(show)
        self:setHeight(show and self.autoPlayFullHeight or self.autoPlayBaseHeight)
    end
    return read
end

local original_update = RWMMedia.update
function RWMMedia:update()
    original_update(self)
    if self.autoPlayTickBox and self.device and isTelevision(self) then
        -- Read every frame, so the box follows the mod data when another
        -- player changes it.
        self.autoPlayTickBox:setSelected(1, not self.device:getModData()[DISABLED_KEY])
    end
end

--- ISTickBox callback, called when the player ticks or unticks the box.
---@param index integer always 1; the tick box has one option
---@param selected boolean true if the box is now ticked
function RWMMedia:onAutoPlayTicked(index, selected)
    if not (self.player and self.device and isTelevision(self)) then
        return
    end
    local square = self.device:getSquare()
    if not square then
        return
    end
    -- update() sets the box from the mod data every frame, so write it here
    -- too or the box jumps back until the server's copy arrives.
    self.device:getModData()[DISABLED_KEY] = (not selected) or nil
    sendClientCommand(self.player, "LeaveTheTVOn", "setEnabled", {
        x = square:getX(),
        y = square:getY(),
        z = square:getZ(),
        index = self.device:getObjectIndex(),
        enabled = selected,
    })
end
