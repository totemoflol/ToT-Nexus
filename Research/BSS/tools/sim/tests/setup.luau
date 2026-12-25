-- The very first start on a device (UI/Setup). ANSWER: "start", "myself", "beside"; AGAIN and ATLAS: no question.
-- Run with SETUP = true.
SIM.layoutEvery = 0
local PLAYER = game:GetService("Players").LocalPlayer.Name
if AGAIN then
    FOLDERS["AtlasX"], FOLDERS["AtlasX/configs"] = true, true
    FILESYS["AtlasX/configs/ToT Hub.json"] = '{"autofarm":{"enabled":false}}'
end
if ATLAS then
    FOLDERS["atlas"] = true
    FILESYS["atlas/Preset 1.json"] = '{"autofarm":{"enabled":false,"field1":"Rose Field"},"convert":{},"combat":{},"vars":{},"toys":{},"planters":{},"autoquest":{},"antilag":{}}'
    FILESYS["atlas-" .. PLAYER .. ".json"] = "Preset 1.json"
end
SIM.boot()
SIM.layoutEvery = 1
SIM.run(4)
local config = SIM.settings("ui.animations=false")
local window = SIM.window()
local function open()
    local panel = window.OverlayPanel
    return panel and panel:FindFirstChild("Title") and panel.Title.Text or "", panel
end
local title, panel = open()
if AGAIN or ATLAS then
    SIM.check("no question for somebody who has a config", not title:find("Welcome", 1, true))
    SIM.report()
    return
end
SIM.check("a new player is asked", title == "Welcome to ToT Hub")
SIM.check("nothing runs before", config.get("autofarm.enabled") == false)
if SNAP then SIM.snap("setup") end
local function press(name)
    local label = SIM.find(panel, function(object)
        return object.Name == "Label" and object:IsA("TextLabel") and object.Text == name
    end)
    SIM.press(label.Parent)
    SIM.run(0.5)
end
if ANSWER == "start" then
    press("Blue")
    press("Do Quests")
    press("Start")
    SIM.check("it farms the best field for the bees", config.get("autofarm.enabled") == true and config.get("autofarm.fieldchoice") == "Best For My Bees")
    SIM.check("the blue route", config.get("progression.enabled") == true and config.get("progression.preset") == "Blue - Tide Popper")
    SIM.check("no quests, as asked", config.get("autoquest.enabled") == false and config.get("autoquest.farm") == false)
    SIM.check("nothing that rolls or deletes", config.get("hive.rjbudget") == 0 and config.get("hive.autobuild") == false and config.get("progression.buyjelly") == false and config.get("progression.buytickets") == false)
elseif ANSWER == "myself" then
    press("I Do It Myself")
    SIM.check("nothing is switched on", config.get("autofarm.enabled") == false and config.get("progression.enabled") == false)
else
    window:CloseOverlay()
    SIM.run(1)
    SIM.check("nothing is switched on", config.get("autofarm.enabled") == false)
end
SIM.check("it is closed", window.OverlayPanel == nil)
SIM.run(20, 1 / 30)
SIM.check("all goes on", not SIM.logged("[Error]"))
getgenv().AtlasX.Reload()
SIM.run(12, 1 / 30)
SIM.check("not asked again", SIM.window().OverlayPanel == nil and SIM.require("Configuration/ConfigManager").get("autofarm.enabled") == (ANSWER == "start"))
SIM.printLogs(1, 30)
SIM.report()
