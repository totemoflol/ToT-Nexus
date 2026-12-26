--[[
    Game/Sawmills.lua
    The player's own sawmills.

        Sawmills.list() -> { { model, title, length, thick }, ... }     title: "Fair Sawmill", with a number when there are more of a kind
        Sawmills.find(title) -> that one, or the first, or nil
        Sawmills.entry(mill, part) -> cframe        where a piece of a tree has to lie to be drawn in

    Read live 2026-12-26: a sawmill is a structure in PlayerModels with Main, Settings (DimX, DimZ: the plank), Conveyor and an Info sign that names the
    greatest length and thickness of a log (Fair Sawmill 10 / 1.6, Sawmax 02 10 / 2.6, Sawmax 02L 18 / 2.6). Wood goes in at -X and leaves as a Plank at +X.
    The stubs that a cut leaves on a piece do no harm.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local INSIDE = 2.7 -- studs from the first roller to the middle of the piece
local ON_TOP = 0.3 -- studs from the middle of the rollers to where wood lies

local Sawmills = {}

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

function Sawmills.find(title)
    local list = Sawmills.list()
    for _, mill in ipairs(list) do
        if mill.title == title then
            return mill
        end
    end
    return list[1]
end

function Sawmills.entry(mill, part)
    local frame = mill.model.Main.CFrame
    local first, high = 0, 0
    for _, roller in ipairs(mill.model.Conveyor:GetDescendants()) do
        if roller:IsA("BasePart") then
            local at = frame:PointToObjectSpace(roller.Position)
            first, high = math.min(first, at.X), math.max(high, at.Y)
        end
    end
    return frame * CFrame.new(first + INSIDE, high + ON_TOP + part.Size.X / 2, 0) * CFrame.Angles(0, 0, -math.pi / 2) -- a piece is long along its own Y
end

return Sawmills
