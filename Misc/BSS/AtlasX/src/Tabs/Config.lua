--[[
    Tabs/Config.lua
    The Config tab: Movement on the left, Settings (configs) on the right.
    Configs are saved in Atlas X's own folder (AtlasX/configs) in the same
    file format Atlas uses (Configuration/AtlasFormat.lua), so a config can
    be imported from there or exported to there. The "Autoload For Username",
    "Rename Config" and "Import Config" boxes act when you press Enter. Atlas
    X's extras (interface, save, named configs, reload) follow. " !" marks
    features that are not available yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local Player = require("Game/Player")
local Theme = require("UI/Theme")
local Notify = require("UI/Notify")

local CREATE_OPTIONS = { "Default", "Copy Current" }

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Split = true })
    local playerName = Player.get().Name

    -- Movement (left) ------------------------------------------------------------
    -- [Atlas shot] in this order
    local movement = tab:AddSection("Movement")
    movement:AddDropdown({ Text = "Movement", Flag = "vars.movement", Options = { "Tween", "Walk" }, Width = Theme.Sizes.WideControlWidth })
    movement:AddSwitch({ Text = "Enable Walk Speed", Flag = "vars.walkspeedenabled" })
    movement:AddSlider({ Text = "Walk Speed", Flag = "vars.walkspeed", Min = 16, Max = 100 })
    movement:AddSwitch({
        Text = "Dynamic Walk Speed",
        Flag = "vars.dynamicwalkspeed",
        Tooltip = "Walk speed = your BASE speed (gear and bees, no Haste or other buffs) times Speed Multiplier, and never below what the game gives you at that moment. Haste is x2 at ten stacks, so the multiplier never stacks on a buff. Replaces the fixed Walk Speed while on",
    })
    movement:AddSlider({ Text = "Speed Multiplier", Flag = "vars.dynamicwalkspeedmult", Min = 1, Max = 2, Step = 0.05, Suffix = "x", Tooltip = "How much faster than your base speed (1x - 2x; 2x is the speed of a full Haste)" })
    movement:AddSlider({
        Text = "Precise Speed Limit",
        Flag = "vars.precisespeedbonus",
        Min = 0,
        Max = 100,
        Step = 5,
        Suffix = "%",
        Tooltip = "While one of your Precise targets is up, the walk speed is limited to the game's own speed (33 and up, more with Haste) plus this much. 100% = no limit at all. Running faster than the server expects at those targets is suspected of getting accounts kicked",
    })
    -- [Atlas] tween speed is 1-12 (x10 studs/s, handler 186)
    movement:AddSlider({ Text = "Tween Speed", Flag = "vars.tweenspeed", Min = 1, Max = 12 })
    movement:AddLabel("Speeds above 70 and 8 are not recommended")
    movement:AddLabel("If your character is sliding or stuck on ledges change it")
    movement:AddMissing("Button", "Copy Discord", { Note = "Not available." })
    -- Atlas X
    movement:AddSwitch({ Text = "Glide Downhill", Flag = "vars.walkglide", Tooltip = "When the way goes downhill, Walk opens the equipped glider and glides down instead of walking round (needs a glider; only used when it saves a few seconds)" })
    movement:AddSwitch({ Text = "Enable Jump Power", Flag = "vars.jumpenabled" })
    movement:AddSlider({ Text = "Jump Power", Flag = "vars.jumppower", Min = 50, Max = 150 })

    -- Settings (right): atlas/<name>.json, the same files Atlas uses ---------------
    local profiles = tab:AddSection("Settings", true)
    local selected = Config.currentName()
    local profileDropdown = profiles:AddDropdown({
        Text = "Selected Config",
        Options = Config.list,
        Default = selected,
        Callback = function(value)
            selected = value
        end,
    })
    local currentLabel

    local function refresh()
        if currentLabel then
            currentLabel:Set("Loaded: " .. Config.currentName())
        end
        profileDropdown:Refresh()
    end

    -- [Atlas] handler 39: type a username, press Enter
    local autoloadBox
    autoloadBox = profiles:AddTextbox({
        Placeholder = "Autoload For Username",
        Tooltip = "Type a username and press Enter: that player loads the selected config",
        Callback = function(text)
            if text == nil or text == "" then
                return
            end
            local user = Util.trim(text)
            if user == "" then
                window:Notify("Config", "Invalid username")
            else
                local ok, err = Config.setAutoload(user, selected)
                window:Notify("Config", ok and ("Set autoload for " .. user .. " to " .. selected) or tostring(err))
            end
            autoloadBox:Set("")
        end,
    })

    local renameBox
    renameBox = profiles:AddTextbox({
        Placeholder = "Rename Config",
        Tooltip = "Type a new name for the selected config and press Enter",
        Callback = function(text)
            if text == nil or text == "" then
                return
            end
            local old = selected
            local ok, result = Config.rename(old, Util.trim(text))
            window:Notify("Config", ok and ("Renamed " .. old .. " to " .. result) or tostring(result))
            if ok then
                selected = result
                profileDropdown:Set(result)
            end
            renameBox:Set("")
            refresh()
        end,
    })

    profiles:AddButton({
        Text = "Export Config To Clipboard",
        Callback = function()
            local json = Config.encode()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                window:Notify("Config", "Config copied to clipboard")
            else
                window:Notify("Config", "Clipboard is not available in this executor")
            end
        end,
    })

    local deleteArmed = nil -- { name, time }: Atlas deletes on a second click within 5 s
    profiles:AddButton({
        Text = "Delete Config",
        Callback = function()
            if not Config.exists(selected) then
                window:Notify("Config", "Config not found")
                return
            end
            if selected == Config.currentName() then
                window:Notify("Config", "Cannot delete currently loaded config")
                return
            end
            if not (deleteArmed and deleteArmed.name == selected and os.clock() - deleteArmed.time <= 5) then
                deleteArmed = { name = selected, time = os.clock() }
                window:Notify("Config", "Click Delete Config again to delete " .. selected)
                return
            end
            deleteArmed = nil
            local ok, err = Config.delete(selected)
            window:Notify("Config", ok and ("Deleted config " .. selected) or tostring(err))
            if ok then
                selected = Config.currentName()
                profileDropdown:Set(selected)
            end
            refresh()
        end,
    })
    profiles:AddButton({
        Text = "Load Config",
        Callback = function()
            local ok, err = Config.load(selected)
            window:Notify("Config", ok and ("Loaded config " .. selected) or tostring(err))
            refresh()
        end,
    })
    profiles:AddLabel("")

    -- [Atlas] handler 33: "Create Config" makes a new Preset N. Atlas's Blue
    -- and Red presets are downloaded from Atlas's server, so they are "!".
    profiles:AddDropdown({
        Text = "Create Config",
        Options = CREATE_OPTIONS,
        Action = true,
        Callback = function(choice)
            if choice == nil then
                return
            end
            local ok, result
            if choice == "Default" then
                ok, result = Config.createPreset()
            elseif choice == "Copy Current" then
                ok, result = Config.createCopy()
            else
                window:Notify("Create Config", "The " .. (string.gsub(choice, " !", "")) .. " preset is not available.")
                return
            end
            window:Notify("Config", ok and ("Created config " .. result) or tostring(result))
            refresh()
        end,
    })

    -- [Atlas] handler 32: paste a config and press Enter
    local importBox
    importBox = profiles:AddTextbox({
        Placeholder = "Import Config",
        Tooltip = "Paste a config (JSON) and press Enter; it is saved as a new Preset N here and your loaded config stays as it is",
        Callback = function(text)
            if type(text) ~= "string" or text == "" then
                return
            end
            local ok, result = Config.import(text)
            window:Notify("Config", ok and ("Imported config as " .. result) or tostring(result))
            importBox:Set("")
            refresh()
        end,
    })

    -- Atlas X
    currentLabel = profiles:AddLabel({ Text = "Loaded: " .. Config.currentName(), Sub = true })
    profiles:AddButton({
        Text = "Save Config",
        Callback = function()
            local ok, err = Config.save(true)
            window:Notify("Config", ok and ("Saved config " .. Config.currentName()) or ("Save failed: " .. tostring(err)))
        end,
    })
    local newName = profiles:AddTextbox({ Text = "Config Name", Placeholder = "name" })
    profiles:AddButton({
        Text = "Create Named Config",
        Tooltip = "Saves the current settings under this name and switches to it",
        Callback = function()
            local ok, result = Config.create(newName:Get())
            window:Notify("Config", ok and ("Created config " .. result) or tostring(result))
            if ok then
                selected = result
                profileDropdown:Set(result)
            end
            refresh()
        end,
    })
    profiles:AddButton({
        Text = "Clear My Autoload",
        Tooltip = "Removes the autoload entry of " .. playerName,
        Callback = function()
            local ok, err = Config.setAutoload(playerName, nil)
            window:Notify("Config", ok and ("Cleared autoload for " .. playerName) or tostring(err))
        end,
    })
    profiles:AddButton({
        Text = "Reset To Defaults",
        Callback = function()
            Config.resetToDefaults()
            window:Notify("Config", "All settings reset to defaults")
        end,
    })

    -- Interface (Atlas X) ---------------------------------------------------------
    -- Theme, background, scale and the toggle icon are in the Special tab.
    local interface = tab:AddSection("Interface", false, true)
    interface:AddTextbox({ Text = "Toggle Key", Flag = "ui.togglekey", Placeholder = "RightShift" })
    interface:AddTextbox({ Text = "Stop Everything Key", Flag = "ui.stopkey", Placeholder = "None", Tooltip = "A key that turns Stop Everything on and off (for example F6). None = no key." })
    interface:AddSwitch({ Text = "Notifications", Flag = "ui.notifications" })

    Binder.watch("ui.togglekey", function(key)
        if not window:SetToggleKey(key) then
            Logger.warn("Unknown key '" .. tostring(key) .. "' (use names like RightShift, LeftControl, K)")
        end
    end)
    Binder.watch("ui.stopkey", function(key)
        if not window:SetStopKey(key) then
            Logger.warn("Unknown key '" .. tostring(key) .. "' for Stop Everything (use names like F6, P, or None)")
        end
    end)
    window.OnResized = function(size)
        Config.set("ui.width", math.floor(size.X))
        Config.set("ui.height", math.floor(size.Y))
    end
    local width, height = Config.get("ui.width"), Config.get("ui.height")
    if width == 620 and height == 400 then
        width, height = 790, 420 -- the old default size: use Atlas's
    end
    window:SetSize(Vector2.new(width, height))
    Binder.watch("ui.notifications", function(enabled)
        Notify.setEnabled(enabled ~= false)
    end)
    Binder.watch("ui.debuglog", function(enabled)
        Logger.debugEnabled = enabled == true
    end)

    local about = tab:AddSection(Info.Name, true, true)
    about:AddLabel({ Text = ("Version %s - executor: %s"):format(Info.Version, Env.executorName()), Sub = true })
    about:AddLabel({
        Text = Env.hasFileSystem() and "Configs, backups and caches are saved in your executor's workspace folder."
            or "This executor has no file API: settings will not be saved.",
        Sub = true,
    })
    local lifecycle = about:AddRow()
    lifecycle:AddButton({
        Text = "Reload",
        Callback = function()
            app.reload()
        end,
    })
    lifecycle:AddButton({
        Text = "Unload",
        Callback = function()
            app.unload()
        end,
    })

    return tab
end
