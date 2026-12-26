-- Experimental features (owner, 2026-12-26: "label testing features with (EXP) for experimental and only in beta version of
-- script"): Configuration/Beta. The same control and setting in both builds; BETA = true for the test build.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(3)
local Beta = SIM.require("Configuration/Beta")
local Config = SIM.require("Configuration/ConfigManager")
local window = SIM.window()
local beta = Beta.isBeta()
print(beta and "test build" or "normal build")

Beta.ONLY["Test Feature"] = { "misc.anonymous" } -- a real setting, default off
Beta.reset()
local heard = {}
Config.onChanged("misc.anonymous", function(value)
    table.insert(heard, value)
end)
SIM.run(0.5)
table.clear(heard)
Config.set("misc.anonymous", true) -- as another account's test build would leave it in the shared config
SIM.run(0.5)

local tab = window:AddTab({ Name = "ExpTest" })
local card = tab:AddCard("Test")
local plain = card:AddSwitch({ Text = "Plain Switch", Flag = "autofarm.autodig" })
local switch = card:AddSwitch({ Text = "Tested Switch", Flag = "misc.anonymous", Experimental = "Test Feature" })
local row = card:AddFeature({ Text = "Tested Row", Flag = "misc.anonymous", Experimental = true, Settings = function(page)
    page:AddSlider({ Text = "Inside", Flag = "vars.walkspeed", Min = 1, Max = 100 })
end })
SIM.run(0.5)
local function label(text)
    return SIM.find(game, function(object)
        return (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text == text
    end)
end

SIM.check("a plain control is the same in both builds", plain ~= nil and plain ~= SIM.require("UI/Section").Skipped and label("Plain Switch") ~= nil)
if beta then
    SIM.check("the test build marks it (EXP)", label("Tested Switch (EXP)") ~= nil and label("Tested Switch") == nil)
    SIM.check("a feature row too", label("Tested Row (EXP)") ~= nil)
    SIM.check("its setting is what the config says", Config.get("misc.anonymous") == true and heard[#heard] == true)
    SIM.check("the test build has the feature", Beta.has("Test Feature"))
else
    SIM.check("the normal build leaves it out", label("Tested Switch") == nil and label("Tested Switch (EXP)") == nil)
    SIM.check("and the row", label("Tested Row") == nil and label("Tested Row (EXP)") == nil)
    SIM.check("what it gives back can be used without errors", pcall(function()
        switch:Set(true)
        switch.Frame.Visible = false
        local _ = row.Panel and row:Open()
    end))
    SIM.check("its setting reads as off although the config has it on", Config.get("misc.anonymous") == false)
    SIM.check("a watcher hears off", heard[#heard] == false)
    SIM.check("the normal build does not have the feature", not Beta.has("Test Feature"))
end
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
SIM.report()
