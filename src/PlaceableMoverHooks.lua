local NXMPR = PlaceableMover

function NXMPR:handleMoveButtonClick(dialog)
    if dialog == nil then return end

    local placeable = dialog.placeable
    local supported, reasonKey = self:isMoveSupported(placeable)
    if not supported then
        self:notify(self:t(reasonKey or "nxmpr_unsupported"))
        return
    end

    local snapshotPosition, snapshotRotation = self:getCurrentTransform(placeable)
    local transformSnapshot = self:copyTransform(snapshotPosition, snapshotRotation)
    self:log(string.format(
        "Move button clicked | placeable=%s | rootNode=%s | hasSetPreview=%s",
        tostring(placeable),
        tostring(placeable ~= nil and placeable.rootNode or nil),
        tostring(placeable ~= nil and placeable.setPreviewPosition ~= nil)))

    if placeable ~= nil and placeable.rootNode ~= nil then
        local lx, ly, lz = getTranslation(placeable.rootNode)
        local wx, wy, wz = getWorldTranslation(placeable.rootNode)
        self:log(string.format("Transform snapshot | local=%.3f %.3f %.3f | world=%.3f %.3f %.3f", lx, ly, lz, wx, wy, wz))
    end

    if dialog.onClickBack ~= nil then dialog:onClickBack() end

    self:startMoveMode(placeable, transformSnapshot)
end

function NXMPR:installDialogHook()
    if self.dialogHookInstalled then return end
    self.dialogHookInstalled = true

    PlaceableInfoDialog.onClickMovePlaceable = function(dialog, ...)
        NXMPR:handleMoveButtonClick(dialog)
    end

    PlaceableInfoDialog.setPlaceable = Utils.prependedFunction(PlaceableInfoDialog.setPlaceable, function(dialog, placeable, ...)
        NXMPR:refreshMoveButton(dialog, placeable)
    end)
end

function NXMPR:installConstructionHooks()
    if self.constructionHookInstalled then return end
    self.constructionHookInstalled = true

    ConstructionScreen.mouseEvent = Utils.overwrittenFunction(ConstructionScreen.mouseEvent,
        function(screen, superFunc, posX, posY, isDown, isUp, button, eventUsed, ...)
            NXMPR.constructionScreen = screen
            if NXMPR.isActive then
                local result = superFunc(screen, posX, posY, isDown, isUp, button, eventUsed, ...)
                NXMPR:handleMouseEvent(screen, posX, posY, isDown, isUp, button, eventUsed)

                if NXMPR.currentPlaceable ~= nil and NXMPR.lockedRotationY ~= nil then
                    local p, _ = NXMPR:getCurrentTransform(NXMPR.currentPlaceable)
                    if p ~= nil then
                        NXMPR:applyTransform(NXMPR.currentPlaceable, p, {x = 0, y = NXMPR.lockedRotationY, z = 0})
                    end
                end
                return true
            end
            return superFunc(screen, posX, posY, isDown, isUp, button, eventUsed, ...)
        end)

    ConstructionScreen.draw = Utils.appendedFunction(ConstructionScreen.draw, function(screen, ...)
        NXMPR.constructionScreen = screen
        if NXMPR.isActive then NXMPR:draw() end
    end)

    ConstructionScreen.setBrush = Utils.appendedFunction(ConstructionScreen.setBrush, function(screen, ...)
        NXMPR.constructionScreen = screen
        if NXMPR.isActive then NXMPR:stopMoveMode(false) end
    end)

    ConstructionScreen.onButtonMenuBack = Utils.overwrittenFunction(ConstructionScreen.onButtonMenuBack,
        function(screen, superFunc, ...)
            NXMPR.constructionScreen = screen
            if NXMPR.isActive then
                NXMPR:stopMoveMode(false)
                return
            end
            return superFunc(screen, ...)
        end)
end

function NXMPR:installHooksIfReady()
    if self.isInstalled then return end
    if ConstructionScreen == nil or PlaceableInfoDialog == nil then return end

    self:installDialogHook()
    self:installConstructionHooks()
    self.isInstalled = true
    self:log("Hooks installed")
end
