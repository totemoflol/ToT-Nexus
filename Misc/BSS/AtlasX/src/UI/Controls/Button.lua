--[[
    UI/Controls/Button.lua
    Clickable button: blue, as wide as its text, 20 px high, GothamBold 14,
    with Atlas's click ripple.
    The callback runs in its own thread; errors are logged and shown as a
    notification instead of breaking the UI.

        section:AddButton({ Text = "Stop Everything", Callback = fn, Tooltip = "..." })
        section:AddButton({ Text = "Short", Callback = fn, Width = 110 })   -- fixed width
        row:AddButton({ Text = "Save", Callback = fn })   -- inside a Row
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Logger = require("Core/Logger")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Notify = require("UI/Notify")
local Info = require("UI/Controls/Info")

-- [Atlas] click ripple (handler 236 AddButton): a circle image that grows
-- from the click point while fading from 0.5 to 1 transparency in 0.5 s.
local RIPPLE_IMAGE = "rbxassetid://266543268"

local function ripple(button, input)
    local position = input and input.Position
    local x = position and (position.X - button.AbsolutePosition.X) or button.AbsoluteSize.X / 2
    local y = position and (position.Y - button.AbsolutePosition.Y) or button.AbsoluteSize.Y / 2
    local circle = Create("ImageLabel", {
        Name = "Circle",
        BackgroundTransparency = 1,
        Image = RIPPLE_IMAGE,
        ImageTransparency = 0.5,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(0, 0),
        ZIndex = button.ZIndex + 1,
        Parent = button,
    })
    local size = math.max(button.AbsoluteSize.X, button.AbsoluteSize.Y) * 1.5
    local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    Services.TweenService:Create(circle, info, { Size = UDim2.fromOffset(size, size) }):Play()
    local fade = Services.TweenService:Create(circle, Theme.tweenInfo(0.5), { ImageTransparency = 1 })
    fade:Play()
    task.delay(0.5, function()
        circle:Destroy()
    end)
end

return function(section, options, parent)
    -- [Atlas shot] blue (accent) button as wide as its text plus 9 px each
    -- side, 20 px high, white GothamBold 14, corner 4.
    local button = Create("TextButton", {
        Name = "Button",
        ClipsDescendants = true,
        Size = UDim2.new(0, 0, 0, Theme.Sizes.ControlHeight),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Theme.Fonts.Bold,
        Text = tostring(options.Text or "Button"),
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = parent or section.Box,
    }, {
        Create.corner(Theme.Sizes.Corner),
        Create.padding(0, Theme.Sizes.ButtonPadding + (Info.has(options) and Info.SIZE + 2 or 0), 0, Theme.Sizes.ButtonPadding),
    })
    Info.attach(section, button, options, { Position = UDim2.new(1, -(Theme.Sizes.ButtonPadding * 0.5 + 2), 0.5, 0) })
    Style.button(button)
    Style.shieldText(button) -- the accent gradient must not tint the label
    if options.Width then
        -- [Atlas] AddButton(text, fn, width): fixed width
        button.AutomaticSize = Enum.AutomaticSize.None
        button.Size = UDim2.new(0, options.Width, 0, Theme.Sizes.ControlHeight)
    end
    section:_register(button, options.Text)

    local maid = section.Window.Maid
    maid:Give(button.MouseEnter:Connect(function()
        Services.TweenService:Create(button, Theme.tweenInfo(), { BackgroundTransparency = 0.15 }):Play()
    end))
    maid:Give(button.MouseLeave:Connect(function()
        Services.TweenService:Create(button, Theme.tweenInfo(), { BackgroundTransparency = 0 }):Play()
    end))
    maid:Give(button.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            pcall(ripple, button, input)
        end
    end))

    local busy = false
    maid:Give(button.MouseButton1Click:Connect(function()
        if busy or not options.Callback then
            return
        end
        busy = true -- ignore double clicks while the callback runs
        task.spawn(function()
            local ok, err = pcall(options.Callback)
            busy = false
            if not ok then
                Logger.error(("%s: %s"):format(tostring(options.Text), tostring(err)))
                Notify.show(tostring(options.Text), "Error: " .. tostring(err), 5)
            end
        end)
    end))

    local control = { Frame = button, Section = section }

    function control:SetText(text)
        button.Text = tostring(text)
    end

    return control
end
