local NXMPR = PlaceableMover

function NXMPR:updateBackText(forceDefault)
    if self.constructionScreen == nil then return end

    local eventId = self.constructionScreen.backButtonEvent
    if eventId == nil or self.constructionScreen.inputManager == nil then return end

    local text = self:t("nxmpr_cancel_back")
    if forceDefault then
        if g_i18n ~= nil and g_i18n.hasText ~= nil and g_i18n:hasText("input_CONSTRUCTION_EXIT") then
            text = g_i18n:getText("input_CONSTRUCTION_EXIT")
        elseif g_i18n ~= nil and g_i18n.hasText ~= nil and g_i18n:hasText("button_back") then
            text = g_i18n:getText("button_back")
        else
            text = "Back"
        end
    end

    self.constructionScreen.inputManager:setActionEventText(eventId, text)
end

function NXMPR:noopAction() end

function NXMPR:unregisterHelpActionEvents()
    local inputBinding = self.helpInputBinding
        or (self.constructionScreen ~= nil and self.constructionScreen.inputManager)
        or g_inputBinding

    if inputBinding ~= nil and inputBinding.removeActionEventsByTarget ~= nil then
        inputBinding:removeActionEventsByTarget(self)
    end

    self.helpEventsRegistered   = false
    self.helpInputBinding       = nil
    self.pendingGroundRefreshes = {}
end

function NXMPR:registerHelpActionEvents()
    self:unregisterHelpActionEvents()

    local inputBinding = (self.constructionScreen ~= nil and self.constructionScreen.inputManager) or g_inputBinding
    if inputBinding == nil or inputBinding.registerActionEvent == nil then
        self:log("Could not register move mode help controls: no input binding available")
        return
    end

    local actions = {
        {name = InputAction.PM_MOVE_HEIGHT_UP,   text = self:t("nxmpr_help_height_up")},
        {name = InputAction.PM_MOVE_HEIGHT_DOWN, text = self:t("nxmpr_help_height_down")},
        {name = InputAction.PM_ROTATE_LEFT,      text = self:t("nxmpr_help_rotate_left")},
        {name = InputAction.PM_ROTATE_RIGHT,     text = self:t("nxmpr_help_rotate_right")},
        {name = InputAction.PM_RESET,            text = self:t("nxmpr_help_reset")},
        {name = InputAction.PM_CONFIRM,          text = self:t("nxmpr_help_confirm")}
    }

    for _, action in ipairs(actions) do
        if action.name ~= nil then
            local ok, eventId = inputBinding:registerActionEvent(action.name, self, self.noopAction, false, true, false, true)
            if ok and eventId ~= nil then
                if inputBinding.setActionEventText          ~= nil then inputBinding:setActionEventText(eventId, action.text) end
                if inputBinding.setActionEventTextVisibility ~= nil then inputBinding:setActionEventTextVisibility(eventId, true) end
                if inputBinding.setActionEventTextPriority   ~= nil then inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH) end
            end
        end
    end

    self.helpInputBinding     = inputBinding
    self.helpEventsRegistered = true
    self:log("Move mode help controls registered")
end

function NXMPR:drawMarker()
    if not self.isActive or self.currentPlaceable == nil or drawDebugLine == nil then return end

    local position, _ = self:getCurrentTransform(self.currentPlaceable)
    if position == nil then return end

    local y     = self:getTerrainHeight(position.x, position.z) + 0.15
    local pulse = g_time ~= nil and (1.4 + math.sin(g_time / 180) * 0.2) or 1.4

    local r, g, b = 1, 0.95, 0.2
    drawDebugLine(position.x - pulse, y, position.z, r, g, b, position.x + pulse, y, position.z, r, g, b)
    drawDebugLine(position.x, y, position.z - pulse, r, g, b, position.x, y, position.z + pulse, r, g, b)
    drawDebugLine(position.x, y, position.z, r, g, b, position.x, y + 1.5, position.z, r, g, b)
end

function NXMPR:drawRotationRing()
    if not self.isActive or self.currentPlaceable == nil or drawDebugLine == nil then return end

    local position, _ = self:getCurrentTransform(self.currentPlaceable)
    if position == nil then return end

    local rotY   = self.lockedRotationY or 0
    local origY  = (self.originalTransform ~= nil) and (self.originalTransform.rotation.y or 0) or rotY
    local y      = self:getTerrainHeight(position.x, position.z) + 0.15
    local radius = self.ringRadius or PlaceableMover.RING_RADIUS or 5.0

    -- Compute signed delta, clamped to -180..180
    local delta = rotY - origY
    while delta >  math.pi do delta = delta - math.pi * 2 end
    while delta < -math.pi do delta = delta + math.pi * 2 end

    -- Base ring (white, dimmer)
    local rr, rg, rb = 0.55, 0.55, 0.55
    local segments   = 48
    for i = 0, segments - 1 do
        local a1 = (i       / segments) * math.pi * 2
        local a2 = ((i + 1) / segments) * math.pi * 2
        drawDebugLine(
            position.x + math.sin(a1) * radius, y, position.z + math.cos(a1) * radius, rr, rg, rb,
            position.x + math.sin(a2) * radius, y, position.z + math.cos(a2) * radius, rr, rg, rb)
    end

    -- Rotation arc (cyan) swept from original facing to current facing
    if math.abs(delta) > 0.005 then
        local arcSegs = math.max(2, math.floor(math.abs(delta) / (math.pi / 36)))
        local ar, ag, ab = 0.2, 0.9, 1.0
        for i = 0, arcSegs - 1 do
            local a1 = origY + delta * (i       / arcSegs)
            local a2 = origY + delta * ((i + 1) / arcSegs)
            drawDebugLine(
                position.x + math.sin(a1) * radius, y, position.z + math.cos(a1) * radius, ar, ag, ab,
                position.x + math.sin(a2) * radius, y, position.z + math.cos(a2) * radius, ar, ag, ab)
        end
        -- Radial line marking original direction (cyan, faint)
        drawDebugLine(
            position.x, y, position.z, ar, ag, ab,
            position.x + math.sin(origY) * radius, y, position.z + math.cos(origY) * radius, ar, ag, ab)
    end

    -- Direction line: current facing (white, solid)
    drawDebugLine(
        position.x, y, position.z, 1, 1, 1,
        position.x + math.sin(rotY) * radius, y, position.z + math.cos(rotY) * radius, 1, 1, 1)

    -- Tick marks at 90° intervals (relative to current rotation)
    for i = 0, 3 do
        local a      = rotY + i * math.pi * 0.5
        local ox, oz = math.sin(a), math.cos(a)
        drawDebugLine(
            position.x + ox * radius * 0.84, y, position.z + oz * radius * 0.84, 0.7, 0.7, 0.7,
            position.x + ox * radius,         y, position.z + oz * radius,         0.7, 0.7, 0.7)
    end

    -- Drag handle: small yellow ring at the tip of the direction line
    -- Shows the player where to click-and-drag to rotate
    local hx       = position.x + math.sin(rotY) * radius
    local hz       = position.z + math.cos(rotY) * radius
    local hr, hg, hb = 1.0, 0.85, 0.0
    local handleR  = 0.45
    local hSegs    = 10
    local isGrabbed = self.dragMode == "rotate"
    if isGrabbed then hr, hg, hb = 1.0, 0.4, 0.0 end  -- orange when held
    for i = 0, hSegs - 1 do
        local a1 = (i       / hSegs) * math.pi * 2
        local a2 = ((i + 1) / hSegs) * math.pi * 2
        drawDebugLine(
            hx + math.sin(a1) * handleR, y, hz + math.cos(a1) * handleR, hr, hg, hb,
            hx + math.sin(a2) * handleR, y, hz + math.cos(a2) * handleR, hr, hg, hb)
    end

    -- Degree label floating above the placeable
    if renderText ~= nil and project ~= nil then
        local degDelta  = delta * (180 / math.pi)
        local label
        if math.abs(degDelta) < 0.5 then
            label = "0°"
        elseif degDelta > 0 then
            label = string.format("+%.0f°", degDelta)
        else
            label = string.format("%.0f°", degDelta)
        end

        local sx, sy, sz = project(position.x, position.y + 3.5, position.z)
        if sz > 0 and sz < 1 then
            if setTextAlignment ~= nil then setTextAlignment(RenderText.ALIGN_CENTER) end
            if setTextColor     ~= nil then setTextColor(0.2, 0.9, 1.0, 1.0) end
            renderText(sx, sy, 0.020, label)
            if setTextColor     ~= nil then setTextColor(1, 1, 1, 1) end
            if setTextAlignment ~= nil then setTextAlignment(RenderText.ALIGN_LEFT) end
        end
    end
end

function NXMPR:draw()
    if not self.isActive then return end
    self:drawMarker()
    self:drawRotationRing()
end

function NXMPR:createMoveButton(dialog)
    if dialog == nil or dialog.pmMoveButton ~= nil then return end

    local prefab = dialog.renameButton or dialog.sellButton
    if prefab == nil then
        self:log("No suitable prefab button found in PlaceableInfoDialog")
        return
    end

    local button = prefab:clone(prefab.parent)
    button:setVisible(false)
    button:setText(self:t("nxmpr_move_button"))
    button:setCallback("onClickCallback", "onClickMovePlaceable")
    if button.setInputAction ~= nil and InputAction ~= nil and InputAction.MENU_EXTRA_1 ~= nil then
        button:setInputAction(InputAction.MENU_EXTRA_1)
    end

    dialog.pmMoveButton = button
    if button.parent ~= nil then button.parent:invalidateLayout() end

    self:log("Move button created")
end

function NXMPR:refreshMoveButton(dialog, placeable)
    self:createMoveButton(dialog)
    if dialog ~= nil and dialog.pmMoveButton ~= nil then
        dialog.pmMoveButton:setText(self:t("nxmpr_move_button"))
        local supported = placeable ~= nil and select(1, self:isMoveSupported(placeable)) or false
        dialog.pmMoveButton:setVisible(supported)
        if dialog.pmMoveButton.parent ~= nil then dialog.pmMoveButton.parent:invalidateLayout() end
    end
end
