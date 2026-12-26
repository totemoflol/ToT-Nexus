--[[
    Features/TreeSelect.lua
    Choosing the player's cut trees and planks in the world, with a mouse or a finger (Wood tab).

        TreeSelect.build(window)        once
        TreeSelect.setEnabled(on)       switch wood.select; the way is the setting wood.mode: "Single" (one, again: not any more) or "Group" (all of that kind: trees, or planks
                                        that do not lie in a truck)
        TreeSelect.list() -> models     TreeSelect.count()      TreeSelect.clear()      TreeSelect.remove(model)     TreeSelect.add(models)
        TreeSelect.words() -> "2 trees, 5 planks selected"        TreeSelect.loosePlanks() -> planks that lie in no truck
        TreeSelect.onChanged(fn)        TreeSelect.unload()

    Only the player's own wood in workspace.LogModels and planks in PlayerModels. The game starts dragging on every click; it leaves out what Mouse.TargetFilter
    names, which is one thing only: all of workspace here.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Trees = require("Game/Trees")
local Config = require("Configuration/ConfigManager")
local Items = require("Game/Items")
local Things = require("Game/Things")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BLUE = Color3.fromRGB(70, 160, 255)
local SLOP, TAP = 8, 1.5 -- px and s of a press
local FAR = 900 -- studs
local FINGER, MOUSE = 34, 12 -- px beside a piece of wood that still mean it
local CHECK = 0.5 -- s

local TreeSelect = {}
local chosen, count, listeners, links = {}, 0, {}, {}
local enabled, window, folder, press = false, nil, nil, nil

local function changed()
    for _, fn in ipairs(listeners) do
        task.spawn(fn)
    end
end

function TreeSelect.onChanged(fn)
    table.insert(listeners, fn)
end

function TreeSelect.count()
    return count
end

function TreeSelect.words()
    local planks = 0
    for model in pairs(chosen) do
        planks += model.Name == "Plank" and 1 or 0
    end
    local parts = {}
    for _, entry in ipairs({ { count - planks, "tree" }, { planks, "plank" } }) do
        if entry[1] > 0 then
            table.insert(parts, entry[1] .. " " .. entry[2] .. (entry[1] == 1 and "" or "s"))
        end
    end
    return #parts > 0 and table.concat(parts, ", ") .. " selected" or "Nothing selected"
end

function TreeSelect.loosePlanks()
    local list, vehicles = {}, Things.vehicles()
    for _, plank in ipairs(Trees.planks()) do
        if not Things.vehicleOf(plank, vehicles) then
            table.insert(list, plank)
        end
    end
    return list
end

function TreeSelect.list()
    local list = {}
    for model in pairs(chosen) do
        if model.Parent then
            table.insert(list, model)
        end
    end
    return list
end

local function set(model, on)
    if on and not chosen[model] then
        if not folder or not folder.Parent then
            folder = Instance.new("Folder")
            folder.Name = "ToTTrees"
            folder.Parent = Workspace
        end
        local boxes = Instance.new("Folder")
        for _, part in ipairs(Trees.sections(model)) do -- one box round it all would hide what lies beside it
            local box = Instance.new("SelectionBox")
            box.Color3, box.SurfaceColor3 = BLUE, BLUE
            box.LineThickness = 0.04
            box.SurfaceTransparency = 0.7
            box.Adornee = part
            box.Parent = boxes
        end
        boxes.Parent = folder
        chosen[model] = boxes
        count += 1
    elseif not on and chosen[model] then
        chosen[model]:Destroy()
        chosen[model] = nil
        count -= 1
    end
end

function TreeSelect.remove(model)
    set(model, false)
    changed()
end

function TreeSelect.add(models)
    for _, model in ipairs(models) do
        set(model, true)
    end
    changed()
end

function TreeSelect.clear()
    for model in pairs(table.clone(chosen)) do
        set(model, false)
    end
    changed()
end

local function under(position, touch)
    local camera, logs, items = Workspace.CurrentCamera, Trees.logs(), Items.folder()
    local from = camera:ScreenPointToRay(position.X, position.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local skip = {}
    for _, object in ipairs({ Players.LocalPlayer.Character or false, Workspace:FindFirstChild("ToTPhantom") or false }) do
        if object then
            table.insert(skip, object)
        end
    end
    params.FilterDescendantsInstances = skip
    local hit = Workspace:Raycast(from.Origin, from.Direction * FAR, params)
    local model = hit and logs and hit.Instance:IsDescendantOf(logs) and hit.Instance:FindFirstAncestorOfClass("Model")
    if model then
        return model
    end
    local item = hit and items and hit.Instance:IsDescendantOf(items) and Things.fromPart(hit.Instance)
    if item and item.Name == "Plank" then
        return item
    end
    local best, least = nil, touch and FINGER or MOUSE -- thin branches are hard to hit
    local near = Trees.mine()
    for _, plank in ipairs(not item and Trees.planks() or {}) do -- not when something else was hit squarely
        table.insert(near, plank)
    end
    for _, log in ipairs(near) do
        for _, part in ipairs(Trees.sections(log)) do
            local at, seen = camera:WorldToScreenPoint(part.Position)
            local away = (Vector2.new(at.X, at.Y) - position).Magnitude
            if seen and at.Z > 0 and away < least then
                best, least = log, away
            end
        end
    end
    return best
end

local function pressed(position, touch)
    local model = under(position, touch)
    if not model then
        return
    elseif not Trees.isMine(model) and not Trees.isPlank(model) then
        window:Notify("Wood", Items.mine(model) and "That one is fixed to something" or "That is not yours", 3)
        return
    end
    if Config.get("wood.mode") == "Group" then
        for _, log in ipairs(Trees.isPlank(model) and TreeSelect.loosePlanks() or Trees.mine()) do
            if log.TreeClass.Value == model.TreeClass.Value then
                set(log, true)
            end
        end
        set(model, true)
    else
        set(model, chosen[model] == nil)
    end
    changed()
end

function TreeSelect.setEnabled(on)
    if on == enabled or not window then
        return
    end
    enabled = on
    for _, link in ipairs(links) do
        link:Disconnect()
    end
    links, press = {}, nil
    local mouse = Players.LocalPlayer:GetMouse()
    if not on then
        if mouse.TargetFilter == Workspace then
            mouse.TargetFilter = nil
        end
        return
    end
    local looked = 0
    links = {
        UserInputService.InputBegan:Connect(function(input, taken)
            local touch = input.UserInputType == Enum.UserInputType.Touch
            if not taken and not press and not window.Visible and (touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
                press = { input = input, touch = touch, at = Vector2.new(input.Position.X, input.Position.Y), since = os.clock() }
            end
        end),
        UserInputService.InputEnded:Connect(function(input)
            if press and (input == press.input or not press.touch and input.UserInputType == Enum.UserInputType.MouseButton1) then
                local mine, at = press, Vector2.new(input.Position.X, input.Position.Y)
                press = nil
                if (at - mine.at).Magnitude <= SLOP and os.clock() - mine.since < TAP then
                    pressed(at, mine.touch)
                end
            end
        end),
        RunService.RenderStepped:Connect(function()
            if mouse.TargetFilter ~= Workspace then
                mouse.TargetFilter = Workspace
            end
            if os.clock() - looked > CHECK then
                looked = os.clock()
                local gone = false
                for model in pairs(table.clone(chosen)) do
                    if not model.Parent then
                        set(model, false)
                        gone = true
                    end
                end
                if gone then
                    changed()
                end
            end
        end),
    }
end

function TreeSelect.build(target)
    window = target
end

function TreeSelect.unload()
    TreeSelect.setEnabled(false)
    listeners = {}
    TreeSelect.clear()
    if folder then
        folder:Destroy()
        folder = nil
    end
end

return TreeSelect
