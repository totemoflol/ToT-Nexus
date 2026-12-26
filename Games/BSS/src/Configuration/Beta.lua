--[[
    Configuration/Beta.lua
    Experimental features (owner, 2026-12-26: "label testing features with (EXP) for experimental and only in beta version of
    script"). A feature that is new or not yet seen working in the game exists only in the test build (Games/BSS/Test/ToTHub.lua),
    and there its name carries " (EXP)". Once it has proved itself it is taken off the list; then every build has it, unmarked.

    Three things follow from one entry in Beta.ONLY:
      - its controls (any control with `Experimental = "<name>"`, or `Experimental = true` for the control's own Text) are drawn
        with " (EXP)" after their name in the test build, and are not built at all in the normal build (UI/Section);
      - its settings read as off (false for a switch, else the default) in the normal build, whatever the shared config holds,
        so a switch set in the test build never starts the feature in the normal one (Configuration/ConfigManager `Config.get`);
        a switch may therefore be ON by default: the test build has it on, the normal build off;
      - `Beta.has(name)` is false in the normal build, for code that has to ask.

        Beta.ONLY = { ["Hive Editor"] = { "hive.ghost", "hive.hidefaces" } }   -- name -> its settings (may be empty)
        page:AddSwitch({ Text = "Show Plan On My Hive", Flag = "hive.ghost", Experimental = "Hive Editor" })
        if Beta.has("Hive Editor") then ... end
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")

local Beta = {}

Beta.LABEL = " (EXP)"

-- name -> list of its settings.
Beta.ONLY = {
    ["Re-enter When A Mob Is Stuck"] = { "combat.unstickmobs" }, -- 2026-12-26, Features/Combat/MobAvoidance + BugRun
    ["Stay For Drops"] = { "combat.staydrops" }, -- 2026-12-26, Features/Combat/Loot
    ["Hive Designer"] = {}, -- 2026-12-26, UI/HiveDesigner (the normal build keeps UI/HiveEditor)
    ["Account Check"] = {}, -- 2026-12-26, Features/Misc/AccountCheck
}

local flags = nil -- setting -> feature name, built from Beta.ONLY on first use

local function flagMap()
    if not flags then
        flags = {}
        for name, settings in pairs(Beta.ONLY) do
            if type(settings) == "table" then
                for _, path in ipairs(settings) do
                    flags[path] = name
                end
            end
        end
    end
    return flags
end

-- For tests that change Beta.ONLY.
function Beta.reset()
    flags = nil
end

-- What an experimental control gives back in the normal build, where it is not built: anything read from it is itself, anything
-- called on it does nothing, anything set on it is dropped.
Beta.Skipped = setmetatable({}, {
    __index = function(self)
        return self
    end,
    __newindex = function() end,
    __call = function() end,
})

function Beta.isBeta()
    return Info.Beta == true
end

-- This build has the feature.
function Beta.has(feature)
    return Info.Beta == true or not Beta.ONLY[feature]
end

-- The setting belongs to an experimental feature that this build does not have: it reads as its default.
function Beta.hidesSetting(path)
    if Info.Beta == true or next(Beta.ONLY) == nil then
        return false
    end
    return flagMap()[path] ~= nil
end

--[[
    For a control's options: nil when the control is not built in this build, else the options to build it with (the name
    marked " (EXP)" in the test build). `Experimental = true` names the feature by the control's Text; a name not in Beta.ONLY
    still counts as experimental, so a forgotten entry never shows an unmarked test control in the normal build.
]]
function Beta.control(options)
    local tag = options.Experimental
    if not tag then
        return options
    end
    if Info.Beta ~= true then
        return nil
    end
    local copy = table.clone(options)
    if type(copy.Text) == "string" and not copy.Text:find(Beta.LABEL, 1, true) then
        copy.Text = copy.Text .. Beta.LABEL
    end
    return copy
end

return Beta
