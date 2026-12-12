--[[
    Tabs/Order.lua
    Tabs in sidebar order (Atlas's order). Each entry names the module in
    Tabs/ that builds the tab (it returns function(window)), the tab name and
    its sidebar icon. Every button appears at once; the contents are built
    in this order, the open tab first (Loading/Bootstrap.lua).
]]

return {
    { Module = "Tabs/Home", Name = "Home", Icon = "H" },
    { Module = "Tabs/Farming", Name = "Farming", Icon = "F" },
    { Module = "Tabs/Combat", Name = "Combat", Icon = "C" },
    { Module = "Tabs/Quests", Name = "Quests", Icon = "Q" },
    { Module = "Tabs/Planters", Name = "Planters", Icon = "P" },
    { Module = "Tabs/Toys", Name = "Toys", Icon = "T" },
    { Module = "Tabs/RBC", Name = "RBC", Icon = "R" },
    { Module = "Tabs/Webhook", Name = "Webhook", Icon = "W" },
    { Module = "Tabs/Config", Name = "Config", Icon = "S" },
    { Module = "Tabs/Debug", Name = "Debug", Icon = "D" },
}
