-- Every mini window: opened, checked and closed again; and the search, which knows them before they are built.
-- PICTURES = true also takes a picture of each (run.py --pictures).
SIM.layoutEvery = 0
SIM.http = SIM.http
local bound = {} -- setting -> true: it has a control
do -- every control goes through Binding.attach
    local url = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/src/UI/Binding.lua"
    SIM.http[url] = SIM.http[url]:gsub("function Binding%.attach%(control, options, applyToUi%)", "%0 getgenv().SIM_BOUND(options)", 1)
    getgenv().SIM_BOUND = function(options)
        if options.Compute then
            for _, flag in ipairs(options.Compute.Flags) do
                bound[flag] = true
            end
        elseif options.Flag then
            bound[options.Flag] = true
        end
    end
end
SIM.boot()
SIM.run(4)
SIM.layoutEvery = 1
local config = SIM.settings("ui.animations=false;ui.theme=" .. (THEME or "ToT"))
local window = SIM.window()
local Search = SIM.require("UI/Search")

-- what the search says is in the mini windows, before any is built
local before = {}
for _, word in ipairs({ "a", "e", "i", "o", "u" }) do
    for _, item in ipairs(Search.find(window, word)) do
        before[table.concat(item.Path, " > ") .. " > " .. item.Name] = true
    end
end

local function visible(object)
    while object and object:IsA("GuiObject") do
        if not object.Visible then
            return false
        end
        object = object.Parent
    end
    return true
end
-- texts that do not fit their label, and whatever sticks out at the sides
local function badly(root, left, right)
    local list = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("GuiObject") and visible(object) then
            if object:IsA("TextLabel") and object.Text ~= "" and object.TextTransparency < 1 and not object.TextWrapped
                and object.TextBounds.X > object.AbsoluteSize.X + 1 and object.Parent.Name ~= "List" then
                table.insert(list, "cut off: " .. object.Text)
            end
            if object.AbsoluteSize.X > 0 and (object.AbsolutePosition.X < left - 1 or object.AbsolutePosition.X + object.AbsoluteSize.X > right + 1)
                and object.Name ~= "Info" and object.Name ~= "Open" and object.Name ~= "Edge" then
                table.insert(list, "sticks out: " .. object.Name .. " " .. (object:IsA("TextLabel") and object.Text or ""))
            end
        end
    end
    return list
end

local seen, count, tallest = {}, 0, 0
local Order = SIM.require("Tabs/Order")
local again = true
while again do -- a mini window may have others in it: they are there once it was built
    again = false
    for _, entry in ipairs(Order) do
        for _, panel in ipairs(SIM.panels(entry.Name)) do
            if not seen[panel] and not panel.Options.Unlisted then
                seen[panel], again = true, true
                local errors, logs = #ERRORS, #LOGS
                SIM.panel(entry.Name, panel.Title)
                local name = table.concat(panel:Path(), " > ")
                local frame = panel.Frame
                SIM.run(1.2)
                count += 1
                local problems = badly(frame, frame.AbsolutePosition.X, frame.AbsolutePosition.X + frame.AbsoluteSize.X)
                if #ERRORS > errors then
                    table.insert(problems, #ERRORS - errors .. " errors")
                end
                for index = logs + 1, #LOGS do
                    if LOGS[index].text:find("[Error]", 1, true) or LOGS[index].text:find("[Warn", 1, true) then
                        table.insert(problems, LOGS[index].text)
                    end
                end
                if not (window.OverlayPanel == frame and visible(frame)) then
                    table.insert(problems, "it is not open")
                end
                if frame.AbsoluteSize.Y > window.Main.AbsoluteSize.Y * 0.91 then
                    table.insert(problems, "taller than the window")
                end
                tallest = math.max(tallest, frame.AbsoluteSize.Y)
                if panel.Scroll.AbsoluteCanvasSize.Y > panel.Scroll.AbsoluteSize.Y + 1 then
                    SIM.print("scrolls", name, math.floor(panel.Scroll.AbsoluteCanvasSize.Y - panel.Scroll.AbsoluteSize.Y))
                end
                if #problems > 0 then
                    SIM.print("FAIL", name .. ": " .. table.concat(problems, " | "):sub(1, 600))
                end
                if PICTURES then
                    SIM.snap("panel-" .. name:gsub("%W+", "-"))
                end
                -- its cross
                SIM.press(SIM.named(frame, "Close"))
                SIM.run(0.4)
                if panel.IsOpen then
                    SIM.print("FAIL", name .. ": the cross does not close it")
                end
                window:CloseOverlays()
            end
        end
    end
end
SIM.print(count .. " mini windows, the tallest " .. math.floor(tallest) .. " px")
SIM.check("there are many", count > 40)

-- the tabs themselves
for _, entry in ipairs(Order) do
    local tab = window.TabsByName[entry.Name]
    tab:Select()
    SIM.run(1.5)
    local main = window.Main
    local problems = badly(tab.Frame, main.AbsolutePosition.X, main.AbsolutePosition.X + main.AbsoluteSize.X)
    SIM.check("nothing cut off in " .. tab.Title .. " " .. table.concat(problems, " | "):sub(1, 400), #problems == 0)
end

-- the names the search had before they were built are those that are there now
local after = {}
for _, word in ipairs({ "a", "e", "i", "o", "u" }) do
    for _, item in ipairs(Search.find(window, word)) do
        after[table.concat(item.Path, " > ") .. " > " .. item.Name] = true
    end
end
local wrong = {}
for name in pairs(before) do
    if not after[name] then
        table.insert(wrong, "gone: " .. name)
    end
end
for name in pairs(after) do
    if not before[name] then
        table.insert(wrong, "not known before: " .. name)
    end
end
table.sort(wrong)
for _, name in ipairs(wrong) do
    SIM.print("search", name)
end

-- every setting has a control, except these
local WITHOUT = {
    -- kept so that config files keep Atlas's keys, or taken over from old configs
    "autofarm.field2", "autofarm.field3", "autofarm.rotate", "autofarm.fieldinterval", "convert.convertField",
    "progression.bestfield", "progression.fieldcolor", "ui.showmissing",
    -- what the script or the window remembers
    "autofarm.standspots", "misc.settingsbefore", "sprouts.left", "progression.openstep", "progression.saved", "hive.saved", "hive.savedname",
    "hive.planedits", "hive.plancells", "hive.plancounts", "hive.planmode", "hive.rjused", "hive.hidefaces", "hive.autobuild",
    "ui.width", "ui.height", "ui.folders", "ui.windowplace", "ui.buttonspot",
    -- paused for everybody: Configuration/Paused.lua
    "autofarm.farmprecise", "autofarm.precisegroup", "autofarm.precisepace", "convert.standInPrecise", "convert.standInPreciseAt",
    "vars.precisespeedbonus",
}
local without = {}
for _, flag in ipairs(WITHOUT) do
    without[flag] = true
end
local missing = {}
local function walk(node, path)
    for key, value in pairs(node) do
        local flag = path == "" and key or path .. "." .. key
        if not (bound[flag] or without[flag]) then
            if type(value) == "table" and next(value) ~= nil then
                walk(value, flag)
            elseif flag:sub(1, 8) ~= "webhook." then -- that tab is hidden
                table.insert(missing, flag)
            end
        end
    end
end
walk(SIM.require("Configuration/Defaults"), "")
table.sort(missing)
SIM.check("every setting can be changed somewhere: " .. table.concat(missing, ", "), #missing == 0)
SIM.report()
