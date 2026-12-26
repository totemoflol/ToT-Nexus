--[[
    UI/TreeView.lua
    A small picture of a tree that turns slowly: its wood and leaves copied into a ViewportFrame.

        local view = TreeView.new(window, parent, layoutOrder, height)
        view.Show(model)        nil: empty       view.Shown() -> true while somebody can see it: only then it turns

    Copied are only sizes, colours and places, never the game's own objects.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")

local RunService = game:GetService("RunService")

local MOST = 320 -- parts
local TURN = 0.45 -- radians a second
local VIEW = 40 -- degrees
local DOWN = 0.16 -- how far from above it is seen

local TreeView = {}

function TreeView.new(window, parent, order, height, visible)
    local frame = Create("ViewportFrame", {
        Name = "TreeView",
        BackgroundColor3 = "@Control",
        BorderSizePixel = 0,
        LayoutOrder = order,
        Size = UDim2.new(1, 0, 0, height),
        Ambient = Color3.fromRGB(170, 170, 170),
        LightColor = Color3.fromRGB(255, 250, 235),
        LightDirection = Vector3.new(-0.5, -1, -0.4),
        Parent = parent,
    }, { Create.corner(8) })
    Style.edge(frame, 0.9)
    local camera = Instance.new("Camera")
    camera.FieldOfView = VIEW
    camera.Parent = frame
    frame.CurrentCamera = camera
    local copy, middle, away, angle = nil, Vector3.zero, 10, 0.6

    local function aim()
        local from = Vector3.new(math.cos(angle), DOWN, math.sin(angle)).Unit * away
        camera.CFrame = CFrame.lookAt(middle + from, middle)
    end

    local view = { Frame = frame }
    function view.Show(model)
        if copy then
            copy:Destroy()
            copy = nil
        end
        if not model then
            return
        end
        copy = Instance.new("Model")
        copy.Name = "Tree"
        local least, most, count = Vector3.one * math.huge, Vector3.one * -math.huge, 0
        for _, part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") and (part.Name == "WoodSection" or part.Name == "LeafPart") and count < MOST then
                count += 1
                local new = Instance.new("Part")
                new.Anchored = true
                new.Size, new.CFrame, new.Color, new.Material, new.Transparency = part.Size, part.CFrame, part.Color, part.Material, part.Transparency
                new.Parent = copy
                local half = Vector3.one * math.min(part.Size.Magnitude / 2, math.max(part.Size.X, part.Size.Y, part.Size.Z) / 2)
                least, most = least:Min(part.Position - half), most:Max(part.Position + half)
            end
        end
        if count == 0 then
            copy:Destroy()
            copy = nil
            return
        end
        copy.Parent = frame
        middle = (least + most) / 2
        local size = most - least
        local wide = math.max(size.X, size.Z)
        local screen = frame.AbsoluteSize
        local across = screen.Y > 0 and math.max(screen.X / screen.Y, 0.5) or 1.5
        away = math.max(size.Y, wide / across) / 2 / math.tan(math.rad(VIEW / 2)) * 1.06 + wide / 3
        aim()
    end
    window.Maid:Give(RunService.RenderStepped:Connect(function(passed)
        if copy and visible() then
            angle += passed * TURN
            aim()
        end
    end))
    return view
end

return TreeView
