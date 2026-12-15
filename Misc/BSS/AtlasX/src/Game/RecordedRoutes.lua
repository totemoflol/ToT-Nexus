--[[
    Game/RecordedRoutes.lua
    Routes the owner walked and jumped BY HAND while a recorder logged them
    (2026-12-15, account with 50 bees, Walk speed 33, Jump power 77), for places
    the walk planner cannot find a way to on its own.

    Each route is a macro for Game/WalkPath.lua: when walking alone finds no path
    the planner may use it as an edge from `from` (where it starts) to `to` (where
    it ends). `steps` are root positions in the order they were walked; a step
    with `jump = true` is a take-off ("press jump here and head for `landing`").
    The map is static, so the positions stay valid; if the game changes, the walker
    replans from wherever it stands when a step does not work.

    Pepper climb: Pepper Patch (a plateau at y 120) is reached from the hive row by
    running west to the end of the hive platforms, jumping onto the Black Bear Cave
    wedge, running along the cave roof, then ten jumps up Strong Hill, over the
    35 Bee Gate platform, the 35 Zone and past the Spirit Bear, ending in Pepper
    Patch at (-443, 123, 518). Each jump rises 5 to 17.5 studs (the highest was the
    jump onto the Strong Hill ledge and the one past the Spirit Bear). It needs
    35 bees (the 35 Bee Gate).
]]

local RecordedRoutes = {}

local function step(x, y, z, landing)
    if landing then
        return { position = Vector3.new(x, y, z), jump = true, landing = Vector3.new(landing[1], landing[2], landing[3]) }
    end
    return { position = Vector3.new(x, y, z), jump = false }
end

RecordedRoutes.list = {
    {
        name = "Pepper climb",
        minBees = 35,
        steps = {
            step(-197.1, 5.9, 330.1, { -213.7, 8.9, 332.7 }),
            step(-213.7, 8.9, 332.7),
            step(-215.1, 16.7, 352.3),
            step(-217.0, 17.1, 359.0),
            step(-256.9, 17.1, 359.1),
            step(-266.6, 17.1, 353.6),
            step(-284.2, 17.1, 350.2),
            step(-296.4, 17.1, 349.3, { -310.7, 34.5, 347.6 }),
            step(-310.7, 34.5, 347.6),
            step(-321.2, 32.7, 346.6, { -341.6, 46.7, 348.7 }),
            step(-341.6, 46.7, 348.7),
            step(-349.5, 45.7, 351.3, { -362.5, 50.2, 374.9 }),
            step(-362.5, 50.2, 374.9),
            step(-376.3, 50.0, 387.6),
            step(-396.8, 50.0, 403.5),
            step(-405.1, 50.0, 409.2, { -426.0, 59.4, 421.9 }),
            step(-426.0, 59.4, 421.9),
            step(-427.8, 59.5, 422.2, { -426.2, 71.4, 439.3 }),
            step(-426.2, 71.4, 439.3),
            step(-413.7, 71.5, 445.4),
            step(-395.2, 71.5, 444.2),
            step(-385.6, 71.5, 449.2, { -361.2, 81.4, 457.1 }),
            step(-361.2, 81.4, 457.1),
            step(-356.0, 81.4, 459.3, { -352.2, 98.4, 472.0 }),
            step(-352.2, 98.4, 472.0),
            step(-356.6, 97.8, 477.7),
            step(-372.2, 97.9, 487.2),
            step(-386.7, 97.5, 497.5),
            step(-388.9, 97.5, 499.2, { -407.3, 110.9, 513.4 }),
            step(-407.3, 110.9, 513.4),
            step(-417.7, 111.0, 517.3),
            step(-419.9, 111.0, 517.6, { -443.2, 123.0, 518.3 }),
            step(-443.2, 123.0, 518.3),
        },
    },
    {
        -- Recorded 2026-12-15 with the Route Recorder (4 pieces, 24 steps, 8 jumps, 472 studs, 17 s): from the owner's hive
        -- slot over the BlackBearCave wedge and roof, up Strong Hill (it passes by the 35 Bee Gate instead of over its
        -- platform), through the 35 Zone and past the Spirit Bear into Pepper Patch. minBees is the bee count of the
        -- recording's 35 Zone, kept as a safe limit (the recording was made with 50 bees, so a lower limit is not known).
        name = "Pepper climb direct",
        minBees = 35,
        steps = {
            step(-186.6, 5.9, 332.0),
            step(-191.8, 5.9, 335.0),
            step(-192.7, 5.9, 335.6, { -212.7, 16.2, 347.7 }),
            step(-231.9, 17.1, 359.3),
            step(-251.2, 17.1, 354.7),
            step(-294.3, 17.1, 350.2),
            step(-297.6, 17.1, 349.9, { -312.2, 34.5, 348.4 }),
            step(-315.2, 32.7, 348.1),
            step(-315.3, 32.9, 348.3, { -322.3, 50.7, 358.0 }),
            step(-339.3, 50.0, 380.1),
            step(-330.8, 50.0, 398.8),
            step(-330.3, 50.0, 399.8, { -325.4, 67.9, 413.3 }),
            step(-325.3, 67.9, 414.0),
            step(-325.3, 68.0, 414.1, { -321.3, 83.6, 426.2 }),
            step(-325.9, 81.3, 431.3),
            step(-330.6, 81.4, 436.7),
            step(-340.8, 81.4, 457.1),
            step(-341.6, 81.4, 458.5, { -348.5, 98.9, 471.2 }),
            step(-355.4, 97.7, 481.2),
            step(-392.7, 97.5, 497.1),
            step(-395.3, 97.5, 498.4, { -413.5, 111.7, 507.7 }),
            step(-421.9, 111.0, 512.1),
            step(-424.9, 111.0, 513.6, { -444.8, 124.3, 520.1 }),
            step(-496.9, 123.2, 527.5),
        },
    },
}

return RecordedRoutes
