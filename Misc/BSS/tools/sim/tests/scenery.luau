-- What the window and its scene cost: shown, minimised, hidden and in Lite Mode.
SIM.layoutEvery = 0
SIM.boot()
SIM.run(2)
local window = SIM.window()
for _, theme in ipairs({ "Classic Blue", "Galaxy", "Sakura" }) do
    SIM.settings("ui.theme=" .. theme)
    window:SetVisible(true)
    SIM.run(3)
    SIM.measure(theme .. ", shown", 10)
    window:SetMinimized(true)
    SIM.run(3)
    SIM.measure(theme .. ", minimised", 10)
    window:SetMinimized(false)
    window:SetVisible(false)
    SIM.run(3)
    SIM.measure(theme .. ", hidden", 10)
end
window:SetVisible(true)
SIM.settings("special.lite=true")
SIM.run(3)
SIM.measure("Lite Mode, shown", 10)
SIM.report()
