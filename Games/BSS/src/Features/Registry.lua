--[[
    Features/Registry.lua
    Every feature module, in start order. Each module exposes init(), which
    registers its Runner job or config bindings.

    To add a feature: create Features/<Category>/<Name>.lua with an init()
    function, add its path here, and add its controls to a tab in Tabs/.
    To remove a feature: delete its line here and its controls.
]]

return {
    "Features/Hive/ClaimHive",
    "Features/Farming/Convert",
    "Features/Farming/Autofarm",
    "Features/Farming/FastTween",
    "Features/Farming/Face",
    "Features/Farming/Stand",
    "Features/Farming/AutoDig",
    "Features/Farming/Sprouts",
    "Features/Farming/Badges",
    "Features/Farming/BoostedField",
    "Features/Farming/Stars",
    "Features/Toys/Dispensers",
    "Features/Toys/WindShrine",
    "Features/Toys/StickerStacker",
    "Features/Toys/NectarCondenser",
    "Features/Toys/Amulets",
    "Features/Toys/DapperShop",
    "Features/Planters/AutoPlanters",
    "Features/Combat/FightItems",
    "Features/Combat/Hunter",
    "Features/Combat/BugRun",
    "Features/Combat/RoboChallenge",
    "Features/Combat/Puffshrooms",
    "Features/Combat/BossKiller",
    "Features/Combat/StickBug",
    "Features/Misc/FollowPlayer",
    "Features/Toys/MemoryMatch",
    "Features/Combat/MobAvoidance",
    "Features/Quests/AutoQuest",
    "Features/Quests/QuestFarming",
    "Features/Quests/QuestFeeding",
    "Features/Quests/QuestTool",
    "Features/Quests/AntChallenge",
    "Features/Farming/CoconutCrab",
    "Features/Progression/Blender",
    "Features/Progression/AutoProgression",
    "Features/Progression/Grind",
    "Features/Misc/AutoItems",
    "Features/Hive/HiveSlots",
    "Features/Hive/EggHatcher",
    "Features/Hive/BeeRoller",
    "Features/Hive/Mutations",
    "Features/Hive/Beequips",
    "Features/Hive/HiveBuilder",
    "Features/Hive/HiveEditor",
    "Features/Hive/BasicBees",
    "Features/Misc/AntiAfk",
    "Features/Misc/NavWarmup",
    "Features/Misc/PlayerMods",
    "Features/Misc/Performance",
    "Features/Misc/Honeystorm",
    "Features/Misc/Lite",
    "Features/Misc/FpsLimit",
    "Features/Misc/Anonymous",
    "Features/Misc/AccountCheck", -- experimental: test build only (Configuration/Beta)
    "Features/Misc/SafeTriggers",
    "Features/Misc/AutoRejoin",
    "Features/Misc/SessionLog",
    "Features/Misc/Accounts",
    -- "Features/Webhook/Webhook", -- hidden for now (owner): the tab is off in Tabs/Order.lua too
}
