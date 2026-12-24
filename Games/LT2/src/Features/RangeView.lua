--[[
    Features/RangeView.lua
    Shows the Ball Opener's reach: a see-through sphere round the character the size of `opener.range`, and an outline on every
    gift and box inside it (green = it can be opened now, white = waiting for the game to make it openable, yellow = a box to
    open). Everything is made on this client only, in the camera, and reused; at most MAX_OUTLINES outlines.

        RangeView.setEnabled(on)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Opener = require("Features/Opener")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MAX_OUTLINES = 200
local COLORS = {
    ready = Color3.fromRGB(80, 230, 120),
    waiting = Color3.fromRGB(235, 235, 245),
    box = Color3.fromRGB(255, 210, 70),
    sphere = Color3.fromRGB(90, 170, 255),
}

local RangeView = {}
local folder, sphere, follow = nil, nil, nil
local outlines = {}

local function make()
    folder = Instance.new("Folder")
    folder.Name = "ToTLumberRange"
    folder.Parent = workspace.CurrentCamera
    sphere = Instance.new("Part")
    sphere.Name = "Range"
    sphere.Shape = Enum.PartType.Ball
    sphere.Anchored = true
    sphere.CanCollide = false
    sphere.CanQuery = false
    sphere.CanTouch = false
    sphere.CastShadow = false
    sphere.Material = Enum.Material.ForceField
    sphere.Color = COLORS.sphere
    sphere.Transparency = 0.2
    sphere.Parent = folder
end

local function outline(index)
    local box = outlines[index]
    if not box then
        box = Instance.new("SelectionBox")
        box.LineThickness = 0.06
        box.SurfaceTransparency = 0.85
        box.Parent = folder
        outlines[index] = box
    end
    return box
end

local function refresh()
    Opener.preview()
    local index = 0
    local function show(item, color)
        if index >= MAX_OUTLINES then
            return
        end
        index += 1
        local box = outline(index)
        if box.Adornee ~= item.part then
            box.Adornee = item.part
        end
        box.Color3 = color
        box.SurfaceColor3 = color
        box.Visible = true
    end
    for _, item in ipairs(Opener.inRange.boxes) do
        show(item, COLORS.box)
    end
    for _, item in ipairs(Opener.inRange.gifts) do
        show(item, item.ready and COLORS.ready or COLORS.waiting)
    end
    for rest = index + 1, #outlines do
        outlines[rest].Adornee = nil
        outlines[rest].Visible = false
    end
end

function RangeView.setEnabled(on)
    TaskManager:Cancel("range.outlines")
    if follow then
        follow:Disconnect()
        follow = nil
    end
    if folder then
        folder:Destroy()
        folder, sphere = nil, nil
        table.clear(outlines)
    end
    if not on then
        return
    end
    make()
    follow = RunService.RenderStepped:Connect(function()
        local character = Players.LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if root and sphere then
            local size = Config.get("opener.range") * 2
            if sphere.Size.X ~= size then
                sphere.Size = Vector3.new(size, size, size)
            end
            sphere.CFrame = CFrame.new(root.Position)
        end
    end)
    TaskManager:Loop("range.outlines", 0.25, refresh)
end

return RangeView
