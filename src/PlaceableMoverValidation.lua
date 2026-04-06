local NXMPR = PlaceableMover

local ANIMAL_KEYWORDS   = {"animal", "husbandry", "pasture", "coop"}
local ANIMAL_TYPES      = {"cow", "sheep", "pig", "horse", "chicken", "goat"}
local ANIMAL_STRUCTURES = {"barn", "stable", "pen"}

function NXMPR:containsAnimalPenHint(value)
    if value == nil then return false end
    local s = tostring(value):lower()

    for _, kw in ipairs(ANIMAL_KEYWORDS) do
        if string.find(s, kw) ~= nil then return true end
    end

    local hasType, hasStructure = false, false
    for _, t  in ipairs(ANIMAL_TYPES)      do if string.find(s, t)  ~= nil then hasType      = true; break end end
    for _, st in ipairs(ANIMAL_STRUCTURES) do if string.find(s, st) ~= nil then hasStructure = true; break end end
    return hasType and hasStructure
end

function NXMPR:isAnimalPenPlaceable(placeable)
    if placeable == nil then return false end

    if placeable.getHusbandry ~= nil or placeable.husbandry ~= nil or placeable.husbandries ~= nil then return true end
    if placeable.spec_husbandry ~= nil or placeable.spec_animalHusbandry ~= nil or placeable.spec_animals ~= nil then return true end

    local mt = getmetatable(placeable)
    if mt ~= nil then
        if self:containsAnimalPenHint(mt.__name) then return true end
        if type(mt.__index) == "table" and self:containsAnimalPenHint(mt.__index.className) then return true end
    end

    if self:containsAnimalPenHint(placeable.className)
        or self:containsAnimalPenHint(placeable.typeName)
        or self:containsAnimalPenHint(placeable.customEnvironment)
    then
        return true
    end

    for _, value in ipairs({placeable.configFileName, placeable.xmlFilename, placeable.filename, placeable.husbandryFilename}) do
        if self:containsAnimalPenHint(value) then return true end
    end

    return false
end

function NXMPR:hasMovableTransform(placeable)
    return placeable ~= nil
        and (placeable.rootNode ~= nil
            or placeable.setPreviewPosition ~= nil
            or (placeable.position ~= nil and placeable.rotation ~= nil))
end

function NXMPR:isMoveSupported(placeable)
    if not self:hasMovableTransform(placeable) then return false, "nxmpr_unsupported" end
    if self:isAnimalPenPlaceable(placeable)    then return false, "nxmpr_animal_pen_blocked" end
    return true, nil
end
