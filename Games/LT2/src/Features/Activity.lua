--[[
    Features/Activity.lua
    What the script is doing, in words: the Mini Status at the round button and the title bar.

        Activity.now() -> what, more, kind      "Opening gifts", "12 left, 40 opened", "run" or "idle" (kinds as in UI/TitleBar)
        Activity.job() -> what runs that has a progress (AutoBuy, Organiser, Woodcutter, WoodSeller, WoodWorker, WoodFarm or Repainter), or nil
        Activity.ended(job)                     it is over: named while nothing runs

    The first thing that runs is named; with nothing running, the switches that are on, else the last job.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local AutoBuy = require("Features/AutoBuy")
local Config = require("Configuration/ConfigManager")
local DiceCleaner = require("Features/DiceCleaner")
local Driving = require("Features/Driving")
local ExpandView = require("UI/ExpandView")
local Opener = require("Features/Opener")
local Organiser = require("Features/Organiser")
local PadSelect = require("Features/PadSelect")
local Repainter = require("Features/Repainter")
local Selection = require("Features/Selection")
local Shop = require("Game/Shop")
local TreeSelect = require("Features/TreeSelect")
local WoodFarm = require("Features/WoodFarm")
local WoodSeller = require("Features/WoodSeller")
local WoodWorker = require("Features/WoodWorker")
local Woodcutter = require("Features/Woodcutter")

local ON = { -- setting -> its name while nothing else is going on
    { "player.noclip", "Noclip" },
    { "player.infinitejump", "Infinite Jump" },
    { "player.walk", "Walk Speed", "player.walkspeed" },
    { "player.jump", "Jump Power", "player.jumppower" },
    { "player.harddrag", "Hard Dragger" },
    { "player.btools", "BTools" },
    { "game.waterwalk", "Walk On Water" },
}

local Activity = {}
local last = nil

local DID = {
    [AutoBuy] = { "item", "bought" },
    [Organiser] = { "item", "moved" },
    [Woodcutter] = { "tree", "brought" },
    [WoodSeller] = { "piece", "sold" },
    [WoodWorker] = { "piece", "cut" },
    [WoodFarm] = { "tree", "farmed" },
    [Repainter] = { "vehicle", "in your colour" },
}

function Activity.job()
    return AutoBuy.running() and AutoBuy or Organiser.running() and Organiser or Woodcutter.running() and Woodcutter
        or WoodSeller.running() and WoodSeller or WoodWorker.running() and WoodWorker or WoodFarm.running() and WoodFarm or Repainter.running() and Repainter or nil
end

function Activity.ended(job)
    local state, did = job.state, DID[job]
    if state.done > 0 then
        last = ("Last: %d %s %s"):format(state.done, did[1] .. (state.done == 1 and "" or "s"), did[2])
    else
        last = "Last: " .. state.text
    end
end

local function choosing()
    local info = ArrangeView.info
    if ArrangeView.mode == "truck" then
        return "Loading a truck", "Press the truck to fill"
    elseif ArrangeView.mode == "grid" then
        return ("Placing %d x %d"):format(info.wide, info.long), info.free and "Press where, then Done" or "No room there"
    elseif ArrangeView.mode == "buy" then
        return ("Placing %d %s"):format(info.count, info.count == 1 and "box" or "boxes"), info.tall and "Too high, make it wider" or info.free and "Press where, then Buy" or "No room there"
    elseif ArrangeView.mode == "teleport" then
        return "Placing " .. info.count .. (info.count == 1 and " item" or " items"), info.free and "Press where, then Done" or "No room there"
    end
    local count = Selection.count()
    return "Selecting items", (count == 0 and "Nothing yet" or count .. " selected") .. ", " .. Config.get("items.mode")
end

local function gifts()
    local stats = Opener.stats
    local left = Config.get("opener.everywhere") and stats.left or #Opener.inRange.gifts + #Opener.inRange.boxes
    local opened = stats.giftsOpened .. " opened"
    if left == 0 then
        return "Waiting for gifts", opened
    end
    return "Opening gifts", ("%d%s left, %s"):format(left, left >= Opener.FOCUS_MAX and "+" or "", opened)
end

function Activity.now()
    local what, more
    if AutoBuy.running() then
        what, more = ("Buying %d / %d"):format(AutoBuy.state.done, AutoBuy.state.total), AutoBuy.state.doing or AutoBuy.state.text
    elseif Organiser.running() then
        what, more = ("Moving %d / %d"):format(Organiser.state.done, Organiser.state.total), Organiser.state.text
    elseif WoodFarm.running() then
        local state = WoodFarm.state
        what, more = "Farming wood, $" .. Shop.commas(state.spent), state.doing
    elseif Woodcutter.running() or WoodSeller.running() or WoodWorker.running() or Repainter.running() then
        local state = Activity.job().state
        what, more = ("%s %d / %d"):format(state.text, state.done, state.total), state.doing
    elseif ExpandView.isOpen() then
        what, more = "Expanding land", "Press a square"
    elseif Config.get("items.select") then
        what, more = choosing()
    elseif Config.get("wood.select") then
        what, more = "Selecting wood", TreeSelect.words()
    elseif Config.get("vehicle.select") then
        local count = PadSelect.count()
        what, more = "Selecting spawn pads", count == 0 and "Nothing yet" or count .. " selected"
    elseif Driving.now.driving and (Config.get("vehicle.fast") or Config.get("vehicle.drift")) then
        what, more = Driving.now.sliding and "Drifting" or "Driving", ("%d studs a second"):format(Driving.now.speed)
    elseif Config.get("opener.enabled") then
        what, more = gifts()
    elseif Config.get("dice.deleteplain") then
        what, more = "Deleting plain dice", ("%d deleted, %d golden"):format(DiceCleaner.stats.deleted, DiceCleaner.stats.golden)
    elseif Config.get("fly.enabled") then
        what, more = "Flying", "Speed " .. Config.get("fly.speed")
    end
    if what then
        return what, more, "run"
    end
    local on = {}
    for _, entry in ipairs(ON) do
        if Config.get(entry[1]) then
            table.insert(on, entry[2] .. (entry[3] and " " .. Config.get(entry[3]) or ""))
        end
    end
    return "Idle", #on > 0 and table.concat(on, ", ") or last or "Press to open", "idle"
end

return Activity
