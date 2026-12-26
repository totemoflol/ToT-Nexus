--[[
    Tabs/Config.lua (Settings)
    left   Movement
           Window: theme, size, how it looks, keys
           ToT Hub: version, reload, unload
    right  Configs: saved in ToT Hub's own folder (AtlasX/configs); accounts that use the same one stay in
           step (Configuration/ConfigManager.lua). An Atlas config, pasted or from the executor's folder, is
           converted after a question (UI/ConvertDialog.lua). The text boxes act when you press Enter
           Performance: Lite Mode, the FPS limit, what is not drawn
           Tools: staying in the game, codes, the console
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Paused = require("Configuration/Paused")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local AccountCheck = require("Features/Misc/AccountCheck")
local Codes = require("Features/Misc/Codes")
local FpsLimit = require("Features/Misc/FpsLimit")
local Player = require("Game/Player")
local TokenKinds = require("Game/TokenKinds")
local Updater = require("Loading/Updater")
local Console = require("UI/Console")
local ConsolePage = require("UI/ConsolePage")
local ConvertDialog = require("UI/ConvertDialog")
local Dialog = require("UI/Dialog")
local Logo = require("UI/Logo")
local Theme = require("UI/Theme")
local Notes = require("Tabs/Notes")

local CREATE_OPTIONS = { "Default", "Copy Current" }

local FOREVER = "Removed for good: when you switch it off, it comes back the next time you join. "
local HIDDEN = "Hidden until you rejoin (not deleted: the game's own scripts still use these): "
local HONEY = {
    { Text = "Anti Honeystorm", Flag = "antilag.honeystorm", Tooltip = "Takes the yellow fog away, and the honey tokens while a Honeystorm runs. Honey you walk over still counts, but Autofarm does not go for it" },
    { Text = "Remove Honey Tokens", Flag = "antilag.removehoney", Tooltip = "Plain honey tokens are never drawn, storm or not. Honey you walk over still counts, but Autofarm does not go for it" },
}
local LESS_LAG = {
    { Text = "Lowest Graphics", Flag = "antilag.enabled", Tooltip = "Lowest graphics quality, still water, no shadows or fog" },
    { Text = "No Pollen Numbers", Flag = "misc.disablepopups" },
    { Text = "Draw Nothing", Flag = "antilag.disable3d", Tooltip = "Stops drawing the 3D world (saves the most); the windows keep working" },
    { Text = "Hide The Game UI", Flag = "antilag.hidebssui", Tooltip = "Hides the game's own interface; this window stays" },
    { Text = "Hide Other Players", Flag = "antilag.hideplayers", Tooltip = "Other players and their bees. The one you follow (Follow Player) stays" },
    { Text = "Hide Bees", Flag = "antilag.hidebees", Tooltip = "All bees, yours too: they still collect and fight, this device just does not draw them or work out where they fly" },
    { Text = "Hide Flowers", Flag = "antilag.hideflowers", Tooltip = "Not done while Leaves (Farming > Field Targets) is on" },
    { Text = "Hide Decorations", Flag = "antilag.hidedecorations", Tooltip = "Not drawn any more, but still something to stand on" },
    { Text = "Hide Precise", Flag = "antilag.hideprecise", Tooltip = "Precise marks and beams are not drawn" },
}
local GONE = {
    { Text = "Hide Tokens", Flag = "antilag.hidetokens", Tooltip = HIDDEN .. "tokens can still be collected" },
    { Text = "Hide Particles", Flag = "misc.hideparticles", Tooltip = FOREVER .. "Particles are deleted and the game's effects (fires, ripples, abilities) are not played" },
    { Text = "Hide Precise Targets", Flag = "antilag.hideprecisetargets", Tooltip = HIDDEN .. "the Precise bee's crosshairs" },
    { Text = "Hide Duped Tokens", Flag = "antilag.hideduped", Tooltip = HIDDEN .. "duped tokens (Digital Bee). Duped Tokens (Farming) still collects them" },
    { Text = "Hide Marks", Flag = "antilag.hidemarks", Tooltip = FOREVER .. "Mark towers are never built, except Precise ones while Precise Marks (Farming) is on" },
    { Text = "Hide Fuzz Bombs", Flag = "antilag.hidefuzz", Tooltip = HIDDEN .. "fuzz bombs, except while Fuzz Bombs (Farming) is on" },
    { Text = "Remove Balloons", Flag = "antilag.hideballoons", Tooltip = FOREVER .. "The hive balloon stays (conversion needs it); your field balloons stay while Balloons (Farming) is on" },
    { Text = "Remove Textures", Flag = "antilag.textures", Tooltip = FOREVER .. "Textures and decals on the map (effects and tokens keep theirs)" },
}
local ALL_LAG = {}
for _, list in ipairs({ LESS_LAG, HONEY, GONE }) do
    table.move(list, 1, #list, #ALL_LAG + 1, ALL_LAG)
end

local FAST = "While Autofarm farms, flies at 300 studs/s "
local RISK = ". Moving this fast can get you kicked"
local RISKY = {
    { Text = "Fly To Showers", Flag = "detected.fastshowertween", Tooltip = FAST .. "to falling stars and meteors, smallest first, and waits on each until it lands" .. RISK },
    { Text = "Fly To Coconuts", Flag = "detected.fastcoconuttween", Tooltip = FAST .. "to coconuts and combo coconuts (Lowest Combo applies) and waits until they land" .. RISK },
    { Text = "Fly To Rare Tokens", Flag = "detected.fastraretween", Tooltip = FAST .. "to tokens from Rare Tokens in your field" .. RISK },
}

local function switches(page, list)
    for _, item in ipairs(list) do
        page:AddSwitch(item)
    end
end

return function(window, app)
    local tab = window:AddTab({ Name = "Config", Split = true })
    local playerName = Player.get().Name

    -- Left column ------------------------------------------------------------
    local movement = tab:AddCard("Movement")
    movement:AddDropdown({ Text = "Travel By", Flag = "vars.movement", Options = { "Tween", "Walk" }, Wide = true, Tooltip = "Between places. Tween flies there, Walk goes on foot" })
    -- [Atlas] tween speed is 1-12 (x10 studs/s, handler 186)
    movement:AddSlider({ Text = "Flight Speed", Flag = "vars.tweenspeed", Min = 1, Max = 12, Tooltip = "Times 10 studs a second. Above 8 is not recommended" })
    movement:AddFeature({
        Text = "Change Walk Speed",
        Flag = "vars.walkspeedenabled",
        Tooltip = "How fast you walk. When your gear or Haste makes you faster than this, you keep that. Above 70 is not recommended. If your character slides or gets stuck on ledges, change it",
        Detail = function()
            if Config.get("vars.dynamicwalkspeed") then
                return ("%.2fx"):format(Config.get("vars.dynamicwalkspeedmult"))
            end
            return tostring(Config.get("vars.walkspeed"))
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Walk Speed", Flag = "vars.walkspeed", Min = 16, Max = 100 })
            page:AddSwitch({
                Text = "Scale Walk Speed",
                Flag = "vars.dynamicwalkspeed",
                Tooltip = "Walk speed = your BASE speed (gear and bees, no Haste or other buffs) times Speed Multiplier, and never below what the game gives you at that moment. Haste is x2 at ten stacks, so the multiplier never stacks on a buff. Replaces the fixed Walk Speed while on",
            })
            page:AddSlider({ Text = "Speed Multiplier", Flag = "vars.dynamicwalkspeedmult", Min = 1, Max = 2, Step = 0.05, Suffix = "x", Tooltip = "How much faster than your base speed (1x - 2x; 2x is the speed of a full Haste)" })
            if not Paused.Precise then
                page:AddSlider({
                    Text = "Precise Speed Limit",
                    Flag = "vars.precisespeedbonus",
                    Min = 0,
                    Max = 100,
                    Step = 5,
                    Suffix = "%",
                    Tooltip = "While one of your Precise targets is up, the walk speed is limited to the game's own speed (33 and up, more with Haste) plus this much. 100% = no limit at all. Running faster than the server expects at those targets is suspected of getting accounts kicked",
                })
            end
        end,
    })
    movement:AddFeature({
        Text = "Change Jump Power",
        Flag = "vars.jumpenabled",
        Detail = Notes.value("vars.jumppower"),
        Settings = function(page)
            page:AddSlider({ Text = "Jump Power", Flag = "vars.jumppower", Min = 50, Max = 150 })
        end,
    })
    movement:AddSwitch({ Text = "Glide Downhill", Flag = "vars.walkglide", Tooltip = "When the way goes downhill, Walk opens the equipped glider and glides down instead of walking round (needs a glider; only used when it saves a few seconds)" })

    local look = tab:AddCard("Window")
    look:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.names(), Wide = true })
    look:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })
    look:AddFeature({
        Text = "Look",
        Tooltip = "The window, the round button and the messages",
        Settings = function(page)
            page:AddSwitch({
                Text = "Animated Background",
                Flag = "ui.animatedbg",
                Tooltip = "Moving stars, petals, embers and lights behind the window on the scene themes. Off keeps the still picture (a little lighter on slow devices)",
            })
            page:AddSwitch({ Text = "Round Button", Flag = "ui.mobilebutton", Tooltip = "Opens and hides this window. Without a keyboard it always comes back while the window is hidden" })
            page:AddDropdown({
                Text = "Toggle Icon",
                Flag = "ui.toggleicon",
                Options = Logo.Icons,
                Wide = true,
                Tooltip = "The picture on the round button. Every bee has its own colours, ring and click effect",
            })
            page:AddSwitch({
                Text = "Mini Status",
                Flag = "ui.ministatus",
                Tooltip = "While the window is hidden, the round button shows the running task, honey per hour and how full the bag is",
            })
            page:AddSwitch({ Text = "Notifications", Flag = "ui.notifications" })
        end,
    })
    look:AddFeature({
        Text = "Keys",
        Tooltip = "Press a box, then the key you want (Escape: leave it as it is)",
        Detail = Notes.value("ui.togglekey"),
        Settings = function(page)
            page:AddKeybind({ Text = "Toggle Key", Flag = "ui.togglekey", Wide = true, Tooltip = "Opens and hides this window" })
            page:AddKeybind({ Text = "Stop Everything Key", Flag = "ui.stopkey", Clearable = true, Wide = true, Tooltip = "Turns Stop Everything on and off. Backspace: no key" })
        end,
    })

    local about = tab:AddCard(Info.Name)
    about:AddLabel({ Text = ("Version %s - executor: %s"):format(Info.Version, Env.executorName()), Sub = true })
    local updates = about:AddLabel({ Text = Updater.status(), Sub = true })
    tab:Loop("ui.config.version", 5, function()
        updates:Set(Updater.status())
    end)
    if not Env.hasFileSystem() then
        about:AddLabel({ Text = "This executor has no file API: settings will not be saved", Sub = true })
    end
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

    -- Right column -----------------------------------------------------------
    local profiles = tab:AddCard("Configs", true)
    local selected = Config.currentName()
    local loadedLabel = profiles:AddLabel("Loaded: " .. selected)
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

    -- An Atlas config was converted (or not).
    local function converted(ok, result, loaded)
        if ok then
            select(result)
        end
        done(ok, loaded and ("Converted. You are on %s now"):format(tostring(result))
            or ("Converted to %s. Press Load to use it"):format(tostring(result)), result)
    end

    -- A box that does something with its text when Enter is pressed, and is empty again afterwards.
    local function actionBox(page, placeholder, tooltip, run)
        local box
        box = page:AddTextbox({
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
    -- Check My Account (experimental): reads the hive, measures the best fields, then offers a whole config for it
    local function checked(result, why)
        if not result then
            window:Notify("Check My Account", "Stopped: " .. tostring(why), 5)
            return
        end
        local function keep(use)
            local ok, name, loaded = AccountCheck.save(result, use)
            if ok then
                select(name)
            end
            done(ok, loaded and ("You are on %s now"):format(name) or ("Saved as %s. Press Load to use it"):format(tostring(name)), name)
        end
        Dialog.open(window, {
            Title = "A config for this account",
            Text = ('It becomes a new config, "%s". The one you use now is not changed.'):format(result.Name),
            Groups = result.Groups,
            Buttons = {
                { Text = "Save And Use", Kind = "primary", Callback = function()
                    keep(true)
                end },
                { Text = "Only Save", Callback = function()
                    keep(false)
                end },
                { Text = "Cancel" },
            },
        })
    end
    profiles:AddFeature({
        Text = "Check My Account",
        Experimental = "Account Check",
        Tooltip = "Reads your hive (bees, colours, levels), counts your frames and measures the best fields for it, then writes a whole config for this account. Takes about two minutes; your character goes to the fields meanwhile",
        Detail = function()
            local now = AccountCheck.state()
            return now.running and ("%d of %d"):format(math.min(now.step, now.steps), now.steps) or ""
        end,
        Settings = function(page)
            page:AddLabel({
                Text = "Reads your hive and gear, counts the frames a second and stands in the three best fields for your bees for half a minute each. Then it shows a whole config for this account, and you choose whether to save or use it. Window, speeds, keys and your hive plan stay as they are.",
                Sub = true,
            })
            local progress = page:AddLabel({ Text = " " })
            local start
            start = page:AddButton({
                Text = "Start The Check",
                Kind = "primary",
                Callback = function()
                    if AccountCheck.state().running then
                        AccountCheck.stop()
                        return
                    end
                    local ok, why = AccountCheck.start(function(result, problem)
                        checked(result, problem)
                    end)
                    if not ok then
                        window:Notify("Check My Account", tostring(why), 3)
                    end
                end,
            })
            page:Loop("ui.accountcheck", 0.5, function()
                local now = AccountCheck.state()
                start:SetText(now.running and "Stop The Check" or "Start The Check")
                progress:Set(now.text ~= "" and (now.running and ("Step %d of %d: %s"):format(math.min(now.step, now.steps), now.steps, now.text) or now.text) or "Not run yet")
            end)
        end,
    })
    profiles:AddFeature({
        Text = "Create And Rename",
        Tooltip = "A change reaches every account on this device that uses the same config within seconds",
        Settings = function(page)
            actionBox(page, "Save As", "Type a name and press Enter: saves the current settings under it and switches to it", function(text)
                local ok, result = Config.create(text)
                if ok then
                    select(result)
                end
                done(ok, "Created config " .. tostring(result), result)
            end)
            -- [Atlas] handler 33: "Create Config" makes a new Preset N
            page:AddDropdown({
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
            if #Config.atlasNames() > 0 then
                page:AddDropdown({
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
            actionBox(page, "Rename Config", "Type a new name for the selected config and press Enter", function(text)
                local old = selected
                local ok, result = Config.rename(old, text)
                if ok then
                    select(result)
                end
                done(ok, "Renamed " .. old .. " to " .. tostring(result), result)
            end)
            page:AddButton({
                Text = "Delete Config",
                Kind = "danger",
                Confirm = "Press again to delete it",
                Tooltip = "The one selected in the list, never the loaded one",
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
        end,
    })
    profiles:AddFeature({
        Text = "Share And Autoload",
        Tooltip = "A config as text, and which one another account uses",
        Settings = function(page)
            page:AddButton({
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
            actionBox(page, "Import Config", "Paste a config (a ToT Hub or an Atlas one) and press Enter; it is saved as a new Preset N here and your loaded config stays as it is", function(text)
                local atlas = Config.pastedAtlas(text)
                if atlas then
                    ConvertDialog.show(window, atlas, nil, converted)
                    return
                end
                local ok, result = Config.import(text)
                done(ok, "Imported config as " .. tostring(result), result)
            end)
            -- [Atlas] handler 39: type a username, press Enter
            actionBox(page, "Autoload For Username", "Type the username of another account and press Enter: it switches to the selected config, within seconds when it is running", function(text)
                local ok, err = Config.setAutoload(text, selected)
                done(ok, "Set autoload for " .. text .. " to " .. selected, err)
            end)
            page:AddButton({
                Text = "Clear My Autoload",
                Tooltip = "Removes the autoload entry of " .. playerName,
                Callback = function()
                    local ok, err = Config.setAutoload(playerName, nil)
                    done(ok, "Cleared autoload for " .. playerName, err)
                end,
            })
            page:AddButton({
                Text = "Reset To Defaults",
                Kind = "danger",
                Confirm = "Press again to reset every setting",
                Tooltip = "Puts every setting of the loaded config back to its default",
                Callback = function()
                    Config.resetToDefaults()
                    window:Notify("Config", "All settings reset to defaults")
                end,
            })
        end,
    })

    local performance = tab:AddCard("Performance", true)
    performance:AddFeature({
        Text = "Lite Mode",
        Flag = "special.lite",
        Tooltip = "For farming on slow devices. The map is not drawn but as solid as before; switch it off and everything comes back",
        Settings = function(page)
            page:AddLabel({ Text = "Not drawn: the map, flowers, all bees (yours still work), other players, effects, pollen numbers and the buff bar", Sub = true })
            page:AddLabel({ Text = "Still there: bears, machines, shops, gates, tokens, planters, monsters and your hive. Fields are flat plates", Sub = true })
        end,
    })
    if FpsLimit.possible() then
        performance:AddSlider({
            Text = "FPS Limit",
            Flag = "special.fpslimit",
            Min = 0,
            Max = 60,
            Step = 5,
            Zero = "Off",
            Tooltip = "For several accounts on one device: 15 to 20 each leaves enough for all of them. Never lower than 10; under 15 the character gets slower too",
        })
    end
    performance:AddFeature({
        Text = "Less Lag",
        Tooltip = "Single things to leave out. Lite Mode does most of these at once",
        Detail = Notes.on(ALL_LAG),
        Wide = true,
        Settings = function(page)
            switches(page, LESS_LAG)
            switches(page.Right, HONEY)
            page.Right:AddHeading("Gone until you rejoin")
            switches(page.Right, GONE)
        end,
    })

    local tools = tab:AddCard("Tools", true)
    tools:AddSwitch({ Text = "Auto Rejoin", Flag = "misc.autorejoin", Tooltip = "Rejoins the server when you are disconnected" })
    tools:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Keeps Roblox from removing you for doing nothing" })
    tools:AddSwitch({ Text = "Anonymous Mode", Flag = "misc.anonymous", Tooltip = "For screenshots and streams. Your accounts are X on hive slots, hive pads and leaderboards, and Account 1, 2, 3 in this window; the player list is hidden" })
    tools:AddFeature({
        Text = "Codes",
        Tooltip = "Redeems codes on this account, separated by commas",
        Settings = function(page)
            page:AddTextbox({ Flag = "misc.codes", Wide = true, Placeholder = "Codes (comma separated)" })
            page:AddButton({
                Text = "Redeem Codes",
                Callback = function()
                    local ok, result = Codes.redeem(Config.get("misc.codes"))
                    window:Notify("Codes", ok and ("Tried " .. result .. " code(s)") or result)
                end,
            })
        end,
    })
    tools:AddFeature({
        Text = "Risky",
        Tooltip = "Use these at your own risk",
        Detail = Notes.on(RISKY),
        Settings = function(page)
            switches(page, RISKY)
            page:AddModal({
                Text = "Rare Tokens",
                Flag = "detected.rares",
                Options = TokenKinds.rareOptions(),
                Tooltip = "Tokens for Fly To Rare Tokens. Sticker: sticker tokens",
            })
            page:AddSwitch({
                Text = "Run Without Autofarm",
                Flag = "detected.alone",
                Tooltip = "The flights above also work with Autofarm off, in the field you stand in",
            })
            page:AddHeading("Not risky")
            page:AddSwitch({
                Text = "Disable Dangerous Triggers",
                Flag = "misc.safetriggers",
                Tooltip = "Keeps you from walking into the Diamond Mask Hall, the Retro portal and the pit of the 30 Bee Zone",
            })
        end,
    })
    ConsolePage.record(window)
    tools:AddFeature({
        Text = "Console",
        Width = 640,
        Settings = function(page)
            ConsolePage.fill(page, window)
            page:AddSwitch({ Text = "Show Console", Flag = "ui.console", Tooltip = "Keeps a small console on the screen, also while this window is hidden" })
            page:AddSwitch({ Text = "Debug Log", Flag = "ui.debuglog", Tooltip = "Also log debug lines" })
        end,
    })
    local floating = nil -- the console that stays on the screen, made when it is wanted
    Binder.watch("ui.console", function(visible)
        if visible == true and not floating then
            floating = Console.build(window)
        end
        if floating then
            floating.Visible = visible == true
        end
    end)

    ConvertDialog.offer(window, playerName, converted)

    return tab
end
