--[[
    Features/Selection.lua
    Choosing the player's things in the world (Items tab), with a mouse or a finger.

        Selection.build(window)                once
        Selection.setEnabled(on)               switch items.select; the way is the setting items.mode:
            Single    press a thing: it is chosen, or not any more
            Group     press one: all of that kind that lie around. What lies in a truck stays out (or, pressed in a truck: only that truck's)
            Smart     press one in a truck: all of that kind in that truck only
            Drag      pull a frame over them, like on a desktop. A press without pulling is Single
        Selection.list() -> models             Selection.count()
        Selection.clear()    Selection.remove(models)
        Selection.onChanged(fn)
        Selection.Intercept = fn(model, position, moved) or nil     takes the presses instead (UI/ArrangeView: where to, which truck)

    The game starts dragging a thing on every left click, through windows too; it leaves out what Mouse.TargetFilter names (its UserInput module, read live
    2026-12-26), so that points to the things while this is on. A finger that pulls a frame would turn the camera: a sheet over the screen takes it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Device = require("Core/Device")
local Items = require("Game/Items")
local Things = require("Game/Things")

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BLUE = Color3.fromRGB(70, 160, 255)
local SLOP = 8 -- px a press may wander and still be a press
local TAP = 1.5 -- s for a finger that stays where it is; much slower than a tap, for phones that lag
local FAR = 900 -- studs a press reaches
local FINGER, MOUSE = 34, 12 -- px beside a thing that still mean it
local FRAME = 0.05 -- s between two looks at what is in the frame
local CHECK = 1 -- s

local Selection = {}

local chosen = {} -- model -> its box on the screen
local count = 0
local listeners = {}
local folder = nil -- the boxes
local enabled, links = false, {}
local sheet, frame = nil, nil
local pull = nil -- { input, from, at, moved, since, base }
local window = nil

local function changed()
    for _, fn in ipairs(listeners) do
        task.spawn(fn)
    end
end

function Selection.onChanged(fn)
    table.insert(listeners, fn)
end

function Selection.count()
    return count
end

function Selection.list()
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
            folder.Name = "ToTSelection"
            folder.Parent = Workspace
        end
        local box = Instance.new("SelectionBox")
        box.Color3, box.SurfaceColor3 = BLUE, BLUE
        box.LineThickness = 0.05
        box.SurfaceTransparency = 0.7
        box.Adornee = Items.part(model)
        box.Parent = folder
        chosen[model] = box
        count += 1
        return true
    elseif not on and chosen[model] then
        chosen[model]:Destroy()
        chosen[model] = nil
        count -= 1
        return true
    end
    return false
end

function Selection.remove(models)
    local any = false
    for _, model in ipairs(models) do
        any = set(model, false) or any
    end
    if any then
        changed()
    end
end

function Selection.clear()
    local all = {}
    for model in pairs(chosen) do
        table.insert(all, model)
    end
    Selection.remove(all)
end

local function say(text)
    window:Notify("Items", text, 4)
end

local function ray(position)
    local from = Workspace.CurrentCamera:ScreenPointToRay(position.X, position.Y)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local skip = {}
    for _, object in ipairs({ Players.LocalPlayer.Character or false, Workspace:FindFirstChild("ToTPhantom") or false, Workspace:FindFirstChild("ToTGhosts") or false }) do
        if object then
            table.insert(skip, object)
        end
    end
    params.FilterDescendantsInstances = skip
    return Workspace:Raycast(from.Origin, from.Direction * FAR, params)
end

-- What lies there: straight under the press, else the nearest thing a finger could have meant.
local function under(position, touch)
    local hit = ray(position)
    local model = hit and Things.fromPart(hit.Instance)
    if model and model:FindFirstChild("Owner") then -- also somebody else's: never the one beside it then
        return model, hit
    end
    local camera = Workspace.CurrentCamera
    local best, least = nil, touch and FINGER or MOUSE
    for _, other in ipairs(Things.all()) do
        local part = Items.part(other)
        local at, seen = camera:WorldToScreenPoint(part.Position)
        if seen and at.Z > 0 and not (hit and at.Z > (hit.Position - camera.CFrame.Position).Magnitude + 6) then
            local away = (Vector2.new(at.X, at.Y) - position).Magnitude
            if away < least then
                best, least = other, away
            end
        end
    end
    return best or model, hit
end

local function group(model, vehicle, vehicles)
    local kind, any = Things.kind(model), false
    for _, other in ipairs(Things.all()) do
        if Things.kind(other) == kind and Things.vehicleOf(other, vehicles) == vehicle then
            any = set(other, true) or any
        end
    end
    return any
end

local function press(position, touch)
    local model, hit = under(position, touch)
    if Selection.Intercept then
        Selection.Intercept(model, hit and hit.Position)
        return
    elseif not model or not Things.usable(model) then
        if model and Things.vehicle(model) then
            say("That is a truck. Press Load Truck to fill it with what you selected")
        elseif model and model:FindFirstChild("Owner") and not Items.mine(model) then
            say("That is not yours")
        end
        return
    end
    local mode = Config.get("items.mode")
    if mode == "Single" or mode == "Drag" then
        set(model, chosen[model] == nil)
        changed()
        return
    end
    local vehicles = Things.vehicles()
    local vehicle = Things.vehicleOf(model, vehicles)
    if mode == "Smart" and not vehicle then
        say("Smart is for loads: press something that lies in one of your trucks")
        return
    end
    group(model, vehicle, vehicles)
    changed()
end

-- What is in the frame, added to what was chosen before.
local function inside()
    local a, b = pull.from, pull.at
    local low, high = Vector2.new(math.min(a.X, b.X), math.min(a.Y, b.Y)), Vector2.new(math.max(a.X, b.X), math.max(a.Y, b.Y))
    local camera, reach = Workspace.CurrentCamera, Config.get("items.reach")
    local eye = camera.CFrame.Position
    local any = false
    for _, entry in ipairs(pull.things) do
        local model, part = entry.model, entry.part
        if part.Parent then
            local at, seen = camera:WorldToScreenPoint(part.Position)
            local on = seen and at.Z > 0 and at.X >= low.X and at.X <= high.X and at.Y >= low.Y and at.Y <= high.Y and (part.Position - eye).Magnitude <= reach
            any = set(model, on or pull.base[model] ~= nil) or any
        end
    end
    if any then
        changed()
    end
end

local function drawFrame()
    local shown = pull ~= nil and pull.framing == true
    frame.Visible = shown
    if shown then
        local inset = GuiService:GetGuiInset()
        local a, b = pull.from, pull.at
        frame.Position = UDim2.fromOffset(math.min(a.X, b.X) + inset.X, math.min(a.Y, b.Y) + inset.Y)
        frame.Size = UDim2.fromOffset(math.abs(a.X - b.X), math.abs(a.Y - b.Y))
    end
end

local function begin(input)
    if pull then
        return
    end
    local at = Vector2.new(input.Position.X, input.Position.Y)
    pull = { input = input, touch = input.UserInputType == Enum.UserInputType.Touch, from = at, at = at, since = os.clock(), looked = 0 }
end

local function move(input)
    local same = pull and (pull.touch and input == pull.input or not pull.touch and input.UserInputType == Enum.UserInputType.MouseMovement)
    if not same then
        return
    end
    pull.at = Vector2.new(input.Position.X, input.Position.Y)
    if not pull.moved and (pull.at - pull.from).Magnitude > SLOP then
        pull.moved = true
        if Config.get("items.mode") == "Drag" and not Selection.Intercept then
            pull.framing, pull.base, pull.things = true, table.clone(chosen), {}
            local vehicles = Config.get("items.skiptrucks") and Things.vehicles() or {}
            for _, model in ipairs(Things.all()) do
                if #vehicles == 0 or not Things.vehicleOf(model, vehicles) then
                    table.insert(pull.things, { model = model, part = Items.part(model) })
                end
            end
        end
    end
    if pull.framing then
        drawFrame()
        if os.clock() - pull.looked > FRAME then
            pull.looked = os.clock()
            inside()
        end
    end
end

local function finish(input)
    if not pull or input ~= pull.input and not (not pull.touch and input.UserInputType == Enum.UserInputType.MouseButton1) then
        return
    end
    local mine = pull
    if mine.framing then
        inside()
    end
    pull = nil
    drawFrame()
    if not mine.framing and not mine.moved and (not mine.touch or os.clock() - mine.since < TAP) then
        press(mine.at, mine.touch)
    end
end

-- The sheet lies there only for a finger that is to pull a frame.
local function showSheet()
    local finger = Device.mobile() or UserInputService:GetLastInputType() == Enum.UserInputType.Touch
    sheet.Visible = enabled and finger and Config.get("items.mode") == "Drag" and not Selection.Intercept and not window.Visible
end
Selection.showSheet = showSheet

local function filter(on)
    local mouse = Players.LocalPlayer:GetMouse()
    local things = Items.folder()
    if on and mouse.TargetFilter ~= things then
        mouse.TargetFilter = things
    elseif not on and mouse.TargetFilter == things then
        mouse.TargetFilter = nil
    end
end

function Selection.setEnabled(on)
    if on == enabled or not window then
        return
    end
    enabled = on
    for _, link in ipairs(links) do
        link:Disconnect()
    end
    links = {}
    if not on then
        pull = nil
        drawFrame()
        filter(false)
        showSheet()
        return
    end
    local checked = 0
    links = {
        UserInputService.InputBegan:Connect(function(input, taken)
            local kind = input.UserInputType
            if not taken and not window.Visible and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
                begin(input)
            end
        end),
        sheet.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch then
                begin(input)
            end
        end),
        UserInputService.InputChanged:Connect(move),
        UserInputService.InputEnded:Connect(finish),
        UserInputService.LastInputTypeChanged:Connect(showSheet),
        RunService.RenderStepped:Connect(function()
            filter(true)
            if os.clock() - checked > CHECK then
                checked = os.clock()
                showSheet()
                local gone = {}
                for model in pairs(chosen) do
                    if not model.Parent then
                        table.insert(gone, model)
                    end
                end
                Selection.remove(gone)
            end
        end),
    }
    showSheet()
end

function Selection.build(target)
    window = target
    sheet = Create("Frame", {
        Name = "SelectSheet",
        Active = true,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        ZIndex = 1,
        Parent = window.Hud,
    })
    frame = Create("Frame", {
        Name = "SelectFrame",
        BackgroundColor3 = BLUE,
        BackgroundTransparency = 0.78,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 2,
        Parent = window.Hud,
    }, { Create("UIStroke", { Color = BLUE, Thickness = 1 }) })
end

function Selection.unload()
    Selection.setEnabled(false)
    Selection.Intercept = nil
    listeners = {}
    Selection.clear()
    if folder then
        folder:Destroy()
        folder = nil
    end
end

return Selection
