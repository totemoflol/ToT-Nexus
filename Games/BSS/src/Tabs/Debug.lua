--[[
    Tabs/Debug.lua
    Atlas's Debug tab (from screenshots of Atlas v1.0): Debug and Detected
    Features on the left, Anti Lag on the right, in Atlas's order.

    Show Console opens the floating console (UI/Console.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Binder = require("Features/Binder")
local Codes = require("Features/Misc/Codes")
local TokenKinds = require("Game/TokenKinds")
local Console = require("UI/Console")

return function(window)
    local tab = window:AddTab({ Name = "Debug", Split = true })

    local consoleWindow = Console.build(window)
    Binder.watch("ui.console", function(visible)
        consoleWindow.Visible = visible == true
    end)

    -- [Atlas shot] in this order
    local debug = tab:AddSection("Debug")
    debug:AddSwitch({ Text = "Anonymous Mode", Flag = "misc.anonymous", Tooltip = "Show your username as X on your hive slot, the hive pad and the leaderboards, and hide the player list" })
    debug:AddSwitch({ Text = "Mobile Toggle Button", Flag = "ui.mobilebutton" })
    debug:AddSwitch({ Text = "Show Console", Flag = "ui.console" })
    debug:AddSwitch({ Text = "Auto Rejoin", Flag = "misc.autorejoin", Tooltip = "Rejoins the server when you are disconnected" })
    -- ToT Hub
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
    detected:AddSwitch({
        Text = "Run Without Autofarm",
        Flag = "detected.alone",
        Tooltip = "The fast tweens below also work with Autofarm off, in the field you stand in",
    })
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

    -- ToT Hub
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
    local FOREVER = "Removed for good: switching it off does nothing, it only comes back when you rejoin. "
    local HIDDEN = "Hidden for good (not deleted: the game's own scripts still use these and error when they are gone): "
    antiLag:AddSwitch({ Text = "Anti Lag", Flag = "antilag.enabled", Tooltip = "Lowest graphics quality, still water, no shadows or fog" })
    antiLag:AddSwitch({ Text = "Disable Pollen Pop-ups", Flag = "misc.disablepopups" })
    antiLag:AddSwitch({ Text = "Disable 3D Rendering", Flag = "antilag.disable3d", Tooltip = "Stops drawing the 3D world (saves the most CPU/GPU); the UI keeps working" })
    antiLag:AddSwitch({ Text = "Hide BSS UI", Flag = "antilag.hidebssui", Tooltip = "Hides the game's own interface; this window stays" })
    antiLag:AddSwitch({ Text = "Hide Precise", Flag = "antilag.hideprecise", Tooltip = "Precise marks and beams are not drawn" })
    antiLag:AddSwitch({ Text = "Anti Honeystorm", Flag = "antilag.honeystorm", Tooltip = "Takes the yellow fog away, and the honey tokens while a Honeystorm runs. Honey you walk over still counts, but Autofarm does not go for it" })
    antiLag:AddSwitch({ Text = "Remove Honey Tokens", Flag = "antilag.removehoney", Tooltip = "Plain honey tokens are never drawn, storm or not. Honey you walk over still counts, but Autofarm does not go for it" })
    antiLag:AddHeading("Gone until you rejoin")
    antiLag:AddSwitch({ Text = "Hide Tokens", Flag = "antilag.hidetokens", Tooltip = HIDDEN .. "tokens are drawn invisible but stay collectable." })
    antiLag:AddSwitch({ Text = "Hide Particles", Flag = "misc.hideparticles", Tooltip = FOREVER .. "Particle emitters are deleted and the game's effects (fires, ripples, ability effects) are not played." })
    antiLag:AddSwitch({ Text = "Hide Precise Targets", Flag = "antilag.hideprecisetargets", Tooltip = HIDDEN .. "the Precise bee's crosshair targets are drawn invisible." })
    antiLag:AddSwitch({ Text = "Hide Duped Tokens", Flag = "antilag.hideduped", Tooltip = HIDDEN .. "duped tokens (Digital Bee) are drawn invisible; Farm Duped Tokens still collects them." })
    antiLag:AddSwitch({ Text = "Hide Marks", Flag = "antilag.hidemarks", Tooltip = FOREVER .. "Mark towers are never built. Precise-mark towers still appear while Farm Precise Mark is on." })
    antiLag:AddSwitch({ Text = "Hide Fuzz Bombs", Flag = "antilag.hidefuzz", Tooltip = HIDDEN .. "fuzz bombs, except while Farm Fuzz Bombs is on." })
    antiLag:AddSwitch({ Text = "Hide Bees", Flag = "antilag.hidebees", Tooltip = HIDDEN .. "every bee model." })
    antiLag:AddSwitch({ Text = "Hide Flowers", Flag = "antilag.hideflowers", Tooltip = FOREVER .. "Not done while Farm Leaves is on." })
    antiLag:AddSwitch({ Text = "Destroy Balloons", Flag = "antilag.hideballoons", Tooltip = FOREVER .. "The hive balloon stays (conversion needs it); your field balloons stay while Farm Balloons is on." })
    antiLag:AddSwitch({ Text = "Destroy Textures", Flag = "antilag.textures", Tooltip = FOREVER .. "Textures and decals on the map are deleted (effects and tokens keep theirs)." })
    antiLag:AddSwitch({ Text = "Destroy Decorations", Flag = "antilag.hidedecorations", Tooltip = FOREVER .. "Safe Triggers' parts stay." })
    antiLag:AddSwitch({ Text = "Hide Other Players", Flag = "antilag.hideplayers", Tooltip = HIDDEN .. "other players' characters." })

    return tab
end
