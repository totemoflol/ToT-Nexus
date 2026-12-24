--[[
    Tabs/Order.lua
    Tabs in sidebar order. Each entry names the module in Tabs/ that builds the tab (it returns
    function(window)), the tab name and its options. Title is what the sidebar shows; Name stays as it is
    (saved settings and the code use it). Every button appears at once; the contents are built in this
    order. The first one is the tab every start opens on (Loading/Bootstrap.lua).

    A tab is a few cards (Tab:AddCard) with one row per feature. What a feature can do besides on and off
    is in its mini window (UI/Controls/Feature): keep it that way, or the window fills up again.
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
    { Module = "Tabs/Accounts", Name = "Accounts" },
    -- { Module = "Tabs/Webhook", Name = "Webhook" }, -- hidden for now (owner); the code is kept
    { Module = "Tabs/Config", Name = "Config", Title = "Settings" },
}
