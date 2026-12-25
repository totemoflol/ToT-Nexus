--[[
    Features/BTools.lua
    Building tools in the hotbar (Player tab): Delete, Copy, Move, Undo. They change only what this player sees and touches: the server
    and everybody else keep the part as it was. Switching off puts everything back.

        BTools.setEnabled(on)
        BTools.delete(part)    BTools.copy(part)    BTools.move(part, position)    BTools.undo()

    Move takes two clicks: the part, then where it goes. Characters and the terrain are left alone.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local KEEP_EVERY = 1 -- s between looks whether the tools are still there (a new character has an empty backpack)
local NAMES = { "Delete", "Copy", "Move", "Undo" }

local BTools = {}
local tools = nil -- name -> Tool
local undos = {} -- functions, newest last
local moving, mark = nil, nil

local function drop()
    moving = nil
    if mark then
        mark:Destroy()
        mark = nil
    end
end

local function allowed(part)
    if typeof(part) ~= "Instance" or not part:IsA("BasePart") or part:IsA("Terrain") then
        return false
    end
    local model = part:FindFirstAncestorWhichIsA("Model")
    while model do
        if model:FindFirstChildOfClass("Humanoid") then
            return false
        end
        model = model:FindFirstAncestorWhichIsA("Model")
    end
    return true
end

function BTools.delete(part)
    if not allowed(part) then
        return
    end
    local parent = part.Parent
    part.Parent = nil
    table.insert(undos, function()
        part.Parent = parent
    end)
end

function BTools.copy(part)
    if not allowed(part) or not part.Archivable then
        return
    end
    local copy = part:Clone()
    copy.Anchored = true
    copy.CFrame = part.CFrame + Vector3.new(0, part.Size.Y, 0)
    copy.Parent = Workspace
    table.insert(undos, function()
        copy:Destroy()
    end)
    return copy
end

function BTools.move(part, position)
    if not allowed(part) then
        return
    end
    local before = part.CFrame
    part.CFrame = before - before.Position + position
    table.insert(undos, function()
        part.CFrame = before
    end)
end

function BTools.undo()
    drop()
    local back = table.remove(undos)
    if back then
        pcall(back) -- the game may have destroyed the part or its parent meanwhile
    end
end

local USE = {
    Delete = function(mouse)
        BTools.delete(mouse.Target)
    end,
    Copy = function(mouse)
        BTools.copy(mouse.Target)
    end,
    Undo = function()
        BTools.undo()
    end,
    Move = function(mouse)
        if moving then
            local part = moving
            mouse.TargetFilter = part -- the spot behind it, not on it
            local spot = mouse.Hit.Position + Vector3.new(0, part.Size.Y / 2, 0)
            mouse.TargetFilter = nil
            drop()
            BTools.move(part, spot)
        elseif allowed(mouse.Target) then
            moving = mouse.Target
            mark = Instance.new("SelectionBox")
            mark.Adornee = moving
            mark.LineThickness = 0.05
            mark.Parent = moving
        end
    end,
}

local function give()
    local player = Players.LocalPlayer
    local backpack = player:FindFirstChildOfClass("Backpack")
    if not backpack then
        return
    end
    for _, name in ipairs(NAMES) do
        local tool = tools[name]
        if not tool or not tool.Parent or tool.Parent ~= backpack and tool.Parent ~= player.Character then
            if tool then
                tool:Destroy()
            end
            tool = Instance.new("Tool")
            tool.Name = name
            tool.ToolTip = "BTools"
            tool.RequiresHandle = false
            tool.CanBeDropped = false
            tool.Activated:Connect(function()
                USE[name](player:GetMouse())
            end)
            tool.Unequipped:Connect(drop)
            tool.Parent = backpack
            tools[name] = tool
        end
    end
end

function BTools.setEnabled(on)
    if on and not tools then
        local mine = {}
        tools = mine
        task.spawn(function()
            while tools == mine do
                give()
                task.wait(KEEP_EVERY)
            end
        end)
    elseif not on and tools then
        for _, tool in pairs(tools) do
            tool:Destroy()
        end
        tools = nil
        while #undos > 0 do
            BTools.undo()
        end
        drop()
    end
end

return BTools
