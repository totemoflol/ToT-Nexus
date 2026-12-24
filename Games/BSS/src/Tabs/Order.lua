--[[
    Tabs/Order.lua
    Tabs in sidebar order (Atlas's order; Progression and Hive are ToT Hub's own tabs). Each entry names the module in
    Tabs/ that builds the tab (it returns function(window)), the tab name and
    its options. Title is what the sidebar shows; Name stays as it is (saved
    settings and the code use it). Every button appears at once; the contents
    are built in this order. The first one is the tab every start opens on (Loading/Bootstrap.lua).
]]

return {
    { Module = "Tabs/Home", Name = "Home" },
    { Module = "Tabs/Farming", Name = "Farming" },
    { Module = "Tabs/Combat", Name = "Combat" },
    { Module = "Tabs/Quests", Name = "Quests" },
    { Module = "Tabs/Progression", Name = "Progression" },
    { Module = "Tabs/Planters", Name = "Planters" },
    { Module = "Tabs/Hive", Name = "Hive" },
    { Module = "Tabs/Toys", Name = "Toys", Title = "Extras" },
    { Module = "Tabs/RBC", Name = "RBC", Title = "Robo Bear" },
    -- { Module = "Tabs/Webhook", Name = "Webhook" }, -- hidden for now (owner); the code is kept
    { Module = "Tabs/Config", Name = "Config", Title = "Settings" },
    { Module = "Tabs/Debug", Name = "Debug", Title = "Tools" },
    { Module = "Tabs/Console", Name = "Console", Custom = true }, -- no columns: the tab builds its own views
    { Module = "Tabs/Special", Name = "Special" },
}
