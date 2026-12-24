--[[
    Game/BeeModels.lua
    The bees flying about, off this screen and out of this device's work. The server flies them: they
    collect, convert and fight the same whether the client draws them or not.

        BeeModels.hideOthers(owner) / showOthers(owner)
        BeeModels.hideMine(owner)   / showMine(owner)

    Measured with five accounts and 200 bees together: the game's client works out every bee's way,
    wings and place each frame, 305 ms of scripts a second with all of them, 169 with the own 28,
    130 with none.

    Others: the game's own setting "Hide Other Bees". The server then stops sending them (113
    messages a second before, none after) and sends them all again when it is off.
    Your own: taken out of the two lists the game goes through each frame (LocalFlyingEntity and
    LocalAnimation/LocalBees) and put back later. Two effects the hub farms start at a bee, so the
    game has to know where that bee is: Triangulate (Vector bees) and Precise targets (Precise bees).
    Those stay in the first list while they are farmed; they are not drawn either.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Paused = require("Configuration/Paused")
local Env = require("Core/Env")
local TaskManager = require("Core/TaskManager")
local GameModules = require("Game/GameModules")
local GameSettings = require("Game/GameSettings")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local BeeModels = {}

local LOOK_EVERY = 3 -- s: new bees (hatched, a player who joined)

local othersFor, mineFor = {}, {} -- who wants them hidden: owner -> true
local away = {} -- FlyingEntity.ID -> the game's record of an own bee that is not drawn

local function myId()
    return Player.get().UserId
end

-- Other players' ------------------------------------------------------------------

local function removeOthers()
    local bees = GameModules.get("LocalAnimation/LocalBees")
    if not bees or type(bees.GetOwnerBeeArrays) ~= "function" then
        return
    end
    local ok, lists = Env.gameCall(bees.GetOwnerBeeArrays)
    if not ok or type(lists) ~= "table" then
        return
    end
    for id, list in pairs(table.clone(lists)) do
        if id ~= myId() then
            for _, bee in ipairs(table.clone(list)) do
                local entity = bee.FlyingEntity
                if entity and entity.Alive then
                    Env.gameCall(entity.Destroy, entity) -- what the game's own menu does; its next frame clears the rest
                end
            end
        end
    end
end

function BeeModels.hideOthers(owner)
    local first = next(othersFor) == nil
    othersFor[owner] = true
    if first then
        GameSettings.hold("beemodels", "HideOtherBees", true)
        TaskManager:Loop("beemodels.others", LOOK_EVERY, removeOthers)
    end
end

function BeeModels.showOthers(owner)
    if othersFor[owner] then
        othersFor[owner] = nil
        if next(othersFor) == nil then
            TaskManager:Cancel("beemodels.others")
            GameSettings.release("beemodels", "HideOtherBees")
        end
    end
end

-- Your own -------------------------------------------------------------------------

-- The game's lists: entities by id, and the bees drawn now by id (a new table every frame).
local function lists()
    local bees = GameModules.get("LocalAnimation/LocalBees")
    local entities = GameModules.get("LocalFlyingEntity")
    local getupvalue = debug and debug.getupvalue
    if not bees or not entities or type(getupvalue) ~= "function" or type(bees.GetByFEID) ~= "function" or type(entities.GetEntities) ~= "function" then
        return nil
    end
    local okFlying, flying = Env.gameCall(entities.GetEntities)
    local okDrawn, drawn = pcall(getupvalue, bees.GetByFEID, 1)
    local okOwners, owners = Env.gameCall(bees.GetOwnerBeeArrays)
    if okFlying and okDrawn and okOwners and type(flying) == "table" and type(drawn) == "table" and type(owners) == "table" then
        return flying, drawn, owners
    end
    return nil
end

-- Bees whose place is needed: bee type -> true
local function needed()
    return {
        Vector = Config.get("autofarm.farmtriangulate") == true,
        Precise = not Paused.Precise and (Config.get("autofarm.farmprecise") == true or Config.get("convert.standInPrecise") == true),
    }
end

local function place(bee, parent)
    pcall(function()
        bee.Body.Parent = parent
    end)
end

local function giveBack()
    if next(away) == nil then
        return
    end
    local flying, drawn = lists()
    if not flying then
        return
    end
    for id, bee in pairs(away) do
        if bee.FlyingEntity.Alive then
            flying[id], drawn[id] = bee.FlyingEntity, bee
            place(bee, workspace:FindFirstChild("Bees"))
        end
    end
    table.clear(away)
end

local function takeMine()
    local flying, drawn, owners = lists()
    if not flying then
        return
    end
    local stays = needed()
    for _, bee in ipairs(owners[myId()] or {}) do
        local entity = bee.FlyingEntity
        if entity and entity.Alive then
            if not away[entity.ID] then
                away[entity.ID] = bee
                drawn[entity.ID] = nil
                place(bee, nil)
            end
            flying[entity.ID] = bee.File and stays[bee.File.Type] and entity or nil
        end
    end
end

-- The server took a bee away that is not drawn: the game no longer knows it, so it ends here.
local function onDestroyed(id)
    local bee = away[id]
    if not bee then
        return
    end
    away[id] = nil
    local _, _, owners = lists()
    local list = owners and owners[myId()]
    local index = list and table.find(list, bee)
    if index then
        table.remove(list, index)
    end
    Env.gameCall(bee.FlyingEntity.Destroy, bee.FlyingEntity)
    pcall(function()
        bee.Body:Destroy()
    end)
end

function BeeModels.hideMine(owner)
    local first = next(mineFor) == nil
    mineFor[owner] = true
    if first then
        local gone = Remotes.find("FlyingEntityDestroy")
        if gone and gone:IsA("RemoteEvent") then
            TaskManager:Add("beemodels.destroyed", gone.OnClientEvent:Connect(onDestroyed))
        end
        TaskManager:Loop("beemodels.mine", LOOK_EVERY, takeMine)
    end
end

function BeeModels.showMine(owner)
    if mineFor[owner] then
        mineFor[owner] = nil
        if next(mineFor) == nil then
            TaskManager:Cancel("beemodels.mine")
            TaskManager:Cancel("beemodels.destroyed")
            giveBack()
        end
    end
end

return BeeModels
