--[[
    Tabs/Config.lua
    The Config tab: Movement and the window's own settings on the left, configs on the right.
    Configs are saved in ToT Hub's own folder (AtlasX/configs); accounts that use the same one stay in
    step (Configuration/ConfigManager.lua). An Atlas config, pasted or from the
    executor's folder, is converted after a question (UI/ConvertDialog.lua).
    The text boxes act when you press Enter.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Paused = require("Configuration/Paused")
local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Player = require("Game/Player")
local Updater = require("Loading/Updater")
local ConvertDialog = require("UI/ConvertDialog")

local CREATE_OPTIONS = { "Default", "Copy Current" }

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Split = true })
    local playerName = Player.get().Name

    -- Movement (left) ------------------------------------------------------------
    -- [Atlas shot] in this order
    local movement = tab:AddSection("Movement")
    movement:AddDropdown({ Text = "Travel By", Flag = "vars.movement", Options = { "Tween", "Walk" }, Wide = true })
    movement:AddSwitch({ Text = "Change Walk Speed", Flag = "vars.walkspeedenabled" })
    movement:AddSlider({ Text = "Walk Speed", Flag = "vars.walkspeed", Min = 16, Max = 100, Tooltip = "How fast you walk. When your gear or Haste makes you faster than this, you keep that" })
    movement:AddSwitch({
        Text = "Scale Walk Speed",
        Flag = "vars.dynamicwalkspeed",
        Tooltip = "Walk speed = your BASE speed (gear and bees, no Haste or other buffs) times Speed Multiplier, and never below what the game gives you at that moment. Haste is x2 at ten stacks, so the multiplier never stacks on a buff. Replaces the fixed Walk Speed while on",
    })
    movement:AddSlider({ Text = "Speed Multiplier", Flag = "vars.dynamicwalkspeedmult", Min = 1, Max = 2, Step = 0.05, Suffix = "x", Tooltip = "How much faster than your base speed (1x - 2x; 2x is the speed of a full Haste)" })
    if Paused.Precise then
        movement:AddCrossed("Slider", "Precise Speed Limit", Paused.Precise)
    else
        movement:AddSlider({
            Text = "Precise Speed Limit",
            Flag = "vars.precisespeedbonus",
            Min = 0,
            Max = 100,
            Step = 5,
            Suffix = "%",
            Tooltip = "While one of your Precise targets is up, the walk speed is limited to the game's own speed (33 and up, more with Haste) plus this much. 100% = no limit at all. Running faster than the server expects at those targets is suspected of getting accounts kicked",
        })
    end
    -- [Atlas] tween speed is 1-12 (x10 studs/s, handler 186)
    movement:AddSlider({ Text = "Flight Speed", Flag = "vars.tweenspeed", Min = 1, Max = 12 })
    movement:AddLabel("Speeds above 70 and 8 are not recommended")
    movement:AddLabel("If your character is sliding or stuck on ledges change it")
    -- ToT Hub
    movement:AddSwitch({ Text = "Glide Downhill", Flag = "vars.walkglide", Tooltip = "When the way goes downhill, Walk opens the equipped glider and glides down instead of walking round (needs a glider; only used when it saves a few seconds)" })
    movement:AddSwitch({ Text = "Change Jump Power", Flag = "vars.jumpenabled" })
    movement:AddSlider({ Text = "Jump Power", Flag = "vars.jumppower", Min = 50, Max = 150 })

    -- Configs (right) ----------------------------------------------------------------
    local profiles = tab:AddSection("Configs", true)
    local selected = Config.currentName()
    local loadedLabel = profiles:AddLabel("Loaded: " .. selected)
    profiles:AddLabel({ Text = "A change reaches every account on this device that uses the same config within seconds", Sub = true })
    local profileDropdown = profiles:AddDropdown({
        Text = "Selected Config",
        Options = Config.list,
        Default = selected,
        Wide = true,
        Callback = function(value)
            selected = value
        end,
    })

    -- Says how it went and brings the list and the "Loaded" line up to date.
    local function done(ok, success, problem)
        window:Notify("Config", ok and success or tostring(problem))
        loadedLabel:Set("Loaded: " .. Config.currentName())
        profileDropdown:Refresh()
    end
    local function select(name)
        selected = name
        profileDropdown:Set(name)
    end
    Config.onLoaded(function(name) -- chosen for this account on another one
        select(name)
        loadedLabel:Set("Loaded: " .. name)
        profileDropdown:Refresh()
    end)

    local main = profiles:AddRow()
    main:AddButton({
        Text = "Load",
        Kind = "primary",
        Tooltip = "Uses the selected config on this account, now and at every start. Royal Jelly rolls, Auto Build and the delete switches are off afterwards",
        Callback = function()
            local ok, err = Config.load(selected)
            done(ok, "Loaded config " .. selected, err)
        end,
    })
    main:AddButton({
        Text = "Save",
        Tooltip = "Saves the loaded config now. Changes are also saved by themselves a moment after you make them",
        Callback = function()
            local ok, err = Config.save(true)
            done(ok, "Saved config " .. Config.currentName(), "Save failed: " .. tostring(err))
        end,
    })

    -- [Atlas] handler 33: "Create Config" makes a new Preset N
    profiles:AddDropdown({
        Text = "Create Config",
        Options = CREATE_OPTIONS,
        Action = true,
        Wide = true,
        Callback = function(choice)
            if choice == nil then
                return
            end
            local ok, result
            if choice == "Copy Current" then
                ok, result = Config.createCopy()
            else
                ok, result = Config.createPreset()
            end
            done(ok, "Created config " .. tostring(result), result)
        end,
    })

    -- An Atlas config was converted (or not).
    local function converted(ok, result, loaded)
        if ok then
            select(result)
        end
        done(ok, loaded and ("Converted. You are on %s now"):format(tostring(result))
            or ("Converted to %s. Press Load to use it"):format(tostring(result)), result)
    end
    if #Config.atlasNames() > 0 then
        profiles:AddDropdown({
            Text = "Convert Atlas Config",
            Options = Config.atlasNames,
            Action = true,
            Wide = true,
            Tooltip = "The Atlas configs in your executor's folder. Shows what does not come along before anything is done",
            Callback = function(name)
                local decoded, problem = Config.readAtlas(name)
                if decoded then
                    ConvertDialog.show(window, decoded, name, converted)
                else
                    window:Notify("Config", tostring(problem))
                end
            end,
        })
    end

    -- A box that does something with its text when Enter is pressed, and is empty again afterwards.
    local function actionBox(section, placeholder, tooltip, run)
        local box
        box = section:AddTextbox({
            Placeholder = placeholder,
            Tooltip = tooltip,
            Wide = true,
            Callback = function(text)
                text = Util.trim(text or "")
                if text ~= "" then
                    run(text)
                    box:Set("")
                end
            end,
        })
    end
    actionBox(profiles, "Save As", "Type a name and press Enter: saves the current settings under it and switches to it", function(text)
        local ok, result = Config.create(text)
        if ok then
            select(result)
        end
        done(ok, "Created config " .. tostring(result), result)
    end)
    actionBox(profiles, "Rename Config", "Type a new name for the selected config and press Enter", function(text)
        local old = selected
        local ok, result = Config.rename(old, text)
        if ok then
            select(result)
        end
        done(ok, "Renamed " .. old .. " to " .. tostring(result), result)
    end)
    profiles:AddButton({
        Text = "Delete Config",
        Kind = "danger",
        Confirm = "Press again to delete it",
        Callback = function()
            if not Config.exists(selected) then
                window:Notify("Config", "Config not found")
            elseif selected == Config.currentName() then
                window:Notify("Config", "Cannot delete the loaded config")
            else
                local name = selected
                local ok, err = Config.delete(name)
                if ok then
                    select(Config.currentName())
                end
                done(ok, "Deleted config " .. name, err)
            end
        end,
    })

    local share = tab:AddSection("Share And Autoload", true, true)
    share:AddButton({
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
    -- [Atlas] handler 32: paste a config and press Enter
    actionBox(share, "Import Config", "Paste a config (a ToT Hub or an Atlas one) and press Enter; it is saved as a new Preset N here and your loaded config stays as it is", function(text)
        local atlas = Config.pastedAtlas(text)
        if atlas then
            ConvertDialog.show(window, atlas, nil, converted)
            return
        end
        local ok, result = Config.import(text)
        done(ok, "Imported config as " .. tostring(result), result)
    end)
    -- [Atlas] handler 39: type a username, press Enter
    actionBox(share, "Autoload For Username", "Type the username of another account and press Enter: it switches to the selected config, within seconds when it is running", function(text)
        local ok, err = Config.setAutoload(text, selected)
        done(ok, "Set autoload for " .. text .. " to " .. selected, err)
    end)
    share:AddButton({
        Text = "Clear My Autoload",
        Tooltip = "Removes the autoload entry of " .. playerName,
        Callback = function()
            local ok, err = Config.setAutoload(playerName, nil)
            done(ok, "Cleared autoload for " .. playerName, err)
        end,
    })
    share:AddButton({
        Text = "Reset To Defaults",
        Kind = "danger",
        Confirm = "Press again to reset every setting",
        Tooltip = "Puts every setting of the loaded config back to its default",
        Callback = function()
            Config.resetToDefaults()
            window:Notify("Config", "All settings reset to defaults")
        end,
    })

    -- Interface (ToT Hub) ---------------------------------------------------------
    -- Theme, background, scale and the toggle icon are in the Special tab.
    local interface = tab:AddSection("Interface", false, true)
    interface:AddKeybind({
        Text = "Toggle Key",
        Flag = "ui.togglekey",
        Wide = true,
        Tooltip = "Opens and hides this window. Press the box, then the key you want (Escape: leave it as it is)",
    })
    interface:AddKeybind({
        Text = "Stop Everything Key",
        Flag = "ui.stopkey",
        Clearable = true,
        Wide = true,
        Tooltip = "Turns Stop Everything on and off. Press the box, then the key you want (Escape: leave it as it is, Backspace: no key)",
    })
    interface:AddSwitch({ Text = "Notifications", Flag = "ui.notifications" })

    local about = tab:AddSection(Info.Name, true, true)
    about:AddLabel({ Text = ("Version %s - executor: %s"):format(Info.Version, Env.executorName()), Sub = true })
    local updates = about:AddLabel({ Text = Updater.status(), Sub = true })
    tab:Loop("ui.config.version", 5, function()
        updates:Set(Updater.status())
    end)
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
        Kind = "danger",
        Callback = function()
            app.unload()
        end,
    })

    ConvertDialog.offer(window, playerName, converted)

    return tab
end
