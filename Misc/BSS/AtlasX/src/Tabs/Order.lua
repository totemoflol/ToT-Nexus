--[[
    Tabs/Order.lua
    Tabs in sidebar order (Atlas's order). Each entry is a module in Tabs/
    that returns function(window) and builds one tab.

    Reorder, remove or add tabs here. Tabs are built one after another with a
    short stagger (Loading/Pacer.lua TAB_STAGGER), Home first and instantly.
]]

return {
    "Tabs/Home",
    "Tabs/Farming",
    "Tabs/Combat",
    "Tabs/Quests",
    "Tabs/Planters",
    "Tabs/Toys",
    "Tabs/RBC",
    "Tabs/Webhook",
    "Tabs/Config",
    "Tabs/Debug",
}
