--[[
    Tabs/Debug.lua
    Atlas's Debug tab (from screenshots of Atlas v1.0): Debug and Detected
    Features on the left, Anti Lag on the right, in Atlas's order. " !"
    marks Atlas features Atlas X does not have yet; "Show Missing Features"
    hides them.

    The Atlas X Console is a floating window (Atlas's "Show Atlas Console"):
    it holds a Frame named "Console" with a "ScrollingFrame" of log lines,
    the structure the Atlas Hive Monitor in this repository looks for.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Binder = require("Features/Binder")
local Codes = require("Features/Misc/Codes")
local TokenKinds = require("Game/TokenKinds")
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
    }, { Create.corner(Theme.Sizes.Corner) })
    local bar = Create("Frame", {
        Name = "TopBar",
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.TitleBarHeight),
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    Theme.bind(bar, "BackgroundColor3", "TopBar")
    Create.text({
        Name = "Title",
        Text = "Console",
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
    local tab = window:AddTab({ Name = "Debug", Split = true })

    local consoleWindow = buildConsoleWindow(window)
    Binder.watch("ui.console", function(visible)
        consoleWindow.Visible = visible == true
    end)

    -- [Atlas shot] in this order
    local debug = tab:AddSection("Debug")
    debug:AddSwitch({ Text = "Anonymous Mode", Flag = "misc.anonymous", Tooltip = "Show your username as X on your hive slot, the hive pad and the leaderboards, and hide the player list" })
    debug:AddSwitch({ Text = "Mobile Toggle Button", Flag = "ui.mobilebutton" })
    debug:AddSwitch({ Text = "Show Console", Flag = "ui.console" })
    debug:AddSwitch({ Text = "Auto Rejoin", Flag = "misc.autorejoin", Tooltip = "Rejoins the server when you are disconnected" })
    -- Atlas X
    debug:AddSwitch({
        Text = "Show Missing Features",
        Flag = "ui.showmissing",
        Tooltip = "Shows the features that are not available yet, marked with !",
    })
    debug:AddSwitch({ Text = "Debug Log", Flag = "ui.debuglog", Tooltip = "Also log debug lines in the console" })
    debug:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk" })
    debug:AddSwitch({
        Text = "Disable Dangerous Triggers",
        Flag = "misc.safetriggers",
        Tooltip = "Diamond Mask Hall, Retro portal, 30 Bee Zone pit",
    })

    -- [Atlas shot] Atlas's detected features (Atlas warns they can get you reset)
    local detected = tab:AddSection("Detected Features")
    detected:AddLabel("Use this at your own risk")
    detected:AddMissing("Switch", "Run without autofarm")
    local FAST = "While Autofarm farms, flies at 300 studs/s "
    local RISK = ". Detected: moving this fast can get you kicked"
    detected:AddSwitch({
        Text = "Fast Shower Tween",
        Flag = "detected.fastshowertween",
        Tooltip = FAST .. "to falling stars and meteors, smallest first, and waits on each until it lands" .. RISK,
    })
    detected:AddSwitch({
        Text = "Fast Coconut Tween",
        Flag = "detected.fastcoconuttween",
        Tooltip = FAST .. "to coconuts and combo coconuts (Combo Amount applies) and waits until they land" .. RISK,
    })
    detected:AddSwitch({
        Text = "Fast Tween To Rares",
        Flag = "detected.fastraretween",
        Tooltip = FAST .. "to tokens from the Rares List in your field" .. RISK,
    })
    detected:AddModal({
        Text = "Rares List",
        Flag = "detected.rares",
        Options = TokenKinds.rareOptions(),
        Tooltip = "Tokens for Fast Tween To Rares. Sticker: sticker tokens",
    })

    -- Atlas X
    local codes = tab:AddSection("Codes", false, true)
    codes:AddTextbox({ Flag = "misc.codes", Wide = true, Placeholder = "Codes (comma separated)" })
    codes:AddButton({
        Text = "Redeem Codes",
        Callback = function()
            local ok, result = Codes.redeem(Config.get("misc.codes"))
            window:Notify("Codes", ok and ("Tried " .. result .. " code(s)") or result)
        end,
    })

    -- [Atlas shot] in this order
    local antiLag = tab:AddSection("Anti Lag", true)
    local FOREVER = "Removed for good: switching it off does nothing, it only comes back when you rejoin. "
    local HIDDEN = "Hidden for good (not deleted: the game's own scripts still use these and error when they are gone): "
    antiLag:AddSwitch({ Text = "Hide Tokens", Flag = "antilag.hidetokens", Tooltip = HIDDEN .. "tokens are drawn invisible but stay collectable." })
    antiLag:AddSwitch({ Text = "Hide Particles", Flag = "misc.hideparticles", Tooltip = FOREVER .. "Particle emitters are deleted and the game's effects (fires, ripples, ability effects) are not played." })
    antiLag:AddSwitch({ Text = "Hide Precise", Flag = "antilag.hideprecise", Tooltip = "Precise marks and beams are not drawn" })
    antiLag:AddSwitch({ Text = "Hide Precise Targets", Flag = "antilag.hideprecisetargets", Tooltip = HIDDEN .. "the Precise bee's crosshair targets are drawn invisible; Farm Precise still touches them." })
    antiLag:AddSwitch({ Text = "Hide Duped Tokens", Flag = "antilag.hideduped", Tooltip = HIDDEN .. "duped tokens (Digital Bee) are drawn invisible; Farm Duped Tokens still collects them." })
    antiLag:AddSwitch({ Text = "Hide Marks", Flag = "antilag.hidemarks", Tooltip = FOREVER .. "Mark towers are never built. Precise-mark towers still appear while Farm Precise Mark is on." })
    antiLag:AddSwitch({ Text = "Hide Fuzz Bombs", Flag = "antilag.hidefuzz", Tooltip = HIDDEN .. "fuzz bombs, except while Farm Fuzz Bombs is on." })
    antiLag:AddSwitch({ Text = "Hide Bees", Flag = "antilag.hidebees", Tooltip = HIDDEN .. "every bee model." })
    antiLag:AddSwitch({ Text = "Hide Flowers", Flag = "antilag.hideflowers", Tooltip = FOREVER .. "Not done while Farm Leaves is on." })
    antiLag:AddSwitch({ Text = "Destroy Balloons", Flag = "antilag.hideballoons", Tooltip = FOREVER .. "The hive balloon stays (conversion needs it); your field balloons stay while Farm Balloons is on." })
    antiLag:AddSwitch({ Text = "Destroy Textures", Flag = "antilag.textures", Tooltip = FOREVER .. "Textures and decals on the map are deleted (effects and tokens keep theirs)." })
    antiLag:AddSwitch({ Text = "Destroy Decorations", Flag = "antilag.hidedecorations", Tooltip = FOREVER .. "Safe Triggers' parts stay." })
    antiLag:AddSwitch({ Text = "Disable 3D Rendering", Flag = "antilag.disable3d", Tooltip = "Stops drawing the 3D world (saves the most CPU/GPU); the UI keeps working" })
    antiLag:AddSwitch({ Text = "Hide Other Players", Flag = "antilag.hideplayers", Tooltip = HIDDEN .. "other players' characters." })
    antiLag:AddSwitch({ Text = "Hide BSS UI", Flag = "antilag.hidebssui", Tooltip = "Hides the game's own interface; this window stays" })
    antiLag:AddSwitch({ Text = "Anti Lag", Flag = "antilag.enabled", Tooltip = "Lowest graphics quality, still water, no shadows or fog" })
    -- Atlas X
    antiLag:AddSwitch({ Text = "Disable Pollen Pop-ups", Flag = "misc.disablepopups" })

    Binder.watch("ui.showmissing", function(show)
        window:SetShowMissing(show ~= false)
    end)

    return tab
end
