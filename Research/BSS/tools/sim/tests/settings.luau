-- What can be set: every setting has a control somewhere, and the search finds each control, also in mini
-- windows nobody has opened yet, and goes there.
SIM.layoutEvery = 0
SIM.w.stats.WindShrine = { WindyFavor = 1234 }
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
local config = SIM.settings("ui.animations=false")
local window = SIM.window()
local Search = SIM.require("UI/Search")
local Order = SIM.require("Tabs/Order")

local function everything()
    local names = {}
    for _, letter in ipairs({ "a", "e", "i", "o", "u" }) do
        for _, item in ipairs(Search.find(window, letter)) do
            names[table.concat(item.Path, " > ") .. " > " .. item.Name] = true
        end
    end
    return names
end

-- what the search knows before any mini window was built, and after all were
local before = everything()
local opened, count = {}, 0
local again = true
while again do -- those inside others are made when the outer one is built
    again = false
    for _, entry in ipairs(Order) do
        for _, panel in ipairs(SIM.panels(entry.Name)) do
            if not opened[panel] and not panel.Options.Unlisted then
                opened[panel], again = true, true
                count += 1
                panel:Open()
                SIM.run(0.1, 1 / 20)
                panel:Close()
            end
        end
    end
end
window:CloseOverlays()
SIM.print(count .. " mini windows")
SIM.check("there are many", count > 60)
local after, unknown, hidden = everything(), {}, 0
for name in pairs(after) do
    if not before[name] then
        table.insert(unknown, name)
    end
end
for name in pairs(before) do
    hidden += after[name] and 0 or 1 -- hidden on purpose now: they would have nothing to do
end
table.sort(unknown)
SIM.print(hidden .. " are hidden for now")
SIM.check("the search knew all of it before: " .. table.concat(unknown, ", "), #unknown == 0)

-- every setting has a control, except these
local WITHOUT = {
    -- kept so that config files keep Atlas's keys, or taken over from old configs
    "autofarm.field2", "autofarm.field3", "autofarm.rotate", "autofarm.fieldinterval", "autofarm.farmtriangulate", "convert.convertField",
    "progression.bestfield", "progression.fieldcolor", "ui.showmissing",
    -- what the script or the window remembers, or a button does
    "autofarm.standspots", "misc.settingsbefore", "sprouts.left", "progression.route", "progression.openstep", "progression.saved",
    "progression.jellyspent", "autoquest.treatspent", "hive.saved", "hive.savedname", "hive.planedits", "hive.plancells",
    "hive.plancounts", "hive.planmode", "hive.rjused", "hive.hidefaces", "hive.autobuild", "ui.width", "ui.height", "ui.folders",
    "ui.windowplace", "ui.buttonspot",
    -- paused for everybody: Configuration/Paused.lua
    "autofarm.farmprecise", "autofarm.precisegroup", "autofarm.precisepace", "convert.standInPrecise", "convert.standInPreciseAt",
    "vars.precisespeedbonus",
}
local without = {}
for _, flag in ipairs(WITHOUT) do
    without[flag] = true
end
local Beta = SIM.require("Configuration/Beta")
local missing, total = {}, 0
local function walk(node, path)
    for key, value in pairs(node) do
        local flag = path == "" and key or path .. "." .. key
        if bound[flag] then
            total += 1
        elseif not without[flag] and not Beta.hidesSetting(flag) then -- an experimental one has no control in the normal build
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
SIM.print(total .. " settings with a control")
SIM.check("every setting can be changed somewhere: " .. table.concat(missing, ", "), #missing == 0)

-- going there: from a mini window inside a mini window to a plain card
for _, wanted in ipairs({ { "Combat", "Red Mask" }, { "Farming", "Load Natro Patterns" }, { "Config", "FPS Limit" }, { "Progression", "Spend At Most" }, { "Home", "Convert Now" } }) do
    window:CloseOverlays()
    window.TabsByName.Quests:Select()
    window.SearchBox.Text = wanted[2]
    SIM.run(0.2)
    local row = nil
    for _, one in ipairs(window.Results.Rows) do
        if one.Button.Visible and one.Item.Name == wanted[2] and one.Item.Path[1] == window.TabsByName[wanted[1]].Title then
            row = row or one
        end
    end
    SIM.check(wanted[2] .. " is found", window.Results.Frame.Visible and row ~= nil)
    if row then
        local item = row.Item
        SIM.press(row.Button)
        SIM.run(0.8)
        SIM.check("...and a press goes there: " .. table.concat(item.Path, " > "), window.SelectedTab.Name == wanted[1]
            and #window.Layers == #item.Path - 2 and not window.Results.Frame.Visible and window.SelectedTab.Frame.Visible)
    end
end
window:CloseOverlays()
window.SearchBox.Text = "no such thing at all"
SIM.run(0.2)
SIM.check("nothing is called that", window.Results.Count.Text == "Nothing is called that")
window.SearchBox.Text = ""
SIM.run(0.2)
SIM.check("an empty box brings the tab back", window.SelectedTab.Frame.Visible and not window.Results.Frame.Visible)
SIM.report()
