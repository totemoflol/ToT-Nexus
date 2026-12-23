--[[
    Research/BSS/tools/BakeRoutes.lua
    Writes the entries of Games/BSS/src/Game/BakedRoutes.lua: for every farm
    field, the walk from the hive to it and back, as the planner finds it now (cannon
    trips, recorded routes and glides included), so the game does not have to plan
    them on the spot. Run in the executor, after the test loader has put the Atlas X
    modules in getgenv().AXG (loaded by commit hash; AtlasX_Dev/harness.lua):

        getgenv().AXHASH = "<commit>"
        loadstring(readfile("AtlasX_Dev/harness.lua"))()
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/<commit>/Research/BSS/tools/BakeRoutes.lua"))()

    The text goes to the clipboard and to AtlasX_Recordings/baked-routes.lua. Paste it
    inside BakedRoutes.list, then WALK EVERY ROUTE once in the game (the planner can be
    wrong) before keeping it. Fields with no walking answer (no path) are skipped: the
    game falls back to the planner and the Tween as before.

    The hive spot is the owner's hive slot, HIVE below; change it for another slot.
]]

local G = getgenv().AXG
assert(G and G.req, "Load the Atlas X modules first (getgenv().AXG from the test loader)")

local HIVE = Vector3.new(-186.6, 5.9, 332.0)
local FOLDER = "AtlasX_Recordings"

local WalkPath = G.req("Game/WalkPath")
local Glide = G.req("Game/Glide")
local Movement = G.req("Game/Movement")
local Data = G.req("Game/Data")
local RecordedRoutes = G.req("Game/RecordedRoutes")

local function yieldFn()
    task.wait()
    return true
end

local function num(n)
    return string.format("%.1f", n)
end

local function coords(p)
    return ("%s, %s, %s"):format(num(p.X), num(p.Y), num(p.Z))
end

local function stepText(step)
    local p = step.position
    if step.glide then
        return ("g(%s, %s)"):format(coords(p), coords(step.glide.goal))
    elseif step.transport then
        return ("c(%s, %s)"):format(coords(p), coords(step.landing))
    elseif step.route then
        if step.jump and step.landing then
            return ("r(%q, %d, %s, %s)"):format(step.route, step.routeIndex or 0, coords(p), coords(step.landing))
        end
        return ("r(%q, %d, %s)"):format(step.route, step.routeIndex or 0, coords(p))
    elseif step.jump and step.landing then
        return ("j(%s, %s)"):format(coords(p), coords(step.landing))
    end
    return ("w(%s)"):format(coords(p))
end

-- Bees a route needs: the cannon 25, a recorded route its own minBees.
local function minBeesOf(steps)
    local bees = 0
    for _, step in ipairs(steps) do
        if step.transport then
            bees = math.max(bees, 25)
        end
        if step.route then
            for _, route in ipairs(RecordedRoutes.list) do
                if route.name == step.route then
                    bees = math.max(bees, route.minBees or 0)
                end
            end
        end
    end
    return bees
end

local humanoid = game.Players.LocalPlayer.Character and game.Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
local walkSpeed = humanoid and math.max(humanoid.WalkSpeed, 8) or 33

local lines, skipped, count = {}, {}, 0
for _, field in ipairs(Data.Fields) do
    local zone = workspace.FlowerZones:FindFirstChild(field)
    if zone then
        local fieldSpot = Vector3.new(zone.Position.X, zone.Position.Y + 2.5, zone.Position.Z)
        for _, direction in ipairs({ "to", "from" }) do
            local a, b, name = HIVE, fieldSpot, "hive > " .. field
            if direction == "from" then
                a, b, name = fieldSpot, HIVE, field .. " > hive"
            end
            local ok, steps = pcall(WalkPath.plan, a, b, { transports = Movement.transportsFor(b), yield = yieldFn, fresh = true })
            if ok and steps then
                local okGlide, better = pcall(Glide.shortcuts, a, steps, walkSpeed, yieldFn)
                if okGlide and better then
                    steps = better
                end
                local body = {}
                for _, step in ipairs(steps) do
                    body[#body + 1] = "            " .. stepText(step) .. ","
                end
                lines[#lines + 1] = ("    {\n        name = %q,\n        from = v(%s),\n        to = v(%s),\n        minBees = %d,\n        steps = {\n%s\n        },\n    },"):format(
                    name, coords(a), coords(b), minBeesOf(steps), table.concat(body, "\n"))
                count += 1
            else
                skipped[#skipped + 1] = name .. (ok and " (no path)" or (" (" .. tostring(steps) .. ")"))
            end
        end
    end
end

local text = table.concat(lines, "\n")
if not isfolder(FOLDER) then
    makefolder(FOLDER)
end
writefile(FOLDER .. "/baked-routes.lua", text)
pcall(setclipboard, text)
print(("Baked %d routes (%d characters). Skipped: %s"):format(count, #text, #skipped > 0 and table.concat(skipped, ", ") or "none"))
getgenv().AXBAKED = { text = text, skipped = skipped, count = count }
