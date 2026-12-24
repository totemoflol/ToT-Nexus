--[[
    UI/Setup.lua
    The very first start on a device: two questions and ToT Hub runs. It only switches on what the tabs have as
    well (Farming, Progression, Quests), so everything can be changed there afterwards.

        Setup.offer(window, playerName)     at the end of every start; shows it once, and only when there was
                                            no config at all. A player with an Atlas config is asked about that
                                            instead (UI/ConvertDialog)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoProgression = require("Features/Progression/AutoProgression")
local Config = require("Configuration/ConfigManager")
local FieldChoice = require("Features/Farming/FieldChoice")
local FileSystem = require("Core/FileSystem")
local Info = require("Configuration/Info")
local Pacer = require("Loading/Pacer")
local Panel = require("UI/Panel")
local RoutePresets = require("Game/RoutePresets")
local TaskManager = require("Core/TaskManager")

local Setup = {}

local ASKED = Info.MainFolder .. "/cache/setup.txt"
local NOT_SURE = "Not Sure"

-- colour: one of RoutePresets.COLORS or NOT_SURE; gear, quests: true or false
function Setup.apply(colour, gear, quests)
    Config.set("autofarm.fieldchoice", FieldChoice.BEST)
    Config.set("autofarm.enabled", true)
    if gear then
        colour = colour == NOT_SURE and RoutePresets.ANY or colour
        AutoProgression.loadPreset(RoutePresets.nameOf(colour, RoutePresets.goals(colour)[1]))
        Config.set("progression.enabled", true)
    end
    if quests then
        Config.set("autoquest.enabled", true)
        Config.set("autoquest.farm", true)
    end
end

function Setup.show(window)
    local colour, wants = NOT_SURE, { gear = true, quests = true }
    local panel
    panel = Panel.new(window, {
        Title = "Welcome to " .. Info.Name,
        Note = "Two questions and it starts. All of it can be changed in the tabs later.",
        Unlisted = true,
        Build = function(page)
            local colours = table.clone(RoutePresets.COLORS)
            colours[table.find(colours, RoutePresets.ANY)] = NOT_SURE
            page:AddChoice({
                Text = "What colour is your hive?",
                Options = colours,
                Default = colour,
                Tooltip = "Decides which gear is bought. The field is always the best one for the bees you have",
                Callback = function(value)
                    colour = value
                end,
            })
            page:AddChips({
                Text = "What should it do besides farming?",
                Columns = 2,
                Items = {
                    {
                        Text = "Buy Gear And Bees",
                        Default = wants.gear,
                        Tooltip = "Auto Progression: spends your honey on the gear, hive slots and eggs of that colour, cheapest first",
                        Callback = function(on)
                            wants.gear = on
                        end,
                    },
                    {
                        Text = "Do Quests",
                        Default = wants.quests,
                        Tooltip = "Takes the quests of the first bears, farms what they ask for and turns them in",
                        Callback = function(on)
                            wants.quests = on
                        end,
                    },
                },
            })
            local row = page:AddRow()
            row:AddButton({
                Text = "Start",
                Kind = "primary",
                Callback = function()
                    panel:Close()
                    Setup.apply(colour, wants.gear, wants.quests)
                    window:Notify(Info.Name, "It is farming. The tabs on the left have everything else", 6)
                end,
            })
            row:AddButton({
                Text = "I Do It Myself",
                Callback = function()
                    panel:Close()
                end,
            })
            page:OnClose(function() -- however it was closed: it is not asked again
                FileSystem.write(ASKED, "asked", false)
            end)
        end,
    })
    panel:Open()
end

function Setup.offer(window, playerName)
    if not Config.isNew() or not FileSystem.available() or FileSystem.exists(ASKED) or Config.atlasInUse(playerName) then
        return
    end
    TaskManager:Loop("setup.offer", 1, function()
        if not Pacer.isComplete() or not window:IsOpen() or window.OverlayPanel then
            return true
        end
        Setup.show(window)
        return false -- ends the loop
    end)
end

return Setup
