-- First half of the config tests: changes nearly every setting and prints the saved files.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(1)
local config = SIM.require("Configuration/ConfigManager")
local Util = SIM.require("Core/Util")

local changes = {}
local function collect(node, path)
    for key, value in pairs(node) do
        local flag = path == "" and tostring(key) or path .. "." .. tostring(key)
        if type(value) == "table" then
            if type(next(value)) == "string" then
                collect(value, flag)
            end
        elseif type(value) == "boolean" then
            changes[flag] = not value
        elseif type(value) == "number" then
            changes[flag] = value + 1
        end
    end
end
collect(SIM.require("Configuration/Defaults"), "")
for flag, value in pairs({
    ["ui.theme"] = "Galaxy",
    ["ui.toggleicon"] = "Precise Bee",
    ["ui.togglekey"] = "K",
    ["ui.scale"] = 90,
    ["ui.width"] = 700,
    ["ui.height"] = 460,
    ["vars.movement"] = "Walk",
    ["autofarm.field1"] = "Pepper Patch",
    ["hive.targets"] = { Tadpole = true, Buoyant = true },
    ["toys.list"] = { ["Wealth Clock"] = true },
}) do
    changes[flag] = value
end
-- switches that turn themselves off again when there is nothing for them to do
for _, flag in ipairs({ "antilag.disable3d", "hive.hatch", "hive.buyslots", "hive.roller", "autofarm.enabled" }) do
    changes[flag] = nil
end

for flag, value in pairs(changes) do
    config.set(flag, value)
end
SIM.run(6)
local values = {}
for flag in pairs(changes) do
    values[flag] = config.get(flag)
end
FILESYS["ToTHub/badge-1.png"] = nil -- a picture is no text
SIM.print("@@CONFIG " .. Util.jsonEncode({ files = FILESYS, values = values }))
SIM.report()
