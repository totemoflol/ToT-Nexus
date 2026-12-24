--[[
    Features/Misc/Honeystorm.lua
    Settings > Less Lag, both undone when switched off:

      antilag.removehoney  Remove Honey Tokens: plain honey tokens are never drawn
      antilag.honeystorm   Anti Honeystorm: no fog, and no honey tokens while a Honeystorm runs

    Read from the game (2026-12-23): the server only tells the client about a token; the client's
    CollectiblesAnimator.Spawn(data) then builds a part with two pictures, an endless turning tween,
    sparkles and a sound for each, and looks at all of them 30 times a second. A Honeystorm drops
    honey tokens on the whole map at once. So Spawn is not run for them: nothing is built, and the
    later Collect / Destroy of a token the client does not know do nothing in the game's own code.
    The server decides what is picked up, by where the player stands, so honey tokens that are
    walked over still count (seen live: tokens that were not drawn were collected). Autofarm does
    not go for tokens that are not there.

    The storm itself is made by the server, which says nothing about it. It is told by its tokens:
    many honey tokens within a few seconds in several parts of the map (a sprout, a planter or a
    dead mob drops them in one place).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Overrides = require("Core/Overrides")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local GameModules = require("Game/GameModules")
local Tokens = require("Game/Tokens")

local Honeystorm = {}

local WINDOW = 5 -- seconds of honey tokens looked at
local MANY = 10 -- this many of them within WINDOW...
local ZONES = 3 -- ...in this many parts of the map: a storm
local ZONE_SIZE = 150 -- studs
local GOES_ON = 4 -- this many within WINDOW and it still runs
local OVER = 15 -- seconds without that: it is over
local CHUNK = 100 -- tokens taken away per frame

local HONEY_ID = string.match(Tokens.HONEY_DECAL, "%d+")

local animator, original = nil, nil -- the game's module and its Spawn
local recent = {} -- { at, zone } of the last honey tokens
local storm = false
local lastBusy = -math.huge
local kept = 0 -- honey tokens not drawn in this storm

local function isHoney(icon)
    return type(icon) == "string" and string.match(icon, "%d+") == HONEY_ID
end

-- Keeps count of the honey tokens and tells whether a storm runs. Called from the game's own
-- thread: no logging and no drawing in here.
local function note(position)
    local now = os.clock()
    while recent[1] and now - recent[1].at > WINDOW do
        table.remove(recent, 1)
    end
    if typeof(position) ~= "Vector3" then
        return
    end
    table.insert(recent, { at = now, zone = position.X // ZONE_SIZE .. "," .. position.Z // ZONE_SIZE })
    if storm then
        lastBusy = #recent >= GOES_ON and now or lastBusy
    elseif #recent >= MANY then
        local zones, count = {}, 0
        for _, entry in ipairs(recent) do
            if not zones[entry.zone] then
                zones[entry.zone] = true
                count += 1
            end
        end
        if count >= ZONES then
            storm, lastBusy = true, now
        end
    end
end

-- true when this token is not to be drawn
local function skip(data)
    if data.TreasureID then
        return false
    end
    if Config.get("antilag.honeystorm") then
        note(data.Pos)
    end
    return Config.get("antilag.removehoney") == true or storm
end

local function spawn(data, ...)
    if type(data) == "table" and isHoney(data.Icon) then
        local ok, skipped = pcall(skip, data)
        if ok and skipped then
            kept += 1
            return nil
        end
    end
    return original(data, ...)
end

-- The game's list of tokens on the map (an upvalue of CollectiblesAnimator.Update): ID -> { Body, Dur, ... }.
local function known()
    local getupvalue = debug and debug.getupvalue
    if type(getupvalue) ~= "function" or type(animator.Update) ~= "function" then
        return nil
    end
    local ok, list = pcall(getupvalue, animator.Update, 1)
    return ok and type(list) == "table" and list or nil
end

local function honeyPart(part)
    local decal = part and part:FindFirstChild("FrontDecal")
    return decal ~= nil and isHoney(decal.Texture)
end

-- Takes away the honey tokens that were drawn before.
local function sweep()
    local list = known()
    local done = 0
    local function step()
        done += 1
        if done % CHUNK == 0 then
            task.wait()
        end
    end
    if list then
        local ids = {}
        for id, entry in pairs(list) do
            -- one without a lifetime is a treasure, not a drop
            if type(entry) == "table" and entry.Dur and entry.Body and honeyPart(entry.Body) then
                table.insert(ids, id)
            end
        end
        for _, id in ipairs(ids) do
            Env.gameCall(animator.Destroy, id)
            step()
        end
        return
    end
    -- without a look at the list they stay, drawn invisible: the game's code still uses the parts
    local folder = workspace:FindFirstChild("Collectibles")
    for _, part in ipairs(folder and folder:GetChildren() or {}) do
        if honeyPart(part) then
            for _, instance in ipairs({ part, table.unpack(part:GetChildren()) }) do
                pcall(function()
                    if instance:IsA("ParticleEmitter") then
                        instance.Enabled = false
                    elseif instance:IsA("BasePart") or instance:IsA("Decal") then
                        instance.LocalTransparencyModifier = 1
                    end
                end)
            end
            step()
        end
    end
end

local function release()
    if animator and animator.Spawn == spawn then
        animator.Spawn = original
        animator = nil
    end
end

local warned = false

-- Puts our Spawn in the game's module while a switch needs it.
local function update()
    if not (Config.get("antilag.honeystorm") or Config.get("antilag.removehoney")) then
        release()
        return
    end
    if animator then
        return
    end
    local module = GameModules.get("CollectiblesAnimator")
    if module and type(module.Spawn) == "function" and not table.isfrozen(module) then
        animator, original = module, module.Spawn
        module.Spawn = spawn
    elseif not warned then
        warned = true
        Logger.warn("Less Lag: honey tokens cannot be taken away here (the game's token code was not found)")
    end
end

function Honeystorm.running()
    return storm
end

local function noFog()
    local lighting = Services.Lighting
    Overrides.set("honeystorm", lighting, "FogEnd", math.huge)
    Overrides.set("honeystorm", lighting, "FogStart", math.huge)
    local function clear(child)
        if child:IsA("Atmosphere") then
            Overrides.set("honeystorm", child, "Density", 0)
            Overrides.set("honeystorm", child, "Haze", 0)
        end
    end
    for _, child in ipairs(lighting:GetChildren()) do
        clear(child)
    end
    TaskManager:Add("antilag.fog", lighting.ChildAdded:Connect(clear))
end

function Honeystorm.init()
    Binder.toggle("antilag.removehoney", function()
        update()
        if animator then
            task.spawn(sweep)
        end
    end, update, { automation = false })

    Binder.toggle("antilag.honeystorm", function()
        update()
        noFog()
        local told = false
        TaskManager:Loop("antilag.honeystorm", 0.5, function()
            if storm and not told then
                told, kept = true, 0
                Logger.info(("Honeystorm: honey tokens and fog are off until it is over (%d tokens in %d s, fog from %s studs)"):format(
                    #recent, WINDOW, tostring(Overrides.original(Services.Lighting, "FogEnd"))))
                sweep()
            elseif storm and os.clock() - lastBusy > OVER then
                storm, told = false, false
                Logger.info(("Honeystorm: over, %d honey tokens were not drawn"):format(kept))
            end
        end)
    end, function()
        TaskManager:Cancel("antilag.honeystorm")
        TaskManager:Cancel("antilag.fog")
        Overrides.release("honeystorm")
        storm = false
        table.clear(recent)
        update()
    end, { automation = false })

    TaskManager:Add("antilag.honeytokens", release) -- unload gives the game its own Spawn back
end

return Honeystorm
