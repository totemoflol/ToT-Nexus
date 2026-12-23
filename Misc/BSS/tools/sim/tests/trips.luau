-- How long planning a trip takes. PLANNER = "Game/Route" (Tween) or "Game/WalkPath"; try it with
-- FRAME=1/13 CPU_SCALE=1 for the owner's frame rate.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(3)
local Fields = SIM.require("Game/Fields")
local Planner = SIM.require(PLANNER or "Game/Route")
local from = SIM.require("Game/Player").position()
local longest = 0
for _, field in ipairs({ "Sunflower Field", "Rose Field", "Mushroom Field", "Cactus Field" }) do
    local startedAt, result = NOW, nil
    task.spawn(function()
        local route, reason = Planner.plan(from, Fields.center(field) + Vector3.new(0, 3, 0), { fresh = true })
        result = route and #route .. " steps" or tostring(reason)
    end)
    while not result and NOW - startedAt < 40 do
        SIM.step()
        longest = math.max(longest, SIM.frameCpu)
    end
    SIM.print(("%-18s %5.2f s  %s"):format(field, NOW - startedAt, tostring(result)))
end
SIM.print(("longest frame %.0f ms"):format(longest * 1000))
SIM.report()
