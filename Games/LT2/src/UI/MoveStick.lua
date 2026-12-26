--[[
    UI/MoveStick.lua
    A stick at the lower right of the screen that moves the ghosts of UI/ArrangeView.lua over the ground: a little for a small push, faster the
    farther it is pushed, up as one looks. It is there only while there are ghosts. It takes the finger, so the camera stays still; on a phone it
    lies over the game's jump button, which is not needed meanwhile.

        MoveStick.build(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Organiser = require("Features/Organiser")
local Style = require("UI/Style")

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SIZE, KNOB, EDGE = 118, 48, 20 -- px
local REACH = (SIZE - KNOB) / 2
local DEAD = 0.08 -- share of the way that does nothing
local FASTEST = 24 -- studs a second
local CURVE = 2.2 -- a small push is slow: 0.6 studs a second at a fifth of the way
local LONGEST = 0.1 -- s that count for one frame

local MoveStick = {}

function MoveStick.build(window)
    local push = Vector2.zero
    local pad = Create("TextButton", {
        Name = "MoveStick",
        Text = "",
        AutoButtonColor = false,
        Active = true, -- the finger must not reach the camera
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.one,
        Position = UDim2.new(1, -EDGE, 1, -EDGE),
        Size = UDim2.fromOffset(SIZE, SIZE),
        Visible = false,
        ZIndex = 7,
        Parent = window.Hud,
    }, { Create.corner(SIZE / 2) })
    Style.edge(pad, 0.7)
    local knob = Create("Frame", {
        Name = "Knob",
        BackgroundColor3 = "@Accent",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(KNOB, KNOB),
        ZIndex = 8,
        Parent = pad,
    }, { Create.corner(KNOB / 2) })

    local function set(position)
        local middle = pad.AbsolutePosition + pad.AbsoluteSize / 2
        local away = position and position - middle or Vector2.zero
        if away.Magnitude > REACH then
            away = away.Unit * REACH
        end
        push = away / REACH
        knob.Position = UDim2.new(0.5, away.X, 0.5, away.Y)
    end
    local function release()
        set(nil)
        ArrangeView.settle()
    end
    window.Maid:Give(Drag.attach(pad, {
        Begin = set,
        Move = function(_, position)
            set(position)
        end,
        End = release,
    }))
    local function refresh()
        local shown = ArrangeView.ghosts() and not Organiser.running() and not window.Visible
        if pad.Visible ~= shown then
            pad.Visible = shown
            set(nil)
        end
    end
    ArrangeView.onChanged(refresh)
    window.Maid:Give(RunService.RenderStepped:Connect(function(passed)
        if pad.Visible and (window.Visible or not ArrangeView.ghosts()) then
            refresh()
        elseif not pad.Visible and not window.Visible and ArrangeView.ghosts() then
            refresh()
        end
        local strength = push.Magnitude
        if not pad.Visible or strength < DEAD then
            return
        end
        local look = Workspace.CurrentCamera.CFrame
        local right = look.RightVector * Vector3.new(1, 0, 1)
        right = right.Magnitude > 0.01 and right.Unit or Vector3.xAxis
        local ahead = Vector3.yAxis:Cross(right) -- up on the screen, also when one looks straight down
        local way = right * push.X - ahead * push.Y
        ArrangeView.nudge(way.Unit * (strength ^ CURVE * FASTEST * math.min(passed, LONGEST)))
    end))
    return pad
end

return MoveStick
