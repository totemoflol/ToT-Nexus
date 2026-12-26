--[[
    Game/Sawmills.lua
    The player's own sawmills.

        Sawmills.list() -> { { model, title, length, thick }, ... }     title: "Fair Sawmill", with a number when there are more of a kind
        Sawmills.ALL        the choice "every one at once"
        Sawmills.chosen(title) -> list      that one, or all of them for ALL (also when it is gone)
        Sawmills.best(mills, part) -> title of none ("long", "thick"), or nil and those that suit it best
        Sawmills.reach(mills, thickness) -> how long a piece that thick may be, or nil
        Sawmills.lane(mill, part, front) -> cframe  a piece on its rollers, the front end so many studs behind the blade (- before it)

    Read live 2026-12-26: a sawmill is a structure in PlayerModels with Main, Settings (DimX, DimZ: the plank), Conveyor and an Info sign that names the
    greatest length and thickness of a log (Fair Sawmill 10 / 1.6, Sawmax 02 10 / 2.6, Sawmax 02L 18 / 2.6). Wood goes in at -X and leaves as a Plank at +X.
    It is sawn when its front end reaches 2.8 studs before the far end of Main (Fair Sawmill and both Sawmax 02); the plank is there at once, whole.
    The stubs that a cut leaves on a piece do no harm.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BLADE = 2.8 -- studs from the far end of Main to where the front of a piece is sawn
local ON_TOP = 0.3 -- studs from the middle of the rollers to where wood lies

local Sawmills = { ALL = "All, by size" }

local function sign(model, name)
    local info = model:FindFirstChild("Info")
    local label = info and info:FindFirstChild(name, true)
    return label and tonumber(label.Text) or nil
end

local function titleOf(id)
    local info = ReplicatedStorage:FindFirstChild("ClientItemInfo")
    local item = info and info:FindFirstChild(id)
    local title = item and item:FindFirstChild("ItemName")
    return title and title.Value or id
end

function Sawmills.list()
    local list, folder = {}, Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        local id = model:FindFirstChild("ItemName")
        if id and string.find(id.Value, "^Sawmill") and Items.mine(model) and model:FindFirstChild("Main") and model:FindFirstChild("Conveyor") then
            local length, thick = sign(model, "MaxLength"), sign(model, "MaxThick")
            if length and thick then
                table.insert(list, { model = model, title = titleOf(id.Value), length = length, thick = thick })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.title ~= b.title then
            return a.title < b.title
        end
        local one, other = a.model.Main.Position, b.model.Main.Position
        return one.X + one.Z * 1000 < other.X + other.Z * 1000
    end)
    local seen = {}
    for _, mill in ipairs(list) do
        seen[mill.title] = (seen[mill.title] or 0) + 1
        if seen[mill.title] > 1 then
            mill.title ..= " " .. seen[mill.title]
        end
    end
    return list
end

function Sawmills.chosen(title)
    local list = Sawmills.list()
    for _, mill in ipairs(list) do
        if mill.title == title then
            return { mill }
        end
    end
    return list
end

-- The smallest that takes it: thin wood hardly works in the big ones (owner; live: a twig of 0.8 took 2.6 s in the Fair Sawmill,
-- 10 s in the Sawmax 02 and got stuck in the Sawmax 02L). Several of that size share the work.
function Sawmills.best(mills, part)
    local thick, long, suited = false, false, {}
    local least = math.huge
    for _, mill in ipairs(mills) do
        if part.Size.X > mill.thick then
            thick = true
        elseif part.Size.Y > mill.length then
            long = true
        elseif mill.thick <= least then
            if mill.thick < least then
                suited, least = {}, mill.thick
            end
            table.insert(suited, mill)
        end
    end
    if #suited == 0 then
        return long and "long" or thick and "thick" or "none"
    end
    return nil, suited
end

-- How long a piece that thick may be for the mills that would get it, or nil when none takes it.
function Sawmills.reach(mills, thickness)
    local least, reach = math.huge, nil
    for _, mill in ipairs(mills) do
        if thickness <= mill.thick and mill.thick <= least then
            reach = mill.thick < least and mill.length or math.max(reach or 0, mill.length)
            least = mill.thick
        end
    end
    return reach
end

-- On the rollers with its front end so many studs before (-) or behind (+) the blade.
function Sawmills.lane(mill, part, front)
    local main = mill.model.Main
    local high = 0
    for _, roller in ipairs(mill.model.Conveyor:GetDescendants()) do
        if roller:IsA("BasePart") then
            high = math.max(high, main.CFrame:PointToObjectSpace(roller.Position).Y)
        end
    end
    return main.CFrame * CFrame.new(main.Size.X / 2 - BLADE + front - part.Size.Y / 2, high + ON_TOP + part.Size.X / 2, 0) * CFrame.Angles(0, 0, -math.pi / 2) -- a piece is long along its own Y
end

return Sawmills
