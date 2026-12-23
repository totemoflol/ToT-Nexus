--[[
    Features/Farming/Stars.lua
    Farming > Star Settings: makes the most of the Star Amulet's stars.

      Pop, Scorching, Gummy Star  while the star's 45 s run the farmer stays in the field (no
          trip to the hive) and goes for what makes the star grow: bubbles for the Pop Star,
          flames for the Scorching Star.
      Auto Gummy Star  also drops Gumdrops to call it: the game gives each one dropped in a
          field a 2% chance, and at least one star per 75, with 60 s between two stars. Only
          with the ability on a worn amulet.
      Guiding Star  farms the field one of them hangs over. The game draws it as a part
          called "Guiding Star" in workspace.Particles, 12 studs above the field.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Logger = require("Core/Logger")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local Convert = require("Features/Farming/Convert")
local Boosts = require("Game/Boosts")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local Stars = {}

local GUIDING_PRIORITY = 16
local GUMDROP_INTERVAL = 2.5
local GUMMY_COOLDOWN = 61 -- seconds from one Gummy Star to the next
local STARS = {
    { name = "Pop Star", flag = "autofarm.autopopstar", kind = "bubbles" },
    { name = "Scorching Star", flag = "autofarm.autoscorchingstar", kind = "flames" },
    { name = "Gummy Star", flag = "autofarm.autogummystar" },
}

local lastDrop, gummySeen = -math.huge, -math.huge
local shown = nil

function Stars.guidingField(bees)
    local particles = workspace:FindFirstChild("Particles")
    for _, part in ipairs(particles and particles:GetChildren() or {}) do
        if part.Name == "Guiding Star" and part:IsA("BasePart") then
            local field = Fields.at(part.Position)
            local info = field and Data.FieldInfo[field]
            if field and (not info or info.bees <= bees) and not Safety.avoided(field) then
                return field
            end
        end
    end
    return nil
end

local function guide()
    local field = nil
    if Config.get("autofarm.autoguidingstar") == true and Config.get("autofarm.enabled") == true then
        field = Stars.guidingField(Hive.beeCount())
    end
    if field then
        FarmState.setOverride("guidingstar", field, GUIDING_PRIORITY, "Guiding Star")
    else
        FarmState.clearOverride("guidingstar")
    end
end

local function dropGumdrops()
    local now = os.clock()
    local job = Runner.current()
    if now - lastDrop < GUMDROP_INTERVAL or now - gummySeen < GUMMY_COOLDOWN then
        return
    end
    if not (job and job.Name == "Autofarm") or not Fields.at(Player.position()) then
        return
    end
    if not Boosts.hasPassive("Gummy Star") then
        Logger.warnEvery(1800, "Auto Gummy Star: no worn amulet has the Gummy Star ability, so no Gumdrops are used")
    elseif GameModules.itemCount("Gumdrops") <= 0 then
        Logger.warnEvery(1800, "Auto Gummy Star: you have no Gumdrops")
    else
        lastDrop = now
        Remotes.useItem("Gumdrops")
    end
end

local function step()
    local up = nil
    table.clear(FarmState.starKinds)
    for _, star in ipairs(STARS) do
        if Config.get(star.flag) == true and Boosts.starActive(star.name) then
            up = up or star.name
            if star.kind then
                FarmState.starKinds[star.kind] = true
            end
        end
    end
    -- a trip to the hive that is already under way is finished first
    FarmState.setNoConvert("stars", up ~= nil and not Convert.isConverting())
    if up ~= shown then
        shown = up
        if up then
            Logger.info(up .. " is up: staying in the field")
        end
    end
    if Config.get("autofarm.autogummystar") == true then
        if Boosts.starActive("Gummy Star") then
            gummySeen = os.clock()
        else
            dropGumdrops()
        end
    end
    guide()
end

local FLAGS = { "autofarm.autoguidingstar", "autofarm.autopopstar", "autofarm.autoscorchingstar", "autofarm.autogummystar" }

function Stars.init()
    local on = 0
    for _, flag in ipairs(FLAGS) do
        Binder.toggle(flag, function()
            on += 1
            if on == 1 then
                TaskManager:Loop("autofarm.stars", 1, step)
            end
        end, function()
            on -= 1
            if on == 0 then
                TaskManager:Cancel("autofarm.stars")
                table.clear(FarmState.starKinds)
                FarmState.setNoConvert("stars", false)
                FarmState.clearOverride("guidingstar")
                shown = nil
            end
        end)
    end
end

return Stars
