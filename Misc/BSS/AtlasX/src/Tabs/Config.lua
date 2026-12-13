--[[
    Tabs/Config.lua
    Atlas's Config tab (from screenshots of Atlas v1.0): Movement on the
    left, Settings (configs) on the right, in Atlas's order. Configs use
    Atlas's format and folder (Atlas config handlers 32-39): the "Autoload
    For Username", "Rename Config" and "Import Config" boxes act when you
    press Enter. Atlas X's extras (interface, save, named configs, reload)
    follow. " !" marks Atlas features Atlas X does not have yet.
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

local CREATE_OPTIONS = { "Default", "Copy Current", "Blue !", "Red !" }

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Split = true })
    local playerName = Player.get().Name

    -- Movement (left) ------------------------------------------------------------
    -- [Atlas shot] in this order
    local movement = tab:AddSection("Movement")
    movement:AddDropdown({ Text = "Movement", Flag = "vars.movement", Options = { "Tween", "Walk" }, Width = Theme.Sizes.WideControlWidth })
    movement:AddSwitch({ Text = "Enable Walk Speed", Flag = "vars.walkspeedenabled" })
    movement:AddMissing("Switch", "Dynamic Walk Speed")
    movement:AddSlider({ Text = "Walk Speed", Flag = "vars.walkspeed", Min = 16, Max = 100 })
    -- [Atlas] tween speed is 1-12 (x10 studs/s, handler 186)
    movement:AddSlider({ Text = "Tween Speed", Flag = "vars.tweenspeed", Min = 1, Max = 12 })
    movement:AddLabel("Speeds above 70 and 8 are not recommended")
    movement:AddLabel("If your character is sliding or stuck on ledges change it")
    movement:AddMissing("Button", "Copy Discord", { Note = "Atlas's Discord link is Atlas's own; Atlas X does not copy it." })
    -- Atlas X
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
        Tooltip = "Type a username and press Enter: that player loads the selected config (atlas-<user>.json)",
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
                window:Notify("Create Config", "Atlas downloads the " .. (string.gsub(choice, " !", "")) .. " preset from its own server; it is not in Atlas X.")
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
        Tooltip = "Paste a config (JSON) and press Enter. Atlas and Atlas X configs are accepted; it is saved as a new Preset N.",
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
        Tooltip = "Removes atlas-" .. playerName .. ".json",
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
    local interface = tab:AddSection("Interface", false, true)
    interface:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.names() })
    interface:AddSwitch({
        Text = "Animated Background",
        Flag = "ui.animatedbg",
        Tooltip = "Moving stars, petals, embers and lights behind the window on the scene themes. Off keeps the still picture (a little lighter on slow devices).",
    })
    interface:AddTextbox({ Text = "Toggle Key", Flag = "ui.togglekey", Placeholder = "RightShift" })
    interface:AddTextbox({ Text = "Stop Everything Key", Flag = "ui.stopkey", Placeholder = "None", Tooltip = "A key that turns Stop Everything on and off (for example F6). None = no key." })
    interface:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })
    interface:AddSwitch({ Text = "Notifications", Flag = "ui.notifications" })

    Binder.watch("ui.theme", function(name)
        Theme.apply(name)
    end)
    Binder.watch("ui.animatedbg", function(enabled)
        if window.Backdrop then
            window.Backdrop:SetAnimated(enabled ~= false)
        end
    end)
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
    Binder.watch("ui.scale", function(scale)
        window:SetUserScale((tonumber(scale) or 100) / 100)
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
    Binder.watch("ui.mobilebutton", function(visible)
        window:SetToggleButtonVisible(visible ~= false)
    end)
    Binder.watch("ui.notifications", function(enabled)
        Notify.setEnabled(enabled ~= false)
    end)
    Binder.watch("ui.debuglog", function(enabled)
        Logger.debugEnabled = enabled == true
    end)

    local about = tab:AddSection(Info.Name, true, true)
    about:AddLabel({ Text = ("Version %s - executor: %s"):format(Info.Version, Env.executorName()), Sub = true })
    about:AddLabel({
        Text = Env.hasFileSystem() and "Configs: workspace/atlas (Atlas format); backups and caches: workspace/" .. Info.Folder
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
