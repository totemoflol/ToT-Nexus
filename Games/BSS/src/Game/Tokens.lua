--[[
    Game/Tokens.lua
    Collectible targets on a field.

    Each provider returns a list of BaseParts to walk to. Autofarm asks for
    the providers its settings enable (Farming > Field Targets). Where to
    find each kind is taken from Atlas's readable watchers (original.lua.txt
    v687, handlers 212-220):

      kind            Atlas key                  game object
      tokens          (ToT Hub)                  workspace.Collectibles
      bubbles         autofarm.farmbubbles       Particles "Bubble"
      flames          autofarm.farmfires         workspace.PlayerFlames
      clouds          autofarm.farmclouds        workspace.Clouds
      balloons        autofarm.farmballoons2     Balloons.FieldBalloons, own
                                                 balloon (PlayerName), BalloonBody
      leaves          autofarm.farmleaves        Flowers: a flower with a
                                                 LeafBurst or Sparkles child
      marks           autofarm.farmmarks         Particles "AreaRing"
      precise         autofarm.farmprecise       Particles "Crosshair"
      precisemark     autofarm.farmprecisemark   Stations whose Sign.FrontDecal
                                                 is asset 8173559749
      fuzzbombs       autofarm.farmfuzzbombs     Particles "DustBunnyInstance"
      fireflies       autofarm.farmfireflies     NPCBees "Firefly"
      blooms          autofarm.farmblooms        Happenings.PoppablePlants (Stem)
      petals          autofarm.farmpetals        Particles "PetalPart", while it falls
      coconuts        autofarm.farmcoconuts      Particles "WarningDisk", 20-40
                                                 wide, no GuiAttach
      combococonuts   autofarm.farmcombococonuts the same with a GuiAttach
      showers         autofarm.farmshowers       Particles "WarningDisk" under
                                                 10 wide (not purple)
      meteorshowers   autofarm.farmmeteorshowers Particles "WarningDisk",
                                                 BrickColor Royal purple
      duped           autofarm.farmdupedtokens   Camera.DupedTokens (Digital Bee),
                                                 stood on until charged

    Kinds in URGENT are picked before anything else (something is about to
    land there); HOLD kinds are stood on until they are gone. Both are ToT
    Hub's choice: Atlas's own target order is in its protected part.

    Not a target: the triangle of a Vector Bee (Atlas: autofarm.farmtriangulate). Its corners are the spot of
    its token, the bee and the character itself, so walking to it squeezes it flat: 11 to 15 flowers when it goes
    off, about 25 when it is left alone (measured in the game). And the game draws it anew every frame, so there
    was never anything to arrive at.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")
local Fields = require("Game/Fields")
local Player = require("Game/Player")
local PreciseTargets = require("Game/PreciseTargets")
local PreciseBuff = require("Game/PreciseBuff")
local Scenery = require("Game/Scenery")

local Tokens = {}

-- The picture on a plain honey token: the game's own honey icon
-- (ReplicatedStorage.ItemPackages.Honey.HoneyIcon). Power tokens use other pictures.
local HONEY_TOKEN_DECAL = "rbxassetid://1472135114"
Tokens.HONEY_DECAL = HONEY_TOKEN_DECAL -- Features/Misc/Honeystorm

local PRECISE_MARK_DECAL = "http://www.roblox.com/asset/?id=8173559749" -- [Atlas] handler 217

-- Precise targets (Game/PreciseTargets) live ~3 s and give one Precise boost
-- each when touched, so they come before tokens; the farmer touches each and
-- moves on (no hold; Precise Convert holds the last one, Autofarm.lua).
Tokens.URGENT = { coconuts = true, combococonuts = true, showers = true, meteorshowers = true, precise = true }
Tokens.TIER = { duped = 1, petals = 1 } -- taken before ordinary tokens, like a priority token
Tokens.HOLD = { coconuts = 4, combococonuts = 4, showers = 4, meteorshowers = 4, duped = 6 } -- max seconds

-- Settings key (autofarm.<key>) for each kind.
Tokens.SettingKeys = {
    { kind = "tokens", key = "farmtokens" },
    { kind = "bubbles", key = "farmbubbles" },
    { kind = "balloons", key = "farmballoons2" },
    { kind = "flames", key = "farmflames" },
    { kind = "clouds", key = "farmclouds" },
    { kind = "leaves", key = "farmleaves" },
    { kind = "marks", key = "farmmarks" },
    { kind = "precise", key = "farmprecise" },
    { kind = "precisemark", key = "farmprecisemark" },
    { kind = "fuzzbombs", key = "farmfuzzbombs" },
    { kind = "fireflies", key = "farmfireflies" },
    { kind = "blooms", key = "farmblooms" },
    { kind = "petals", key = "farmpetals" },
    { kind = "coconuts", key = "farmcoconuts" },
    { kind = "combococonuts", key = "farmcombococonuts" },
    { kind = "showers", key = "farmshowers" },
    { kind = "meteorshowers", key = "farmmeteorshowers" },
    { kind = "duped", key = "farmdupedtokens" },
}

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

local function partOf(instance)
    if instance:IsA("BasePart") then
        return instance
    end
    if instance:IsA("Model") and instance.PrimaryPart then
        return instance.PrimaryPart
    end
    return instance:FindFirstChildWhichIsA("BasePart", true)
end

-- A token that was picked up does not go at once: it rises and turns on its side for 0.8 s, as solid as before
-- (the game's CollectiblesAnimator.AnimateCollect). One that waits only spins, upright.
local function pickedUp(token)
    return token.CFrame.UpVector.Y < 0.97
end

--[[
    A petal of a popped Bloom flies up to its place in the first 0.3 s, falls straight down for 1.7 s and is gone
    (the game's LocalFX.PluckedPetal). Whoever runs under it catches it, at any height; it then grows and floats
    for half a second. A catch gives 8 s of pollen (x1.25 to x3, by the colour) and 40% instant conversion, and
    each further petal of that colour within the 8 s makes it stronger: so petals come before tokens (TIER).
]]
local PETAL_SECONDS = 1.8 -- (the server hears of the character a little later than it moves here)
local petals = Util.instanceMap() -- part -> what was seen of it

-- What is known of a petal, looked at again (at most once a frame).
local function petalSeen(part)
    local now = os.clock()
    local place, size = part.Position, part.Size.X
    local seen = petals[part]
    if not seen then
        seen = { x = place.X, z = place.Z, size = size, at = now, looked = now, falls = false }
        petals[part] = seen
    elseif now - seen.looked > 0.01 then
        seen.falls = seen.falls or math.abs(place.X - seen.x) + math.abs(place.Z - seen.z) < 0.05
        seen.x, seen.z, seen.looked = place.X, place.Z, now
    end
    seen.caught = seen.caught or math.abs(size - seen.size) > 0.01
    return seen
end

-- Seconds a token or petal is still there; nil: long enough. A token gets more see-through all along its last
-- two seconds, up to 0.75 (the game's CollectiblesAnimator.Update).
local FADE = 2
local function secondsLeft(part, kind)
    if kind == "tokens" then
        local shade = part.Transparency
        return shade > 0 and math.max(FADE * (1 - shade / 0.75), 0) or nil
    elseif kind == "petals" then
        return PETAL_SECONDS - (os.clock() - petalSeen(part).at)
    end
    return nil
end

-- Parts of the children of `container` that pass `filter(child)`.
-- checkVisible: skip see-through parts (tokens fading after pickup).
local function partsIn(container, filter, checkVisible)
    local parts = {}
    if not container then
        return parts
    end
    for _, child in ipairs(container:GetChildren()) do
        if not filter or filter(child) then
            local part = partOf(child)
            if part and part.Parent and (not checkVisible or visible(part)) then
                table.insert(parts, part)
            end
        end
    end
    return parts
end

local function particles(name)
    return partsIn(workspace:FindFirstChild("Particles"), function(child)
        return child.Name == name
    end)
end

local function isDisk(child)
    return child.Name == "WarningDisk" and child:IsA("BasePart")
end

local function isPurple(disk)
    return disk.BrickColor.Name == "Royal purple"
end

-- Combo coconuts: the number on the disk's GuiAttach (best guess at where
-- the game shows the combo), or nil when none can be read.
local function comboNumber(disk)
    local attach = disk:FindFirstChild("GuiAttach")
    if not attach then
        return nil
    end
    for _, label in ipairs(attach:GetDescendants()) do
        if label:IsA("TextLabel") then
            local number = tonumber((string.gsub(label.Text, "%D", "")))
            if number then
                return number
            end
        end
    end
    return nil
end

-- Leaves: flowers that get a LeafBurst / Sparkles child (Atlas handler 214).
-- Watched with events because scanning every flower would be slow.
local leafFlowers = Util.instanceMap()
local leafConnections = {}

local function isLeafMarker(instance)
    return instance.Name == "LeafBurst" or instance.Name == "Sparkles"
end

function Tokens.watchLeaves()
    if #leafConnections > 0 then
        return
    end
    local flowers = Scenery.flowerFolder() -- they may be out of the world until now (Hide Flowers, Lite Mode)
    if not flowers then
        return
    end
    table.insert(leafConnections, flowers.DescendantAdded:Connect(function(instance)
        if isLeafMarker(instance) and instance.Parent then
            leafFlowers[instance.Parent] = true
        end
    end))
    table.insert(leafConnections, flowers.DescendantRemoving:Connect(function(instance)
        if isLeafMarker(instance) and instance.Parent then
            leafFlowers[instance.Parent] = nil
        end
    end))
end

function Tokens.unwatchLeaves()
    for _, connection in ipairs(leafConnections) do
        connection:Disconnect()
    end
    table.clear(leafConnections)
    table.clear(leafFlowers)
end

local PRECISE_PURPLE = Color3.fromRGB(90, 61, 255) -- a target of yours that has turned purple (the bee shoots it next)
local PRECISE_IDLE = Color3.fromRGB(144, 119, 87)
local PRECISE_MARK = Color3.fromRGB(119, 85, 255)
local PRECISE_COLOR_TOLERANCE = 0.12 -- summed difference of the three channels (0..3)

local function colorNear(a, b)
    return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < PRECISE_COLOR_TOLERANCE
end

-- When a Crosshair part was first looked at: about when it appeared (they live ~2.7 s).
local firstSeenAt = Util.instanceMap()

function Tokens.preciseAge(part)
    local at = firstSeenAt[part]
    return at and os.clock() - at or 0
end

-- A Crosshair part that is yours (or a Precise Mark target), not touched yet and not shot.
function Tokens.preciseOpen(part)
    if not part:IsA("BasePart") or not part.Parent or part.Size.X < 1 then
        return false
    end
    if not firstSeenAt[part] then
        firstSeenAt[part] = os.clock()
    end
    return colorNear(part.Color, PRECISE_IDLE) or colorNear(part.Color, PRECISE_MARK)
end

local PRECISE_TOUCHED = Color3.fromRGB(17, 134, 19)
local aroundCache, aroundAt = false, -math.huge

-- True while any Crosshair part of yours is up (waiting, touched or purple, not yet shot). Read at most
-- every 0.1 s. Used by the walk speed limit (Features/Misc/PlayerMods).
function Tokens.preciseAround()
    local now = os.clock()
    if now - aroundAt < 0.1 then
        return aroundCache
    end
    aroundAt = now
    aroundCache = false
    local folder = workspace:FindFirstChild("Particles")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do
            if child.Name == "Crosshair" and child:IsA("BasePart") and child.Size.X >= 1 then
                local color = child.Color
                if colorNear(color, PRECISE_IDLE) or colorNear(color, PRECISE_MARK)
                    or colorNear(color, PRECISE_TOUCHED) or colorNear(color, PRECISE_PURPLE) then
                    aroundCache = true
                    break
                end
            end
        end
    end
    return aroundCache
end

-- A purple Crosshair part (the group has been touched; the bee's shot comes next) not yet shot.
function Tokens.preciseTurnedPurple(part)
    return part:IsA("BasePart") and part.Parent ~= nil and part.Size.X >= 1 and colorNear(part.Color, PRECISE_PURPLE)
end

-- Your purple targets, read from the world (Precise Convert stands in one).
function Tokens.purpleTargets()
    return partsIn(workspace:FindFirstChild("Particles"), function(child)
        return child.Name == "Crosshair" and Tokens.preciseTurnedPurple(child)
    end)
end

-- Options read by providers (set by Autofarm from the settings).
Tokens.comboAmount = 0
-- Set by Autofarm from autofarm.ignorehoneytokens: plain honey tokens are left
-- on the ground so only the power tokens are picked up.
Tokens.ignoreHoney = false

--[[
    Precise groups (Farming > Field Targets > Finish Groups, autofarm.precisegroup).
    A Precise token makes three targets within about a second of each other. The groups are told
    apart without any hook, by when each Crosshair part was first seen: a part joins the newest
    group while that has fewer than GROUP_SIZE parts and its last member was first seen no more
    than GROUP_GAP seconds ago, else it starts a new group.
    With the setting on, the farmer LOCKS the group of the target it goes for (Tokens.lockGroup,
    called by Autofarm): the "precise" provider then offers only that group's targets that can
    still be touched, so all three are finished before any target of another token is chosen
    (also when Precise Refresh would otherwise leave targets alone: the first touch refreshes the
    buff, and the other two are still finished). The lock ends when no member is left to touch, or
    after GROUP_LOCK_MAX seconds (a target lives about 3 s).
]]
local GROUP_SIZE = 3
local GROUP_GAP = 1.0
local GROUP_LOCK_MAX = 5
local GROUPS_KEPT = 12

Tokens.finishGroups = false -- follows autofarm.precisegroup (set by Autofarm)

local groups = {} -- oldest first: { parts = { part ... }, at = when the newest member was first seen }
local groupOf = Util.instanceMap() -- part -> its group
local lockedGroup, lockedAt = nil, 0

local function assignGroup(part)
    if groupOf[part] then
        return
    end
    local now = os.clock()
    local newest = groups[#groups]
    if newest and #newest.parts < GROUP_SIZE and now - newest.at <= GROUP_GAP then
        table.insert(newest.parts, part)
        newest.at = now
        groupOf[part] = newest
        return
    end
    local group = { parts = { part }, at = now }
    table.insert(groups, group)
    groupOf[part] = group
    if #groups > GROUPS_KEPT then
        table.remove(groups, 1)
    end
end

-- The targets of the locked group that can still be touched, or nil when nothing is locked.
local function lockedMembers()
    if not lockedGroup then
        return nil
    end
    if os.clock() - lockedAt > GROUP_LOCK_MAX then
        lockedGroup = nil
        return nil
    end
    local live = {}
    for _, part in ipairs(lockedGroup.parts) do
        if part.Parent and Tokens.preciseOpen(part) then
            table.insert(live, part)
        end
    end
    if #live == 0 then
        lockedGroup = nil
        return nil
    end
    return live
end

-- The farmer goes for `part`: its group is finished before another one is started.
function Tokens.lockGroup(part)
    if not Tokens.finishGroups then
        return
    end
    local group = groupOf[part]
    if group and group ~= lockedGroup then
        lockedGroup, lockedAt = group, os.clock()
    end
end

function Tokens.unlockGroup()
    lockedGroup = nil
end

Tokens.Providers = {
    tokens = function()
        return partsIn(workspace:FindFirstChild("Collectibles"), function(token)
            if token:IsA("BasePart") and pickedUp(token) then
                return false
            end
            local decal = Tokens.ignoreHoney and token:FindFirstChild("FrontDecal")
            return not (decal and decal.Texture == HONEY_TOKEN_DECAL)
        end, true)
    end,
    bubbles = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            return child.Name == "Bubble"
        end, true)
    end,
    flames = function()
        return partsIn(workspace:FindFirstChild("PlayerFlames"))
    end,
    clouds = function()
        return partsIn(workspace:FindFirstChild("Clouds"))
    end,
    balloons = function()
        local balloons = workspace:FindFirstChild("Balloons")
        local field = balloons and balloons:FindFirstChild("FieldBalloons")
        local name = Player.get().Name
        local parts = {}
        if not field then
            return parts
        end
        for _, balloon in ipairs(field:GetChildren()) do
            local owner = balloon:FindFirstChild("PlayerName")
            local body = balloon:FindFirstChild("BalloonBody")
            if body and owner and owner.Value == name then
                table.insert(parts, body)
            end
        end
        return parts
    end,
    leaves = function()
        local parts = {}
        for flower in pairs(leafFlowers) do
            if flower.Parent and flower:IsA("BasePart") then
                table.insert(parts, flower)
            end
        end
        return parts
    end,
    marks = function()
        return particles("AreaRing")
    end,
    precise = function()
        if PreciseTargets.tracking() then
            return PreciseTargets.untouched()
        end
        -- No effect hook (Farm Precise alone does not install one): the targets are read from the
        -- world. Each is a Crosshair part; the game colours it by state (LocalTargetPracticeBeam):
        -- brown (144,119,87) = yours and not yet touched, violet (119,85,255) = a Precise Mark target,
        -- grey (100,99,92) = another player's, green (17,134,19) = touched, blue (90,61,255) = turned
        -- purple. Only the first two are walked to; a part shrinking away (size < 1) has been shot.
        local open = partsIn(workspace:FindFirstChild("Particles"), function(child)
            return child.Name == "Crosshair" and Tokens.preciseOpen(child)
        end)
        for _, part in ipairs(open) do
            assignGroup(part)
        end
        -- Finish the group the farmer started (Finish Precise Groups) ...
        if Tokens.finishGroups then
            local members = lockedMembers()
            if members then
                return members
            end
        end
        -- ... else leave targets alone while the Precision buff has time left and Precise Convert
        -- does not need them (Game/PreciseBuff, Field Targets > Precise Refresh).
        if PreciseBuff.skipTargets() then
            return {}
        end
        return open
    end,
    precisemark = function()
        if PreciseBuff.skipTargets() then
            return {}
        end
        return partsIn(workspace:FindFirstChild("Stations"), function(station)
            local sign = station:FindFirstChild("Sign")
            local decal = sign and sign:FindFirstChild("FrontDecal")
            return decal ~= nil and decal.Texture == PRECISE_MARK_DECAL
        end)
    end,
    fuzzbombs = function()
        return particles("DustBunnyInstance")
    end,
    fireflies = function()
        return partsIn(workspace:FindFirstChild("NPCBees"), function(child)
            return child.Name == "Firefly"
        end)
    end,
    blooms = function()
        local happenings = workspace:FindFirstChild("Happenings")
        local plants = happenings and happenings:FindFirstChild("PoppablePlants")
        local parts = {}
        if not plants then
            return parts
        end
        for _, plant in ipairs(plants:GetChildren()) do
            local stem = plant:FindFirstChild("Stem")
            local part = (stem and stem:IsA("BasePart")) and stem or partOf(plant)
            if part then
                table.insert(parts, part)
            end
        end
        return parts
    end,
    petals = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            if child.Name ~= "PetalPart" or not child:IsA("BasePart") then
                return false
            end
            local seen = petalSeen(child)
            return seen.falls and not seen.caught
        end)
    end,
    coconuts = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            return isDisk(child) and child.Size.X > 20 and child.Size.X < 40 and not child:FindFirstChild("GuiAttach")
        end)
    end,
    combococonuts = function()
        local amount = tonumber(Tokens.comboAmount) or 0
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            if not (isDisk(child) and child.Size.X > 20 and child.Size.X < 40 and child:FindFirstChild("GuiAttach")) then
                return false
            end
            if amount <= 0 then
                return true
            end
            local combo = comboNumber(child)
            return combo == nil or combo >= amount
        end)
    end,
    showers = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            return isDisk(child) and child.Size.X < 10 and not isPurple(child)
        end)
    end,
    meteorshowers = function()
        return partsIn(workspace:FindFirstChild("Particles"), function(child)
            return isDisk(child) and isPurple(child)
        end)
    end,
    -- Duped tokens (Digital Bee): the game draws them under the camera [Atlas handlers 82, 83].
    duped = function()
        local camera = workspace.CurrentCamera
        return partsIn(camera and camera:FindFirstChild("DupedTokens"), function(child)
            return child:FindFirstChild("FrontDecal") ~= nil
        end)
    end,
}

-- A duped token is charged by standing on it: its ring (Attachment.BillboardGuiBack.FrontCircle1)
-- reads under 90 degrees when it is done [Atlas handler 279].
function Tokens.charged(part)
    local attachment = part:FindFirstChild("Attachment")
    local gui = attachment and attachment:FindFirstChild("BillboardGuiBack")
    local ring = gui and gui:FindFirstChild("FrontCircle1")
    return ring ~= nil and ring.Rotation < 90
end

-- Pick Up First (Farming > Collect Tokens): token pictures (asset ids, see
-- Game/TokenKinds) the farmer takes before other tokens. Set by Autofarm from
-- the setting; nil = no priority.
local priorityIds = nil
local priorityCache = Util.instanceMap() -- token part -> true / false

function Tokens.setPriority(ids)
    priorityIds = ids
    priorityCache = Util.instanceMap()
end

local function isPriority(part)
    if not priorityIds then
        return false
    end
    local cached = priorityCache[part]
    if cached ~= nil then
        return cached
    end
    local decal = part:FindFirstChild("FrontDecal")
    local id = decal and string.match(decal.Texture, "%d+")
    local result = id ~= nil and priorityIds[id] == true
    if decal then
        priorityCache[part] = result -- a token's picture does not change
    end
    return result
end

-- How much a target matters: 2 = urgent kind (about to land / expire), 1 =
-- a token from Priority Tokens, 0 = anything else.
function Tokens.tier(part, kind)
    if Tokens.URGENT[kind] == true then
        return 2
    end
    if kind == "tokens" and part and isPriority(part) then
        return 1
    end
    return Tokens.TIER[kind] or 0
end

-- Recently visited targets are skipped for a few seconds so the farmer does
-- not walk to the same token repeatedly while it fades.
local visited = Util.instanceMap() -- part -> os.clock() until which it is skipped
local SKIP_SECONDS = 3

function Tokens.markVisited(part, seconds)
    visited[part] = os.clock() + (seconds or SKIP_SECONDS)
end

-- Clears the mark when the farmer turned away before reaching `part`.
function Tokens.unmarkVisited(part)
    visited[part] = nil
end

local function recentlyVisited(part)
    local untilTime = visited[part]
    return untilTime ~= nil and os.clock() < untilTime
end

-- Each kind's parts are listed at most every PROVIDER_TTL seconds: the
-- farmer asks for the nearest target dozens of times a second, and a fresh
-- scan of every token each time was most of ToT Hub's garbage. Targets that
-- vanish inside the window are caught by Tokens.available.
local PROVIDER_TTL = 0.08
local REACT = 0.1 -- s until the game knows that the character stands on a token
local providerAt = {}
local providerParts = {}

local function partsOfKind(kind)
    local now = os.clock()
    local at = providerAt[kind]
    if at and now - at < PROVIDER_TTL then
        return providerParts[kind]
    end
    local ok, parts = pcall(Tokens.Providers[kind])
    parts = ok and parts or {}
    providerAt[kind], providerParts[kind] = now, parts
    return parts
end
Tokens.partsOfKind = partsOfKind

-- Studs of running it takes to get to something dx, dz away (`distance` studs): a turn costs some as well.
-- `motion`: see Tokens.nearest. math.huge for a token that will be gone by then.
local function costOf(part, kind, dx, dz, distance, motion)
    local cost = distance
    if distance > 0.1 then
        cost += motion.turn * (1 - (dx * motion.x + dz * motion.z) / distance) / 2
    end
    local left = secondsLeft(part, kind)
    if left and cost / motion.speed + REACT > left then
        return math.huge
    end
    return cost
end

function Tokens.cost(part, kind, here, motion)
    local dx, dz = part.Position.X - here.X, part.Position.Z - here.Z
    return costOf(part, kind, dx, dz, math.sqrt(dx * dx + dz * dz), motion)
end

--[[
    The target to go to next inside `fieldName`: an URGENT kind first, else
    the nearest of any kind, within `radius` studs of `origin` (math.huge =
    the whole field). Returns part, distance, kind, cost.
    kinds: list of provider names, e.g. { "tokens", "bubbles" }.
    motion (optional: Autofarm, while it runs from target to target) says how
    the character runs: { x, z = the way, length 1; turn = studs a complete
    turn round costs at this speed; speed = studs a second }. Then the target
    that is reached soonest wins, not the nearest one: what lies ahead goes
    before what lies behind, and a token that will be gone by then is left
    out. `cost` is that way in studs (without motion the distance).
]]
function Tokens.nearest(kinds, fieldName, origin, radius, motion)
    local best, bestDistance, bestKind = nil, radius or math.huge, nil
    local bestTier, bestCost = -1, math.huge
    -- the field's rectangle, read once (plus 2 studs of margin)
    local zone = Fields.zone(fieldName)
    if not zone then
        return nil, bestDistance, nil, math.huge
    end
    local inverse = zone.CFrame:Inverse()
    local halfX, halfZ = zone.Size.X / 2 + 2, zone.Size.Z / 2 + 2
    local originX, originZ = origin.X, origin.Z
    local maxRadius = radius or math.huge
    for _, kind in ipairs(kinds) do
        if Tokens.Providers[kind] then
            local kindTier = Tokens.URGENT[kind] == true and 2 or Tokens.TIER[kind] or 0
            for _, part in ipairs(partsOfKind(kind)) do
                if not recentlyVisited(part) then
                    local position = part.Position
                    local inField = inverse * position -- the same test as Fields.contains(field, pos, 2)
                    if math.abs(inField.X) <= halfX and math.abs(inField.Z) <= halfZ and math.abs(inField.Y) < 40 then
                        local dx, dz = position.X - originX, position.Z - originZ
                        local distance = math.sqrt(dx * dx + dz * dz)
                        local tier = kindTier
                        if tier == 0 and priorityIds and kind == "tokens" and isPriority(part) then
                            tier = 1
                        end
                        local cost = motion and costOf(part, kind, dx, dz, distance, motion) or distance
                        local better
                        if cost == math.huge then
                            better = false
                        elseif tier ~= bestTier then
                            better = tier > bestTier and distance <= maxRadius
                        else
                            better = cost < bestCost and distance <= maxRadius
                        end
                        if better then
                            best, bestDistance, bestKind, bestTier, bestCost = part, distance, kind, tier, cost
                        end
                    end
                end
            end
        end
    end
    return best, bestDistance, bestKind, bestCost
end

-- True while `part` can still be collected: in the game and, for tokens and bubbles, not picked up or
-- fading out.
function Tokens.available(part, kind)
    if not part or not part.Parent then
        return false
    end
    if kind == "precise" then
        if type(part) == "table" then
            return PreciseTargets.isAlive(part) and not part.Touched
        end
        return Tokens.preciseOpen(part)
    end
    if kind == "tokens" then
        return visible(part) and not pickedUp(part)
    elseif kind == "bubbles" then
        return visible(part)
    elseif kind == "petals" then
        return not petalSeen(part).caught
    end
    return true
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
