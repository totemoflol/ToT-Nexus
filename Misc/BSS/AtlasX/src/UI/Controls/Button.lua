--[[
    UI/Controls/Button.lua
    Clickable button. The callback runs in its own thread; errors are logged
    and shown as a notification instead of breaking the UI.

        section:AddButton({ Text = "Stop Everything", Callback = fn, Tooltip = "..." })
        row:AddButton({ Text = "Save", Callback = fn })   -- inside a Row
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Logger = require("Core/Logger")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Notify = require("UI/Notify")

return function(section, options, parent)
    local button = Create("TextButton", {
        Name = "Button",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Font = Theme.Fonts.Medium,
        Text = tostring(options.Text or "Button"),
        TextColor3 = options.Danger and Theme.Colors.Danger or Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = parent or section.Box,
    }, {
        Create.corner(4),
        Create.stroke(Theme.Colors.Stroke, 1, 0.4),
    })
    section:_register(button, options.Text, options.Tooltip)

    local maid = section.Window.Maid
    maid:Give(button.MouseEnter:Connect(function()
        Services.TweenService:Create(button, TweenInfo.new(Theme.TweenTime), { BackgroundColor3 = Theme.Colors.ControlHover }):Play()
    end))
    maid:Give(button.MouseLeave:Connect(function()
        Services.TweenService:Create(button, TweenInfo.new(Theme.TweenTime), { BackgroundColor3 = Theme.Colors.Control }):Play()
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
