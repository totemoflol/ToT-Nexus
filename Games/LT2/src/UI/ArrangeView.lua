--[[
    UI/ArrangeView.lua
    Where the selected things go, as see-through ghosts (Items tab): rows on the ground, one heap that is teleported, or a truck to fill. Also where a purchase goes
    (Auto Buy tab): rows of boxes that are still in the shop.

        ArrangeView.build(window)
        ArrangeView.grid() / .teleport() / .truck() -> true, or false and why     begins it; ArrangeView.cancel()
            teleport: with the setting items.tome the things come to the player at once, no ghosts
        ArrangeView.spot(groups, done) -> true, or false and why      the same for what is bought: groups = { { key, count, size }, ... }
            done({ base = CFrame, size, slots = { [key] = { { at }, ... } } }), the lowest slots first
        ArrangeView.back()          Cancel on the panel: for a purchase the window comes back
        ArrangeView.mode            nil, "grid", "teleport", "truck" or "buy"
        ArrangeView.rows()          true while width and length can be changed
        ArrangeView.ghosts()        true while there are ghosts to move
        ArrangeView.wider(by) / .longer(by)      X and Z: 1, 2, 3 ... and from the most back to 1; settings items.wide and items.long. How high (Y) follows
        ArrangeView.higher(by)      Y: so many on each other; Z follows
        ArrangeView.turn()          an eighth of a turn
        ArrangeView.nudge(offset)   moves the ghosts by that much along the ground (UI/MoveStick.lua)
        ArrangeView.place()         "Done": puts the things where the ghosts are
        ArrangeView.info            { wide, long, high, count, free }
        ArrangeView.onChanged(fn)

    A press, with a mouse or a finger, says where; the stick moves them a little; Done does it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Device = require("Core/Device")
local Organiser = require("Features/Organiser")
local Pack = require("Game/Pack")
local Selection = require("Features/Selection")
local Things = require("Game/Things")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local MOST = 99 -- things one way
local FULL = 160 -- ghosts; more are shown as one box
local GOOD, BAD = Color3.fromRGB(90, 220, 130), Color3.fromRGB(240, 90, 90)
local TRUCK = Color3.fromRGB(90, 220, 130)
local FAR = 600 -- studs
local START = 14 -- studs before the player
local LOOK = 0.1 -- s
local UNEVEN = 0.4 -- studs
local BESIDE = 3 -- studs between the player and what comes to them
local ROUND = { 0, 45, -45, 90, -90, 135, -135, 180 } -- degrees from straight ahead

local ArrangeView = { mode = nil, info = { wide = 1, long = 1, high = 1, count = 0, free = true } }
ArrangeView.MOST = MOST

local listeners = {}
local window = nil
local mine = nil -- { models, plan, ghosts, at, yaw, link, looked, mark }

local function changed()
    for _, fn in ipairs(listeners) do
        task.spawn(fn)
    end
end

function ArrangeView.onChanged(fn)
    table.insert(listeners, fn)
end

local function finger()
    return Device.mobile() or UserInputService:GetLastInputType() == Enum.UserInputType.Touch
end

local function skip()
    local list = {}
    for _, object in ipairs({ Players.LocalPlayer.Character or false, Workspace:FindFirstChild("ToTGhosts") or false, Workspace:FindFirstChild("ToTSelection") or false }) do
        if object then
            table.insert(list, object)
        end
    end
    for _, model in ipairs(mine and mine.models or {}) do
        table.insert(list, model)
    end
    return list
end

local function ground(position)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = skip()
    return Workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
end

local function ghost(size, folder)
    local part = Instance.new("Part")
    part.Name = "Ghost"
    part.Anchored = true
    part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
    part.Material = Enum.Material.SmoothPlastic
    part.Transparency = 0.55
    part.Size = size
    part.Parent = folder
    return part
end

local function frameNow()
    return CFrame.new(mine.at) * CFrame.Angles(0, mine.yaw, 0)
end

local function show()
    if not (mine and mine.plan and mine.at) then
        return
    end
    local base = frameNow()
    for _, entry in ipairs(mine.ghosts) do
        entry.part.CFrame = base * entry.at
    end
end

local function paint(free)
    ArrangeView.info.free = free
    for _, entry in ipairs(mine.ghosts) do
        entry.part.Color = free and GOOD or BAD
    end
end

-- Nothing else there, and the ground even (`anyhow`: also when it is not).
local function freeAt(base, size, anyhow)
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = skip()
    if #Workspace:GetPartBoundsInBox(base * CFrame.new(0, size.Y / 2 + 0.35, 0), Vector3.new(size.X, math.max(size.Y - 0.3, 0.2), size.Z), look) > 0 then
        return false
    elseif anyhow then
        return true
    end
    for _, corner in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
        local hit = ground((base * CFrame.new(corner[1] * (size.X / 2 - 0.1), 0, corner[2] * (size.Z / 2 - 0.1))).Position)
        if not hit or math.abs(hit.Position.Y - base.Position.Y) > UNEVEN then
            return false
        end
    end
    return true
end

local function free()
    return freeAt(frameNow(), mine.plan.size, mine.groups ~= nil)
end

local function across()
    return mine.wide or Config.get("items.wide"), mine.long or Config.get("items.long")
end

local function move(position)
    mine.at = position
    show()
    paint(free())
end

local function rebuild()
    for _, entry in ipairs(mine.ghosts) do
        entry.part:Destroy()
    end
    mine.ghosts = {}
    local asked = ArrangeView.mode == "grid"
    local wide, long = across()
    local plan
    if mine.groups then
        local slots, size = Pack.grid(mine.groups, wide, long)
        plan = { groups = mine.groups, slots = slots, size = size }
    else
        plan = Organiser.plan(mine.models, asked and wide or nil, asked and long or nil)
    end
    mine.plan = plan
    local most = 0
    for _, group in ipairs(plan.groups) do
        local columns = math.min(wide, group.count)
        local rows = math.min(long, math.ceil(group.count / columns))
        most = math.max(most, math.ceil(group.count / (columns * rows)))
    end
    ArrangeView.info = { wide = wide, long = long, high = most, count = #plan.slots, free = true }
    if #plan.slots <= FULL then
        for _, slot in ipairs(plan.slots) do
            table.insert(mine.ghosts, { part = ghost(slot.size, mine.folder), at = CFrame.new(slot.at.Position) })
        end
    else
        table.insert(mine.ghosts, { part = ghost(plan.size, mine.folder), at = CFrame.new(0, plan.size.Y / 2, 0) })
    end
    show()
    paint(free())
    changed()
end

function ArrangeView.rows()
    return ArrangeView.mode == "grid" or ArrangeView.mode == "buy"
end

local function keep(flag, value)
    if not mine.groups then
        Config.set(flag, value)
    elseif flag == "items.wide" then
        mine.wide = value
    else
        mine.long = value
    end
end

local function step(flag, by)
    if not ArrangeView.rows() then
        return
    end
    local buying = mine.groups ~= nil
    local most = math.clamp(buying and mine.most or #mine.models, 1, MOST)
    local wide, long = across()
    local value = (flag == "items.wide" and wide or long) + by
    value = value > most and 1 or value < 1 and most or value
    keep(flag, value)
    rebuild()
end

-- One more on each other: as short as that needs. Not every number is possible (7 things, 3 wide: 1, 2 or 3 high), so on to the next one that is.
function ArrangeView.higher(by)
    if not ArrangeView.rows() then
        return
    end
    by = by or 1
    local count = 0
    for _, group in ipairs(mine.plan.groups) do
        count = math.max(count, group.count)
    end
    local wide = math.min((across()), count)
    local now, most = ArrangeView.info.high, math.ceil(count / wide)
    local wanted = now
    for _ = 1, most do
        wanted += by
        wanted = wanted > most and math.ceil(count / (wide * math.min(MOST, count))) or wanted < 1 and most or wanted
        local long = math.clamp(math.ceil(count / (wide * wanted)), 1, MOST)
        local high = math.ceil(count / (wide * long))
        if high ~= now then
            keep("items.long", long)
            rebuild()
            return
        end
    end
end

function ArrangeView.wider(by)
    step("items.wide", by or 1)
end

function ArrangeView.longer(by)
    step("items.long", by or 1)
end

function ArrangeView.turn()
    if ArrangeView.ghosts() then
        mine.yaw += math.rad(45)
        show()
        paint(free())
    end
end

function ArrangeView.ghosts()
    return ArrangeView.rows() or ArrangeView.mode == "teleport"
end

function ArrangeView.nudge(offset)
    if not ArrangeView.ghosts() then
        return
    end
    local wanted = mine.at + offset
    local hit = ground(wanted)
    mine.at = hit and hit.Position or wanted
    show()
    if os.clock() - mine.looked > LOOK then
        mine.looked = os.clock()
        paint(free())
    end
end

-- Whether they fit there, looked at once more when the stick has been let go.
function ArrangeView.settle()
    if ArrangeView.ghosts() then
        paint(free())
    end
end

function ArrangeView.cancel()
    local old = mine
    mine, ArrangeView.mode, Selection.Intercept = nil, nil, nil
    if old then
        if old.link then
            old.link:Disconnect()
        end
        old.folder:Destroy()
        changed()
        if old.quiet then -- nothing was being selected before
            Config.set("items.select", false)
        end
    end
    Selection.showSheet()
end

function ArrangeView.back()
    local buying = ArrangeView.mode == "buy"
    ArrangeView.cancel()
    if buying then
        window:SetVisible(true)
    end
end

local function begin(mode, groups)
    local models = {}
    for _, model in ipairs(groups and {} or Selection.list()) do
        if Things.usable(model) then
            table.insert(models, model)
        end
    end
    if Organiser.running() then
        return false, "Still moving things"
    elseif #models == 0 and not groups then
        return false, "Select something first"
    end
    ArrangeView.cancel()
    local folder = Instance.new("Folder")
    folder.Name = "ToTGhosts"
    folder.Parent = Workspace
    mine = { models = models, ghosts = {}, folder = folder, yaw = 0, looked = 0, groups = groups, quiet = groups ~= nil and not Config.get("items.select") }
    ArrangeView.mode = mode
    Config.set("items.select", true)
    window:SetVisible(false)
    return true
end

-- The ground straight before the player, and which way they look.
local function before(root, far)
    local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
    ahead = ahead.Magnitude > 0.1 and ahead.Unit or -Vector3.zAxis
    local spot = root.Position + ahead * far
    local hit = ground(spot)
    return hit and hit.Position or spot - Vector3.new(0, 3, 0), ahead
end

local function root()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function ghosts(mode, groups)
    local from = root()
    if not from then
        return false, "You have no character right now"
    end
    local ok, why = begin(mode, groups)
    if not ok then
        return false, why
    end
    if groups then -- to begin with flat, or so high that it is not too wide
        mine.most = 0
        for _, group in ipairs(groups) do
            mine.most = math.max(mine.most, group.count)
        end
        local layers = mine.most <= 25 and 1 or math.ceil(mine.most ^ (1 / 3) / 2)
        local floor = math.ceil(mine.most / layers)
        mine.wide = math.clamp(math.ceil(math.sqrt(floor)), 1, MOST)
        mine.long = math.clamp(math.ceil(floor / mine.wide), 1, MOST)
    end
    mine.at = before(from, START)
    rebuild()
    Selection.Intercept = function(_, position)
        if position then
            local hit = ground(position) -- a press on one of the things themselves means the ground under it
            move(hit and hit.Position or position)
        end
    end
    Selection.showSheet()
    return true
end

function ArrangeView.grid()
    return ghosts("grid")
end

function ArrangeView.spot(groups, done)
    local ok, why = ghosts("buy", groups)
    if ok then
        mine.done = done
    end
    return ok, why
end

-- Next to the player, straight ahead if there is room.
local function toMe()
    local from = root()
    if not from then
        return false, "You have no character right now"
    end
    local ok, why = begin("teleport")
    if not ok then
        return false, why
    end
    local plan = Organiser.plan(mine.models)
    local _, ahead = before(from, 0)
    local reach = math.max(plan.size.X, plan.size.Z) / 2 + BESIDE
    local spot = nil
    for _, far in ipairs({ reach, reach + 6, reach + 14 }) do
        for _, angle in ipairs(ROUND) do
            local way = CFrame.Angles(0, math.rad(angle), 0) * ahead
            local hit = ground(from.Position + way * far)
            local base = hit and CFrame.lookAt(hit.Position, hit.Position + way)
            if base and freeAt(base, plan.size) then
                spot = base
                break
            end
        end
        if spot then
            break
        end
    end
    ArrangeView.cancel()
    if not spot then
        return false, "No room round you for that many. Stand on open ground, or switch Teleport To Me off"
    end
    return Organiser.place(plan, spot, "Teleporting")
end

function ArrangeView.teleport()
    if Config.get("items.tome") then
        return toMe()
    end
    return ghosts("teleport")
end

local function truckAt(model)
    if not model then
        return nil
    end
    return Things.vehicle(model) and model or Things.usable(model) and Things.vehicleOf(model, Things.vehicles()) or nil
end

function ArrangeView.truck()
    local ok, why = begin("truck")
    if not ok then
        return false, why
    end
    local mark = Instance.new("SelectionBox")
    mark.Color3, mark.SurfaceColor3 = TRUCK, TRUCK
    mark.LineThickness = 0.12
    mark.SurfaceTransparency = 0.85
    mark.Parent = mine.folder
    Selection.Intercept = function(model)
        local truck = truckAt(model)
        if not truck then
            window:Notify("Items", "Press one of your trucks or trailers", 3)
            return
        end
        local models = mine.models
        ArrangeView.cancel()
        local done, text = Organiser.load(models, truck)
        if text then
            window:Notify("Items", text, 5)
        end
        return done
    end
    mine.link = RunService.RenderStepped:Connect(function()
        if finger() or os.clock() - mine.looked < LOOK then
            return
        end
        mine.looked = os.clock()
        local at = UserInputService:GetMouseLocation()
        local from = Workspace.CurrentCamera:ViewportPointToRay(at.X, at.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { Players.LocalPlayer.Character }
        local hit = Workspace:Raycast(from.Origin, from.Direction * FAR, params)
        mark.Adornee = hit and truckAt(Things.fromPart(hit.Instance)) or nil
    end)
    changed()
    Selection.showSheet()
    return true
end

function ArrangeView.place()
    if not ArrangeView.ghosts() then
        return
    end
    if not free() then
        paint(false)
        window:Notify("Items", mine.groups and "Something is in the way there" or "No room there: something is in the way or the ground is not even", 4)
        return
    end
    if mine.groups then
        local done, base, size, slots = mine.done, frameNow(), mine.plan.size, {}
        for _, slot in ipairs(mine.plan.slots) do
            slots[slot.key] = slots[slot.key] or {}
            table.insert(slots[slot.key], { at = slot.at, size = slot.size })
        end
        ArrangeView.cancel()
        done({ base = base, size = size, slots = slots })
        return
    end
    local plan, frame, text = mine.plan, frameNow(), ArrangeView.mode == "teleport" and "Teleporting" or nil
    ArrangeView.cancel()
    local ok, why = Organiser.place(plan, frame, text)
    if not ok then
        window:Notify("Items", why, 4)
    end
end

function ArrangeView.build(target)
    window = target
end

return ArrangeView
