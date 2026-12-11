--[[
    Game/Tokens.lua
    Collectible targets on a field: tokens, bubbles, flames and clouds.

    Each provider returns a list of BaseParts. Add a provider to `Providers`
    to farm a new kind of target; Autofarm checks the providers enabled by
    its settings (autofarm.farmtokens, farmbubbles, ...).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Fields = require("Game/Fields")

local Tokens = {}

local function visible(part)
    if not part:IsA("BasePart") or not part.Parent then
        return false
    end
    if part.Transparency >= 0.9 then
        return false
    end
    local decal = part:FindFirstChild("FrontDecal")
    if decal and decal.Transparency >= 0.9 then
        return false -- collected token fading out
    end
    return true
end

local function partsIn(container, filter)
    local parts = {}
    if not container then
        return parts
    end
    for _, child in ipairs(container:GetChildren()) do
        local part = child:IsA("BasePart") and child or child:FindFirstChildWhichIsA("BasePart")
        if part and (not filter or filter(child)) and visible(part) then
            table.insert(parts, part)
        end
    end
    return parts
end

Tokens.Providers = {
    -- Tokens dropped by bees and abilities.
    tokens = function()
        return partsIn(workspace:FindFirstChild("Collectibles"))
    end,
    -- Bubbles on the field (Bubble Bee / Bubble Bloat).
    bubbles = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            return child.Name == "Bubble"
        end)
    end,
    -- Flames left by Fire bees.
    flames = function()
        return partsIn(workspace:FindFirstChild("PlayerFlames"))
    end,
    -- Clouds (stand under them).
    clouds = function()
        return partsIn(workspace:FindFirstChild("Clouds"))
    end,
}

-- Recently visited targets are skipped for a few seconds so the farmer does
-- not walk to the same token repeatedly while it fades.
local visited = setmetatable({}, { __mode = "k" })
local SKIP_SECONDS = 3

function Tokens.markVisited(part)
    visited[part] = os.clock()
end

local function recentlyVisited(part)
    local time = visited[part]
    return time ~= nil and os.clock() - time < SKIP_SECONDS
end

--[[
    Nearest target inside `fieldName` within `radius` of `origin`.
    kinds: list of provider names, e.g. { "tokens", "bubbles" }.
]]
function Tokens.nearest(kinds, fieldName, origin, radius)
    local best, bestDistance = nil, radius or math.huge
    for _, kind in ipairs(kinds) do
        local provider = Tokens.Providers[kind]
        if provider then
            local ok, parts = pcall(provider)
            if ok then
                for _, part in ipairs(parts) do
                    if not recentlyVisited(part) and Fields.contains(fieldName, part.Position, 2) then
                        local flat = Vector3.new(part.Position.X - origin.X, 0, part.Position.Z - origin.Z)
                        local distance = flat.Magnitude
                        if distance < bestDistance then
                            best, bestDistance = part, distance
                        end
                    end
                end
            end
        end
    end
    return best, bestDistance
end

function Tokens.count(kind, fieldName)
    local provider = Tokens.Providers[kind]
    if not provider then
        return 0
    end
    local ok, parts = pcall(provider)
    if not ok then
        return 0
    end
    local count = 0
    for _, part in ipairs(parts) do
        if not fieldName or Fields.contains(fieldName, part.Position, 2) then
            count += 1
        end
    end
    return count
end

return Tokens
