-- What players run now (origin/main) while this build is put on GitHub: it takes over by itself, with their config.
SIM.layoutEvery = 0
local ROOT = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"
local BUNDLE = BETA and "Test/ToTHub.lua" or "dist/ToTHub.lua"
local function numberOf(text)
    return text and text:match("^%-%- ToT Hub ([%d%.]+),") or "none"
end
local before, now = numberOf(SIM.http[ROOT .. BUNDLE]), numberOf(SIM.http["new:" .. BUNDLE])
SIM.print("on GitHub: " .. before .. ", here: " .. now)
if before == now or before == "none" then
    SIM.print("nothing newer to go to")
    SIM.report()
    return
end
FOLDERS["AtlasX"], FOLDERS["AtlasX/configs"] = true, true
SIM.boot()
SIM.run(3)
local config = SIM.settings("autofarm.field1=Rose Field;autofarm.enabled=true;vars.walkspeed=61;autoquest.enabled=true;progression.preset=Balanced;hive.rjbudget=500;toys.windshrineitem=Glue;ui.scale=90")
config.set("toys.list", { ["Wealth Clock"] = true })
config.set("autoquest.npcs", { ["Black Bear"] = true })
SIM.run(5)
local function values(of)
    local text = {}
    local function walk(node, path)
        for key, value in pairs(node) do
            local flag = path .. "." .. tostring(key)
            if type(value) == "table" then
                walk(value, flag)
            else
                text[flag] = tostring(value)
            end
        end
    end
    walk(of, "")
    return text
end
local was, name, old = values(config.snapshot()), config.currentName(), getgenv().AtlasX
SIM.check("the one players have runs", old.Version:find(before, 1, true) == 1)
local files = {}
for _, path in ipairs({ "dist/ToTHub.lua", "Test/ToTHub.lua", "src/Configuration/Version.lua", "Test/Version.lua" }) do
    files["Games/BSS/" .. path] = SIM.http["new:" .. path]
end
SIM.push(files)
local errors = #ERRORS
SIM.run(420, 1 / 10)
local handle = getgenv().AtlasX
SIM.check("this build has taken over", handle ~= old and handle ~= nil and not handle.Loading and handle.Version:find(now, 1, true) == 1)
SIM.check("without an error", #ERRORS == errors and not SIM.logged("[Error]") and getgenv().AtlasXBadVersion == nil)
SIM.check("on the same config", handle.Config.currentName() == name)
local changed, is = {}, values(handle.Config.snapshot())
for flag, value in pairs(was) do
    if is[flag] ~= nil and is[flag] ~= value and flag:sub(1, 4) ~= ".ui." then
        table.insert(changed, flag .. ": " .. value .. " -> " .. is[flag])
    end
end
SIM.check("with every setting as it was " .. table.concat(changed, ", "), #changed == 0)
SIM.check("one window, on Home", select(2, SIM.guis():gsub("AtlasX%f[^%w]", "")) == 1 and handle.Window.SelectedTab.Name == "Home" and handle.Window.OverlayPanel == nil)
SIM.run(20, 1 / 10)
local updated, working = false, false -- (SIM.require is still the old copy's)
for _, entry in ipairs(LOGS) do
    working = working or updated and (entry.text:find("[Tween OK]", 1, true) or entry.text:find("[Sprinkler OK]", 1, true)) ~= nil
    updated = updated or entry.text:find("Updated from version " .. before .. " to " .. now, 1, true) ~= nil
end
SIM.check("it says so and goes on farming", updated and working)
SIM.printLogs(1, 60)
SIM.report()
