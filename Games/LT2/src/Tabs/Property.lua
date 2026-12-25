--[[
    Tabs/Property.lua
    Land: Get Land and Max Land. Both on hold until the way the game gives and sells land has been looked at live (CLAUDE.md,
    Lumber Tycoon 2).
]]

return function(window)
    local tab = window:AddTab({ Name = "Property", Split = true })
    local land = tab:AddCard("Land")
    land:AddMissing("Button", "Get Land")
    land:AddMissing("Button", "Max Land")
end
