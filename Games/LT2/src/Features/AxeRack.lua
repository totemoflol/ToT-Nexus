--[[
    Features/AxeRack.lua
    Borrows better axes from the player's land for a while: picked up as the game's own prompt does it, put back where they lay.

        AxeRack.wanted(names) -> { { id, title, model, names }, ... }      own axes on the land that cut some of these kinds clearly faster than what is carried
        AxeRack.take(body, list, going)     the real character (Features/Phantom) fetches them
        AxeRack.giveBack(body)              and puts back what it took

    Read and tried live 2026-12-26: ClientInteracted(model, "Pick up tool") gives the tool after 0.25 s, right into the hand; ClientInteracted(tool, "Drop tool", cframe)
    makes a model of it again, called "Model" from then on, that tumbles a few studs. So it is laid back into its place afterwards. The game does not allow dropping while it saves.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Things = require("Game/Things")
local Trees = require("Game/Trees")
local WoodCarry = require("Features/WoodCarry")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GAIN = 1.3 -- times as fast, else it is not worth the trip
local FULL = 7 -- tools carried
local OVER = 6 -- studs over it
local ARRIVE, ANSWER = 0.35, 2 -- s
local LAID, TRIES = 0.25, 3 -- s it is held at its place; times

local AxeRack = {}
local taken = {} -- { id, title, tool, frame, main }

local function idOf(model)
    local name = model:FindFirstChild("ToolName")
    return name and name:IsA("StringValue") and name.Value or nil
end

local function character()
    return Players.LocalPlayer.Character
end

local function carriedTool(id, but)
    for _, place in ipairs({ character() or false, Players.LocalPlayer:FindFirstChildOfClass("Backpack") or false }) do
        for _, tool in ipairs(place and place:GetChildren() or {}) do
            if tool:IsA("Tool") and idOf(tool) == id and not (but and but[tool]) then
                return tool
            end
        end
    end
    return nil
end

function AxeRack.wanted(names)
    local folder, carried, lying, list = Items.folder(), Trees.carried(), {}, {}
    local vehicles = Things.vehicles()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        local id = idOf(model)
        if id and not lying[id] and not carriedTool(id) and Items.mine(model) and Items.loose(model) and not Things.vehicleOf(model, vehicles) then
            local axe = Trees.axeOf(id)
            if axe then
                axe.model = model
                lying[id] = axe
            end
        end
    end
    while #carried < FULL do -- the one that helps the most first; the next has to be better than that one as well
        local best, most, helps = nil, 0, nil
        for _, axe in pairs(lying) do
            local sum, better = 0, {}
            for _, name in ipairs(names) do
                local now, new = Trees.power(carried, name), Trees.power({ axe }, name)
                if new > now * GAIN then
                    sum += new / math.max(now, 0.01)
                    table.insert(better, name)
                end
            end
            if sum > most then
                best, most, helps = axe, sum, better
            end
        end
        if not best then
            break
        end
        lying[best.id] = nil
        table.insert(carried, best)
        table.insert(list, { id = best.id, title = best.title, model = best.model, names = helps })
    end
    return list
end

local function near(body, going, position)
    WoodCarry.new(body, going).Travel(CFrame.new(position + Vector3.new(0, OVER, 0)))
    task.wait(ARRIVE)
end

local function waitFor(find)
    local over, found = os.clock() + ANSWER, nil
    repeat
        task.wait()
        found = find()
    until found or os.clock() > over
    return found
end

function AxeRack.take(body, list, going)
    for _, one in ipairs(list) do
        local main = Items.part(one.model)
        if not going() then
            return
        elseif one.model.Parent and main then
            local entry = { id = one.id, title = one.title, frame = one.model:GetPivot(), main = main.CFrame }
            near(body, going, entry.frame.Position)
            ReplicatedStorage.Interaction.ClientInteracted:FireServer(one.model, "Pick up tool")
            entry.tool = waitFor(function()
                return carriedTool(one.id)
            end)
            if entry.tool then
                table.insert(taken, entry)
                task.wait(0.1)
                character():FindFirstChildOfClass("Humanoid"):UnequipTools()
            else
                Logger.warn("Autofarm: could not pick up the " .. one.title)
            end
        end
    end
end

local function lay(model, frame)
    local main = Items.part(model)
    for _ = 1, TRIES do
        ReplicatedStorage.Interaction.ClientIsDragging:FireServer(model)
        local over = os.clock() + 0.5
        repeat
            task.wait()
        until not main.Parent or Items.held(model) or os.clock() > over
        if main.Parent and Items.held(model) then
            over = os.clock() + LAID
            repeat
                model:PivotTo(frame)
                main.AssemblyLinearVelocity, main.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
                task.wait()
            until os.clock() > over
            return true
        end
    end
    return false
end

function AxeRack.giveBack(body)
    for index = #taken, 1, -1 do
        local entry = table.remove(taken, index)
        if entry.tool.Parent and body.Alive() then
            near(body, body.Alive, entry.frame.Position)
            local folder, known = Items.folder(), {}
            for _, model in ipairs(folder:GetChildren()) do
                known[model] = true
            end
            character():FindFirstChildOfClass("Humanoid"):UnequipTools()
            ReplicatedStorage.Interaction.ClientInteracted:FireServer(entry.tool, "Drop tool", entry.main)
            local model = waitFor(function()
                for _, other in ipairs(folder:GetChildren()) do
                    if not known[other] and idOf(other) == entry.id and Items.mine(other) and Items.part(other) then
                        return other
                    end
                end
                return nil
            end)
            if not model then
                Logger.warn("Autofarm: the " .. entry.title .. " could not be put back, you carry it")
            else
                lay(model, entry.frame)
            end
        end
    end
end

return AxeRack
