local NXMPR = PlaceableMover

function NXMPR:startMoveMode(placeable, initialTransform)
    local supported, reasonKey = self:isMoveSupported(placeable)
    if not supported then
        self:notify(self:t(reasonKey or "nxmpr_unsupported"))
        return
    end

    self.currentPlaceable = placeable

    if initialTransform ~= nil then
        self.originalTransform = self:copyTransform(initialTransform.position, initialTransform.rotation)
    else
        self:storeOriginalTransform(placeable)
    end

    if self.originalTransform == nil then
        self.currentPlaceable = nil
        self:notify(self:t("nxmpr_unsupported"))
        return
    end

    local pos = self.originalTransform.position
    self.terrainYOffset  = pos.y - self:getTerrainHeight(pos.x, pos.z)
    self.lockedRotationY = self.originalTransform.rotation.y or 0

    self.originalGroundAreas          = self:captureGroundAreas(placeable)
    self.originalGroundRestoreTargets = self:captureGroundRestoreTargets(self.originalGroundAreas)

    self:applyTransform(placeable, self.originalTransform.position, self.originalTransform.rotation)

    self.prevRDown           = false
    self.prevFDown           = false
    self.prevResetDown       = false
    self.rHoldTimeMs         = 0
    self.fHoldTimeMs         = 0
    self.pendingRestoreFrames    = 24
    self.pendingRestoreTransform = self:copyTransform(self.originalTransform.position, self.originalTransform.rotation)

    if placeable.removeFromPhysics ~= nil then
        pcall(function() placeable:removeFromPhysics() end)
    end

    self.ringRadius = self:getPlaceableRingRadius(placeable)

    self.isActive = true
    self:clearDragState()
    self:updateBackText(false)
    self:registerHelpActionEvents()
    self:log(string.format(
        "Move mode started | rootNode=%s | worldX=%.3f worldY=%.3f worldZ=%.3f | worldRy=%.3f",
        tostring(placeable.rootNode), pos.x, pos.y, pos.z, self.originalTransform.rotation.y))
end

function NXMPR:stopMoveMode(confirm)
    local confirmedTransform = nil

    if self.currentPlaceable ~= nil and not confirm and self.originalTransform ~= nil then
        self:applyTransform(self.currentPlaceable, self.originalTransform.position, self.originalTransform.rotation)
        self:notify(self:t("nxmpr_cancelled"))
    elseif self.currentPlaceable ~= nil and confirm then
        local position, rotation = self:getCurrentTransform(self.currentPlaceable)
        confirmedTransform = self:copyTransform(position, rotation)
        self:notify(self:t("nxmpr_confirmed"))
    end

    if self.currentPlaceable ~= nil and self.currentPlaceable.addToPhysics ~= nil then
        pcall(function() self.currentPlaceable:addToPhysics() end)
    end

    local confirmedPlaceable = self.currentPlaceable

    self.isActive            = false
    self.currentPlaceable    = nil
    self.originalTransform   = nil
    self.terrainYOffset      = 0
    self.lockedRotationY     = nil
    self.prevRDown           = false
    self.prevFDown           = false
    self.prevResetDown       = false
    self.rHoldTimeMs         = 0
    self.fHoldTimeMs         = 0
    self.pendingRestoreFrames    = 0
    self.pendingRestoreTransform = nil
    self.ringRadius              = nil

    self:clearDragState()
    self:updateBackText(true)
    self:unregisterHelpActionEvents()

    self.originalGroundAreas          = nil
    self.originalGroundRestoreTargets = nil

    if confirm and confirmedPlaceable ~= nil and confirmedTransform ~= nil then
        self:restoreOriginalGroundState()
        self:requestGroundRefresh(confirmedPlaceable, confirmedTransform.position, confirmedTransform.rotation)
    end
end

function NXMPR:loadMap(_)
    self.isInstalled               = false
    self.isActive                  = false
    self.constructionScreen        = nil
    self.currentPlaceable          = nil
    self.originalTransform         = nil
    self.terrainYOffset            = 0
    self.lockedRotationY           = nil
    self.prevRDown                 = false
    self.prevFDown                 = false
    self.prevResetDown             = false
    self.rHoldTimeMs               = 0
    self.fHoldTimeMs               = 0
    self.pendingRestoreFrames      = 0
    self.pendingRestoreTransform   = nil
    self.dialogHookInstalled       = false
    self.constructionHookInstalled = false
    self.helpEventsRegistered      = false
    self.helpInputBinding          = nil
    self.originalGroundAreas       = nil
    self.originalGroundRestoreTargets = nil
    self:clearDragState()
end

function NXMPR:deleteMap()
    if self.isActive then
        self:stopMoveMode(false)
    else
        self:unregisterHelpActionEvents()
    end
end

function NXMPR:update(dt)
    if not self.isInstalled then self:installHooksIfReady() end
    self:updateMouseDrag(dt)
end
