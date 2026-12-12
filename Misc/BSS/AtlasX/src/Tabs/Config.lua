--[[
    Tabs/Config.lua
    Config profiles (create/load/save/delete/import/export, autoload per
    player) and interface settings. Also Unload / Reload.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Binder = require("Features/Binder")
local Player = require("Game/Player")
local Theme = require("UI/Theme")
local Notify = require("UI/Notify")

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Icon = "S", Split = true })
    local playerName = Player.get().Name

    -- Profiles ---------------------------------------------------------------
    local profiles = tab:AddSection("Profiles")
    local currentLabel = profiles:AddLabel("Current: " .. Config.currentName())
    local selected = Config.currentName()
    local profileDropdown = profiles:AddDropdown({
        Text = "Profile",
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

    local row = profiles:AddRow()
    row:AddButton({
        Text = "Load",
        Callback = function()
            local ok, err = Config.load(selected)
            window:Notify("Config", ok and ("Loaded " .. selected) or tostring(err))
            refresh()
        end,
    })
    row:AddButton({
        Text = "Save",
        Callback = function()
            local ok, err = Config.save(true)
            window:Notify("Config", ok and ("Saved " .. Config.currentName()) or ("Save failed: " .. tostring(err)))
        end,
    })
    row:AddButton({
        Text = "Delete",
        Danger = true,
        Callback = function()
            local ok, err = Config.delete(selected)
            window:Notify("Config", ok and ("Deleted config " .. selected) or tostring(err))
            refresh()
        end,
    })

    local newName = profiles:AddTextbox({ Text = "New profile", Placeholder = "name" })
    profiles:AddButton({
        Text = "Create From Current Settings",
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
    profiles:AddSwitch({
        Text = "Autoload current for " .. playerName,
        Default = Config.getAutoload(playerName) == Config.currentName(),
        Callback = function(enabled)
            local profile = enabled and Config.currentName() or nil
            local ok, err = Config.setAutoload(playerName, profile)
            if ok then
                window:Notify("Config", "Set autoload for " .. playerName .. " to " .. tostring(profile or "none"))
            else
                window:Notify("Config", "Autoload not saved: " .. tostring(err))
            end
        end,
    })

    local transfer = tab:AddSection("Import / Export")
    local importBox = transfer:AddTextbox({ Placeholder = "Paste config JSON here" })
    local transferRow = transfer:AddRow()
    transferRow:AddButton({
        Text = "Import",
        Callback = function()
            local ok, err = Config.import(importBox:Get())
            window:Notify("Config", ok and ("Imported config as " .. Config.currentName()) or tostring(err))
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
        Text = Env.hasFileSystem() and ("Settings folder: workspace/" .. Info.Folder)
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
