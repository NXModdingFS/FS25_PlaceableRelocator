local NXMPR = PlaceableMover

function NXMPR:captureGroundAreas(placeable)
    local captured = {}
    if placeable == nil then return captured end

    for _, collection in pairs({placeable.clearAreas, placeable.levelAreas, placeable.rampAreas}) do
        if type(collection) == "table" then
            for _, area in pairs(collection) do
                if area ~= nil and area.start ~= nil and area.width ~= nil and area.height ~= nil then
                    local x,  _, z  = getWorldTranslation(area.start)
                    local x1, _, z1 = getWorldTranslation(area.width)
                    local x2, _, z2 = getWorldTranslation(area.height)
                    table.insert(captured, {x = x, z = z, x1 = x1, z1 = z1, x2 = x2, z2 = z2})
                end
            end
        end
    end

    return captured
end

function NXMPR:getGroundTypeMapData()
    local mission = g_currentMission
    if mission == nil then return nil, nil, nil end

    if mission.fieldGroundSystem ~= nil
        and mission.fieldGroundSystem.getDensityMapData ~= nil
        and FieldDensityMap ~= nil
        and FieldDensityMap.GROUND_TYPE ~= nil
    then
        local mapId, firstChannel, numChannels = mission.fieldGroundSystem:getDensityMapData(FieldDensityMap.GROUND_TYPE)
        if mapId ~= nil then return mapId, firstChannel or 0, numChannels or 0 end
    end

    if mission.terrainDetailId ~= nil
        and mission.terrainDetailTypeFirstChannel ~= nil
        and mission.terrainDetailTypeNumChannels ~= nil
    then
        return mission.terrainDetailId, mission.terrainDetailTypeFirstChannel, mission.terrainDetailTypeNumChannels
    end

    return nil, nil, nil
end

function NXMPR:getAreaSamplePoints(area)
    local points = {}
    if area == nil then return points end

    local wx = (area.x1 or 0) - (area.x or 0)
    local wz = (area.z1 or 0) - (area.z or 0)
    local hx = (area.x2 or 0) - (area.x or 0)
    local hz = (area.z2 or 0) - (area.z or 0)

    local wLen = math.sqrt(wx * wx + wz * wz)
    local hLen = math.sqrt(hx * hx + hz * hz)
    if wLen < 0.001 or hLen < 0.001 then return points end

    local ux, uz = wx / wLen, wz / wLen
    local vx, vz = hx / hLen, hz / hLen

    local baseOffset = math.max(wLen, hLen) * 0.35
    local offset     = math.max(2.5, math.min(baseOffset, 8.0))

    local x3 = (area.x1 or 0) + hx
    local z3 = (area.z1 or 0) + hz
    local cx = ((area.x or 0) + (area.x1 or 0) + (area.x2 or 0) + x3) * 0.25
    local cz = ((area.z or 0) + (area.z1 or 0) + (area.z2 or 0) + z3) * 0.25

    local function add(px, pz) table.insert(points, {x = px, z = pz}) end

    local halfW    = wLen * 0.5 + offset
    local halfH    = hLen * 0.5 + offset
    local quarterW = wLen * 0.25 + offset * 0.6
    local quarterH = hLen * 0.25 + offset * 0.6

    add(cx + ux * halfW,  cz + uz * halfW)
    add(cx - ux * halfW,  cz - uz * halfW)
    add(cx + vx * halfH,  cz + vz * halfH)
    add(cx - vx * halfH,  cz - vz * halfH)

    add(cx + ux * halfW  + vx * halfH,  cz + uz * halfW  + vz * halfH)
    add(cx + ux * halfW  - vx * halfH,  cz + uz * halfW  - vz * halfH)
    add(cx - ux * halfW  + vx * halfH,  cz - uz * halfW  + vz * halfH)
    add(cx - ux * halfW  - vx * halfH,  cz - uz * halfW  - vz * halfH)

    add(cx + ux * quarterW + vx * halfH,  cz + uz * quarterW + vz * halfH)
    add(cx - ux * quarterW + vx * halfH,  cz - uz * quarterW + vz * halfH)
    add(cx + ux * quarterW - vx * halfH,  cz + uz * quarterW - vz * halfH)
    add(cx - ux * quarterW - vx * halfH,  cz - uz * quarterW - vz * halfH)

    add(cx + ux * halfW  + vx * quarterH, cz + uz * halfW  + vz * quarterH)
    add(cx + ux * halfW  - vx * quarterH, cz + uz * halfW  - vz * quarterH)
    add(cx - ux * halfW  + vx * quarterH, cz - uz * halfW  + vz * quarterH)
    add(cx - ux * halfW  - vx * quarterH, cz - uz * halfW  - vz * quarterH)

    return points
end

function NXMPR:sampleDominantGroundType(area, mapId, firstChannel, numChannels)
    if area == nil or mapId == nil or numChannels == nil or numChannels <= 0 then return nil end

    local counts    = {}
    local bestValue = nil
    local bestCount = -1
    local mask      = 2 ^ numChannels - 1

    for _, point in ipairs(self:getAreaSamplePoints(area)) do
        local y           = self:getTerrainHeight(point.x, point.z)
        local densityBits = getDensityAtWorldPos(mapId, point.x, y, point.z)
        local groundType  = bitAND(bitShiftRight(densityBits or 0, firstChannel or 0), mask)
        counts[groundType] = (counts[groundType] or 0) + 1
        if counts[groundType] > bestCount then
            bestCount = counts[groundType]
            bestValue = groundType
        end
    end

    return bestValue
end

function NXMPR:captureGroundRestoreTargets(areas)
    local targets = {}
    if areas == nil or #areas == 0 then return targets end

    local mapId, firstChannel, numChannels = self:getGroundTypeMapData()
    if mapId == nil or numChannels == nil or numChannels <= 0 then return targets end

    for index, area in ipairs(areas) do
        local groundType = self:sampleDominantGroundType(area, mapId, firstChannel, numChannels)
        if groundType ~= nil then
            targets[index] = {groundType = groundType, mapId = mapId, firstChannel = firstChannel, numChannels = numChannels}
            self:log(string.format("Captured restore target | area=%d | groundType=%s", index, tostring(groundType)))
        end
    end

    return targets
end

function NXMPR:restoreOriginalGroundState()
    local areas   = self.originalGroundAreas
    local targets = self.originalGroundRestoreTargets

    if areas == nil or #areas == 0 then
        self:log("Old ground restore skipped: no captured ground areas")
        return false
    end
    if targets == nil or next(targets) == nil then
        self:log("Old ground restore skipped: no captured restore targets")
        return false
    end

    local restoredAny = false

    for index, area in ipairs(areas) do
        local target = targets[index]
        if target ~= nil and target.groundType ~= nil then
            local x, z, widthX, widthZ, heightX, heightZ
            if MathUtil ~= nil and MathUtil.getXZWidthAndHeight ~= nil then
                x, z, widthX, widthZ, heightX, heightZ = MathUtil.getXZWidthAndHeight(
                    area.x, area.z, area.x1, area.z1, area.x2, area.z2)
            else
                x, z         = area.x, area.z
                widthX, widthZ   = (area.x1 or 0) - (area.x or 0), (area.z1 or 0) - (area.z or 0)
                heightX, heightZ = (area.x2 or 0) - (area.x or 0), (area.z2 or 0) - (area.z or 0)
            end

            local ok, changedPixels = pcall(function()
                return setDensityParallelogram(
                    target.mapId, x, z, widthX, widthZ, heightX, heightZ,
                    target.firstChannel, target.numChannels, target.groundType)
            end)

            if ok then
                restoredAny = true
                self:log(string.format("Old ground restore | area=%d | groundType=%s | pixels=%s",
                    index, tostring(target.groundType), tostring(changedPixels)))
            else
                self:log(string.format("Old ground restore failed | area=%d", index))
            end
        end
    end

    return restoredAny
end

function NXMPR:requestGroundRefresh(placeable, position, rotation)
    if placeable == nil or position == nil or rotation == nil then return false end

    if PlaceableLoadingData == nil then
        self:log("Ground refresh skipped: PlaceableLoadingData unavailable")
        self:notify(self:t("nxmpr_terrain_refresh_failed"))
        return false
    end

    local storeItem = self:resolveStoreItemForPlaceable(placeable)
    if storeItem == nil then
        self:log("Ground refresh skipped: no store item found for selected placeable")
        self:notify(self:t("nxmpr_terrain_refresh_failed"))
        return false
    end

    local data = PlaceableLoadingData.new()
    if data == nil then
        self:log("Ground refresh skipped: could not create PlaceableLoadingData")
        self:notify(self:t("nxmpr_terrain_refresh_failed"))
        return false
    end

    data:setStoreItem(storeItem)
    data:setOwnerFarmId(self:getOwnerFarmIdSafe(placeable))
    data:setPosition(position.x, position.y, position.z)
    data:setRotation(0, rotation.y or 0, 0)
    data:setIsSaved(false)
    data:setIsRegistered(false)

    if data.setConfigurations      ~= nil then data:setConfigurations(self:cloneTableDeep(placeable.configurations)) end
    if data.setBoughtConfigurations ~= nil then data:setBoughtConfigurations(self:cloneTableDeep(placeable.boughtConfigurations)) end
    if data.setConfigurationData   ~= nil then data:setConfigurationData(self:cloneTableDeep(placeable.configurationData)) end

    local refreshId = tostring(g_time or os.time()) .. "_" .. tostring(math.random(1000, 9999))
    self.pendingGroundRefreshes[refreshId] = {active = true, storeItem = storeItem.xmlFilename or tostring(storeItem)}

    self:notify(self:t("nxmpr_terrain_refresh_started"))
    self:log(string.format("Ground refresh requested | id=%s | xml=%s | pos=%.3f %.3f %.3f | rotY=%.3f",
        refreshId, tostring(storeItem.xmlFilename), position.x or 0, position.y or 0, position.z or 0, rotation.y or 0))

    local function callback(_, loadedPlaceable, placeableLoadingState, args)
        self.pendingGroundRefreshes[args.refreshId] = nil

        if placeableLoadingState ~= nil and PlaceableLoadingState ~= nil
            and placeableLoadingState ~= PlaceableLoadingState.OK
        then
            self:log(string.format("Ground refresh failed | id=%s | state=%s", args.refreshId, tostring(placeableLoadingState)))
            self:notify(self:t("nxmpr_terrain_refresh_failed"))
            if loadedPlaceable ~= nil then pcall(function() loadedPlaceable:delete(true) end) end
            return
        end

        if loadedPlaceable == nil then
            self:log(string.format("Ground refresh failed | id=%s | no loaded placeable returned", args.refreshId))
            self:notify(self:t("nxmpr_terrain_refresh_failed"))
            return
        end

        local finalizeOk, finalizeErr = pcall(function() loadedPlaceable:finalizePlacement() end)
        if not finalizeOk then
            self:log(string.format("Ground refresh finalize failed | id=%s | err=%s", args.refreshId, tostring(finalizeErr)))
        end

        local deleteOk, deleteErr = pcall(function() loadedPlaceable:delete(true) end)
        if not deleteOk then
            self:log(string.format("Ground refresh cleanup warning | id=%s | err=%s", args.refreshId, tostring(deleteErr)))
        end

        if finalizeOk then
            self:notify(self:t("nxmpr_terrain_refresh_done"))
            self:log(string.format("Ground refresh completed | id=%s | xml=%s", args.refreshId, tostring(args.xmlFilename)))
        else
            self:notify(self:t("nxmpr_terrain_refresh_failed"))
        end
    end

    data:load(callback, nil, {refreshId = refreshId, xmlFilename = storeItem.xmlFilename})
    return true
end
