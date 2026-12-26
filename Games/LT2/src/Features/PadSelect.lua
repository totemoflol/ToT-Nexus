--[[
    Features/PadSelect.lua
    Choosing the player's vehicle spawn pads in the world, with a mouse or a finger (Vehicle tab): press a pad, or the vehicle that came from it.

        PadSelect.build(window)        once
        PadSelect.setEnabled(on)       switch vehicle.select
        PadSelect.list() -> pads       PadSelect.count()      PadSelect.clear()
        PadSelect.empty() -> how many  chooses every pad whose vehicle carries nothing and has nobody in it
        PadSelect.onChanged(fn)        PadSelect.unload()

    The game starts dragging on every click; it leaves out what Mouse.TargetFilter names.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")
local Things = require("Game/Things")
local Vehicles = require("Game/Vehicles")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BLUE = Color3.fromRGB(70, 160, 255)
local SLOP, TAP = 8, 1.5 -- px and s of a press
local FAR = 900 -- studs
local CHECK = 0.5 -- s

local PadSelect = {}
local chosen, count, order, listeners, links = {}, 0, 0, {}, {}
local enabled, window, folder, press = false, nil, nil, nil

local function changed()
    for _, fn in ipairs(listeners) do
        task.spawn(fn)
    end
end

function PadSelect.onChanged(fn)
    table.insert(listeners, fn)
end

function PadSelect.count()
    return count
end

function PadSelect.list() -- in the order they were pressed
    local list = {}
    for pad in pairs(chosen) do
        if pad.Parent then
            table.insert(list, pad)
        end
    end
    table.sort(list, function(a, b)
        return chosen[a].number < chosen[b].number
    end)
    return list
end

local function set(pad, on)
    if on and not chosen[pad] then
        if not folder or not folder.Parent then
            folder = Instance.new("Folder")
            folder.Name = "ToTPads"
            folder.Parent = Workspace
        end
        local box = Instance.new("SelectionBox")
        box.Color3, box.SurfaceColor3 = BLUE, BLUE
        box.LineThickness = 0.1
        box.SurfaceTransparency = 0.6
        box.Adornee = pad:FindFirstChild("Main") or pad
        box.Parent = folder
        order += 1
        chosen[pad] = { box = box, number = order }
        count += 1
    elseif not on and chosen[pad] then
        chosen[pad].box:Destroy()
        chosen[pad] = nil
        count -= 1
    end
end

function PadSelect.clear()
    for pad in pairs(table.clone(chosen)) do
        set(pad, false)
    end
    changed()
end

function PadSelect.empty()
    local found = 0
    for index, pad in ipairs(Vehicles.pads()) do
        if index % 3 == 0 then
            task.wait() -- 12 ms a pad with 1,000 things on the land
        end
        local vehicle = Vehicles.ofPad(pad)
        if not vehicle or not Vehicles.occupied(vehicle) and Vehicles.loaded(vehicle) == 0 then
            set(pad, true)
            found += 1
        end
    end
    changed()
    return found
end

local function pressed(position)
    local from = Workspace.CurrentCamera:ScreenPointToRay(position.X, position.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { Players.LocalPlayer.Character }
    local hit = Workspace:Raycast(from.Origin, from.Direction * FAR, params)
    local model = hit and Things.fromPart(hit.Instance)
    if not model then
        return
    end
    local pad = Vehicles.isPad(model) and model or Vehicles.isVehicle(model) and Vehicles.padOf(model) or nil
    if not pad then
        window:Notify("Vehicle", Vehicles.isVehicle(model) and Items.mine(model) and "That one has no spawn pad" or "Press one of your spawn pads, or the vehicle on it", 3)
        return
    elseif not Items.mine(pad) then
        window:Notify("Vehicle", "That is not yours", 3)
        return
    end
    set(pad, chosen[pad] == nil)
    changed()
end

function PadSelect.setEnabled(on)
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
        if mouse.TargetFilter == Items.folder() then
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
                    pressed(at)
                end
            end
        end),
        RunService.RenderStepped:Connect(function()
            local items = Items.folder()
            if items and mouse.TargetFilter ~= items then
                mouse.TargetFilter = items
            end
            if os.clock() - looked > CHECK then
                looked = os.clock()
                local gone = false
                for pad in pairs(table.clone(chosen)) do
                    if not pad.Parent then
                        set(pad, false)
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

function PadSelect.build(target)
    window = target
end

function PadSelect.unload()
    PadSelect.setEnabled(false)
    listeners = {}
    PadSelect.clear()
    if folder then
        folder:Destroy()
        folder = nil
    end
end

return PadSelect
