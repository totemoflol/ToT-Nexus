--[[
    Tabs/Combat.lua
    left   Field Mobs: what happens when one shows up, which are hunted, the special bees
           Gear In Fights
    right  Bosses: each with its timer in the row (Game/Bosses)
           Challenges: Robo Bear, the ants, Stick Bug
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Bosses = require("Game/Bosses")
local Bugs = require("Game/Bugs")
local Data = require("Game/Data")
local Hive = require("Game/Hive")
local FightItems = require("Features/Combat/FightItems")
local RoboChallenge = require("Features/Combat/RoboChallenge")
local StickBug = require("Features/Combat/StickBug")
local Notes = require("Tabs/Notes")

local METHODS = { "Walk", "Tween" }
local RBC_TARGETS = {
    { Text = "Gold Cogmowers", Flag = "rbc.goldcogs" },
    { Text = "Cogmowers", Flag = "rbc.cogs" },
    { Text = "Cogturrets", Flag = "rbc.cogturrets" },
    { Text = "Mega Mechsquitos", Flag = "rbc.megamech" },
    { Text = "Mechsquitos", Flag = "rbc.mech" },
}
local HUNTED = {}
for _, typeName in ipairs(Bugs.Types) do
    table.insert(HUNTED, { Flag = "combat.bugtypes." .. typeName })
end

local function levels(page, low, high, most)
    page:AddSlider({ Text = "Min Level", Flag = low, Min = 1, Max = most })
    page:AddSlider({ Text = "Max Level", Flag = high, Min = 1, Max = most })
end
local function levelNote(low, high)
    return function()
        return ("level %d-%d"):format(Config.get(low), Config.get(high))
    end
end

local function roboGear(page)
    page:AddDropdown({ Text = "Colour Set", Flag = "rbc.preset", Options = RoboChallenge.Presets, Tooltip = "Your hive's colour: wears that colour's mask and collector. Where one is not set, the general one is worn" })
    page:AddSwitch({ Text = "Wear A Mask", Flag = "rbc.usemask", Tooltip = "Wear this mask during the challenge (the Usual Mask of Farming > Wear Honey Mask afterwards)" })
    page:AddDropdown({ Text = "Mask", Flag = "rbc.mask", Options = Data.Masks })
    page:AddSwitch({ Text = "Wear A Collector", Flag = "rbc.usetool" })
    page:AddTextbox({ Text = "Collector", Flag = "rbc.tool", Placeholder = "e.g. Porcelain Dipper", Wide = true })
    page.Right:AddHeading("Colour sets")
    for _, color in ipairs({ "Red", "Blue", "White" }) do
        local key = "rbc." .. color:lower()
        page.Right:AddDropdown({ Text = color .. " Mask", Flag = key .. "mask", Options = Data.Masks })
        page.Right:AddTextbox({ Text = color .. " Collector", Flag = key .. "tool", Placeholder = "for the " .. color .. " set", Wide = true })
    end
end

local function robo(page)
    page:AddSwitch({ Text = "Start By Itself", Flag = "rbc.autostart", Tooltip = "Talk to Robo Bear to start a challenge (needs a Robo Pass)" })
    page:AddSlider({ Text = "Start Attempt Every", Flag = "rbc.startinterval", Min = 1, Max = 60, Suffix = "m" })
    page:AddSwitch({ Text = "Collect When No Mobs", Flag = "rbc.farmidle" })
    page:AddSwitch({ Text = "Track Mobs", Flag = "rbc.trackmobs", Tooltip = "Also go after the ticked targets the game moves as flying entities instead of monsters" })
    page:AddChips({ Text = "Targets", Columns = 2, Items = RBC_TARGETS })
    page:AddFeature({
        Text = "Masks And Collectors",
        Tooltip = "What is worn during the challenge",
        Detail = Notes.value("rbc.preset", function(value)
            return value ~= "None" and value or ""
        end),
        Wide = true,
        Settings = roboGear,
    })
    page:AddFeature({
        Text = "Upgrades And Materials",
        Tooltip = "Type the names exactly as the game shows them on the upgrade and material buttons, best first. The first one found on screen is picked",
        Settings = function(inner)
            inner:AddSwitch({ Text = "Buy Upgrades", Flag = "rbc.upgradesenabled" })
            inner:AddTextbox({ Text = "Upgrades", Flag = "rbc.upgrades", Placeholder = "comma separated, best first", Wide = true })
            inner:AddSwitch({ Text = "Use Materials", Flag = "rbc.materialsenabled" })
            inner:AddTextbox({ Text = "Materials", Flag = "rbc.materials", Placeholder = "comma separated, best first", Wide = true })
        end,
    })
    local status = page:AddLabel({ Text = RoboChallenge.status(), Sub = true })
    page:Loop("ui.rbc", 2, function()
        status:Set(RoboChallenge.status())
    end)
end

return function(window)
    local tab = window:AddTab({ Name = "Combat", Split = true })

    -- Left column ------------------------------------------------------------
    local mobs = tab:AddCard("Field Mobs")
    mobs:AddFeature({
        Text = "Fight Field Mobs",
        Flag = "combat.avoidmobs",
        Tooltip = "A bug in the field: the character flies to the middle of the field (never into the bug), stands still there and jumps while the bees fight",
        Settings = function(page)
            page:AddSwitch({
                Text = "Run From Lost Fights",
                Flag = "autofarm.leavedanger",
                Tooltip = "When a mob is winning, fly to a safer field, heal for a minute and come back. Dying never closes a field. The Mountain Top Field is always left while the Mondo Chick is up, and any field with a Vicious Bee that hurts you, unless you hunt them",
            })
            page:AddSwitch({
                Text = "Re-enter When A Mob Is Stuck",
                Flag = "combat.unstickmobs",
                Experimental = "Re-enter When A Mob Is Stuck",
                Tooltip = "A mob that has not died after 20 s and has taken no hit for 6 s is stuck: fly out of the field and back in, twice at most. A mob that is still being hit is only slow to kill (a weak hive) and is fought on. Also for Hunt Field Mobs",
            })
            page:AddSwitch({
                Text = "Stay For Drops",
                Flag = "combat.staydrops",
                Experimental = "Stay For Drops",
                Tooltip = "After every kill, stay and pick up all the tokens the mob dropped before going on (up to 15 s). Also for Hunt Field Mobs",
            })
        end,
    })
    -- Beside each mob: how many of its spawners are ready, the time left, or the bees needed.
    mobs:AddFeature({
        Text = "Hunt Field Mobs",
        Tooltip = "Goes to the ticked mobs when they are ready, the weakest first",
        Detail = Notes.on(HUNTED),
        Settings = function(page)
            local switches = {}
            for index = #Bugs.Types, 1, -1 do
                local typeName = Bugs.Types[index]
                switches[typeName] = page:AddSwitch({ Text = "Kill " .. typeName, Flag = "combat.bugtypes." .. typeName, Detail = true })
            end
            local function setAll(value)
                for _, typeName in ipairs(Bugs.Types) do
                    Config.set("combat.bugtypes." .. typeName, value)
                end
            end
            local row = page:AddRow()
            row:AddButton({
                Text = "All",
                Callback = function()
                    setAll(true)
                end,
            })
            row:AddButton({
                Text = "None",
                Callback = function()
                    setAll(false)
                end,
            })
            page:AddSwitch({ Text = "Collect Drops", Flag = "combat.bugloot", Tooltip = "After killing a mob, pick up the tokens lying where it died" })
            page:AddSwitch({
                Text = "Re-enter When A Mob Is Stuck",
                Flag = "combat.unstickmobs",
                Experimental = "Re-enter When A Mob Is Stuck",
                Tooltip = "A mob that has not died after 20 s and has taken no hit for 6 s is stuck: fly out of the field and back in, twice at most. A mob that is still being hit is only slow to kill (a weak hive) and is fought on. Also for Hunt Field Mobs",
            })
            page:AddSwitch({
                Text = "Stay For Drops",
                Flag = "combat.staydrops",
                Experimental = "Stay For Drops",
                Tooltip = "After every kill, stay and pick up all the tokens the mob dropped before going on (up to 15 s). Also for Hunt Field Mobs",
            })
            page:Loop("ui.bugtimers", 1, function()
                local bees = Hive.beeCount()
                for typeName, switch in pairs(switches) do
                    switch:SetDetail((Bugs.status(typeName, bees)))
                end
            end)
        end,
    })
    mobs:AddFeature({
        Text = "Vicious Bee",
        Flag = "combat.killvicious",
        Tooltip = "Hunts Vicious Bees on this server",
        Detail = levelNote("combat.viciousmin", "combat.viciousmax"),
        Settings = function(page)
            levels(page, "combat.viciousmin", "combat.viciousmax", 12)
            page:AddSwitch({ Text = "Only Gifted Ones", Flag = "combat.giftedvicious", Tooltip = "Fight only Gifted Vicious Bees, not the plain ones" })
        end,
    })
    mobs:AddFeature({
        Text = "Windy Bee",
        Flag = "combat.killwindy",
        Tooltip = "Hunts Windy Bees on this server",
        Detail = levelNote("combat.windymin", "combat.windymax"),
        Settings = function(page)
            levels(page, "combat.windymin", "combat.windymax", 25)
        end,
    })

    local gear = tab:AddCard("Gear In Fights")
    gear:AddFeature({
        Text = "Wear Demon Mask",
        Flag = "combat.demonmask",
        Tooltip = "Wear the Demon Mask while fighting",
        Detail = Notes.names("combat.dmwhitelist", "every boss"),
        Settings = function(page)
            page:AddModal({ Text = "Demon Mask Fights", Flag = "combat.dmwhitelist", Options = { "Commando Chick", "Coconut Crab", "Tunnel Bear", "King Beetle", "Stump Snail" }, Tooltip = "Bosses to wear the Demon Mask for (none ticked = all)" })
        end,
    })
    gear:AddFeature({
        Text = "Use Stingers",
        Flag = "combat.stingers",
        Tooltip = "Use a Stinger (x1.5 bee attack for 30 s) every 30 s during the ticked fights",
        Detail = Notes.names("combat.wlstingers", "no fight ticked"),
        Settings = function(page)
            page:AddModal({ Text = "Stinger Fights", Flag = "combat.wlstingers", Options = FightItems.FIGHTS, Tooltip = "Fights where Use Stingers is used (none ticked = none)" })
        end,
    })
    gear:AddFeature({
        Text = "Use Star Saw",
        Flag = "combat.starsaw",
        Tooltip = "Keep using Stingers so every third one summons the Star Saw (a Star Amulet ability): in the ticked fights, and while a Star Aura runs",
        Detail = Notes.names("combat.wlstarsaw", "Star Aura"),
        Settings = function(page)
            page:AddModal({ Text = "Star Saw Fights", Flag = "combat.wlstarsaw", Options = FightItems.FIGHTS, Tooltip = "Fights where Use Star Saw is used (none ticked = only while a Star Aura runs)" })
        end,
    })

    -- Right column -----------------------------------------------------------
    -- Beside each boss: the time it still needs, or that it is up.
    local bosses = tab:AddCard("Bosses", true)
    local rows = {
        ["King Beetle"] = bosses:AddSwitch({ Text = "King Beetle", Flag = "combat.killkingbeetle", Detail = true }),
        ["Tunnel Bear"] = bosses:AddSwitch({ Text = "Tunnel Bear", Flag = "combat.killtunnelbear", Detail = true }),
        ["Stump Snail"] = bosses:AddSwitch({ Text = "Stump Snail", Flag = "combat.snail", Detail = true }),
    }
    rows["Coconut Crab"] = bosses:AddFeature({
        Text = "Coconut Crab",
        Flag = "combat.killcrab",
        Tooltip = "Fights the Coconut Crab when it is up",
        Settings = function(page)
            page:AddDropdown({ Text = "Kill Method", Flag = "combat.crabmethod", Options = METHODS, Tooltip = "Tween: fly above the field and stand on an invisible platform where the crab cannot hurt you while the bees fight it (measured: the crab spawns for you there and does no damage). Walk: fight on the field (the crab hurts a lot)" })
        end,
    })
    rows["Commando Chick"] = bosses:AddFeature({
        Text = "Commando Chick",
        Flag = "combat.killcommando",
        Tooltip = "Fights the Commando Chick when it is up",
        Settings = function(page)
            page:AddDropdown({ Text = "Kill Method", Flag = "combat.commandomethod", Options = METHODS, Tooltip = "Tween: stand on an invisible platform in its den while the bees fight. Walk: fight on foot" })
            page:AddSwitch({ Text = "Join Other Fights", Flag = "combat.commandohelp", Tooltip = "Also fight a Commando Chick another player started, while your own timer still counts" })
            page:AddSwitch({ Text = "Step Back From Shell", Flag = "combat.commandoshell", Tooltip = "Stand aside while it hides in its shell, and come back when it is out" })
        end,
    })
    bosses:AddSwitch({ Text = "Mondo Chick", Flag = "combat.killmondochick", Tooltip = "Go to the Mountain Top Field when the Mondo Chick is there (25+ bees) and stay out of its attacks until it is dead" })
    tab:Loop("ui.bosstimers", 1, function()
        for _, line in ipairs(Bosses.timers()) do
            if rows[line[1]] then
                rows[line[1]]:SetDetail(line[2])
            end
        end
    end)

    local challenges = tab:AddCard("Challenges", true)
    challenges:AddFeature({
        Text = "Robo Bear",
        Flag = "rbc.enabled",
        Tooltip = "Fights the challenge mobs while a Robo Bear Challenge runs",
        Settings = robo,
    })
    challenges:AddFeature({
        Text = "Ant Challenge",
        Flag = "ant.enabled",
        Tooltip = "With an Ant Pass and 20+ bees: start the challenge, plant a sprinkler, farm the Ant Field and dodge the ants",
        Settings = function(page)
            page:AddSwitch({ Text = "Buy Ant Passes", Flag = "ant.antpass", Tooltip = "With no Ant Pass left, buy one at the Ant Pass Dispenser (costs Tickets)" })
        end,
    })
    challenges:AddFeature({
        Text = "Stick Bug",
        Flag = "stickbug.enabled",
        Tooltip = "Starts the challenge with the free entry (every 36 hours, never the one for tickets) and fights above the bug. A challenge that is already running is joined",
        Settings = function(page)
            page:AddSwitch({ Text = "Collect Loot", Flag = "stickbug.loot", Tooltip = "Pick up tokens for a few seconds before following the bug to its next field" })
            local status = page:AddLabel({ Text = "Status: -", Sub = true })
            page:Loop("ui.stickbug", 2, function()
                status:Set("Status: " .. StickBug.status())
            end)
        end,
    })

    -- a list switch that is turned on with nothing in its list does nothing: say so
    for _, entry in ipairs({ { "rbc.upgradesenabled", "rbc.upgrades", "Buy Upgrades", "No upgrades selected" }, { "rbc.materialsenabled", "rbc.materials", "Use Materials", "No materials selected" } }) do
        window.Maid:Give(Config.onChanged(entry[1], function(enabled)
            if enabled and #RoboChallenge.parseList(Config.get(entry[2])) == 0 then
                window:Notify(entry[3], entry[4])
            end
        end))
    end

    return tab
end
