--[[
    Tabs/Console.lua
    Console tab: every Atlas X log line, with Clear / Copy buttons.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Console = require("UI/Console")

return function(window)
    local tab = window:AddTab({ Name = "Console", Icon = ">", Custom = true })

    local console = Console.build(tab.Frame, window.Maid)

    local function button(text, position, callback)
        local control = Create("TextButton", {
            Name = text,
            BackgroundColor3 = Theme.Colors.Control,
            Position = position,
            Size = UDim2.fromOffset(80, 24),
            Font = Theme.Fonts.Medium,
            Text = text,
            TextColor3 = Theme.Colors.Text,
            TextSize = Theme.Sizes.SmallTextSize + 1,
            AutoButtonColor = false,
            Parent = tab.Frame,
        }, { Create.corner(4) })
        window.Maid:Give(control.MouseButton1Click:Connect(callback))
    end

    button("Clear", UDim2.fromOffset(6, 6), console.clear)
    button("Copy", UDim2.fromOffset(92, 6), function()
        if Env.setclipboard then
            Env.setclipboard(console.text())
            window:Notify("Console", "Log copied to clipboard")
        else
            window:Notify("Console", "Clipboard is not available in this executor")
        end
    end)

    return tab
end
