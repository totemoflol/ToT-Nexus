--[[
    Game/Calm.lua
    What the game's client moves and redraws every frame only for the eye, made to stand still. The
    server works all of it out by itself; nothing here changes what the player earns.

        Calm.on()  / Calm.off()        -- everything goes on as before

    Each part changes one function of one game module (in the module's own table, where the game
    looks it up for every call) or stops something that is played for ever, and undoes just that. A
    part whose place the game has changed is left out. Measured with five accounts in one field,
    ms of scripts a second at 60 frames, before -> after: mark towers 20 -> 0, countdowns 11 -> 1,
    planters 5 -> 0, the Sticker Stack's lamp 4 -> 0.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Overrides = require("Core/Overrides")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local GameModules = require("Game/GameModules")
local Player = require("Game/Player")

local Calm = {}

-- Puts make(original) in the place of module[key]; returns what undoes it. Should somebody else have
-- put a function over ours by then, ours stays underneath and only passes the call on.
local function replace(module, key, make)
    local original = module and module[key]
    if type(original) ~= "function" or table.isfrozen(module) then
        return nil
    end
    local on, ours = true, make(original)
    local function entry(...)
        if on then
            return ours(...)
        end
        return original(...)
    end
    module[key] = entry
    return function()
        on = false
        if module[key] == entry then
            module[key] = original
        end
    end
end

local function weak()
    return setmetatable({}, { __mode = "k" })
end

-- Mark towers rise and then turn, the whole model moved for every step. The server has put them where
-- they belong before, so without this they simply stand there.
local function towers()
    local listener = GameModules.get("ClientScripts/Listeners/StationsListener")
    return replace(listener and listener.Actions, "AnimCreate", function()
        return function() end
    end)
end

-- The rings with a countdown over blooms: once a second.
local function countdowns()
    local drawn = weak()
    return replace(GameModules.get("Gui/RadialTimer"), "Update", function(original)
        return function(timer, ...)
            local now = os.clock()
            if now - (drawn[timer] or -1) >= 1 then
                drawn[timer] = now
                original(timer, ...)
            end
        end
    end)
end

-- Every planter on the map grows in steps of a second, each drawn as a movement: drawn every 5 s
-- and when it is ready. How far it is stays exact (Auto Planters reads it).
local function planters()
    local drawn = weak()
    return replace(GameModules.get("LocalPlanters"), "SetPlanterGrowthPercent", function(original)
        return function(planter, percent, ...)
            local now = os.clock()
            if type(percent) == "number" and percent < 1 and planter.Active and now - (drawn[planter] or -5) < 5 then
                planter.GrowthPercent = math.clamp(percent, 0, 1)
                return
            end
            drawn[planter] = now
            return original(planter, percent, ...)
        end
    end)
end

-- Blooms and puffshrooms grow for two seconds, every part of them resized for every step.
local GROWING = { "LocalPoppablePlants", "LocalBrickBlooms", "LocalPuffshrooms" }

local function growing()
    return replace(GameModules.get("NumberTween"), "new", function(original)
        return function(how, ...)
            local caller = tostring(debug.info(3, "s"))
            for _, name in ipairs(GROWING) do
                if type(how) == "table" and string.find(caller, name, 1, true) then
                    how.Dur = 0.05
                end
            end
            return original(how, ...)
        end
    end)
end

-- Tokens turn, sparkle and ring; here they only appear.
local function tokens()
    local animator = GameModules.get("CollectiblesAnimator")
    local getupvalue = debug.getupvalue
    return replace(animator, "Spawn", function(original)
        return function(data, ...)
            if type(data) == "table" then
                data.SilentSpawn, data.Sparkles, data.Rainbow = true, nil, nil
            end
            original(data, ...)
            pcall(function()
                getupvalue(animator.Update, 1)[data.ID].Tweens[1]:Cancel() -- the turning; the game cancels it again later
            end)
        end
    end)
end

-- Parts that run through all colours (the lamp of the Sticker Stack). Rainbow sprouts keep theirs.
local function rainbow()
    local animator = GameModules.get("RainbowPartAnimator")
    if not animator or type(animator.RemovePart) ~= "function" or type(animator.Update) ~= "function" then
        return nil
    end
    local kept = {}
    local function wanted(part)
        local sprouts = workspace:FindFirstChild("Sprouts")
        return sprouts ~= nil and part:IsDescendantOf(sprouts)
    end
    local undo = replace(animator, "AddPart", function(original)
        return function(part, how)
            if wanted(part) then
                original(part, how)
            else
                kept[part] = how or {}
            end
        end
    end)
    local ok, parts = pcall(debug.getupvalue, animator.Update, 1)
    for part, how in pairs(ok and type(parts) == "table" and table.clone(parts) or {}) do
        if not wanted(part) then
            kept[part] = how
            Env.gameCall(animator.RemovePart, part)
        end
    end
    return function()
        if undo then
            undo()
        end
        for part in pairs(kept) do
            if part.Parent then
                Env.gameCall(animator.AddPart, part, { SkipParticles = true })
            end
        end
    end
end

-- Bears and other figures breathe and dance for ever: they stand still. Monsters and players do not count.
local function figures()
    local stopped = {} -- track -> true
    local function still(root)
        for _, object in ipairs(root:GetDescendants()) do
            if object:IsA("Animator") then
                for _, track in ipairs(object:GetPlayingAnimationTracks()) do
                    if track.Looped then
                        track:Stop(0)
                        stopped[track] = true
                    end
                end
            end
        end
    end
    TaskManager:Loop("calm.figures", 10, function()
        for _, child in ipairs(workspace:GetChildren()) do
            local standing = child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") ~= nil
                and Services.Players:GetPlayerFromCharacter(child) == nil
            if standing or child.Name == "NPCs" or child.Name == "GummyBox" then
                still(child)
            end
        end
    end)
    return function()
        TaskManager:Cancel("calm.figures")
        for track in pairs(stopped) do
            pcall(track.Play, track)
        end
    end
end

-- Footsteps: the game goes through every character for them each frame.
local function footsteps()
    local scripts = Player.get():FindFirstChild("PlayerScripts")
    local sounds = scripts and scripts:FindFirstChild("RbxCharacterSounds")
    return sounds and Overrides.set("calm", sounds, "Disabled", true) and function() end or nil
end

-- The camera comes closer when something is in the way: looked for every frame, and with a map that is
-- not drawn it would be pushed about by walls nobody sees.
local function camera()
    local scripts = Player.get():FindFirstChild("PlayerScripts")
    local main = scripts and scripts:FindFirstChild("CameraScript")
    local popper = main and main:FindFirstChild("PopperCam")
    if not popper then
        return nil
    end
    local ok, module = Env.gameCall(require, popper)
    return ok and type(module) == "table" and replace(module, "Update", function()
        return function() end
    end) or nil
end

-- The buff bar: its tiles run down all the time, and with each step Roblox draws the game's whole
-- screen anew. The hub reads the tiles all the same.
local function buffBar()
    TaskManager:Loop("calm.buffbar", 10, function()
        local gui = Player.get():FindFirstChild("PlayerGui")
        local screen = gui and gui:FindFirstChild("ScreenGui")
        for _, child in ipairs(screen and screen:GetChildren() or {}) do
            if child.Name == "TileGrid" and child:IsA("GuiObject") and child.Visible then
                Overrides.set("calm", child, "Visible", false)
            end
        end
    end)
    return function()
        TaskManager:Cancel("calm.buffbar")
    end
end

local PARTS = {
    { "mark towers", towers },
    { "countdowns", countdowns },
    { "planters", planters },
    { "blooms", growing },
    { "tokens", tokens },
    { "rainbow parts", rainbow },
    { "figures", figures },
    { "footsteps", footsteps },
    { "the camera", camera },
    { "the buff bar", buffBar },
}

local undos = nil

function Calm.on()
    if undos then
        return
    end
    undos = {}
    local missing = {}
    for _, part in ipairs(PARTS) do
        local ok, undo = pcall(part[2])
        if ok and undo then
            table.insert(undos, undo)
        else
            table.insert(missing, part[1])
        end
    end
    if #missing > 0 then
        Logger.info("Lite Mode: the game has changed these, they go on as always: " .. table.concat(missing, ", "))
    end
end

function Calm.off()
    if not undos then
        return
    end
    for _, undo in ipairs(undos) do
        pcall(undo)
    end
    undos = nil
    Overrides.release("calm")
end

return Calm
