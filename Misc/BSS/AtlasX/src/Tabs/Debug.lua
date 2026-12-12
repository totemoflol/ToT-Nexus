--[[
    Tabs/Debug.lua
    Laid out like Atlas's Debug tab: the mobile toggle button, the console
    window, auto rejoin and other utilities on the left; "Anti Lag" options
    on the right.

    The Atlas X Console is a floating window (Atlas's "Show Atlas Console"):
    it holds a Frame named "Console" with a "ScrollingFrame" of log lines,
    the structure the Atlas Hive Monitor in this repository looks for.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Binder = require("Features/Binder")
local Codes = require("Features/Misc/Codes")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Console = require("UI/Console")
local Library = require("UI/Library")

local function buildConsoleWindow(window)
    local frame = Create("Frame", {
        Name = "ConsoleWindow",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 12, 1, -12),
        Size = UDim2.fromOffset(440, 260),
        BackgroundColor3 = Theme.Colors.Window,
        Visible = false,
        ZIndex = 10,
        Parent = window.Gui,
    }, { Create.corner(6) })
    local bar = Create("Frame", {
        Name = "TopBar",
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.TitleBarHeight),
        Parent = frame,
    }, { Create.corner(6) })
    Theme.bind(bar, "BackgroundColor3", "TopBar")
    Create.text({
        Name = "Title",
        Text = "Atlas X Console",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        Position = UDim2.fromOffset(10, 0),
        Size = UDim2.new(1, -170, 1, 0),
        Parent = bar,
    })
    Library.makeDraggable(window.Maid, bar, frame)

    local console = Console.build(frame, window.Maid)

    local function barButton(text, offset, callback)
        local button = Create("TextButton", {
            Name = text,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, offset, 0.5, 0),
            Size = UDim2.fromOffset(50, 18),
            BackgroundColor3 = Theme.Colors.Control,
            Font = Theme.Fonts.Bold,
            Text = text,
            TextColor3 = Theme.Colors.Text,
            TextSize = Theme.Sizes.SmallTextSize,
            AutoButtonColor = false,
            Parent = bar,
        }, { Create.corner(Theme.Sizes.Corner) })
        window.Maid:Give(button.MouseButton1Click:Connect(callback))
        return button
    end
    barButton("Close", -6, function()
        Config.set("ui.console", false)
    end)
    barButton("Copy", -60, function()
        if Env.setclipboard then
            Env.setclipboard(console.text())
            window:Notify("Console", "Log copied to clipboard")
        else
            window:Notify("Console", "Clipboard is not available in this executor")
        end
    end)
    barButton("Clear", -114, console.clear)

    return frame
end

return function(window)
    local tab = window:AddTab({ Name = "Debug", Icon = "D", Split = true })

    local consoleWindow = buildConsoleWindow(window)
    Binder.watch("ui.console", function(visible)
        consoleWindow.Visible = visible == true
    end)

    local debug = tab:AddSection("Debug")
    debug:AddSwitch({ Text = "Mobile Toggle Button", Flag = "ui.mobilebutton" })
    debug:AddSwitch({ Text = "Show Atlas X Console", Flag = "ui.console" })
    debug:AddSwitch({ Text = "Debug Log", Flag = "ui.debuglog", Tooltip = "Also log debug lines in the console" })
    debug:AddSwitch({ Text = "Auto Rejoin", Flag = "misc.autorejoin", Tooltip = "Rejoins the server when you are disconnected" })
    debug:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk" })
    debug:AddSwitch({
        Text = "Disable Dangerous Triggers",
        Flag = "misc.safetriggers",
        Tooltip = "Diamond Mask Hall, Retro portal, 30 Bee Zone pit",
    })

    local codes = tab:AddSection("Codes", false, true)
    codes:AddTextbox({ Flag = "misc.codes", Wide = true, Placeholder = "Codes (comma separated)" })
    codes:AddButton({
        Text = "Redeem Codes",
        Callback = function()
            local ok, result = Codes.redeem(Config.get("misc.codes"))
            window:Notify("Codes", ok and ("Tried " .. result .. " code(s)") or result)
        end,
    })

    local antiLag = tab:AddSection("Anti Lag", true)
    antiLag:AddSwitch({ Text = "Disable Pollen Pop-ups", Flag = "misc.disablepopups" })
    antiLag:AddSwitch({ Text = "Hide Particles", Flag = "misc.hideparticles" })

    return tab
end
