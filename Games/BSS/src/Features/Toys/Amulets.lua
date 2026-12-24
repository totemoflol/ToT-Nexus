--[[
    Features/Toys/Amulets.lua
    Toys > Auto Moon Amulet, Auto Star Amulet.

    Rolls at the game's own generator (walk there, press E) until the new amulet has enough
    of the ticked stats. Amulets that do not are turned down with the game's No button. One
    that does is left on screen: the player decides, the switch goes off. Nothing is rolled
    with no stat ticked, and never more than Max Rolls per start.

    The game offers a roll in ScreenGui.RewardsPopUp: AmuletFrame.Title is the amulet,
    AmuletFrame.InfoNew lists its stats one per line ("+20% White Pollen", "x1.25 Convert
    Rate", "+Passive: Pop Star"). An offer that was open before the first roll is not ours
    and is not touched.

    Roll Double: with more than 500 billion honey the Supreme generator asks a question
    after the press; the switch answers Yes, otherwise No. What the question says was not
    seen by the author (no account that rich).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Backoff = require("Core/Backoff")
local Util = require("Core/Util")
local Pace = require("Core/Pace")
local Runner = require("Features/Runner")
local Trip = require("Features/Trip")
local GameModules = require("Game/GameModules")
local Input = require("Game/Input")
local Player = require("Game/Player")
local Toys = require("Game/Toys")
local Notify = require("UI/Notify")

local Amulets = {}

Amulets.Tiers = { "Bronze", "Silver", "Gold", "Diamond", "Supreme" }
Amulets.MoonStats = {
    "Capacity", "White Pollen", "Pollen", "Honey Per Pollen", "Instant Conversion", "Bond From Treats",
    "Bond From Battle", "Tool Pollen", "Bee Gather Pollen", "Pineapple Patch Pollen", "Ticket Chance", "Movement Collection",
}
Amulets.StarStats = {
    "Passive: Pop Star", "Passive: Scorching Star", "Passive: Gummy Star", "Passive: Guiding Star",
    "Passive: Star Shower", "Passive: Star Saw", "Capacity", "Convert Rate", "Pollen", "White Pollen", "Red Pollen",
    "Blue Pollen", "Bee Gather Pollen", "Bee Ability Rate", "Critical Chance", "Instant Conversion",
}

local KINDS = {
    { flag = "amulet.moon", stats = "amulet.moonstats", need = "amulet.moonneed", title = "Moon Amulet rolls", amulet = function()
        return "Moon Amulet"
    end },
    { flag = "amulet.star", stats = "amulet.starstats", need = "amulet.starneed", title = "Star Amulet rolls", amulet = function()
        return tostring(Config.get("amulet.startier")) .. " Star Amulet"
    end },
}

local busy = false
local rolls = {} -- flag -> rolls since the switch went on
local wait = Backoff.new(60, 1800)
local status = "Off"

local function screen()
    local gui = Player.get():FindFirstChild("PlayerGui")
    return gui and gui:FindFirstChild("ScreenGui")
end

local function popup()
    local gui = screen()
    local frame = gui and gui:FindFirstChild("RewardsPopUp")
    return frame and frame.Visible and frame or nil
end

-- "+20% White Pollen" -> "White Pollen", "+Passive: Pop Star" -> "Passive: Pop Star"
function Amulets.statNames(text)
    local names = {}
    for line in string.gmatch(tostring(text), "[^\n]+") do
        local name = Util.trim((line:gsub("^%s*[%+%-x]?[%d%.,]*%%?%s*", "")))
        if name ~= "" then
            names[name] = true
        end
    end
    return names
end

-- How many of the ticked stats the text has.
function Amulets.matches(text, wanted)
    local names, count = Amulets.statNames(text), 0
    for stat, on in pairs(wanted) do
        if on == true and names[stat] then
            count += 1
        end
    end
    return count
end

local function finish(kind, message, good)
    status = message
    if good then
        Logger.success(kind.title .. ": " .. message)
    else
        Logger.warn(kind.title .. ": " .. message)
    end
    Notify.show(kind.title, message, 10)
    Config.set(kind.flag, false)
end

local function nextKind()
    for _, kind in ipairs(KINDS) do
        if Config.get(kind.flag) == true and not wait:Waiting(kind.flag) then
            return kind
        end
    end
    return nil
end

-- The generator's question (Roll Double), when it shows up.
local function answerQuestion()
    local gui = screen()
    local question = gui and gui:FindFirstChild("QuestionBox")
    if question and question.Visible then
        task.wait(0.3) -- it takes no answer right after it opened
        Input.clickGui(question.Box[Config.get("amulet.rolldouble") == true and "YesButton" or "NoButton"])
        task.wait(0.3)
    end
end

local function waitForPopup(seconds)
    local deadline = Pace.clock() + seconds
    while Pace.clock() < deadline do
        local frame = popup()
        if frame then
            task.wait(0.6) -- its buttons work half a second after it opened
            return popup()
        end
        answerQuestion()
        task.wait(0.1)
    end
    return nil
end

local function turnDown(frame)
    for _ = 1, 5 do
        Input.clickGui(frame.NoButton)
        local deadline = Pace.clock() + 1.5
        while frame.Visible and Pace.clock() < deadline do
            task.wait(0.1)
        end
        if not frame.Visible then
            return true
        end
    end
    return false
end

local function work(job, kind)
    local wanted = Config.get(kind.stats) or {}
    local ticked = Util.countSet(wanted)
    local amulet = kind.amulet()
    local generator = amulet .. " Generator"
    if ticked == 0 then
        return finish(kind, "tick the stats you want first")
    elseif popup() then
        return finish(kind, "an amulet offer is open: answer it first")
    end
    local blocked = Toys.blockedReason(generator)
    if blocked then
        return finish(kind, blocked == "Have Items" and "not enough honey or Moon Charms for a roll" or blocked)
    end
    local position = Toys.platformPosition(generator)
    if not position then
        return finish(kind, "the " .. generator .. " is not in this server")
    end
    local arrived, why = Trip.go(job, position, generator)
    if not arrived then
        if why ~= "cancelled" then
            Logger.warn(("%s: could not get there (%s); next try in %d s"):format(kind.title, tostring(why), wait:Fail(kind.flag)))
        end
        return nil
    end
    wait:Clear(kind.flag)
    local need = math.clamp(tonumber(Config.get(kind.need)) or 1, 1, ticked)
    while Runner.shouldContinue(job) and Config.get(kind.flag) == true do
        local done, most = rolls[kind.flag] or 0, tonumber(Config.get("amulet.maxrolls")) or 1
        if done >= most then
            return finish(kind, ("no match in %d rolls (Max Rolls)"):format(done))
        end
        local text = Input.activateText(3)
        if not text then
            return finish(kind, "the generator does not answer here")
        elseif text:find("You need", 1, true) or text:find("Discover", 1, true) then
            return finish(kind, text)
        end
        status = ("Rolling a %s (%d of %d)"):format(amulet, done + 1, most)
        Runner.setStatus(status)
        rolls[kind.flag] = done + 1
        Input.pressActivateButton(2)
        local frame = waitForPopup(8)
        if not frame then
            return finish(kind, "no amulet came out after the press")
        end
        local offered = frame.AmuletFrame
        if not tostring(offered.Title.Text):find("Amulet", 1, true) then
            return finish(kind, "something else is on offer: answer it first")
        end
        local info = offered.InfoNew.Text
        local count = Amulets.matches(info, wanted)
        Logger.info(("%s %d: %s"):format(amulet, done + 1, Util.trim(info):gsub("\n+", ", ")))
        if count >= need then
            return finish(kind, ("%d of your stats on this %s. It is on screen: Yes wears it, No keeps the old one"):format(count, amulet), true)
        end
        if not turnDown(frame) then
            return finish(kind, "the offer could not be turned down")
        end
        task.wait(1)
    end
    return nil
end

function Amulets.status()
    return nextKind() and status or (status == "Off" and "Off" or "Last: " .. status)
end

function Amulets.honeyCost(tier)
    local toy = Toys.get(tier .. " Star Amulet Generator")
    local cost = toy and toy:FindFirstChild("CostAmount")
    return cost and tonumber(cost.Value)
end

function Amulets.init()
    for _, kind in ipairs(KINDS) do
        Config.onChanged(kind.flag, function(on)
            if on then
                rolls[kind.flag] = 0
                wait:Clear(kind.flag)
                status = "Starting"
            end
        end)
    end
    Runner.register({
        Name = "Amulets",
        Priority = 81,
        StuckWatch = true,
        TripPauseMax = 0, -- waits by itself
        Ready = function()
            return busy or nextKind() ~= nil and GameModules.stats() ~= nil
        end,
        Run = function(job)
            local kind = nextKind()
            if not kind then
                return
            end
            busy = true
            local ok, err = pcall(work, job, kind)
            busy = false
            if not ok then
                Config.set(kind.flag, false)
                error(err, 0)
            end
        end,
    })
end

return Amulets
