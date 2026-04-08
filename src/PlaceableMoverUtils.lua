local NXMPR = PlaceableMover

function NXMPR:t(key)
    if g_i18n ~= nil then return g_i18n:getText(key) end
    return key
end

function NXMPR:log(msg)
    if not self.DEBUG then return end
    Logging.info("[%s] %s", self.MOD_NAME or "PlaceableMover", tostring(msg))
end

function NXMPR:notify(text)
    self:log(text)
end

function NXMPR:cloneTableDeep(value)
    if type(value) ~= "table" then return value end
    if table.clone ~= nil then return table.clone(value, math.huge) end
    local result = {}
    for k, v in pairs(value) do
        result[self:cloneTableDeep(k)] = self:cloneTableDeep(v)
    end
    return result
end

function NXMPR:getTerrainHeight(x, z)
    if g_currentMission ~= nil and g_currentMission.terrainRootNode ~= nil then
        return getTerrainHeightAtWorldPos(g_currentMission.terrainRootNode, x, 0, z)
    end
    return 0
end

function NXMPR:getCurrentTransform(placeable)
    if placeable == nil then return nil, nil end

    if placeable.rootNode ~= nil then
        local x, y, z    = getWorldTranslation(placeable.rootNode)
        local rx, ry, rz = getWorldRotation(placeable.rootNode)
        return {x = x, y = y, z = z}, {x = rx, y = ry, z = rz}
    end

    if placeable.position ~= nil and placeable.rotation ~= nil then
        return
            {x = placeable.position.x or 0, y = placeable.position.y or 0, z = placeable.position.z or 0},
            {x = placeable.rotation.x or 0, y = placeable.rotation.y or 0, z = placeable.rotation.z or 0}
    end

    return nil, nil
end

function NXMPR:copyTransform(position, rotation)
    if position == nil or rotation == nil then return nil end
    return {
        position = {x = position.x or 0, y = position.y or 0, z = position.z or 0},
        rotation = {x = rotation.x or 0, y = rotation.y or 0, z = rotation.z or 0}
    }
end

function NXMPR:storeOriginalTransform(placeable)
    local position, rotation = self:getCurrentTransform(placeable)
    self.originalTransform   = self:copyTransform(position, rotation)
end

function NXMPR:applyTransform(placeable, position, rotation)
    if placeable == nil or position == nil or rotation == nil then return end

    if placeable.rootNode ~= nil then
        setWorldTranslation(placeable.rootNode, position.x or 0, position.y or 0, position.z or 0)
        setWorldRotation(placeable.rootNode, 0, rotation.y or 0, 0)
    elseif placeable.setPreviewPosition ~= nil then
        placeable:setPreviewPosition(position.x or 0, position.y or 0, position.z or 0, 0, rotation.y or 0, 0)
    elseif placeable.position ~= nil and placeable.rotation ~= nil then
        placeable.position.x = position.x or 0
        placeable.position.y = position.y or 0
        placeable.position.z = position.z or 0
        placeable.rotation.x = 0
        placeable.rotation.y = rotation.y or 0
        placeable.rotation.z = 0
        if placeable.initPose ~= nil then placeable:initPose() end
    end

    if placeable.updatePlacementArea ~= nil then
        pcall(function() placeable:updatePlacementArea() end)
    end
end

-- Computes the ring radius for a placeable so the ring always sits outside it.
-- Walks the scene graph, combining each node's world distance from the root with
-- half its shape diagonal, giving the max reach in XZ. Falls back to 5 m minimum.
function NXMPR:getPlaceableRingRadius(placeable)
    local MARGIN    = 2.0
    local MINIMUM   = PlaceableMover.RING_RADIUS or 5.0
    local MAX_DEPTH = 7   -- enough to find structural geometry without visiting decoration detail

    if placeable == nil or placeable.rootNode == nil then return MINIMUM end

    local cx, _, cz = getWorldTranslation(placeable.rootNode)
    local maxR = 0

    local function walk(node, depth)
        if node == nil or depth > MAX_DEPTH then return end

        -- Distance of this node's pivot from the placeable centre in XZ
        local nx, _, nz = getWorldTranslation(node)
        local pivotDist = math.sqrt((nx - cx)^2 + (nz - cz)^2)

        -- If this node is a shape, add half its XZ diagonal as extra reach
        local shapeReach = 0
        if getShapeSize ~= nil then
            local ok, sx, sy, sz = pcall(getShapeSize, node)
            if ok and sx ~= nil and sx > 0 then
                shapeReach = math.sqrt(sx * sx + sz * sz) * 0.5
            end
        end

        local r = pivotDist + shapeReach
        if r > maxR then maxR = r end

        local n = getNumOfChildren(node)
        for i = 0, n - 1 do
            walk(getChildAt(node, i), depth + 1)
        end
    end

    pcall(walk, placeable.rootNode, 0)

    if maxR > 1.0 then
        return math.max(MINIMUM, maxR + MARGIN)
    end

    return MINIMUM
end

function NXMPR:resolveStoreItemForPlaceable(placeable)
    if placeable == nil then return nil end
    if placeable.storeItem ~= nil then return placeable.storeItem end

    if g_storeManager ~= nil and g_storeManager.getItemByXMLFilename ~= nil then
        for _, filename in ipairs({placeable.configFileName, placeable.xmlFilename, placeable.filename}) do
            if filename ~= nil then
                local item = g_storeManager:getItemByXMLFilename(filename)
                if item ~= nil then return item end
            end
        end
    end

    return nil
end

function NXMPR:getOwnerFarmIdSafe(placeable)
    if placeable ~= nil and placeable.getOwnerFarmId ~= nil then
        local ok, farmId = pcall(function() return placeable:getOwnerFarmId() end)
        if ok and farmId ~= nil then return farmId end
    end
    if g_currentMission ~= nil and g_currentMission.getFarmId ~= nil then
        return g_currentMission:getFarmId()
    end
    return AccessHandler ~= nil and AccessHandler.EVERYONE or 0
end
