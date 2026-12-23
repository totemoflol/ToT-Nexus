-- Every boolean setting on (or off) and back: errors, warnings, and connections or threads left behind.
-- PART / PARTS run a share of them (0 of 4 ...).
SIM.layoutEvery = 0
SIM.boot()
SIM.run(5)

local config = SIM.require("Configuration/ConfigManager")
local flags = {}

local function collect(node, path)
    for key, value in pairs(node) do
        local flag = path == "" and key or path .. "." .. key
        if type(value) == "boolean" then
            table.insert(flags, flag)
        elseif type(value) == "table" and next(value) ~= nil then
            collect(value, flag)
        end
    end
end
collect(SIM.require("Configuration/Defaults"), "")
table.sort(flags)

local tried = 0
for i, flag in ipairs(flags) do
    if (PART == nil or i % PARTS == PART) and flag ~= "misc.stopall" then
        tried += 1
        local before = config.get(flag)
        local errors, logs, connections, threads = #ERRORS, #LOGS, STAT.connected, SIM.threads()
        config.set(flag, not before)
        SIM.run(4, 1 / 30)
        config.set(flag, before)
        SIM.run(2, 1 / 30)
        local moreConnections, moreThreads = STAT.connected - connections, SIM.threads() - threads
        if #ERRORS > errors or moreConnections > 0 or moreThreads > 0 then
            SIM.print(
                ("%-32s %d errors, connections %+d, threads %+d"):format(
                    flag,
                    #ERRORS - errors,
                    moreConnections,
                    moreThreads
                )
            )
        end
        for n = logs + 1, #LOGS do
            if LOGS[n].level ~= "Output" then
                SIM.print(("%-32s %s"):format(flag, LOGS[n].text:gsub("\n", " | "):sub(1, 200)))
            end
        end
    end
end
SIM.print(tried .. " switches")
SIM.report()
