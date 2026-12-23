--[[
    Features/Home/UpNext.lua
    What comes next (Home > Up Next): the dispensers, planters, Memory Match games and bosses that
    are switched on, the soonest first. Only reads what those features already know.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoPlanters = require("Features/Planters/AutoPlanters")
local Bosses = require("Game/Bosses")
local Config = require("Configuration/ConfigManager")
local Dispensers = require("Features/Toys/Dispensers")
local MemoryMatch = require("Features/Toys/MemoryMatch")

local UpNext = {}

local function bosses()
    local list, wanted = {}, {}
    for _, boss in ipairs(Bosses.List) do
        if Config.get(boss.Flag) == true then
            wanted[boss.Name] = true
        end
    end
    if next(wanted) == nil then
        return list
    end
    for _, line in ipairs(Bosses.timers()) do
        if wanted[line[1]] and line[3] then
            table.insert(list, { Name = line[1], Seconds = line[3] })
        end
    end
    return list
end

-- { { Name, Seconds (0 = ready) }, ... }, the soonest first, at most `limit`.
function UpNext.list(limit)
    local all = {}
    for _, provider in ipairs({ Dispensers.timers, AutoPlanters.timers, MemoryMatch.timers, bosses }) do
        local ok, list = pcall(provider)
        if ok then
            for _, entry in ipairs(list) do
                if not entry.Skipped then
                    table.insert(all, { Name = entry.Name, Seconds = math.max(0, math.floor(entry.Seconds)) })
                end
            end
        end
    end
    table.sort(all, function(a, b)
        if a.Seconds ~= b.Seconds then
            return a.Seconds < b.Seconds
        end
        return a.Name < b.Name
    end)
    for index = #all, limit + 1, -1 do
        all[index] = nil
    end
    return all
end

return UpNext
