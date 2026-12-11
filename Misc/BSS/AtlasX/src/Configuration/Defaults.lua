--[[
    Configuration/Defaults.lua
    Default value of every setting.

    * Keys are grouped by category. Category and key names follow the
      recovered Atlas config schema where Atlas had the same setting
      (autofarm.field1, convert.convertHoneyAt, combat.killwindy,
      toys.stickerstacker, vars.movement, webhook.url, ...).
    * A UI control binds to a setting through its `Flag` (for example
      Flag = "autofarm.enabled"), so changing a default here changes the
      initial state of the control.
    * Sets are tables of `[name] = true` (multi-select dropdowns/modals).
    * Saved configs are merged on top of this table; a saved value whose type
      does not match the default is ignored, so keep the types consistent.
]]

return {
    autofarm = {
        enabled = false,
        field1 = "Sunflower Field",
        field2 = "None",
        field3 = "None",
        rotate = false, -- rotate between field 1-3 (Atlas "Field Interval")
        fieldinterval = 15, -- minutes per field when rotating
        pattern = "Snake",
        patternsize = 70, -- % of the field covered by the pattern
        farmtokens = true,
        tokenradius = 40, -- studs
        farmbubbles = true,
        farmflames = false,
        farmclouds = false,
        autodig = true, -- swing the collector while farming
        autosprinkler = true,
        sprinkler = "Basic Sprinkler",
        movement = "Walk", -- how to move inside the field: Walk / Tween
    },

    convert = {
        convertHoneyAt = 100, -- convert when bag is this % full
        convertHiveBalloon = false, -- stay at the hive until the hive balloon is converted
        convertHiveBalloonAt = 0, -- ...only when the balloon holds at least this much pollen
        waitBeforeConverting = 0, -- seconds to keep farming after the bag is full
        timeToWait = 2, -- seconds to stay at the hive after pollen hits 0
        autoHoneyMask = false, -- wear Honey Mask while converting
        defaultMask = "None", -- mask to put back after converting / fighting
        instantToggle = false, -- use an instant converter instead of walking to the hive
        instantType = "Micro-Converter",
    },

    combat = {
        avoidmobs = false, -- jump to dodge monsters that get close
        killvicious = false,
        viciousmin = 1,
        viciousmax = 12,
        killwindy = false,
        windymin = 1,
        windymax = 25,
        stingers = false, -- use a Stinger when a Vicious Bee fight starts
        demonmask = false, -- wear Demon Mask while fighting
        bugrun = false,
        bugrunfields = {
            ["Strawberry Field"] = true,
            ["Mushroom Field"] = true,
            ["Spider Field"] = true,
            ["Bamboo Field"] = true,
            ["Clover Field"] = true,
            ["Blue Flower Field"] = true,
        },
        bugruninterval = 5, -- minutes between bug runs
        bugrunwait = 12, -- max seconds to stay in each field
    },

    autoquest = {
        enabled = false,
        npcs = {
            ["Black Bear"] = true,
            ["Brown Bear"] = true,
            ["Polar Bear"] = true,
        },
        interval = 15, -- seconds between quest claim/turn-in attempts
    },

    planters = {
        enabled = false,
        slot1 = { enabled = true, planter = "Paper Planter", field = "Sunflower Field", hours = 1 },
        slot2 = { enabled = false, planter = "Plastic Planter", field = "Dandelion Field", hours = 1 },
        slot3 = { enabled = false, planter = "Candy Planter", field = "Strawberry Field", hours = 1 },
    },

    toys = {
        enabled = false, -- master switch for dispensers / boosters
        list = {
            ["Wealth Clock"] = true,
            ["Honey Dispenser"] = true,
            ["Treat Dispenser"] = true,
            ["Free Ant Pass Dispenser"] = true,
        },
        usebooster = false, -- also use field boosters
        boosters = {
            ["Blue Field Booster"] = true,
            ["Red Field Booster"] = true,
            ["Field Booster"] = true,
        },
        stickerstacker = false,
        stackselect = "Tickets",
        stackinterval = 30, -- minutes
        windshrine = false,
        windshrineitem = "Cloud Vial",
        windshrineamount = 1,
        windshrineinterval = 60, -- minutes
    },

    items = {
        autouse = false,
        list = {},
        interval = 60, -- seconds between uses of each selected item
    },

    hive = {
        autoclaim = true,
        buyslots = false,
        hatch = false,
        hatchegg = "Basic",
        roller = false, -- Auto Royal Jelly / Auto Gifted Basic
        rollermode = "Royal Jelly",
        cellx = 1,
        celly = 1,
        targets = { ["Any Legendary"] = true, ["Any Mythic"] = true },
        requiregifted = false,
        maxuses = 25,
    },

    misc = {
        antiafk = true,
        disablepopups = false, -- PlayerSettingsEvent "PollenPopUps" off
        hideparticles = false,
        safetriggers = false, -- disable dangerous touch triggers (Atlas native helper)
        autorejoin = false,
        codes = "",
    },

    vars = {
        movement = "Tween", -- travel between places: Tween / Walk
        tweenspeed = 70, -- studs per second
        walkspeedenabled = false,
        walkspeed = 70,
        jumpenabled = false,
        jumppower = 70,
    },

    webhook = {
        enabled = false,
        url = "",
        interval = 30, -- minutes
        pinguser = false,
        userid = "",
    },

    ui = {
        togglekey = "RightShift",
        theme = "Atlas Blue",
        mobilebutton = true,
        notifications = true,
        scale = 100, -- %
        debuglog = false,
    },
}
