--[[
    UI/Controls/Button.lua
    Clickable button with Atlas's click ripple. Classic: blue, as wide as its text, 20 px high.
    Modern: a quiet fill as wide as the card; Kind = "primary" for the one that matters most in a
    card, "danger" for one that deletes or stops something.
    The callback runs in its own thread; errors are logged and shown as a notification instead of
    breaking the UI, and further presses are ignored until it has finished.

        section:AddButton({ Text = "Convert Now", Kind = "primary", Callback = fn, Tooltip = "..." })
        section:AddButton({ Text = "Delete", Kind = "danger", Confirm = "Press again to delete", ... })
        section:AddButton({ Text = "Short", Callback = fn, Width = 110 })   -- fixed width (Classic)
        row:AddButton({ Text = "Save", Callback = fn })   -- inside a Row

    Confirm: the first press only shows this text; the second, within 4 s, runs the callback.

    Returns { SetText(text), Frame }.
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

local CONFIRM_SECONDS = 4
local INFO = 20 -- px the "?" takes inside a button of a row (Modern)

local function ripple(button, input, scale)
    local x = (input.Position.X - button.AbsolutePosition.X) / scale
    local y = (input.Position.Y - button.AbsolutePosition.Y) / scale
    local circle = Create("ImageLabel", {
        Name = "Circle",
        BackgroundTransparency = 1,
        Image = RIPPLE_IMAGE,
        ImageTransparency = Theme.isModern() and 0.8 or 0.5,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(x, y),
        Size = UDim2.fromOffset(0, 0),
        ZIndex = button.ZIndex + 1,
        Parent = button,
    })
    local size = math.max(button.AbsoluteSize.X, button.AbsoluteSize.Y) / scale * 1.5
    local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    Services.TweenService:Create(circle, info, { Size = UDim2.fromOffset(size, size), ImageTransparency = 1 }):Play()
    task.delay(0.5, function()
        circle:Destroy()
    end)
end

return function(section, options, row)
    local control = { Section = section }
    local text = tostring(options.Text or "Button")
    local hasInfo = Info.has(options)
    local frame = Create("Frame", {
        Name = "Button",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = row and row.Frame or section.Box,
    })
    control.Frame = frame

    local label
    local function showText(shown)
        if label.Text ~= shown then
            label.Text = shown
        end
    end

    local busy = false
    local armed = nil -- the thread that ends the wait for the second press
    local function disarm()
        armed = nil
        showText(text)
    end

    local function press()
        if busy or not options.Callback then
            return
        end
        if options.Confirm and not armed then
            armed = task.delay(CONFIRM_SECONDS, disarm)
            showText(options.Confirm)
            return
        elseif armed then
            task.cancel(armed)
            disarm()
        end
        busy = true -- ignore double clicks while the callback runs
        task.spawn(function()
            local ok, err = pcall(options.Callback)
            busy = false
            if not ok then
                Logger.error(("%s: %s"):format(text, tostring(err)))
                Notify.show(text, "Error: " .. tostring(err), 5)
            end
        end)
    end

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        local inside = modern and row ~= nil and hasInfo -- the "?" shares the button
        control.Needed = math.ceil(Create.textWidth(text, sizes.TextSize, Theme.Fonts.Bold) * 1.04) + 14 + (inside and INFO or 0)
        local button = Create("TextButton", {
            Name = "Press",
            AutoButtonColor = false,
            ClipsDescendants = true,
            Font = Theme.Fonts.Bold,
            Text = "",
            TextSize = sizes.TextSize,
            LayoutOrder = 1,
            Parent = frame,
        }, { Create.corner(sizes.Corner) })
        local mark
        if modern then
            frame.AutomaticSize = Enum.AutomaticSize.None
            frame.Size = UDim2.new(1, 0, 0, sizes.ControlHeight)
            button.Size = UDim2.fromScale(1, 1)
            label = Create.text({
                Name = "Label",
                Font = Theme.Fonts.Bold,
                TextSize = sizes.TextSize,
                Text = text,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Position = UDim2.fromOffset(6, 0),
                Size = UDim2.new(1, inside and -6 - INFO or -12, 1, 0),
                ZIndex = 2,
                Parent = button,
            })
            local info = Info.attach(section, inside and button or frame, options, { Inside = inside })
            mark = inside and info:FindFirstChild("Mark") or nil
        else
            -- [Atlas shot] a blue (accent) button as wide as its text plus 9 px each side, white
            -- GothamBold 14; [Atlas] AddButton(text, fn, width): fixed width
            frame.AutomaticSize = Enum.AutomaticSize.X
            frame.Size = UDim2.fromOffset(0, sizes.ControlHeight)
            label = button
            button.Text = text
            if options.Width then
                button.Size = UDim2.new(0, options.Width, 1, 0)
            else
                button.Size = UDim2.fromScale(0, 1)
                button.AutomaticSize = Enum.AutomaticSize.X
                Create.padding(0, sizes.ButtonPadding, 0, sizes.ButtonPadding).Parent = button
            end
            if hasInfo then
                Create.list(5, Enum.FillDirection.Horizontal).Parent = frame
                Info.attach(section, frame, options).LayoutOrder = 2
            end
        end
        Style.button(button, label, options.Kind, mark)
        button.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                pcall(ripple, button, input, section.Window:PixelScale())
            end
        end)
        button.MouseButton1Click:Connect(press)
    end)

    section:_register(row and row.Frame or frame, options.Text, options.Tooltip)

    function control:SetText(newText)
        text = tostring(newText)
        if not armed then
            showText(text)
        end
    end

    return control
end
