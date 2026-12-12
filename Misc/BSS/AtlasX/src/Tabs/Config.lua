--[[
    Tabs/Config.lua
    Configs in Atlas's format and folder (create/load/save/delete/import/
    export, autoload per player, as in Atlas's config handlers 32-39) and
    interface settings. Also Unload / Reload.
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

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Icon = "S", Split = true })
    local playerName = Player.get().Name

    -- Configs (atlas/<name>.json, the same files Atlas uses) -----------------
    local profiles = tab:AddSection("Configs")
    local currentLabel = profiles:AddLabel("Current: " .. Config.currentName())
    local selected = Config.currentName()
    local profileDropdown = profiles:AddDropdown({
        Text = "Config",
        Options = Config.list,
        Default = selected,
        Callback = function(value)
            selected = value
        end,
    })

    local function refresh()
        currentLabel:Set("Current: " .. Config.currentName())
        profileDropdown:Refresh()
    end

    local deleteArmed = nil -- { name, time }: Atlas deletes on a second click within 5 s
    local row = profiles:AddRow()
    row:AddButton({
        Text = "Load",
        Callback = function()
            local ok, err = Config.load(selected)
            window:Notify("Config", ok and ("Loaded config " .. selected) or tostring(err))
            refresh()
        end,
    })
    row:AddButton({
        Text = "Save",
        Callback = function()
            local ok, err = Config.save(true)
            window:Notify("Config", ok and ("Saved config " .. Config.currentName()) or ("Save failed: " .. tostring(err)))
        end,
    })
    row:AddButton({
        Text = "Delete",
        Danger = true,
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
                window:Notify("Config", "Click Delete again to delete " .. selected)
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

    local newName = profiles:AddTextbox({ Text = "Config name", Placeholder = "name" })
    local createRow = profiles:AddRow()
    createRow:AddButton({
        Text = "Create Config",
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
    createRow:AddButton({
        Text = "Create Preset",
        Tooltip = "New Preset N from Atlas's atlas/default.json when Atlas is installed, otherwise from the Atlas X defaults",
        Callback = function()
            local ok, result = Config.createPreset()
            window:Notify("Config", ok and ("Created config " .. result) or tostring(result))
            refresh()
        end,
    })

    local autoloadName = profiles:AddTextbox({ Text = "Autoload user", Default = playerName, Placeholder = playerName })
    local autoloadRow = profiles:AddRow()
    autoloadRow:AddButton({
        Text = "Set Autoload",
        Tooltip = "Writes atlas-<user>.json, so Atlas and Atlas X both load this config for that user",
        Callback = function()
            local user = Util.trim(autoloadName:Get() or "")
            if user == "" then
                window:Notify("Config", "Invalid username")
                return
            end
            local ok, err = Config.setAutoload(user, selected)
            window:Notify("Config", ok and ("Set autoload for " .. user .. " to " .. selected) or tostring(err))
        end,
    })
    autoloadRow:AddButton({
        Text = "Clear Autoload",
        Callback = function()
            local user = Util.trim(autoloadName:Get() or "")
            local ok, err = Config.setAutoload(user, nil)
            window:Notify("Config", ok and ("Cleared autoload for " .. user) or tostring(err))
        end,
    })

    local transfer = tab:AddSection("Import / Export")
    transfer:AddLabel({ Text = "Atlas and Atlas X configs are accepted. An import is saved as a new Preset N.", Sub = true })
    local importBox = transfer:AddTextbox({ Placeholder = "Paste config JSON here" })
    local transferRow = transfer:AddRow()
    transferRow:AddButton({
        Text = "Import",
        Callback = function()
            local ok, result = Config.import(importBox:Get())
            window:Notify("Config", ok and ("Imported config as " .. result) or tostring(result))
            refresh()
        end,
    })
    transferRow:AddButton({
        Text = "Export",
        Callback = function()
            local json = Config.encode()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                window:Notify("Config", "Config copied to clipboard")
            else
                importBox:Set(json or "")
                window:Notify("Config", "Clipboard unavailable; JSON placed in the box")
            end
        end,
    })
    transfer:AddButton({
        Text = "Reset To Defaults",
        Danger = true,
        Callback = function()
            Config.resetToDefaults()
            window:Notify("Config", "All settings reset to defaults")
        end,
    })

    -- Interface --------------------------------------------------------------
    local interface = tab:AddSection("Interface", true)
    interface:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.accentNames() })
    interface:AddTextbox({ Text = "Toggle key", Flag = "ui.togglekey", Placeholder = "RightShift" })
    interface:AddSlider({ Text = "UI scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })
    interface:AddSwitch({ Text = "Show AX button", Flag = "ui.mobilebutton" })
    interface:AddSwitch({ Text = "Notifications", Flag = "ui.notifications" })
    interface:AddSwitch({ Text = "Debug log", Flag = "ui.debuglog" })

    Binder.watch("ui.theme", function(name)
        Theme.setAccent(name)
    end)
    Binder.watch("ui.togglekey", function(key)
        if not window:SetToggleKey(key) then
            Logger.warn("Unknown key '" .. tostring(key) .. "' (use names like RightShift, LeftControl, K)")
        end
    end)
    Binder.watch("ui.scale", function(scale)
        window:SetUserScale((tonumber(scale) or 100) / 100)
    end)
    window.OnResized = function(size)
        Config.set("ui.width", math.floor(size.X))
        Config.set("ui.height", math.floor(size.Y))
    end
    window:SetSize(Vector2.new(Config.get("ui.width"), Config.get("ui.height")))
    Binder.watch("ui.mobilebutton", function(visible)
        window:SetToggleButtonVisible(visible ~= false)
    end)
    Binder.watch("ui.notifications", function(enabled)
        Notify.setEnabled(enabled ~= false)
    end)
    Binder.watch("ui.debuglog", function(enabled)
        Logger.debugEnabled = enabled == true
    end)

    local about = tab:AddSection(Info.Name, true)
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
        Danger = true,
        Callback = function()
            app.unload()
        end,
    })

    return tab
end
