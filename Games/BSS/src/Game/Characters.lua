--[[
    Game/Characters.lua
    Other players' characters, out of this client's world: not drawn, not animated, nothing to run
    into. Only here; the server and the other players see everything as before.

        Characters.hide(owner) / Characters.show(owner)

    The player followed with Follow Player stays: the hub goes by where they stand.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Player = require("Game/Player")

local Characters = {}

local LOOK_EVERY = 1.5 -- s: somebody joined or came back to life

local hiddenFor = {} -- owner -> true
local away = {} -- player -> the character that was taken out

local function put(character, parent)
    return (pcall(function()
        character.Parent = parent
    end))
end

local function followed(player)
    return Config.get("follow.enabled") == true and Config.get("follow.player") == player.Name
end

local function look()
    for player, character in pairs(away) do
        if player.Parent == nil or player.Character ~= character then
            away[player] = nil -- left, or has a new one: the game cleans the old one up
        elseif followed(player) then
            away[player] = nil
            put(character, workspace)
        end
    end
    local me = Player.get()
    for _, player in ipairs(Services.Players:GetPlayers()) do
        local character = player ~= me and player.Character or nil
        if character and character.Parent == workspace and not followed(player) and put(character, nil) then
            away[player] = character
        end
    end
end

function Characters.hide(owner)
    local first = next(hiddenFor) == nil
    hiddenFor[owner] = true
    if first then
        TaskManager:Loop("characters", LOOK_EVERY, look)
    end
end

function Characters.show(owner)
    if not hiddenFor[owner] then
        return
    end
    hiddenFor[owner] = nil
    if next(hiddenFor) ~= nil then
        return
    end
    TaskManager:Cancel("characters")
    for player, character in pairs(away) do
        if player.Parent and player.Character == character then
            put(character, workspace)
        end
    end
    table.clear(away)
end

return Characters
