--[[
    UI/Toggle.lua
    The part of a switch that shows on or off.
      Classic  [Atlas] a dark-blue rounded box with a check mark (utf8.char(10003)) when on
      Modern   a pill whose knob slides to the right; accent gradient when on

        local toggle = Toggle.new(parent, { AnchorPoint = ..., Position = ... })
        toggle:Set(true, animate)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Toggle = {}
Toggle.__index = Toggle

Toggle.WIDTH, Toggle.HEIGHT = 30, 16 -- Modern
local KNOB = 12

function Toggle.new(parent, properties)
    local self = setmetatable({ Value = false }, Toggle)
    local modern = Theme.isModern()
    properties.Name = "Box"
    properties.BorderSizePixel = 0
    properties.Parent = parent
    if modern then
        properties.Size = UDim2.fromOffset(Toggle.WIDTH, Toggle.HEIGHT)
        self.Frame = Create("Frame", properties, { Create.corner(Toggle.HEIGHT / 2) })
        self.Knob = Create("Frame", {
            Name = "Knob",
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 2, 0.5, 0),
            Size = UDim2.fromOffset(KNOB, KNOB),
            ZIndex = 2,
            Parent = self.Frame,
        }, { Create.corner(KNOB / 2) })
    else
        local size = Theme.Sizes.ControlHeight
        properties.Size = UDim2.fromOffset(size, size)
        self.Frame = Create("Frame", properties, { Create.corner(Theme.Sizes.Corner) })
        self.Mark = Create.text({
            Name = "Checkmark",
            Text = "",
            Font = Theme.Fonts.Medium,
            TextSize = 18,
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1),
            Parent = self.Frame,
        })
    end
    Theme.style(self.Frame, function(frame, style, colors)
        if style ~= "Modern" then
            frame.BackgroundColor3 = colors.ToggleBox
        elseif self.Value then
            Style.paintAccent(frame, style, colors)
            self.Knob.BackgroundColor3 = Style.onAccent(colors)
        else
            Style.plain(frame)
            frame.BackgroundColor3 = Theme.mix(colors.Control, colors.Text, 0.12)
            self.Knob.BackgroundColor3 = colors.Hint
        end
    end)
    return self
end

function Toggle:Set(value, animate)
    value = value == true
    if value == self.Value then
        return
    end
    self.Value = value
    if self.Mark then
        self.Mark.Text = value and Theme.CheckMark or ""
        return
    end
    local goal = UDim2.new(value and 1 or 0, value and -(KNOB + 2) or 2, 0.5, 0)
    if animate then
        Animate.tween(self.Knob, { Position = goal }, 0.16)
    else
        self.Knob.Position = goal
    end
    Theme.restyle(self.Frame)
end

return Toggle
