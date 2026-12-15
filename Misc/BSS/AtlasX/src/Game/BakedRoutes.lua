--[[
    Game/BakedRoutes.lua
    Walk routes worked out once and stored here, so a trip does not have to be
    planned on the spot (the planner takes seconds on a slow device and its answer
    never changes: the map is static). Misc/BSS/tools/BakeRoutes.lua writes this
    list from the planner's own answers (cannon trips, recorded routes and glides
    included) and every route is walked once in the game before it is kept.

    A route starts near `from` and ends near `to`. Movement.walkTo asks
    BakedRoutes.find(start, goal, bees) first; when nothing fits (another start
    or goal, too few bees) the planner runs as before. A route that goes wrong in
    the game falls back to the planner like any other (replan), and the switch
    Config > Movement > Use Baked Routes (vars.walkbaked) turns the table off.

    Step helpers (what the generator writes):
        w(x, y, z)                         walk to
        j(x, y, z, lx, ly, lz)             jump at (x, y, z), landing near (lx, ly, lz)
        c(x, y, z, lx, ly, lz)             fire the Red Cannon standing at (x, y, z), landing (glide) at (lx, ly, lz)
        g(x, y, z, gx, gy, gz)             glide down from (x, y, z) to (gx, gy, gz)
        r(route, index, x, y, z, lx, ly, lz)  a step of a recorded route (Game/RecordedRoutes.lua)
]]

local BakedRoutes = {}

local START_RADIUS = 45 -- studs from `from` that still count as the start (a neighbouring hive slot)
local GOAL_RADIUS = 30

local function v(x, y, z)
    return Vector3.new(x, y, z)
end

local function w(x, y, z)
    return { position = v(x, y, z), jump = false }
end

local function j(x, y, z, lx, ly, lz)
    return { position = v(x, y, z), jump = true, landing = v(lx, ly, lz) }
end

local function c(x, y, z, lx, ly, lz)
    return { position = v(x, y, z), jump = false, transport = "Red Cannon", landing = v(lx, ly, lz) }
end

local function g(x, y, z, gx, gy, gz)
    return { position = v(x, y, z), jump = false, glide = { goal = v(gx, gy, gz) } }
end

local function r(route, index, x, y, z, lx, ly, lz)
    local step = { position = v(x, y, z), jump = lx ~= nil, route = route, routeIndex = index }
    if lx ~= nil then
        step.landing = v(lx, ly, lz)
    end
    return step
end

-- Written by Misc/BSS/tools/BakeRoutes.lua. Empty until the routes are baked and walked.
BakedRoutes.list = {
}

-- A copy of the steps of the baked route for this trip, its name and its length, or nil.
-- `bees` is the hive's bee count (0 when unknown); a route may name `minBees`.
function BakedRoutes.find(start, goal, bees)
    for _, route in ipairs(BakedRoutes.list) do
        if (start - route.from).Magnitude <= START_RADIUS and (goal - route.to).Magnitude <= GOAL_RADIUS
            and not (bees and bees > 0 and bees < (route.minBees or 0)) then
            local steps, length, previous = {}, 0, start
            for index, step in ipairs(route.steps) do
                steps[index] = table.clone(step)
                length += (step.position - previous).Magnitude
                previous = step.position
            end
            -- end exactly at the goal (the last step is where the planner stopped)
            if (previous - goal).Magnitude > 2 then
                table.insert(steps, { position = goal, jump = false })
                length += (goal - previous).Magnitude
            end
            return steps, route.name, length
        end
    end
    return nil
end

BakedRoutes.helpers = { w = w, j = j, c = c, g = g, r = r }

return BakedRoutes
