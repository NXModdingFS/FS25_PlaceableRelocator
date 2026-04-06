PlaceableMover = {
    MOD_NAME = g_currentModName,
    MOD_DIR  = g_currentModDirectory,
    DEBUG    = false,

    isInstalled     = false,
    isActive        = false,
    constructionScreen  = nil,
    currentPlaceable    = nil,
    originalTransform   = nil,
    terrainYOffset      = 0,
    RING_RADIUS         = 5.0,
    RING_HIT_TOLERANCE  = 1.5,

    dragMode            = nil,
    lastHit             = nil,
    mousePosX           = nil,
    mousePosY           = nil,
    lockedRotationY     = nil,

    rotateDragAnchorAngle   = nil,
    rotateDragAnchorLockedY = nil,

    prevRDown           = false,
    prevFDown           = false,
    prevResetDown       = false,
    rotateRepeatDelayMs = 1000,
    rHoldTimeMs         = 0,
    fHoldTimeMs         = 0,

    pendingRestoreFrames    = 0,
    pendingRestoreTransform = nil,

    dialogHookInstalled      = false,
    constructionHookInstalled = false,
    helpEventsRegistered     = false,
    helpInputBinding         = nil,

    pendingGroundRefreshes       = {},
    originalGroundAreas          = nil,
    originalGroundRestoreTargets = nil
}

local NXMPR = PlaceableMover

addModEventListener(NXMPR)
