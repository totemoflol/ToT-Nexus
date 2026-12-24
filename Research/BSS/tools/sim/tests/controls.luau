-- Keys, confirm presses and Mini Status, used with a mouse and a keyboard.
SIM.boot()
SIM.run(3)
local config = SIM.settings("ui.theme=" .. (THEME or "Galaxy"))
local window = SIM.window()
local Runner = SIM.require("Features/Runner")

local function press(object, wait)
    SIM.press(object)
    SIM.run(wait or 0.3)
end
local function key(name, wait)
    SIM.key(name)
    SIM.run(wait or 0.3)
end

-- the key boxes
local toggleBox = SIM.named(SIM.open("Config", "Toggle Key"), "Header")
press(toggleBox, 0.1)
SIM.check("the box waits for a key", window.Capturing == true)
key("RightShift")
SIM.check("the old key pressed for the box does not hide the window", window.Visible and not window.Capturing)
SIM.check("and stays", config.get("ui.togglekey") == "RightShift")
press(toggleBox, 0.1)
key("K")
SIM.check("a new key", config.get("ui.togglekey") == "K" and window.ToggleKey == Enum.KeyCode.K and window.Visible)
key("K", 0.5)
SIM.check("hides the window", not window.Visible)
key("K", 0.5)
SIM.check("and shows it", window.Visible)
press(toggleBox, 0.1)
key("Backspace")
SIM.check("it cannot be cleared", config.get("ui.togglekey") == "K")
if not window.Capturing then
    press(toggleBox, 0.1)
end
key("Escape")
SIM.check("Escape ends it", not window.Capturing and config.get("ui.togglekey") == "K")
press(toggleBox, 7)
SIM.check("so does waiting", not window.Capturing)

local stopBox = SIM.named(SIM.control("Config", "Stop Everything Key").Frame, "Header")
press(stopBox, 0.1)
key("F6")
SIM.check("a key for Stop Everything", config.get("ui.stopkey") == "F6")
key("F6")
SIM.check("pauses", Runner.isPaused())
key("F6")
SIM.check("and goes on", not Runner.isPaused())
press(stopBox, 0.1)
key("Backspace")
SIM.check("it can be cleared", config.get("ui.stopkey") == "None" and window.StopKey == nil)

-- buttons that ask first
config.set("vars.walkspeed", 77)
local reset = SIM.named(SIM.open("Config", "Reset To Defaults"), "Press")
press(reset)
SIM.check("the first press only asks", config.get("vars.walkspeed") == 77)
SIM.run(5)
press(reset)
SIM.check("which is forgotten after 4 s", config.get("vars.walkspeed") == 77)
press(reset, 0.5)
SIM.check("the second press resets", config.get("vars.walkspeed") ~= 77)

-- a box for honey: "1.5b" is as good as 1500000000
local money = SIM.find(SIM.open("Progression", "Spend At Most"), function(object)
    return object:IsA("TextBox")
end)
local function type_(text)
    money:CaptureFocus()
    money.Text = text
    SIM.unfocus(true)
    SIM.run(0.2)
    return config.get("progression.jellylimit"), money.Text
end
SIM.check("it shows 1B", money.Text == "1B")
SIM.check("1.5b", type_("1.5b") == 1.5e9 and money.Text == "1.5B")
SIM.check("500 M", type_("500 M") == 5e8 and money.Text == "500M")
SIM.check("plain numbers, with commas too", type_("250000") == 250000 and type_("2,000,000") == 2e6)
SIM.check("anything else leaves it", type_("a lot") == 2e6 and type_("5 bananas") == 2e6 and money.Text == "2M")
window:CloseOverlays()

-- a feature's row: its switch switches, the rest of it opens the mini window, which has the switch as well
local row = SIM.open("Farming", "Make Honey")
press(SIM.named(row, "Power"))
SIM.check("the switch of the row", config.get("convert.convertHoney") == false and #window.Layers == 0)
press(row)
local panel = window.OverlayPanel
SIM.check("a press on the name opens it", #window.Layers == 1 and panel.Title.Text == "Make Honey")
press(SIM.named(panel, "Power"))
SIM.check("the switch in there", config.get("convert.convertHoney") == true)
SIM.press(panel:FindFirstChild("Title")) -- a press on the panel is no press beside it
SIM.run(0.3)
SIM.check("it stays open", #window.Layers == 1)
local place, size = window.Main.AbsolutePosition, window.Main.AbsoluteSize
SIM.click(place.X + size.X - 12, place.Y + size.Y / 2)
SIM.run(0.5)
SIM.check("a press beside it closes it", #window.Layers == 0)

-- Mini Status
window:SetVisible(false)
SIM.run(1)
SIM.check("Mini Status is there while the window is hidden", window.Pill.Frame.Visible)
press(window.Pill.Frame, 0.5)
SIM.check("a press on it opens the window", window.Visible and not window.Pill.Frame.Visible)
config.set("ui.ministatus", false)
window:SetVisible(false)
SIM.run(1)
SIM.check("it can be switched off", not window.Pill.Frame.Visible)
window:SetVisible(true)
SIM.report()
