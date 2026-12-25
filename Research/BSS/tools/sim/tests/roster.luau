-- The Accounts tab: the reports of other accounts, orders to them and from them (Features/Misc/Accounts).
SIM.layoutEvery = 0
local FOLDER = "AtlasX/accounts/"
local PLAYER = game:GetService("Players").LocalPlayer.Name
local HttpService = game:GetService("HttpService")
local HERE = "11111111-aaaa-bbbb-cccc-000000000001"
recOf(game).p.JobId = HERE
local teleports, queued = {}, 0
local TeleportService = game:GetService("TeleportService")
local function put(name, values)
    local report = { name = name, at = os.time(), started = os.time() - 7300, state = "busy", status = "Farming Rose Field", field = "Rose Field",
        honey = 2e9, perHour = 3e7, bag = 42.4, bees = 31, config = "Blue Alt", version = "1.0.9", server = "22222222-aaaa-bbbb-cccc-000000000002", place = game.PlaceId }
    for key, value in pairs(values or {}) do
        report[key] = value
    end
    FILESYS[FOLDER .. name .. ".json"] = HttpService:JSONEncode(report)
end
FOLDERS["AtlasX"], FOLDERS["AtlasX/accounts"] = true, true
put("TOTBALT1")
put("TOTBALT2", { at = os.time() - 120 })
put("TOTBALT3", { state = "closed", at = os.time() - 3600 })
put("TOTBALT4", { state = "closed", at = os.time() - 3 * 86400 })
put("TOTBALT5", { state = "lost", status = "Server error. Please rejoin.", server = HERE })
put("TOTBALT6", { state = "stopped", status = "Paused", server = HERE })
FILESYS[FOLDER .. "broken.json"] = "{ not json"
FILESYS[FOLDER .. "TOTBALT1.orders.json"] = '[{"id":"1-1","at":1,"from":"x","what":"stop","value":true}]'
-- given before this copy starts: not for it
FILESYS[FOLDER .. PLAYER .. ".orders.json"] = HttpService:JSONEncode({ { id = "0-1", at = os.time() - 3, from = "TOTBALT1", what = "stop", value = true } })
SIM.boot()
SIM.layoutEvery = 1
task.spawn(function() -- the others go on writing
    while true do
        put("TOTBALT1", { answer = SIM.answer, status = SIM.status, config = SIM.config })
        put("TOTBALT5", { state = "lost", status = "Server error. Please rejoin.", server = HERE })
        put("TOTBALT6", { state = "stopped", status = "Paused", server = HERE })
        task.wait(5)
    end
end)
local Accounts = SIM.require("Features/Misc/Accounts")
local Runner = SIM.require("Features/Runner")
local FarmState = SIM.require("Features/Farming/FarmState")
local config = SIM.settings("ui.animations=false;autofarm.enabled=true;autofarm.field1=Sunflower Field")
local window = SIM.window()
local tab = window.TabsByName.Accounts
tab:Select()
SIM.run(6)

local function visible(object)
    while object and object:IsA("GuiObject") do
        if not object.Visible then
            return false
        end
        object = object.Parent
    end
    return true
end
local function texts(root)
    local list = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("TextLabel") and object.Text ~= "" and visible(object) then
            table.insert(list, object.Text)
        end
    end
    return table.concat(list, " | ")
end
local function rows()
    local list = {}
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if object.Name == "Account" and object:IsA("TextButton") then
            table.insert(list, object)
        end
    end
    table.sort(list, function(a, b)
        return a.Position.Y.Offset < b.Position.Y.Offset
    end)
    return list
end
local function press(name)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if object.Name == "Press" and object:FindFirstChild("Label") and object.Label.Text == name and visible(object) then
            SIM.press(object)
            SIM.run(0.5)
            return true
        end
    end
    return false
end
local function orders(name)
    return HttpService:JSONDecode(FILESYS[FOLDER .. name .. ".orders.json"] or "[]")
end

local shown = {}
for index, row in ipairs(rows()) do
    shown[index] = texts(row)
    SIM.print(shown[index])
end
SIM.check("this account first, the others by name, the long gone and the broken one left out", #shown == 6 and shown[1]:find(PLAYER .. " (this one)", 1, true) ~= nil
    and shown[2]:find("TOTBALT1", 1, true) ~= nil and shown[6]:find("TOTBALT6", 1, true) ~= nil)
SIM.check("what each is doing and makes", shown[2]:find("Farming Rose Field", 1, true) ~= nil and shown[2]:find("30M / h", 1, true) ~= nil)
SIM.check("one that does not write any more", shown[3]:find("no answer", 1, true) ~= nil)
SIM.check("closed, disconnected, stopped", shown[4]:find("closed", 1, true) ~= nil and shown[5]:find("Server error", 1, true) ~= nil
    and shown[5]:find("disconnected", 1, true) ~= nil and shown[6]:find("stopped", 1, true) ~= nil)
SIM.check("together", texts(tab.Frame):find("2 of 6", 1, true) ~= nil)
if SNAP then SIM.snap("accounts0") end

-- another account
SIM.press(rows()[2])
SIM.run(0.5)
local text = texts(tab.Right)
SIM.print(text)
SIM.check("a press shows it", text:find("TOTBALT1", 1, true) ~= nil and text:find("Blue Alt", 1, true) ~= nil and text:find("2h", 1, true) ~= nil and text:find("42%", 1, true) ~= nil)
if SNAP then SIM.snap("accounts1") end
press("Stop")
local list = orders("TOTBALT1")
SIM.check("Stop writes an order, the old one is gone", #list == 1 and list[1].what == "stop" and list[1].value == true and list[1].from == PLAYER)
SIM.answer = { id = list[1].id, ok = true, text = "Stopped" }
SIM.run(8)
local notes = texts(window.Hud)
SIM.check("its answer is shown", notes:find("Stopped", 1, true) ~= nil)
press("Reload")
SIM.run(16)
SIM.check("no answer is told as well", texts(window.Hud):find("It did not answer", 1, true) ~= nil)
SIM.press(rows()[3])
SIM.run(0.5)
SIM.check("one that is gone takes no orders", not press("Stop") and press("Take Off The List"))
SIM.check("...and can be taken off the list", #rows() == 5 and FILESYS[FOLDER .. "TOTBALT2.json"] == nil)

-- Anonymous Mode: no name of an account in the window or on a hive slot, each can still be told apart
do
    local NAMES = { PLAYER, "TOTBALT1", "TOTBALT3", "TOTBALT4", "TOTBALT5", "TOTBALT6", "Oldie_7" }
    local function leaks(root)
        local found = {}
        for _, object in ipairs(root:GetDescendants()) do
            if object:IsA("TextLabel") or object:IsA("TextButton") then
                for _, name in ipairs(NAMES) do
                    if string.find(string.lower(object.Text), string.lower(name), 1, true) then
                        table.insert(found, object.Name .. ": " .. object.Text)
                    end
                end
            end
        end
        return found
    end
    local function clean(what, ...)
        local found = {}
        for _, root in ipairs({ ... }) do
            for _, text in ipairs(leaks(root)) do
                table.insert(found, text)
            end
        end
        SIM.check(what .. ": no name (" .. table.concat(found, "; "):sub(1, 200) .. ")", #found == 0)
    end
    FILESYS["AtlasX/autoload-Oldie_7.json"] = "Red Main.json" -- an account that is not in the list any more
    FILESYS["AtlasX/configs/TOTBALT1 Blue.json"] = FILESYS["AtlasX/configs/" .. config.currentName() .. ".json"]
    local slot = SIM.w.mk("TextLabel", { Name = "OwnerName", Text = "totbalt1" }, (SIM.w.mk("SurfaceGui", {}, (SIM.w.mk("Part", { Anchored = true }, workspace.Honeycombs)))))
    local stranger = SIM.w.mk("TextLabel", { Name = "OwnerName", Text = "Somebody" }, slot.Parent)
    SIM.answer = nil
    window.TabsByName.Config:Select()
    SIM.run(1)
    tab:Select()
    SIM.run(4)
    SIM.check("names are shown without it", #leaks(tab.Frame) > 5 and #leaks(window.Hud) >= 0)
    config.set("misc.anonymous", true)
    SIM.run(1)
    local list = rows()
    SIM.check("told apart by number", texts(list[1]):find("Account 1 (this one)", 1, true) ~= nil and texts(list[2]):find("Account 2", 1, true) ~= nil and texts(list[3]):find("Account 3", 1, true) ~= nil)
    clean("the tab", window.Gui, window.Hud)
    if SNAP then SIM.snap("accounts2") end
    SIM.check("a hive slot of another account of mine", slot.Text == "X" and stranger.Text == "Somebody")
    -- it works as before
    SIM.press(list[2])
    SIM.run(0.5)
    SIM.check("the one that was pressed", texts(tab.Right):find("Account 2", 1, true) ~= nil)
    SIM.status, SIM.config = "Following " .. PLAYER, "TOTBALT1 Blue"
    SIM.run(9)
    SIM.check("what it does, without the names", texts(tab.Right):find("Following Account 1", 1, true) ~= nil and texts(tab.Right):find("Account 2 Blue", 1, true) ~= nil)
    clean("its status and its config", window.Gui, window.Hud)
    press("Stop")
    local all = orders("TOTBALT1")
    SIM.check("orders go to the right one", all[#all].what == "stop" and all[#all].from == PLAYER)
    SIM.answer = { id = all[#all].id, ok = true, text = "Stopped" }
    local told = SIM.runUntil(function()
        local notes = texts(window.Hud)
        return notes:find("Account 2", 1, true) ~= nil and notes:find("Stopped", 1, true) ~= nil
    end, 15)
    SIM.check("its answer too", told)
    clean("messages", window.Gui, window.Hud)
    -- every tab and every mini window, with the lists of configs in them
    for _, entry in ipairs(SIM.require("Tabs/Order")) do
        window.TabsByName[entry.Name]:Select()
        SIM.run(0.3)
        for _, panel in ipairs(SIM.panels(entry.Name)) do
            if not panel.Options.Unlisted then
                panel:Open()
                SIM.run(0.1)
                clean(entry.Name .. " > " .. tostring(panel.Options.Title or panel.Options.Text or "mini window"), window.Gui)
                panel:Close()
            end
        end
    end
    window:CloseOverlays()
    -- the log, on the screen and on the clipboard
    SIM.require("Core/Logger").warn("Details: AtlasX/last-kick-" .. PLAYER .. ".txt")
    SIM.run(1)
    clean("the log", window.Gui, window.Hud)
    SIM.require("UI/Console").copy(window, "from " .. PLAYER .. " to TOTBALT1")
    SIM.check("copied without names: " .. tostring(CLIPBOARD), CLIPBOARD == "from Account 1 to Account 2")
    -- one that starts now, and a text that changed meanwhile
    NAMES[#NAMES + 1] = "Newcomer9"
    put("Newcomer9")
    slot.Text = "Newcomer9"
    SIM.run(12)
    clean("a new account", window.Gui, window.Hud)
    SIM.check("on a hive slot as well", slot.Text == "X")
    slot.Text = "Nobody"
    config.set("misc.anonymous", false)
    tab:Select()
    SIM.run(4)
    SIM.check("off: the names are back, what changed meanwhile stays", texts(rows()[1]):find(PLAYER, 1, true) ~= nil and slot.Text == "Nobody" and #leaks(tab.Frame) > 5)
    FILESYS[FOLDER .. "Newcomer9.json"], FILESYS["AtlasX/configs/TOTBALT1 Blue.json"], FILESYS["AtlasX/autoload-Oldie_7.json"] = nil, nil, nil
    FILESYS[FOLDER .. "TOTBALT1.orders.json"] = nil
    SIM.status, SIM.config = nil, nil
end

SIM.layoutEvery = 0

-- orders to this account
local function tell(what, value, at)
    local id = "9-" .. what .. tostring(value) .. (at or 0)
    local all = orders(PLAYER)
    table.insert(all, { id = id, at = os.time() - (at or 0), from = "TOTBALT1", what = what, value = value })
    FILESYS[FOLDER .. PLAYER .. ".orders.json"] = HttpService:JSONEncode(all)
    SIM.run(3)
    local report = HttpService:JSONDecode(FILESYS[FOLDER .. PLAYER .. ".json"])
    return report.answer and report.answer.id == id and report.answer or nil, report
end
SIM.check("the order from before its start was not carried out", not Runner.isPaused())
local reply, report = tell("stop", true)
SIM.check("stopped from outside", Runner.isPaused() and reply.ok and report.state == "stopped")
tell("stop", false)
SIM.check("and on again", not Runner.isPaused())
reply = tell("field", "Coconut Field")
SIM.check("a field its bees cannot enter", not reply.ok and reply.text:find("needs 35 bees, it has 30", 1, true) ~= nil and FarmState.override() == nil)
SIM.w.noMonsters = true -- a lost fight on the way there would send it elsewhere, as it should
for _, monster in ipairs(workspace.Monsters:GetChildren()) do
    monster:Destroy()
end
table.clear(SIM.w.monsters)
SIM.ch.hum.i.Health = 100
reply = tell("field", "Clover Field")
SIM.run(5)
report = HttpService:JSONDecode(FILESYS[FOLDER .. PLAYER .. ".json"])
SIM.check("one they can", reply.ok and FarmState.override() == "Clover Field" and report.field == "Clover Field" and report.chosen == "Clover Field" and config.get("autofarm.field1") == "Sunflower Field")
reply = tell("field", Accounts.AS_SET)
SIM.check("back to what is set", reply.ok and FarmState.override() == nil)
reply = tell("print('x')", "y")
SIM.check("nothing it does not know", reply and not reply.ok and reply.text:find("does not know", 1, true) ~= nil)
SIM.run(60, 1 / 10)
SIM.check("an old order is not carried out", tell("stop", true, 90) == nil and not Runner.isPaused())
reply = tell("config", "../../x")
SIM.check("no config by a strange name", reply and not reply.ok)
reply = tell("join", { place = 1, server = HERE })
SIM.check("not into another game", reply and not reply.ok)
reply = tell("join", { place = game.PlaceId, server = HERE })
SIM.check("not where it is already", reply and not reply.ok and reply.text:find("already", 1, true) ~= nil)

-- a reload comes once
local handle, logged = getgenv().AtlasX, #LOGS
tell("reload", nil)
SIM.run(20)
local starts = 0
for index = logged + 1, #LOGS do
    starts += LOGS[index].text:find("Loaded in", 1, true) and 1 or 0
end
SIM.check("reloaded, once", getgenv().AtlasX ~= handle and starts == 1)
getgenv().AtlasX.Unload()
SIM.run(1)
SIM.check("unloaded, it says so", HttpService:JSONDecode(FILESYS[FOLDER .. PLAYER .. ".json"]).state == "closed")
SIM.printLogs(1, 60)
SIM.report()
