--[[
    UI/OpenCounter.lua
    A small floating card while the Ball Opener runs: how many gifts the game takes a second (over the last few seconds) and
    how many were opened and how many balls came out since the opener was switched on. It lives in the window's HUD
    ScreenGui, so it stays on the screen when the window is hidden. Drag it anywhere; the place is kept in `ui.counterplace`.
    Shown while `opener.enabled` and `opener.counter` are both on.

        OpenCounter.new(window) -> counter     counter:Refresh()   counter:Destroy()
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Opener = require("Features/Opener")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")

local OpenCounter = {}
OpenCounter.__index = OpenCounter

local WIDTH, HEIGHT = 176, 76
local DEFAULT = UDim2.new(0.5, 0, 0, 64)

local function placeFromConfig()
    local saved = Config.get("ui.counterplace")
    if type(saved) == "table" and tonumber(saved[1]) and tonumber(saved[2]) and tonumber(saved[3]) and tonumber(saved[4]) then
        return UDim2.new(saved[1], saved[2], saved[3], saved[4])
    end
    return DEFAULT
end

function OpenCounter.new(window)
    local self = setmetatable({}, OpenCounter)
    local frame = Create("Frame", {
        Name = "OpenCounter",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = placeFromConfig(),
        Size = UDim2.fromOffset(WIDTH, HEIGHT),
        BackgroundColor3 = "@Window",
        BackgroundTransparency = 0.08,
        Active = true,
        Visible = false,
        ZIndex = 20,
        Parent = window.Hud,
    }, {
        Create.corner(10),
        Create("UIStroke", { Color = "@Stroke", Thickness = 1 }),
        Create.padding(7, 10, 7, 10),
    })
    self.Frame = frame
    Create("TextLabel", {
        Name = "Title",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 14),
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = "@Hint",
        Text = "Ball Opener",
        ZIndex = 21,
        Parent = frame,
    })
    self.Rate = Create("TextLabel", {
        Name = "Rate",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 15),
        Size = UDim2.new(1, 0, 0, 26),
        Font = Theme.Fonts.Bold,
        TextSize = 24,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = "@Text",
        Text = "0.0 / s",
        ZIndex = 21,
        Parent = frame,
    })
    self.Totals = Create("TextLabel", {
        Name = "Totals",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 43),
        Size = UDim2.new(1, 0, 0, 16),
        Font = Theme.Fonts.Medium,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = "@SubText",
        Text = "0 opened",
        ZIndex = 21,
        Parent = frame,
    })
    self.StopDrag = Drag.move(frame, frame, {
        Moved = function(position)
            Config.set("ui.counterplace", { position.X.Scale, position.X.Offset, position.Y.Scale, position.Y.Offset })
        end,
    })
    TaskManager:Loop("opener.counter", 0.25, function()
        self:Refresh()
    end)
    return self
end

function OpenCounter:Refresh()
    local frame = self.Frame
    if not frame or not frame.Parent then
        return
    end
    local show = Config.get("opener.enabled") and Config.get("opener.counter")
    frame.Visible = show and true or false
    if not show then
        return
    end
    local stats = Opener.stats
    self.Rate.Text = ("%.1f / s"):format(stats.giftRate or 0)
    if Config.get("opener.boxes") then
        self.Totals.Text = ("%d opened, %d balls"):format(stats.giftsOpened or 0, stats.boxesOpened or 0)
    else
        self.Totals.Text = ("%d opened"):format(stats.giftsOpened or 0)
    end
end

function OpenCounter:Destroy()
    TaskManager:Cancel("opener.counter")
    if self.StopDrag then
        pcall(self.StopDrag)
        self.StopDrag = nil
    end
    if self.Frame then
        self.Frame:Destroy()
        self.Frame = nil
    end
end

return OpenCounter
