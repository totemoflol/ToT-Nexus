--[[
    tests/mock/Roblox.luau
    A small offline stand-in for the Roblox + executor environment so the
    real Atlas X build can be loaded and driven by the Luau CLI.

    Provides: datatypes (Vector3, Vector2, CFrame [translation only], UDim2,
    Color3, TweenInfo, Enum), Instance with children/properties/signals,
    services, a virtual-time task scheduler, executor APIs (getgenv, file
    API in memory, request, setclipboard ...) and a tiny Bee Swarm world
    (fields, hive, toys, activate button, pollen/honey, remotes).

    This is NOT Roblox: it cannot prove in-game behaviour. It catches load
    errors, wrong API usage within the modelled surface, broken wiring
    between UI/config/features, and lifecycle bugs (duplicate load, unload).
]]

local Json = require("./Json")

local Mock = {}
local realTypeof = typeof
local realOs = os

-------------------------------------------------------------------------------
-- typeof
-------------------------------------------------------------------------------
local function mockTypeof(value)
    local mt = getmetatable(value)
    if type(mt) == "table" and mt.__type then
        return mt.__type
    end
    return realTypeof(value)
end

-------------------------------------------------------------------------------
-- Datatypes
-------------------------------------------------------------------------------
local Vector3 = {}
local Vector3Meta = { __type = "Vector3" }
local function v3(x, y, z)
    return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3Meta)
end
Vector3.new = v3
Vector3.zero = v3(0, 0, 0)
Vector3.one = v3(1, 1, 1)
Vector3Meta.__add = function(a, b)
    return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
Vector3Meta.__sub = function(a, b)
    return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3Meta.__mul = function(a, b)
    if type(a) == "number" then
        return v3(b.X * a, b.Y * a, b.Z * a)
    elseif type(b) == "number" then
        return v3(a.X * b, a.Y * b, a.Z * b)
    end
    return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3Meta.__div = function(a, b)
    return v3(a.X / b, a.Y / b, a.Z / b)
end
Vector3Meta.__unm = function(a)
    return v3(-a.X, -a.Y, -a.Z)
end
Vector3Meta.__eq = function(a, b)
    return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
Vector3Meta.__tostring = function(a)
    return ("%g, %g, %g"):format(a.X, a.Y, a.Z)
end
Vector3Meta.__index = function(self, key)
    if key == "Magnitude" then
        return math.sqrt(self.X ^ 2 + self.Y ^ 2 + self.Z ^ 2)
    elseif key == "Unit" then
        local m = math.sqrt(self.X ^ 2 + self.Y ^ 2 + self.Z ^ 2)
        return m > 0 and v3(self.X / m, self.Y / m, self.Z / m) or v3()
    end
    return nil
end

local Vector2 = {}
local Vector2Meta = { __type = "Vector2" }
local function v2(x, y)
    return setmetatable({ X = x or 0, Y = y or 0 }, Vector2Meta)
end
Vector2.new = v2
Vector2.zero = v2(0, 0)
Vector2Meta.__add = function(a, b)
    return v2(a.X + b.X, a.Y + b.Y)
end
Vector2Meta.__sub = function(a, b)
    return v2(a.X - b.X, a.Y - b.Y)
end
Vector2Meta.__mul = function(a, b)
    if type(b) == "number" then
        return v2(a.X * b, a.Y * b)
    end
    return v2(a.X * b.X, a.Y * b.Y)
end
Vector2Meta.__div = function(a, b)
    return v2(a.X / b, a.Y / b)
end
Vector2Meta.__index = function(self, key)
    if key == "Magnitude" then
        return math.sqrt(self.X ^ 2 + self.Y ^ 2)
    end
    return nil
end

-- CFrame: translation only (rotation is irrelevant for these tests).
local CFrame = {}
local CFrameMeta = { __type = "CFrame" }
local function cf(position)
    return setmetatable({ Position = position }, CFrameMeta)
end
function CFrame.new(x, y, z)
    if mockTypeof(x) == "Vector3" then
        return cf(x)
    end
    return cf(v3(x or 0, y or 0, z or 0))
end
CFrameMeta.__mul = function(a, b)
    if mockTypeof(b) == "CFrame" then
        return cf(a.Position + b.Position)
    end
    return a.Position + b -- CFrame * Vector3
end
CFrameMeta.__add = function(a, b)
    return cf(a.Position + b)
end
CFrameMeta.__sub = function(a, b)
    return cf(a.Position - b)
end
CFrameMeta.__index = function(self, key)
    if key == "X" or key == "Y" or key == "Z" then
        return self.Position[key]
    elseif key == "PointToObjectSpace" then
        return function(frame, point)
            return point - frame.Position
        end
    elseif key == "LookVector" then
        return v3(0, 0, -1)
    end
    return nil
end

local UDim = {}
local UDimMeta = { __type = "UDim" }
function UDim.new(scale, offset)
    return setmetatable({ Scale = scale or 0, Offset = offset or 0 }, UDimMeta)
end

local UDim2 = {}
local UDim2Meta = { __type = "UDim2" }
function UDim2.new(xs, xo, ys, yo)
    return setmetatable({ X = UDim.new(xs, xo), Y = UDim.new(ys, yo) }, UDim2Meta)
end
function UDim2.fromOffset(x, y)
    return UDim2.new(0, x, 0, y)
end
function UDim2.fromScale(x, y)
    return UDim2.new(x, 0, y, 0)
end

local Color3 = {}
local Color3Meta = { __type = "Color3" }
function Color3.new(r, g, b)
    return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3Meta)
end
function Color3.fromRGB(r, g, b)
    return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

local TweenInfo = {}
function TweenInfo.new(time, style, direction)
    return setmetatable({ Time = time or 1, EasingStyle = style, EasingDirection = direction }, { __type = "TweenInfo" })
end

-- Enum: Enum.<Type>.<Item>, cached so items compare by identity.
local enumTypes = {}
local Enum = setmetatable({}, {
    __index = function(_, typeName)
        if not enumTypes[typeName] then
            local items = {}
            enumTypes[typeName] = setmetatable({}, {
                __index = function(_, itemName)
                    if not items[itemName] then
                        items[itemName] = setmetatable({ Name = itemName, EnumType = typeName }, {
                            __type = "EnumItem",
                            __tostring = function()
                                return "Enum." .. typeName .. "." .. itemName
                            end,
                        })
                    end
                    return items[itemName]
                end,
            })
        end
        return enumTypes[typeName]
    end,
})

-------------------------------------------------------------------------------
-- Scheduler (virtual time)
-------------------------------------------------------------------------------
local Scheduler = { now = 0, queue = {}, errors = {}, frame = 1 / 30 }
Mock.Scheduler = Scheduler
local sequence = 0
local cancelled = setmetatable({}, { __mode = "k" })

local function schedule(thread, wake, args)
    sequence += 1
    table.insert(Scheduler.queue, { thread = thread, wake = wake, seq = sequence, args = args or { n = 0 } })
end

local function resume(thread, ...)
    if cancelled[thread] or coroutine.status(thread) ~= "suspended" then
        return
    end
    local ok, err = coroutine.resume(thread, ...)
    if not ok then
        table.insert(Scheduler.errors, tostring(err) .. "\n" .. debug.traceback(thread))
    end
end

local task = {}
function task.spawn(fn, ...)
    local thread = type(fn) == "thread" and fn or coroutine.create(fn)
    resume(thread, ...)
    return thread
end
function task.defer(fn, ...)
    local thread = type(fn) == "thread" and fn or coroutine.create(fn)
    schedule(thread, Scheduler.now, table.pack(...))
    return thread
end
function task.delay(seconds, fn, ...)
    local thread = type(fn) == "thread" and fn or coroutine.create(fn)
    schedule(thread, Scheduler.now + (seconds or 0), table.pack(...))
    return thread
end
function task.wait(seconds)
    local thread = coroutine.running()
    local start = Scheduler.now
    schedule(thread, Scheduler.now + math.max(seconds or 0, 1 / 60), nil)
    coroutine.yield()
    return Scheduler.now - start
end
function task.cancel(thread)
    local status = coroutine.status(thread)
    if status == "running" or status == "normal" then
        error("cannot cancel thread (" .. status .. ")", 2)
    end
    cancelled[thread] = true
    if status == "suspended" then
        coroutine.close(thread)
    end
end

-- Runs every scheduled thread due at or before `untilTime`.
function Scheduler.runUntil(untilTime)
    while true do
        local bestIndex, best = nil, nil
        for index, entry in ipairs(Scheduler.queue) do
            if entry.wake <= untilTime and (not best or entry.wake < best.wake or (entry.wake == best.wake and entry.seq < best.seq)) then
                bestIndex, best = index, entry
            end
        end
        if not bestIndex then
            break
        end
        table.remove(Scheduler.queue, bestIndex)
        Scheduler.now = math.max(Scheduler.now, best.wake)
        resume(best.thread, table.unpack(best.args, 1, best.args.n or #best.args))
    end
    Scheduler.now = math.max(Scheduler.now, untilTime)
end

-------------------------------------------------------------------------------
-- Signals
-------------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
local ConnectionMeta = { __type = "RBXScriptConnection" }
ConnectionMeta.__index = ConnectionMeta
function ConnectionMeta:Disconnect()
    self.Connected = false
    local list = self._signal._connections
    local index = table.find(list, self)
    if index then
        table.remove(list, index)
    end
end

function Signal.new()
    return setmetatable({ _connections = {}, _waiting = {} }, Signal)
end
function Signal:Connect(fn)
    local connection = setmetatable({ Connected = true, _fn = fn, _signal = self }, ConnectionMeta)
    table.insert(self._connections, connection)
    return connection
end
function Signal:Once(fn)
    local connection
    connection = self:Connect(function(...)
        connection:Disconnect()
        fn(...)
    end)
    return connection
end
function Signal:Wait()
    table.insert(self._waiting, coroutine.running())
    return coroutine.yield()
end
function Signal:Fire(...)
    for _, connection in ipairs(table.clone(self._connections)) do
        if connection.Connected then
            task.spawn(connection._fn, ...)
        end
    end
    local waiting = self._waiting
    self._waiting = {}
    for _, thread in ipairs(waiting) do
        schedule(thread, Scheduler.now, table.pack(...))
    end
end
function Signal:DisconnectAll()
    for _, connection in ipairs(table.clone(self._connections)) do
        connection:Disconnect()
    end
end
Mock.Signal = Signal

-------------------------------------------------------------------------------
-- Instances
-------------------------------------------------------------------------------
local classParents = {
    GuiObject = "GuiBase2d",
    GuiBase2d = "Instance",
    LayerCollector = "GuiBase2d",
    ScreenGui = "LayerCollector",
    Frame = "GuiObject",
    ScrollingFrame = "GuiObject",
    TextLabel = "GuiObject",
    TextButton = "GuiButton",
    ImageButton = "GuiButton",
    GuiButton = "GuiObject",
    TextBox = "GuiObject",
    ImageLabel = "GuiObject",
    UICorner = "UIComponent",
    UIStroke = "UIComponent",
    UIPadding = "UIComponent",
    UIListLayout = "UIComponent",
    UIScale = "UIComponent",
    UIComponent = "Instance",
    Part = "BasePart",
    MeshPart = "BasePart",
    BasePart = "PVInstance",
    Model = "PVInstance",
    PVInstance = "Instance",
    BoolValue = "ValueBase",
    IntValue = "ValueBase",
    NumberValue = "ValueBase",
    StringValue = "ValueBase",
    ObjectValue = "ValueBase",
    CFrameValue = "ValueBase",
    ValueBase = "Instance",
    RemoteEvent = "Instance",
    RemoteFunction = "Instance",
    Folder = "Instance",
    Humanoid = "Instance",
    Tool = "Instance",
    ParticleEmitter = "Instance",
    Decal = "Instance",
    Player = "Instance",
    Tween = "Instance",
    Camera = "Instance",
    ModuleScript = "Instance",
}

local function classIsA(className, target)
    if target == "Instance" then
        return true
    end
    local current = className
    while current do
        if current == target then
            return true
        end
        current = classParents[current]
    end
    return false
end

local eventNames = {
    MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true, MouseEnter = true,
    MouseLeave = true, InputBegan = true, InputChanged = true, InputEnded = true, FocusLost = true,
    Focused = true, Changed = true, ChildAdded = true, ChildRemoved = true, DescendantAdded = true,
    DescendantRemoving = true, Activated = true, Heartbeat = true, RenderStepped = true, Stepped = true,
    Idled = true, CharacterAdded = true, PlayerAdded = true, PlayerRemoving = true, Touched = true,
    Completed = true, AncestryChanged = true, Died = true, Loaded = true, ErrorMessageChanged = true,
    MoveToFinished = true, Destroying = true, OnClientEvent = true,
}

local function defaultsFor(className)
    local defaults = {}
    if classIsA(className, "GuiObject") then
        defaults.Visible = true
        defaults.Size = UDim2.new()
        defaults.Position = UDim2.new()
        defaults.AbsolutePosition = v2(0, 0)
        defaults.AbsoluteSize = v2(200, 24)
        defaults.BackgroundTransparency = 0
        defaults.ZIndex = 1
        defaults.LayoutOrder = 0
    end
    if className == "TextLabel" or className == "TextButton" or className == "TextBox" then
        defaults.Text = className == "TextBox" and "" or className
        defaults.ContentText = defaults.Text
    end
    if className == "ScrollingFrame" then
        defaults.CanvasPosition = v2(0, 0)
        defaults.AbsoluteCanvasSize = v2(0, 0)
        defaults.AbsoluteWindowSize = v2(0, 300)
    end
    if className == "ScreenGui" then
        defaults.Enabled = true
    end
    if classIsA(className, "BasePart") then
        defaults.CFrame = CFrame.new(0, 0, 0)
        defaults.Size = v3(4, 1, 2)
        defaults.Transparency = 0
        defaults.CanTouch = true
        defaults.Anchored = true
        defaults.AssemblyLinearVelocity = v3()
    end
    if className == "Humanoid" then
        defaults.Health = 100
        defaults.WalkSpeed = 16
        defaults.JumpPower = 50
        defaults.Jump = false
        defaults.UseJumpPower = false
    end
    if className == "ParticleEmitter" then
        defaults.Enabled = true
    end
    if className == "Decal" then
        defaults.Transparency = 0
    end
    if className == "BoolValue" then
        defaults.Value = false
    elseif className == "IntValue" or className == "NumberValue" then
        defaults.Value = 0
    elseif className == "StringValue" then
        defaults.Value = ""
    elseif className == "CFrameValue" then
        defaults.Value = CFrame.new(0, 0, 0)
    end
    return defaults
end

local InstanceMeta = { __type = "Instance" }
local methods = {}
local Instance = {}
Mock.allInstances = setmetatable({}, { __mode = "k" })

local function rawProps(instance)
    return rawget(instance, "_props")
end

function Instance.new(className, parent)
    local instance = setmetatable({
        _props = defaultsFor(className),
        _children = {},
        _signals = {},
        _propSignals = {},
        _attributes = {},
        ClassName = className,
    }, InstanceMeta)
    rawProps(instance).Name = className
    Mock.allInstances[instance] = true
    if parent then
        instance.Parent = parent
    end
    return instance
end

local function getSignal(instance, name)
    local signals = rawget(instance, "_signals")
    if not signals[name] then
        signals[name] = Signal.new()
    end
    return signals[name]
end

InstanceMeta.__index = function(self, key)
    local method = methods[key]
    if method then
        return method
    end
    local props = rawProps(self)
    if key == "Parent" then
        return props.Parent
    end
    if key == "Position" and classIsA(rawget(self, "ClassName"), "BasePart") then
        return props.CFrame.Position
    end
    local value = props[key]
    if value ~= nil then
        return value
    end
    if eventNames[key] then
        return getSignal(self, key)
    end
    for _, child in ipairs(rawget(self, "_children")) do
        if rawProps(child).Name == key then
            return child
        end
    end
    return nil
end

local function fireProperty(instance, key)
    local signal = rawget(instance, "_propSignals")[key]
    if signal then
        signal:Fire()
    end
    local changed = rawget(instance, "_signals").Changed
    if changed then
        changed:Fire(key)
    end
end

local function fireDescendantAdded(ancestor, instance)
    local current = ancestor
    while current do
        local signal = rawget(current, "_signals").DescendantAdded
        if signal then
            signal:Fire(instance)
        end
        current = rawProps(current).Parent
    end
end

InstanceMeta.__newindex = function(self, key, value)
    local props = rawProps(self)
    if key == "Parent" then
        if rawget(self, "_destroyed") then
            error("The Parent property of " .. tostring(props.Name) .. " is locked", 2)
        end
        local old = props.Parent
        if old == value then
            return
        end
        if old then
            local siblings = rawget(old, "_children")
            local index = table.find(siblings, self)
            if index then
                table.remove(siblings, index)
            end
            local removed = rawget(old, "_signals").ChildRemoved
            if removed then
                removed:Fire(self)
            end
        end
        props.Parent = value
        if value then
            table.insert(rawget(value, "_children"), self)
            local added = rawget(value, "_signals").ChildAdded
            if added then
                added:Fire(self)
            end
            fireDescendantAdded(value, self)
        end
        fireProperty(self, "Parent")
        return
    end
    if key == "Position" and classIsA(rawget(self, "ClassName"), "BasePart") then
        props.CFrame = CFrame.new(value)
        fireProperty(self, "Position")
        fireProperty(self, "CFrame")
        return
    end
    if key == "Text" then
        props.ContentText = value
    end
    props[key] = value
    fireProperty(self, key)
end

InstanceMeta.__tostring = function(self)
    return tostring(rawProps(self).Name)
end

function methods:IsA(className)
    return classIsA(rawget(self, "ClassName"), className)
end
function methods:GetChildren()
    return table.clone(rawget(self, "_children"))
end
function methods:GetDescendants()
    local result = {}
    local function walk(node)
        for _, child in ipairs(rawget(node, "_children")) do
            table.insert(result, child)
            walk(child)
        end
    end
    walk(self)
    return result
end
function methods:FindFirstChild(name, recursive)
    local list = recursive and self:GetDescendants() or rawget(self, "_children")
    for _, child in ipairs(list) do
        if rawProps(child).Name == name then
            return child
        end
    end
    return nil
end
function methods:FindFirstChildOfClass(className)
    for _, child in ipairs(rawget(self, "_children")) do
        if rawget(child, "ClassName") == className then
            return child
        end
    end
    return nil
end
function methods:FindFirstChildWhichIsA(className, recursive)
    local list = recursive and self:GetDescendants() or rawget(self, "_children")
    for _, child in ipairs(list) do
        if child:IsA(className) then
            return child
        end
    end
    return nil
end
function methods:WaitForChild(name, timeout)
    local deadline = Scheduler.now + (timeout or 5)
    while Scheduler.now <= deadline do
        local child = self:FindFirstChild(name)
        if child then
            return child
        end
        task.wait(0.1)
    end
    return nil
end
function methods:IsDescendantOf(ancestor)
    local current = rawProps(self).Parent
    while current do
        if current == ancestor then
            return true
        end
        current = rawProps(current).Parent
    end
    return false
end
function methods:GetFullName()
    local parts = {}
    local current = self
    while current do
        table.insert(parts, 1, tostring(rawProps(current).Name))
        current = rawProps(current).Parent
    end
    return table.concat(parts, ".")
end
function methods:Destroy()
    if rawget(self, "_destroyed") then
        return
    end
    for _, child in ipairs(table.clone(rawget(self, "_children"))) do
        child:Destroy()
    end
    local destroying = rawget(self, "_signals").Destroying
    if destroying then
        destroying:Fire()
    end
    self.Parent = nil
    rawset(self, "_destroyed", true)
    for _, signal in pairs(rawget(self, "_signals")) do
        signal:DisconnectAll()
    end
    for _, signal in pairs(rawget(self, "_propSignals")) do
        signal:DisconnectAll()
    end
end
function methods:ClearAllChildren()
    for _, child in ipairs(table.clone(rawget(self, "_children"))) do
        child:Destroy()
    end
end
function methods:Clone()
    local copy = Instance.new(rawget(self, "ClassName"))
    for key, value in pairs(rawProps(self)) do
        if key ~= "Parent" then
            rawProps(copy)[key] = value
        end
    end
    for _, child in ipairs(rawget(self, "_children")) do
        child:Clone().Parent = copy
    end
    return copy
end
function methods:GetPropertyChangedSignal(property)
    local signals = rawget(self, "_propSignals")
    if not signals[property] then
        signals[property] = Signal.new()
    end
    return signals[property]
end
function methods:SetAttribute(name, value)
    rawget(self, "_attributes")[name] = value
end
function methods:GetAttribute(name)
    return rawget(self, "_attributes")[name]
end
function methods:IsFocused()
    return false
end
function methods:CaptureFocus() end
function methods:ReleaseFocus() end

Mock.Instance = Instance

-------------------------------------------------------------------------------
-- World + services
-------------------------------------------------------------------------------
function Mock.install(options)
    options = options or {}
    -- The luau CLI's _G is read-only, so the script runs in its own
    -- environment table (see Sim.load).
    local G = options.env or setmetatable({}, { __index = _G })
    G._G = G
    local Sim = {
        remoteLog = {},
        keyLog = {},
        toyUses = {},
        clipboard = nil,
        files = {},
        folders = {},
        http = {},
        requests = {},
        teleports = {},
        notifications = {},
        eggs = 3,
        rollSequence = { "BomberBee", "CoolBee", "RageBee", "LionBee" },
        rollIndex = 0,
        fieldsVisited = {},
    }
    Mock.Sim = Sim

    -- Globals -----------------------------------------------------------------
    G.typeof = mockTypeof
    G.Vector3 = Vector3
    G.Vector2 = Vector2
    G.CFrame = CFrame
    G.UDim = UDim
    G.UDim2 = UDim2
    G.Color3 = Color3
    G.TweenInfo = TweenInfo
    G.Enum = Enum
    G.Instance = Instance
    G.task = task
    G.warn = function(...)
        if options.verbose then
            print("WARN", ...)
        end
    end
    G.os = setmetatable({
        clock = function()
            return Scheduler.now
        end,
        time = function()
            return 1700000000 + math.floor(Scheduler.now)
        end,
    }, { __index = realOs })
    local realPrint = print
    G.print = function(...)
        if options.verbose then
            realPrint(...)
        end
    end

    -- DataModel ------------------------------------------------------------------
    local game = Instance.new("DataModel")
    rawget(game, "_props").Name = "Game"
    rawget(game, "_props").PlaceId = 1537690962
    local services = {}
    methods.GetService = function(self, name)
        if self ~= game then
            error("GetService on non-DataModel")
        end
        local service = services[name]
        if not service then
            service = Instance.new(name)
            rawget(service, "_props").Name = name
            service.Parent = game
            services[name] = service
        end
        return service
    end
    methods.IsLoaded = function()
        return true
    end
    methods.HttpGet = function(_, url)
        local body = Sim.http[url]
        if body == nil then
            error("HTTP 404 (mock) " .. tostring(url))
        end
        if type(body) == "function" then
            -- Lets a test simulate a slow or hanging download (it may yield).
            return body(url)
        end
        return body
    end
    G.game = game

    local workspaceService = game:GetService("Workspace")
    G.workspace = workspaceService
    local camera = Instance.new("Camera", workspaceService)
    rawget(camera, "_props").ViewportSize = v2(1280, 720)
    workspaceService.CurrentCamera = camera

    -- RunService
    local runService = game:GetService("RunService")
    local heartbeat = getSignal(runService, "Heartbeat")

    -- TweenService
    local tweenService = game:GetService("TweenService")
    methods.Create = function(self, instance, info, goals)
        if self ~= tweenService then
            error("Create called on non-TweenService")
        end
        local tween = Instance.new("Tween")
        rawget(tween, "_props").PlaybackState = Enum.PlaybackState.Begin
        rawset(tween, "_target", instance)
        rawset(tween, "_goals", goals)
        rawset(tween, "_time", info.Time or 1)
        return tween
    end
    methods.Play = function(self)
        rawget(self, "_props").PlaybackState = Enum.PlaybackState.Playing
        local token = {}
        rawset(self, "_token", token)
        task.delay(rawget(self, "_time"), function()
            if rawget(self, "_token") ~= token then
                return
            end
            for key, value in pairs(rawget(self, "_goals")) do
                local target = rawget(self, "_target")
                if not rawget(target, "_destroyed") then
                    target[key] = value
                end
            end
            rawget(self, "_props").PlaybackState = Enum.PlaybackState.Completed
            self.Completed:Fire(Enum.PlaybackState.Completed)
        end)
    end
    methods.Cancel = function(self)
        rawset(self, "_token", nil)
        rawget(self, "_props").PlaybackState = Enum.PlaybackState.Cancelled
    end
    methods.Pause = methods.Cancel

    -- UserInputService
    local userInput = game:GetService("UserInputService")
    methods.GetMouseLocation = function()
        return v2(100, 100)
    end

    -- HttpService
    local httpService = game:GetService("HttpService")
    methods.JSONEncode = function(_, value)
        return Json.encode(value)
    end
    methods.JSONDecode = function(_, text)
        return Json.decode(text)
    end

    -- StarterGui / CoreGui
    local starterGui = game:GetService("StarterGui")
    methods.SetCore = function(_, name, data)
        table.insert(Sim.notifications, { name = name, data = data })
    end
    local coreGui = game:GetService("CoreGui")

    -- TeleportService / GuiService / VirtualUser
    game:GetService("TeleportService")
    methods.Teleport = function(_, placeId)
        table.insert(Sim.teleports, placeId)
    end
    game:GetService("GuiService")
    local virtualUser = game:GetService("VirtualUser")
    methods.CaptureController = function() end
    methods.ClickButton2 = function()
        Sim.antiAfkClicks = (Sim.antiAfkClicks or 0) + 1
    end

    -- Players / character ----------------------------------------------------------
    local players = game:GetService("Players")
    local player = Instance.new("Player", players)
    player.Name = "TestPlayer"
    rawget(players, "_props").LocalPlayer = player
    local playerGui = Instance.new("Folder", player)
    playerGui.Name = "PlayerGui"
    local screenGui = Instance.new("ScreenGui", playerGui)
    screenGui.Name = "ScreenGui"
    local activateButton = Instance.new("Frame", screenGui)
    activateButton.Name = "ActivateButton"
    activateButton.Position = UDim2.new(0, 0, 0, -100)
    local activateText = Instance.new("TextLabel", activateButton)
    activateText.Name = "TextBox"
    activateText.Text = ""

    local coreStats = Instance.new("Folder", player)
    coreStats.Name = "CoreStats"
    local pollen = Instance.new("IntValue", coreStats)
    pollen.Name = "Pollen"
    local capacity = Instance.new("IntValue", coreStats)
    capacity.Name = "Capacity"
    capacity.Value = 2000
    local honey = Instance.new("IntValue", coreStats)
    honey.Name = "Honey"
    honey.Value = 5000
    local spawnPos = Instance.new("CFrameValue", player)
    spawnPos.Name = "SpawnPos"
    spawnPos.Value = CFrame.new(0, 3, -150)

    local character = Instance.new("Model", workspaceService)
    character.Name = "TestPlayer"
    local root = Instance.new("Part", character)
    root.Name = "HumanoidRootPart"
    root.Position = v3(0, 3, -100)
    local humanoid = Instance.new("Humanoid", character)
    local tool = Instance.new("Tool", character)
    tool.Name = "Scooper"
    player.Character = character
    methods.Activate = function(self)
        if self == tool then
            Sim.onToolActivate()
        end
    end
    methods.MoveTo = function(self, target)
        if self == humanoid then
            rawset(humanoid, "_moveTarget", target)
        end
    end

    -- ReplicatedStorage.Events -----------------------------------------------------
    local replicated = game:GetService("ReplicatedStorage")
    local events = Instance.new("Folder", replicated)
    events.Name = "Events"
    local remoteHandlers = {}
    local function remote(name, className, handler)
        local instance = Instance.new(className, events)
        instance.Name = name
        remoteHandlers[instance] = handler or function() end
        return instance
    end
    methods.FireServer = function(self, ...)
        table.insert(Sim.remoteLog, { name = rawget(self, "_props").Name, args = table.pack(...) })
        remoteHandlers[self](...)
    end
    methods.InvokeServer = function(self, ...)
        table.insert(Sim.remoteLog, { name = rawget(self, "_props").Name, args = table.pack(...) })
        return remoteHandlers[self](...)
    end

    -- VirtualInputManager
    local vim = game:GetService("VirtualInputManager")
    methods.SendKeyEvent = function(_, isDown, keyCode)
        table.insert(Sim.keyLog, { down = isDown, key = keyCode })
        if isDown and keyCode == Enum.KeyCode.E then
            Sim.onPressE()
        end
    end
    methods.SendMouseButtonEvent = function() end

    -- World --------------------------------------------------------------------------
    local function part(name, parent, position, size)
        local p = Instance.new("Part", parent)
        p.Name = name
        p.Position = position
        if size then
            p.Size = size
        end
        return p
    end
    local function folder(name, parent)
        local f = Instance.new("Folder", parent)
        f.Name = name
        return f
    end

    local zones = folder("FlowerZones", workspaceService)
    local fieldPositions = {
        ["Sunflower Field"] = v3(0, 0, 0),
        ["Dandelion Field"] = v3(100, 0, 0),
        ["Rose Field"] = v3(200, 0, 0),
        ["Strawberry Field"] = v3(0, 0, 120),
        ["Mushroom Field"] = v3(100, 0, 120),
        ["Spider Field"] = v3(200, 0, 120),
    }
    for name, position in pairs(fieldPositions) do
        part(name, zones, position, v3(60, 1, 40))
    end

    local collectibles = folder("Collectibles", workspaceService)
    for index = 1, 4 do
        local token = part("C", collectibles, v3(-20 + index * 8, 3, 5))
        local decal = Instance.new("Decal", token)
        decal.Name = "FrontDecal"
    end
    folder("Particles", workspaceService)
    folder("PlayerFlames", workspaceService)
    folder("Clouds", workspaceService)
    folder("Monsters", workspaceService)
    folder("Planters", workspaceService)
    local balloons = folder("Balloons", workspaceService)
    folder("HiveBalloons", balloons)

    local honeycombs = folder("Honeycombs", workspaceService)
    local hive = Instance.new("Model", honeycombs)
    hive.Name = "Hive"
    local owner = Instance.new("ObjectValue", hive)
    owner.Name = "Owner"
    local hiveId = Instance.new("IntValue", hive)
    hiveId.Name = "HiveID"
    hiveId.Value = 1
    local platform = part("PlatformPart", workspaceService, v3(0, 0, -150))
    local platformRef = Instance.new("ObjectValue", hive)
    platformRef.Name = "Platform"
    platformRef.Value = platform
    local cells = folder("Cells", hive)
    for y = 1, 10 do
        for x = 1, 5 do
            local cell = Instance.new("Model", cells)
            cell.Name = ("C%d,%d"):format(x, y)
            local cx = Instance.new("IntValue", cell)
            cx.Name = "CellX"
            cx.Value = x
            local cy = Instance.new("IntValue", cell)
            cy.Name = "CellY"
            cy.Value = y
            local cellType = Instance.new("StringValue", cell)
            cellType.Name = "CellType"
            cellType.Value = (y == 1 and "BasicBee") or "Empty"
            local locked = Instance.new("BoolValue", cell)
            locked.Name = "CellLocked"
            locked.Value = y > 5
        end
    end
    Sim.hive = hive
    Sim.owner = owner
    Sim.cells = cells

    local toys = folder("Toys", workspaceService)
    local toyPositions = {
        ["Wealth Clock"] = v3(60, 0, -60),
        ["Honey Dispenser"] = v3(-60, 0, -60),
        ["Memory Match"] = v3(-60, 0, 60),
    }
    for name, position in pairs(toyPositions) do
        local toy = Instance.new("Model", toys)
        toy.Name = name
        part("Platform", toy, position)
    end
    local npcs = folder("NPCs", workspaceService)
    local roboBear = Instance.new("Model", npcs)
    roboBear.Name = "Robo Bear"
    local roboPlatform = part("Platform", roboBear, v3(-120, 0, 0))
    local decorations = folder("Decorations", workspaceService)
    local hall = folder("Diamond Mask Hall", decorations)
    local door = part("Door", hall, v3(500, 0, 500))
    Instance.new("Folder", door).Name = "TouchInterest"

    -- Simulation helpers -----------------------------------------------------------
    local function flatDistance(a, b)
        return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
    end

    function Sim.inField()
        for name, position in pairs(fieldPositions) do
            if math.abs(root.Position.X - position.X) <= 30 and math.abs(root.Position.Z - position.Z) <= 20 then
                return name
            end
        end
        return nil
    end

    function Sim.cell(x, y)
        return cells:FindFirstChild(("C%d,%d"):format(x, y))
    end

    function Sim.onToolActivate()
        Sim.toolActivations = (Sim.toolActivations or 0) + 1
        if Sim.onDig then
            Sim.onDig()
        end
        if Sim.inField() then
            pollen.Value = math.min(pollen.Value + 40, capacity.Value)
        end
    end

    local function nearOwnHive()
        return owner.Value == player and flatDistance(root.Position, spawnPos.Value.Position) < 10
    end
    local function nearFreeHive()
        return owner.Value == nil and flatDistance(root.Position, platform.Position) < 10
    end
    local function nearToy()
        for name, position in pairs(toyPositions) do
            if flatDistance(root.Position, position) < 8 then
                return name
            end
        end
        return nil
    end

    function Sim.onPressE()
        if nearFreeHive() then
            owner.Value = player
            spawnPos.Value = CFrame.new(platform.Position + v3(0, 3, 0))
            Sim.claimed = true
        elseif nearOwnHive() then
            if pollen.Value > 0 then
                Sim.converting = not Sim.converting
            end
        else
            local toy = nearToy()
            if toy then
                Sim.toyUses[toy] = (Sim.toyUses[toy] or 0) + 1
                if toy == "Memory Match" and Sim.openMemoryMatch then
                    Sim.openMemoryMatch()
                end
            elseif flatDistance(root.Position, roboPlatform.Position) < 8 and Sim.talkToRoboBear then
                Sim.talkToRoboBear()
            end
        end
    end

    -- Remote handlers
    remote("ToolCollect", "RemoteEvent", Sim.onToolActivate)
    remote("PlayerActivesCommand", "RemoteEvent")
    remote("PlayerSettingsEvent", "RemoteEvent")
    remote("PlayerHiveCommand", "RemoteEvent")
    remote("StickerStackActivate", "RemoteEvent")
    remote("PromoCodeEvent", "RemoteEvent")
    remote("CompleteQuestFromPool", "RemoteEvent")
    remote("GiveQuestFromPool", "RemoteEvent")
    remote("WindShrineDonation", "RemoteFunction")
    remote("WindShrineTrigger", "RemoteEvent")
    remote("PlanterModelCollect", "RemoteEvent")
    remote("ClaimHive", "RemoteEvent")
    remote("ItemPackageEvent", "RemoteFunction", function(action, data)
        if action == "Equip" then
            Sim.equipped[data.Category] = data.Type
            return true
        end
        if action == "Purchase" and data.Type ~= "Hive Slot" then
            local cost = Sim.costs[data.Type]
            if not cost or honey.Value < cost then
                return false
            end
            honey.Value -= cost
            if data.Category == "Eggs" and data.Type == "Basic" then
                Sim.eggs += data.Amount or 1 -- read back through Sim.stats.Eggs.Basic
            else
                local owned = Sim.stats[data.Category == "Accessory" and "Accessories" or (data.Category .. "s")]
                if owned then
                    owned[data.Type] = true
                end
            end
            table.insert(Sim.purchases, data.Type)
            return true
        end
        if action == "Purchase" and data.Type == "Hive Slot" then
            if honey.Value >= 1000 then
                honey.Value -= 1000
                for _, cell in ipairs(cells:GetChildren()) do
                    if cell.CellLocked.Value then
                        cell.CellLocked.Value = false
                        return true
                    end
                end
            end
            return false
        end
        return true
    end)
    remote("ConstructHiveCellFromEgg", "RemoteFunction", function(x, y, item)
        local cell = Sim.cell(x, y)
        if not cell or cell.CellLocked.Value then
            return false
        end
        if item == "RoyalJelly" then
            Sim.rollIndex = Sim.rollIndex % #Sim.rollSequence + 1
            cell.CellType.Value = Sim.rollSequence[Sim.rollIndex]
        elseif item == "Basic" then
            if cell.CellType.Value == "Empty" then
                if Sim.eggs <= 0 then
                    return false
                end
                Sim.eggs -= 1
                cell.CellType.Value = "BasicBee"
            else
                Sim.basicRolls = (Sim.basicRolls or 0) + 1
                cell.CellType.Value = "BasicBee"
                if Sim.basicRolls >= 2 and not cell:FindFirstChild("GiftedCell") then
                    local gifted = Instance.new("BoolValue", cell)
                    gifted.Name = "GiftedCell"
                    gifted.Value = true
                end
            end
        end
        return true
    end)

    -- Per-frame simulation: walking, activate button, converting, tokens.
    function Sim.frame(dt)
        local moveTarget = rawget(humanoid, "_moveTarget")
        if moveTarget then
            local position = root.Position
            local delta = v3(moveTarget.X - position.X, 0, moveTarget.Z - position.Z)
            local distance = delta.Magnitude
            local step = humanoid.WalkSpeed * dt
            if distance <= step then
                root.Position = v3(moveTarget.X, position.Y, moveTarget.Z)
                rawset(humanoid, "_moveTarget", nil)
            else
                root.Position = position + delta.Unit * step
            end
        end

        local text = nil
        if nearFreeHive() then
            text = "Claim Hive"
        elseif nearOwnHive() then
            if Sim.converting then
                text = "Stop Making Honey"
            elseif pollen.Value > 0 then
                text = "Make Honey"
            else
                text = "To Make Honey, Collect Pollen From Flower Fields"
            end
        elseif nearToy() then
            text = "Use " .. nearToy()
        elseif flatDistance(root.Position, roboPlatform.Position) < 8 then
            text = "Talk to Robo Bear"
        end
        if text then
            activateButton.Position = UDim2.new(0, 0, 0, 10)
            activateText.Text = text
        else
            activateButton.Position = UDim2.new(0, 0, 0, -100)
        end

        if Sim.converting then
            if not nearOwnHive() then
                Sim.converting = false
            else
                local amount = math.min(pollen.Value, math.floor(1500 * dt) + 1)
                pollen.Value -= amount
                honey.Value += amount
                if pollen.Value <= 0 then
                    Sim.converting = false
                end
            end
        end

        if Sim.onFrame then
            Sim.onFrame(dt)
        end
        local currentField = Sim.inField()
        if currentField then
            Sim.fieldsVisited[currentField] = (Sim.fieldsVisited[currentField] or 0) + dt
        end

        for _, token in ipairs(collectibles:GetChildren()) do
            if flatDistance(token.Position, root.Position) < 3 then
                token:Destroy()
                Sim.tokensCollected = (Sim.tokensCollected or 0) + 1
            end
        end
    end

    -- Advance virtual time, simulating frames.
    function Sim.advance(seconds)
        local target = Scheduler.now + seconds
        while Scheduler.now < target - 1e-9 do
            local nextFrame = math.min(Scheduler.now + Scheduler.frame, target)
            Scheduler.runUntil(nextFrame)
            Sim.frame(Scheduler.frame)
            heartbeat:Fire(Scheduler.frame)
        end
    end

    -- Executor API --------------------------------------------------------------
    local genv = {}
    Sim.genv = genv
    G.getgenv = function()
        return genv
    end
    G.gethui = function()
        return coreGui
    end
    G.cloneref = function(instance)
        return instance
    end
    G.identifyexecutor = function()
        return "MockExecutor", "1.0"
    end
    G.setclipboard = function(text)
        Sim.clipboard = text
    end
    G.request = function(data)
        table.insert(Sim.requests, data)
        return { StatusCode = 204, Body = "" }
    end
    G.readfile = function(path)
        local content = Sim.files[path]
        if content == nil then
            error("file not found: " .. path)
        end
        return content
    end
    G.writefile = function(path, content)
        local parent = string.match(path, "^(.*)/[^/]+$")
        if parent and not Sim.folders[parent] then
            error("folder does not exist: " .. parent)
        end
        Sim.files[path] = content
    end
    G.isfile = function(path)
        return Sim.files[path] ~= nil
    end
    G.isfolder = function(path)
        return Sim.folders[path] == true
    end
    G.makefolder = function(path)
        Sim.folders[path] = true
    end
    G.delfile = function(path)
        Sim.files[path] = nil
    end
    G.listfiles = function(path)
        local list = {}
        for file in pairs(Sim.files) do
            if string.sub(file, 1, #path + 1) == path .. "/" and not string.find(string.sub(file, #path + 2), "/") then
                table.insert(list, file)
            end
        end
        table.sort(list)
        return list
    end
    G.loadstring = function(source, chunkName)
        local chunk, err = loadstring(source, chunkName)
        if chunk then
            setfenv(chunk, G)
        end
        return chunk, err
    end
    Sim.env = G
    Sim.load = G.loadstring

    -- Game ModuleScripts in ReplicatedStorage (Game/GameModules.lua) ---------
    Sim.stats = { Quests = { Active = {} }, Accessories = {}, Collectors = {} }
    -- Basic eggs in the inventory follow Sim.eggs (hatching and buying change it).
    Sim.stats.Eggs = setmetatable({}, {
        __index = function(_, key)
            if key == "Basic" then
                return Sim.eggs
            end
            return nil
        end,
    })
    Sim.questDefs = {}
    Sim.questProgress = {}
    Sim.costs = { ["Hive Slot"] = 1000, Jar = 650, Rake = 800, Clippers = 2200, ["Basic Boots"] = 4400, Basic = 500 }
    Sim.purchases = {}
    Sim.equipped = {}
    local moduleValues = {}
    local function moduleScript(name, value)
        local module = Instance.new("ModuleScript", replicated)
        module.Name = name
        moduleValues[module] = value
    end
    moduleScript("ClientStatCache", {
        Get = function()
            return Sim.stats
        end,
    })
    moduleScript("Quests", {
        Get = function(self, name)
            return Sim.questDefs[name]
        end,
        Progress = function(self, name)
            return Sim.questProgress[name] or {}
        end,
    })
    moduleScript("ItemPackages", {
        GetCost = function(package)
            local cost = Sim.costs[package.Type]
            return cost and { Type = "Honey", Amount = cost } or nil
        end,
    })
    G.require = function(target)
        local value = moduleValues[target]
        if value == nil then
            error("mock require: unknown module " .. tostring(target))
        end
        return value
    end
    G.firesignal = function(signal, ...)
        signal:Fire(...)
    end

    function Sim.addQuest(name, npc, tasks)
        Sim.questDefs[name] = { Name = name, NPC = npc, Tasks = tasks }
        local progress = {}
        for index in ipairs(tasks) do
            progress[index] = { 0 }
        end
        Sim.questProgress[name] = progress
        table.insert(Sim.stats.Quests.Active, { Name = name })
    end

    -- Puffshrooms ----------------------------------------------------------------
    local happenings = folder("Happenings", workspaceService)
    local puffFolder = folder("Puffshrooms", happenings)
    Sim.puffshrooms = puffFolder
    function Sim.spawnPuffshroom(field, rarity, level, health)
        local model = Instance.new("Model", puffFolder)
        model.Name = "PuffModel"
        local center = fieldPositions[field]
        part("Puffball Stem", model, v3(center.X + 5, 2, center.Z + 5))
        local top = part("Puffball Top", model, v3(center.X + 5, 6, center.Z + 5))
        local gui = folder("Gui", folder("Attachment", top))
        local name = Instance.new("TextLabel", gui)
        name.Name = "NameRow"
        name.Text = rarity == "Common" and "Puffshroom" or (rarity .. " Puffshroom")
        local lvl = Instance.new("TextLabel", gui)
        lvl.Name = "NumberLabel"
        lvl.Text = "Lvl " .. level
        rawset(model, "_health", health or 30)
        return model
    end
    function Sim.onDig()
        for _, model in ipairs(puffFolder:GetChildren()) do
            local stem = model:FindFirstChild("Puffball Stem")
            if stem and flatDistance(stem.Position, root.Position) < 14 then
                rawset(model, "_health", rawget(model, "_health") - 1)
                if rawget(model, "_health") <= 0 then
                    model:Destroy()
                    Sim.puffshroomsCleared = (Sim.puffshroomsCleared or 0) + 1
                end
            end
        end
    end

    -- Memory Match board -------------------------------------------------------------
    Sim.memoryPairs = 4
    Sim.memoryChances = 6
    function Sim.openMemoryMatch()
        local board = Instance.new("Frame", screenGui)
        board.Name = "MemoryMatch"
        board.Position = UDim2.new(0.5, 0, 0.5, 0)
        local grid = Instance.new("Frame", board)
        grid.Name = "GuiGrid"
        local chancesFrame = Instance.new("Frame", board)
        chancesFrame.Name = "ChancesFrame"
        local countLabel = Instance.new("TextLabel", chancesFrame)
        countLabel.Name = "CountLabel"
        local chances = Sim.memoryChances
        countLabel.Text = tostring(chances)
        -- pairs laid out so partners are far apart: 1,2,3,4,1,2,3,4 shuffled
        local layout = {}
        for index = 1, Sim.memoryPairs do
            table.insert(layout, index)
        end
        for index = Sim.memoryPairs, 1, -1 do
            table.insert(layout, index)
        end
        local buttons, up, matched = {}, {}, 0
        Sim.memoryMatched = 0
        Sim.memoryFlips = 0
        local function close()
            board.Position = UDim2.new(0.5, 0, 1, 0)
            task.delay(1, function()
                board:Destroy()
            end)
        end
        for index, pairId in ipairs(layout) do
            local tile = Instance.new("Frame", grid)
            tile.Name = "Tile" .. index
            tile.LayoutOrder = index
            local slot = Instance.new("Frame", tile)
            slot.Name = "MemoryMatchGuiSlot"
            local button = Instance.new("ImageButton", slot)
            button.Name = "Button"
            button.Image = "rbxassetid://cover"
            buttons[index] = button
            button.MouseButton1Click:Connect(function()
                if button.Image ~= "rbxassetid://cover" or #up >= 2 or chances <= 0 then
                    return
                end
                Sim.memoryFlips += 1
                button.Image = "rbxassetid://item" .. pairId
                table.insert(up, { button = button, pair = pairId })
                if #up == 2 then
                    local a, b = up[1], up[2]
                    if a.pair == b.pair then
                        up = {}
                        matched += 1
                        Sim.memoryMatched = matched
                        if matched == Sim.memoryPairs then
                            close()
                        end
                    else
                        chances -= 1
                        countLabel.Text = tostring(chances)
                        task.delay(1, function()
                            a.button.Image = "rbxassetid://cover"
                            b.button.Image = "rbxassetid://cover"
                            up = {}
                            if chances <= 0 then
                                close()
                            end
                        end)
                    end
                end
            end)
        end
    end

    -- Robo Bear Challenge -----------------------------------------------------------
    local dialog = Instance.new("Frame", screenGui)
    dialog.Name = "Dialog"
    dialog.Visible = false
    local overlay = Instance.new("TextButton", dialog)
    overlay.Name = "ButtonOverlay"
    overlay.Text = ""
    local roboPrompt = Instance.new("Frame", screenGui)
    roboPrompt.Name = "RoboBearPrompt"
    roboPrompt.Visible = false
    local startButton = Instance.new("TextButton", roboPrompt)
    startButton.Name = "StartButton"
    startButton.Text = "Start"
    local roundLabel = Instance.new("TextLabel", screenGui)
    roundLabel.Name = "RoundLabel"
    roundLabel.Text = ""
    roundLabel.Visible = false
    local upgradeFrame = Instance.new("Frame", screenGui)
    upgradeFrame.Name = "RoboUpgrades"
    upgradeFrame.Visible = false
    for _, name in ipairs({ "Bee Attack Boost", "Pollen Boost" }) do
        local button = Instance.new("TextButton", upgradeFrame)
        button.Name = "Upgrade"
        button.Text = name
        button.MouseButton1Click:Connect(function()
            Sim.rbcUpgrade = name
            upgradeFrame.Visible = false
            roundLabel.Visible = false
            roundLabel.Text = ""
            Sim.rbcFinished = true
        end)
    end
    Sim.rbcMobs = {}
    function Sim.talkToRoboBear()
        dialog.Visible = true
    end
    overlay.MouseButton1Click:Connect(function()
        dialog.Visible = false
        roboPrompt.Visible = true
    end)
    startButton.MouseButton1Click:Connect(function()
        roboPrompt.Visible = false
        roundLabel.Visible = true
        roundLabel.Text = "Round 1"
        Sim.rbcStarted = true
        for index, name in ipairs({ "Cogmower (Lvl 1)", "Gold Cogmower (Lvl 1)" }) do
            local mob = Instance.new("Model", workspaceService.Monsters)
            mob.Name = name
            local mobRoot = part("HumanoidRootPart", mob, v3(index * 12, 3, 10))
            mobRoot.Name = "HumanoidRootPart"
            Instance.new("Humanoid", mob)
            table.insert(Sim.rbcMobs, mob)
        end
    end)
    Sim.roboPlatform = roboPlatform

    -- RBC mobs lose health while the player stands next to them.
    function Sim.onFrame(dt)
        local alive = 0
        for _, mob in ipairs(Sim.rbcMobs) do
            local humanoidMob = mob:FindFirstChildOfClass("Humanoid")
            if mob.Parent and humanoidMob and humanoidMob.Health > 0 then
                alive += 1
                if flatDistance(mob.HumanoidRootPart.Position, root.Position) < 15 then
                    humanoidMob.Health -= 40 * dt
                    if humanoidMob.Health <= 0 then
                        Sim.rbcKills = (Sim.rbcKills or 0) + 1
                        mob:Destroy()
                    end
                end
            end
        end
        if Sim.rbcStarted and alive == 0 and #Sim.rbcMobs > 0 and not Sim.rbcFinished then
            upgradeFrame.Visible = true
        end
    end

    Sim.player = player
    Sim.character = character
    Sim.root = root
    Sim.humanoid = humanoid
    Sim.pollen = pollen
    Sim.capacity = capacity
    Sim.honey = honey
    Sim.coreGui = coreGui
    Sim.collectibles = collectibles
    Sim.monsters = workspaceService.Monsters
    Sim.game = game
    Sim.door = door
    return Sim
end

Mock.task = task
Mock.Vector3 = Vector3
return Mock
