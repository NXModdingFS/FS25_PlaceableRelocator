local NXMPR = PlaceableMover

function NXMPR:isKeyDown(keyName)
    local keyCode = Input[keyName]
    return keyCode ~= nil and Input.isKeyPressed(keyCode)
end

function NXMPR:isAnyKeyDown(...)
    for i = 1, select("#", ...) do
        if self:isKeyDown(select(i, ...)) then return true end
    end
    return false
end

-- Reads the current digital state of a named input action.
-- Falls back to a raw key check if the binding system is unavailable.
local function actionDown(actionName, fallbackFn)
    if g_inputBinding ~= nil and g_inputBinding.getDigitalInputValue ~= nil then
        local action = InputAction and InputAction[actionName]
        if action ~= nil then
            local v = g_inputBinding:getDigitalInputValue(action)
            return v ~= nil and v ~= false and v ~= 0
        end
    end
    return fallbackFn and fallbackFn() or false
end

function NXMPR:isRotateLeftDown()  return actionDown("PM_ROTATE_LEFT",      function() return self:isKeyDown("KEY_r") end) end
function NXMPR:isRotateRightDown() return actionDown("PM_ROTATE_RIGHT",     function() return self:isKeyDown("KEY_f") end) end
function NXMPR:isPageUpPressed()   return actionDown("PM_MOVE_HEIGHT_UP",   function() return self:isAnyKeyDown("KEY_pageup", "KEY_prior") end) end
function NXMPR:isPageDownPressed() return actionDown("PM_MOVE_HEIGHT_DOWN", function() return self:isAnyKeyDown("KEY_pagedown", "KEY_next") end) end
function NXMPR:isResetDown()       return actionDown("PM_RESET",            function() return self:isKeyDown("KEY_delete") end) end
function NXMPR:isConfirmPressed()  return actionDown("PM_CONFIRM",          function() return self:isKeyDown("KEY_m") end) end
function NXMPR:isCancelPressed()   return self:isAnyKeyDown("KEY_escape", "KEY_backspace") end

function NXMPR:clearDragState()
    self.dragMode               = nil
    self.lastHit                = nil
    self.mousePosX              = nil
    self.mousePosY              = nil
    self.rotateDragAnchorAngle  = nil
    self.rotateDragAnchorLockedY = nil
end

function NXMPR:resetCurrentPlaceable()
    if self.currentPlaceable == nil or self.originalTransform == nil then return end

    self.lockedRotationY     = self.originalTransform.rotation.y or 0
    self.terrainYOffset      = self.originalTransform.position.y
        - self:getTerrainHeight(self.originalTransform.position.x, self.originalTransform.position.z)
    self.pendingRestoreFrames    = 0
    self.pendingRestoreTransform = nil
    self:applyTransform(self.currentPlaceable, self.originalTransform.position, self.originalTransform.rotation)
    self:notify(self:t("nxmpr_reset"))
end

function NXMPR:handleMouseEvent(screen, posX, posY, isDown, isUp, button, eventUsed)
    self.constructionScreen = screen or self.constructionScreen
    self.mousePosX          = posX
    self.mousePosY          = posY

    if not self.isActive or self.currentPlaceable == nil then return end

    local cursor = screen ~= nil and screen.cursor or nil

    if isDown and not eventUsed and button == 1
        and cursor ~= nil
        and cursor.currentHitX ~= nil and cursor.currentHitY ~= nil and cursor.currentHitZ ~= nil
    then
        local position, _ = self:getCurrentTransform(self.currentPlaceable)

        if position ~= nil then
            local dx   = cursor.currentHitX - position.x
            local dz   = cursor.currentHitZ - position.z
            local dist = math.sqrt(dx * dx + dz * dz)
            local ringRadius    = self.ringRadius or self.RING_RADIUS or 5.0
            local ringTolerance = self.RING_HIT_TOLERANCE or 1.5

            if math.abs(dist - ringRadius) <= ringTolerance then
                -- Click is on the ring edge: start rotate drag (dial style)
                self.dragMode               = "rotate"
                self.rotateDragAnchorAngle  = math.atan2(dx, dz)
                self.rotateDragAnchorLockedY = self.lockedRotationY or 0
                self:log(string.format("Rotate drag start | anchorAngle=%.3f", self.rotateDragAnchorAngle))
            else
                -- Click is inside the ring: move drag
                self.dragMode = "move"
                self.lastHit  = {x = cursor.currentHitX, y = cursor.currentHitY, z = cursor.currentHitZ}
                self:log(string.format("Move drag start | hit=%.3f %.3f %.3f", self.lastHit.x, self.lastHit.y, self.lastHit.z))
                self:applyTransform(self.currentPlaceable, position, {x = 0, y = self.lockedRotationY or 0, z = 0})
            end
        end
    end

    if isUp and button == 1 then
        if self.dragMode ~= nil then
            self:log("Drag ended (" .. tostring(self.dragMode) .. ")")
            self:clearDragState()
        end
    end
end

-- Returns newLockedY, newHoldTimeMs, changed.
-- direction: -1 = clockwise (R key), +1 = counter-clockwise (F key)
local function applyRotateStep(pm, dt, isDown, wasDown, holdTimeMs, direction, position, lockedY)
    if not isDown then return lockedY, 0, false end

    local step    = math.rad(5) * direction
    local changed = false

    if not wasDown then
        lockedY    = lockedY + step
        holdTimeMs = 0
        changed    = true
    else
        holdTimeMs = (holdTimeMs or 0) + dt
        local delay = pm.rotateRepeatDelayMs or 1000
        while holdTimeMs >= delay do
            holdTimeMs = holdTimeMs - delay
            lockedY    = lockedY + step
            changed    = true
        end
    end

    if changed then
        pm.lockedRotationY = lockedY
        pm:applyTransform(pm.currentPlaceable, position, {x = 0, y = lockedY, z = 0})
    end

    return lockedY, holdTimeMs, changed
end

function NXMPR:updateMouseDrag(dt)
    if not self.isActive or self.currentPlaceable == nil or self.constructionScreen == nil then return end

    local position, rotation = self:getCurrentTransform(self.currentPlaceable)
    if position == nil or rotation == nil then return end

    local lockedY = self.lockedRotationY
    if lockedY == nil then
        lockedY = rotation.y or 0
        self.lockedRotationY = lockedY
    end

    local cursor  = self.constructionScreen.cursor
    local changed = false

    if self.pendingRestoreFrames ~= nil and self.pendingRestoreFrames > 0 and self.pendingRestoreTransform ~= nil then
        lockedY = self.pendingRestoreTransform.rotation.y or lockedY
        self:applyTransform(self.currentPlaceable, self.pendingRestoreTransform.position, {x = 0, y = lockedY, z = 0})
        position = {
            x = self.pendingRestoreTransform.position.x,
            y = self.pendingRestoreTransform.position.y,
            z = self.pendingRestoreTransform.position.z
        }
        self.lockedRotationY      = lockedY
        self.pendingRestoreFrames = self.pendingRestoreFrames - 1
    end

    -- Rotate drag: dial-style — turn the ring like a knob
    if self.dragMode == "rotate" and cursor ~= nil
        and cursor.currentHitX ~= nil and cursor.currentHitZ ~= nil
        and self.rotateDragAnchorAngle ~= nil
    then
        local dx = cursor.currentHitX - position.x
        local dz = cursor.currentHitZ - position.z
        if math.abs(dx) > 0.01 or math.abs(dz) > 0.01 then
            local currentAngle = math.atan2(dx, dz)
            local delta        = currentAngle - self.rotateDragAnchorAngle
            -- Wrap delta to -pi..pi so crossing the 0/2pi boundary doesn't flip
            while delta >  math.pi do delta = delta - math.pi * 2 end
            while delta < -math.pi do delta = delta + math.pi * 2 end
            lockedY = (self.rotateDragAnchorLockedY or 0) + delta
            self.lockedRotationY = lockedY
            self:applyTransform(self.currentPlaceable, position, {x = 0, y = lockedY, z = 0})
            changed = true
        end
    end

    -- Move drag
    if self.dragMode == "move" and cursor ~= nil and self.lastHit ~= nil
        and cursor.currentHitX ~= nil and cursor.currentHitZ ~= nil
    then
        local dx = cursor.currentHitX - self.lastHit.x
        local dz = cursor.currentHitZ - self.lastHit.z

        if math.abs(dx) > 0 or math.abs(dz) > 0 then
            local newX = position.x + dx
            local newZ = position.z + dz
            local newY = self:getTerrainHeight(newX, newZ) + self.terrainYOffset
            self:applyTransform(self.currentPlaceable, {x = newX, y = newY, z = newZ}, {x = 0, y = lockedY, z = 0})
            position.x = newX
            position.y = newY
            position.z = newZ
            changed = true
        end

        self.lastHit.x = cursor.currentHitX
        self.lastHit.y = cursor.currentHitY or self.lastHit.y
        self.lastHit.z = cursor.currentHitZ
    end

    -- Height
    local heightStep = 1.5 * (dt / 1000)
    if self:isPageUpPressed() then
        self.terrainYOffset = self.terrainYOffset + heightStep
        local newY = self:getTerrainHeight(position.x, position.z) + self.terrainYOffset
        self:applyTransform(self.currentPlaceable, {x = position.x, y = newY, z = position.z}, {x = 0, y = lockedY, z = 0})
        position.y = newY
        changed = true
    elseif self:isPageDownPressed() then
        self.terrainYOffset = self.terrainYOffset - heightStep
        local newY = self:getTerrainHeight(position.x, position.z) + self.terrainYOffset
        self:applyTransform(self.currentPlaceable, {x = position.x, y = newY, z = position.z}, {x = 0, y = lockedY, z = 0})
        position.y = newY
        changed = true
    end

    -- Rotation via input actions (keyboard R/F)
    local rDown = self:isRotateLeftDown()
    local fDown = self:isRotateRightDown()
    local c1, c2 = false, false

    lockedY, self.rHoldTimeMs, c1 = applyRotateStep(self, dt, rDown, self.prevRDown, self.rHoldTimeMs, -1, position, lockedY)
    lockedY, self.fHoldTimeMs, c2 = applyRotateStep(self, dt, fDown, self.prevFDown, self.fHoldTimeMs,  1, position, lockedY)
    changed = changed or c1 or c2

    self.prevRDown = rDown
    self.prevFDown = fDown

    local resetDown = self:isResetDown()
    if resetDown and not self.prevResetDown then
        self:resetCurrentPlaceable()
        changed = true
    end
    self.prevResetDown = resetDown

    if not changed and math.abs((rotation.y or 0) - lockedY) > 0.0001 then
        self:applyTransform(self.currentPlaceable, position, {x = 0, y = lockedY, z = 0})
    end

    if self:isConfirmPressed() then
        self:stopMoveMode(true)
    elseif self:isCancelPressed() then
        self:stopMoveMode(false)
    end
end
