--[[
    Game/Facility.lua
    Everything the script reads from Flee the Facility, in one place. Read live on 2026-12-24 (place 893973440,
    map "Arctic Station by CodedAbyss") and from the game's own client scripts (Character.LocalPlayerScript,
    PlayerGui.ScreenGui.LocalGuiScript):

      ReplicatedStorage   GameStatus (text), GameTimer (s), ComputersLeft, IsGameActive, CurrentPower (beast power
                          name), PowerActive, CurrentMap (ObjectValue -> the map model in workspace)
      Player.TempPlayerStatsModule   one value per stat: IsBeast, Captured, Escaped, Ragdoll, IsCrawling, OnTrigger,
                          ActionInput, ActionProgress, TimingGoalPosition ...
      map children        ComputerTable (a model: Screen part, ComputerTrigger1-3), ExitDoor (Light part, Door,
                          ExitDoorTrigger while closed), FreezePod (PodTrigger: ActionSign 31 while somebody is in it,
                          30 while empty). Prefab* models are templates and are left out.

    A computer's state is its screen colour: blue (13, 105, 172) = not hacked, green (40, 127, 71) = hacked: watched
    live on "Arcade", the screen turned green the moment ComputersLeft went down. Anything else is "other".
    ComputersLeft counts the computers still NEEDED (3 of 4 on Arcade), so one can stay blue in a won round.
    An exit's light is green (0, 1, 0) once it is open (seen with its trigger gone); other colours: closed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Facility = {}

Facility.SCREEN_UNHACKED = Color3.new(0.0509804, 0.411765, 0.67451)
Facility.SCREEN_HACKED = Color3.new(0.156863, 0.498039, 0.278431)
Facility.LIGHT_OPEN = Color3.new(0, 1, 0)
local TOLERANCE = 0.06
local STATS = "TempPlayerStatsModule"

local function near(a, b)
    return math.abs(a.R - b.R) < TOLERANCE and math.abs(a.G - b.G) < TOLERANCE and math.abs(a.B - b.B) < TOLERANCE
end

-- "unhacked", "hacked" or "other" for a screen colour.
function Facility.screenState(color)
    if near(color, Facility.SCREEN_UNHACKED) then
        return "unhacked"
    elseif near(color, Facility.SCREEN_HACKED) then
        return "hacked"
    end
    return "other"
end

local function value(parent, name)
    local object = parent and parent:FindFirstChild(name)
    if object and object:IsA("ValueBase") then
        return object.Value
    end
    return nil
end

-- The round: { status, timer, computersLeft, active, power, powerActive }; fields are nil when not there.
function Facility.round()
    return {
        status = value(ReplicatedStorage, "GameStatus"),
        timer = value(ReplicatedStorage, "GameTimer"),
        computersLeft = value(ReplicatedStorage, "ComputersLeft"),
        active = value(ReplicatedStorage, "IsGameActive"),
        power = value(ReplicatedStorage, "CurrentPower"),
        powerActive = value(ReplicatedStorage, "PowerActive"),
    }
end

-- The map of the round, while it is in the workspace.
function Facility.map()
    local map = value(ReplicatedStorage, "CurrentMap")
    if typeof(map) == "Instance" and map.Parent then
        return map
    end
    return nil
end

-- One of a player's stats (TempPlayerStatsModule), or nil.
function Facility.stat(player, name)
    return value(player:FindFirstChild(STATS), name)
end

function Facility.isBeast(player)
    return Facility.stat(player, "IsBeast") == true
end

-- The beast of the round, or nil.
function Facility.beast()
    for _, player in ipairs(Players:GetPlayers()) do
        if Facility.isBeast(player) then
            return player
        end
    end
    return nil
end

-- Is the player taking part in the running round? The game's own LocalGuiScript treats a survivor whose stat
-- Health is 0 while IsGameActive as not playing (it spectates); seen live 2026-12-25: players in the lobby during a
-- round have Health 0, survivors in the map 100. The beast's Health is 0 too, so this is for survivors.
function Facility.inRound(player)
    local health = Facility.stat(player, "Health")
    return type(health) == "number" and health > 0
end

-- Is the position inside the round's map (the box round its parts, 20 studs of margin)? The lobby is far from it.
-- The map is a Folder (no GetBoundingBox): measured live, 13,114 parts take about 8.5 ms, so the box is kept and
-- measured again only while the answer is "outside" (the map may have been loading), at most every 5 s.
local MARGIN = 20
local boxCache = setmetatable({}, { __mode = "k" })
local function measure(map)
    local low = Vector3.new(math.huge, math.huge, math.huge)
    local high = -low
    for _, child in ipairs(map:GetDescendants()) do
        if child:IsA("BasePart") then
            low, high = low:Min(child.Position), high:Max(child.Position)
        end
    end
    local margin = Vector3.new(MARGIN, MARGIN, MARGIN)
    return { low = low - margin, high = high + margin, at = os.clock() }
end
function Facility.inMap(map, position)
    if not map or not position then
        return false
    end
    local function inside(box)
        local low, high = box.low, box.high
        return position.X >= low.X and position.X <= high.X and position.Y >= low.Y and position.Y <= high.Y
            and position.Z >= low.Z and position.Z <= high.Z
    end
    local box = boxCache[map]
    if box and inside(box) then
        return true
    end
    if not box or os.clock() - box.at > 5 then
        box = measure(map)
        boxCache[map] = box
    end
    return inside(box)
end

-- The box round the map's parts (20 studs of margin): { low, high }, or nil.
function Facility.box(map)
    if not map then
        return nil
    end
    local box = boxCache[map]
    if not box then
        box = measure(map)
        boxCache[map] = box
    end
    return box
end

-- The character's root part while it is alive in the world, or nil.
function Facility.root(player)
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart"), character
end

--[[
    How far a computer is hacked (0..1), or nil when nobody has been seen at it. A computer holds no progress value the
    client can see (read live 2026-12-25: Screen, its BillboardGui, three ComputerTrigger parts); the players typing at
    it do: their stat ActionProgress (replicated for every player) is the computer's progress while they type. So: for
    each player who types (CurrentAnimation "Typing") the nearest computer within TYPING_REACH gets their progress, and
    that stays remembered when they leave.
]]
local TYPING_REACH = 9 -- studs from a typing player's root to the computer's screen
local progressSeen = setmetatable({}, { __mode = "k" })
function Facility.computerProgress(computers)
    local typed = {}
    for _, player in ipairs(Players:GetPlayers()) do
        local root = Facility.root(player)
        local progress = Facility.stat(player, "ActionProgress")
        if root and Facility.stat(player, "CurrentAnimation") == "Typing" and type(progress) == "number" then
            local best, bestDistance = nil, TYPING_REACH
            for _, computer in ipairs(computers) do
                local distance = (computer.screen.Position - root.Position).Magnitude
                if distance < bestDistance then
                    best, bestDistance = computer, distance
                end
            end
            if best then
                typed[best.model] = math.max(typed[best.model] or 0, progress)
            end
        end
    end
    for model, progress in pairs(typed) do
        progressSeen[model] = math.clamp(progress, 0, 1)
    end
    local result = {}
    for _, computer in ipairs(computers) do
        result[computer.model] = progressSeen[computer.model]
    end
    return result
end

-- The computers of the map: { model, screen, state }.
function Facility.computers(map)
    local list = {}
    if not map then
        return list
    end
    for _, child in ipairs(map:GetChildren()) do
        if child.Name == "ComputerTable" and child:IsA("Model") then
            local screen = child:FindFirstChild("Screen")
            if screen and screen:IsA("BasePart") then
                table.insert(list, { model = child, screen = screen, state = Facility.screenState(screen.Color) })
            end
        end
    end
    return list
end

-- The exits: { model, part, open }.
function Facility.exits(map)
    local list = {}
    if not map then
        return list
    end
    for _, child in ipairs(map:GetChildren()) do
        if child.Name == "ExitDoor" and child:IsA("Model") then
            local light = child:FindFirstChild("Light")
            local part = (light and light:IsA("BasePart") and light) or child.PrimaryPart or child:FindFirstChildWhichIsA("BasePart")
            if part then
                local open = light ~= nil and light:IsA("BasePart") and near(light.Color, Facility.LIGHT_OPEN)
                table.insert(list, { model = child, part = part, open = open })
            end
        end
    end
    return list
end

-- The freeze pods: { model, part, trigger, occupied, frozen = player or nil }. Measured on "Shopping Center": a pod
-- with somebody in it keeps its PodTrigger with ActionSign 31 ("Free"), an empty one has 30 ("Trap"); the frozen
-- character is NOT put inside the pod model, so the player is the captured one nearest to the pod.
local POD_REACH = 25 -- studs
function Facility.pods(map)
    local list = {}
    if not map then
        return list
    end
    local captured = {}
    for _, player in ipairs(Players:GetPlayers()) do
        local root = Facility.stat(player, "Captured") == true and Facility.root(player)
        if root then
            table.insert(captured, { player = player, root = root })
        end
    end
    for _, child in ipairs(map:GetChildren()) do
        if child.Name == "FreezePod" and child:IsA("Model") then
            local part = child:FindFirstChild("PodRoof") or child:FindFirstChild("Center") or child:FindFirstChildWhichIsA("BasePart")
            local trigger = child:FindFirstChild("PodTrigger")
            if part and part:IsA("BasePart") then
                local occupied = value(trigger, "ActionSign") == 31
                local frozen, best = nil, POD_REACH
                if occupied then
                    for _, entry in ipairs(captured) do
                        local distance = (entry.root.Position - (trigger or part).Position).Magnitude
                        if distance < best then
                            frozen, best = entry.player, distance
                        end
                    end
                end
                table.insert(list, { model = child, part = part, trigger = trigger, occupied = occupied, frozen = frozen })
            end
        end
    end
    return list
end

-- The trigger parts of a model whose name starts with `prefix` (ComputerTrigger1-3, ExitDoorTrigger, PodTrigger).
-- Standing in one (the Torso's Touched) and pressing E does its action (LocalPlayerScript TriggerTouch).
function Facility.triggers(model, prefix)
    local list = {}
    for _, child in ipairs(model:GetDescendants()) do
        if child:IsA("BasePart") and child.Name:sub(1, #prefix) == prefix then
            table.insert(list, child)
        end
    end
    return list
end

-- The part a survivor walks into to escape through an exit.
function Facility.exitArea(exit)
    local area = exit:FindFirstChild("ExitArea", true)
    return area and area:IsA("BasePart") and area or nil
end

-- The pod a player is frozen in, or nil.
function Facility.podOf(player, map)
    for _, pod in ipairs(Facility.pods(map)) do
        if pod.frozen == player then
            return pod
        end
    end
    return nil
end

-- The game's timing check on the screen: { circle, base, pin } while it is there.
function Facility.timing(player)
    local gui = player:FindFirstChildOfClass("PlayerGui")
    local screen = gui and gui:FindFirstChild("ScreenGui")
    local circle = screen and screen:FindFirstChild("TimingCircle")
    local base = circle and circle:FindFirstChild("TimingBase")
    local pin = circle and circle:FindFirstChild("TimingPin")
    if base and pin and circle:IsA("GuiObject") then
        return { circle = circle, base = base, pin = pin }
    end
    return nil
end

return Facility
