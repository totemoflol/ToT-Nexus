--[[
    Tabs/Special.lua
    Features only Atlas X has; Atlas does not have them. Controls added here
    use settings that are saved in Atlas X's own part of a config file
    (the "atlasx" block), so Atlas never reads them.
    It is empty for now.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

return function(window)
    local tab = window:AddTab({ Name = "Special", Split = true })

    local special = tab:AddSection("Atlas X Only")
    special:AddLabel({ Text = "Features that only Atlas X has will be listed here.", Sub = true })
    special:AddLabel({ Text = "Nothing here yet.", Sub = true })
end
