--!nonstrict
--=============================================================================
-- TEST DOUBLES for the Roblox engine API the editable factories touch.
-- This is not Atlas code and not a Roblox emulator. It implements only the
-- members the factories use (see editable/INTEGRATION-MAP.md), with the
-- simplifications listed below, so factories can be executed offline.
--
-- Simplifications (deliberate, documented):
--  * TweenService:Create(...):Play() applies the goal immediately and records
--    the tween; there is no interpolation or Completed timing.
--  * Signals fire synchronously, in connection order; Signal:Wait() returns
--    at once (there is no scheduler).
--  * Instances keep properties in a plain table; any property name can be
--    written. Reading an unknown member that is neither a property, a child
--    nor an event raises "X is not a valid member of Y", as Roblox does.
--  * Value constructors (UDim2, Vector2, Color3, UDim) return
--    { __stub = "<Type>", <constructor args...> } plus the fields factories
--    read (X/Y, Scale/Offset). The __stub shape is the same one the native
--    side's generated vm_table uses, so states dump identically.
--=============================================================================

local Roblox = {}

-------------------------------------------------------------------------------
-- Signal
-------------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal
Roblox.Signal = Signal

function Signal.new(name)
    return setmetatable({ name = name, connections = {} }, Signal)
end

function Signal:Connect(fn)
    assert(type(fn) == "function", "Connect expects a function")
    local connection = { Connected = true }
    function connection.Disconnect()
        connection.Connected = false
    end
    -- Roblox calls conn:Disconnect(); both forms work.
    table.insert(self.connections, { fn = fn, connection = connection })
    return connection
end

function Signal:Fire(...)
    self.lastArgs = table.pack(...)
    for _, entry in ipairs(table.clone(self.connections)) do
        if entry.connection.Connected then
            entry.fn(...)
        end
    end
end

-- Signal:Wait() does not yield (no scheduler in the harness): it returns
-- immediately with the values of the last Fire, or nothing.
function Signal:Wait()
    return table.unpack(self.lastArgs or {})
end

function Signal:ConnectedCount()
    local n = 0
    for _, entry in ipairs(self.connections) do
        if entry.connection.Connected then
            n += 1
        end
    end
    return n
end

-------------------------------------------------------------------------------
-- Value types
-------------------------------------------------------------------------------

local Vector2Meta = {}
Vector2Meta.__index = Vector2Meta
Vector2Meta.__add = function(a, b)
    return Roblox.Vector2.new(a.X + b.X, a.Y + b.Y)
end
Vector2Meta.__sub = function(a, b)
    return Roblox.Vector2.new(a.X - b.X, a.Y - b.Y)
end
Vector2Meta.__eq = function(a, b)
    return a.X == b.X and a.Y == b.Y
end

Roblox.Vector2 = {
    new = function(x, y)
        return setmetatable({ __stub = "Vector2", x or 0, y or 0, X = x or 0, Y = y or 0 }, Vector2Meta)
    end,
}

Roblox.UDim = {
    new = function(scale, offset)
        return { __stub = "UDim", scale or 0, offset or 0, Scale = scale or 0, Offset = offset or 0 }
    end,
}

Roblox.UDim2 = {
    new = function(xs, xo, ys, yo)
        local v = { __stub = "UDim2", xs, xo, ys, yo }
        v.X = Roblox.UDim.new(xs, xo)
        v.Y = Roblox.UDim.new(ys, yo)
        return v
    end,
}
Roblox.UDim2.fromOffset = function(x, y)
    return Roblox.UDim2.new(0, x, 0, y)
end

Roblox.Color3 = {
    new = function(...)
        return { __stub = "Color3", ... }
    end,
    fromRGB = function(...)
        return { __stub = "Color3.fromRGB", ... }
    end,
}

Roblox.TweenInfo = {
    new = function(...)
        return { __stub = "TweenInfo", ... }
    end,
}

-- Enum.<Type>.<Item>: created on first use and cached, so identity
-- comparisons (input.UserInputType == Enum.UserInputType.Touch) work.
local function enumType(typeName)
    return setmetatable({}, {
        __index = function(t, itemName)
            local item = setmetatable({ EnumType = typeName, Name = itemName }, {
                __tostring = function()
                    return "Enum." .. typeName .. "." .. itemName
                end,
            })
            rawset(t, itemName, item)
            return item
        end,
    })
end
Roblox.Enum = setmetatable({}, {
    __index = function(t, typeName)
        local e = enumType(typeName)
        rawset(t, typeName, e)
        return e
    end,
})

-------------------------------------------------------------------------------
-- Instance
-------------------------------------------------------------------------------

local EVENTS = {
    ChildAdded = true, ChildRemoved = true, DescendantAdded = true, Changed = true,
    MouseEnter = true, MouseLeave = true, MouseButton1Click = true, MouseButton1Down = true,
    MouseButton1Up = true, InputBegan = true, InputChanged = true, InputEnded = true,
    Touched = true, Died = true, Heartbeat = true, RenderStepped = true, Stepped = true,
    PlayerAdded = true, PlayerRemoving = true, CharacterAdded = true,
}

local Instance = {}
Roblox.Instance = Instance
local internals = setmetatable({}, { __mode = "k" })

local InstanceMeta = {}

local function setParent(self, parent)
    local s = internals[self]
    local old = s.props.Parent
    if old == parent then
        return
    end
    if old then
        local siblings = internals[old].children
        for i, c in ipairs(siblings) do
            if c == self then
                table.remove(siblings, i)
                break
            end
        end
        internals[old].events.ChildRemoved = internals[old].events.ChildRemoved or Signal.new("ChildRemoved")
        s.props.Parent = nil
        internals[old].events.ChildRemoved:Fire(self)
    end
    s.props.Parent = parent
    if parent then
        table.insert(internals[parent].children, self)
        internals[parent].events.ChildAdded = internals[parent].events.ChildAdded or Signal.new("ChildAdded")
        internals[parent].events.ChildAdded:Fire(self)
    end
end

local methods = {}

function methods:FindFirstChild(name)
    for _, c in ipairs(internals[self].children) do
        if internals[c].props.Name == name then
            return c
        end
    end
    return nil
end

function methods:WaitForChild(name)
    return assert(self:FindFirstChild(name), "WaitForChild would yield forever: " .. tostring(name))
end

function methods:GetChildren()
    return table.clone(internals[self].children)
end

function methods:GetDescendants()
    local out = {}
    local function visit(node)
        for _, c in ipairs(internals[node].children) do
            table.insert(out, c)
            visit(c)
        end
    end
    visit(self)
    return out
end

function methods:IsA(className)
    return internals[self].className == className
end

function methods:Destroy()
    setParent(self, nil)
    internals[self].destroyed = true
end

function methods:Clone()
    local s = internals[self]
    local copy = Instance.new(s.className)
    for k, v in pairs(s.props) do
        if k ~= "Parent" then
            internals[copy].props[k] = v
        end
    end
    for _, c in ipairs(s.children) do
        c:Clone().Parent = copy
    end
    return copy
end

function methods:GetFullName()
    local s = internals[self]
    local parent = s.props.Parent
    if parent and internals[parent].className ~= "DataModel" then
        return parent:GetFullName() .. "." .. s.props.Name
    end
    return s.props.Name
end

InstanceMeta.__index = function(self, key)
    local s = internals[self]
    local v = s.props[key]
    if v ~= nil then
        return v
    end
    if key == "Parent" then
        return nil
    end
    if methods[key] then
        return methods[key]
    end
    if EVENTS[key] then
        s.events[key] = s.events[key] or Signal.new(key)
        return s.events[key]
    end
    local child = methods.FindFirstChild(self, key)
    if child then
        return child
    end
    error(tostring(key) .. " is not a valid member of " .. s.className .. ' "' .. tostring(s.props.Name) .. '"', 2)
end

InstanceMeta.__newindex = function(self, key, value)
    if key == "Parent" then
        setParent(self, value)
    else
        internals[self].props[key] = value
    end
end

InstanceMeta.__tostring = function(self)
    return tostring(internals[self].props.Name)
end

function Instance.new(className, parent)
    local self = setmetatable({}, InstanceMeta)
    internals[self] = { className = className, props = { Name = className }, children = {}, events = {} }
    if parent then
        setParent(self, parent)
    end
    return self
end

-- Build a tree: Roblox.tree("Folder", { Name = "Sprouts" }, { child, ... })
function Instance.make(className, props, children)
    local self = Instance.new(className)
    for k, v in pairs(props or {}) do
        if k ~= "Parent" then
            self[k] = v
        end
    end
    for _, c in ipairs(children or {}) do
        c.Parent = self
    end
    if props and props.Parent then
        self.Parent = props.Parent -- last, so ChildAdded sees the final properties
    end
    return self
end

function Instance.isInstance(v)
    return type(v) == "table" and internals[v] ~= nil
end

function Instance.className(v)
    return internals[v].className
end

function Instance.properties(v)
    return internals[v].props
end

function Instance.isDestroyed(v)
    return internals[v].destroyed == true
end

-------------------------------------------------------------------------------
-- Services
-------------------------------------------------------------------------------

function Roblox.newTweenService()
    local service = { log = {} }
    function service:Create(instance, info, goal)
        local tween = {}
        function tween.Play()
            for k, v in pairs(goal) do
                instance[k] = v
            end
            table.insert(service.log, { instance = instance, info = info, goal = goal })
        end
        -- Roblox style tween:Play()
        return setmetatable(tween, { __index = function(_, k)
            if k == "Completed" then
                return Signal.new("Completed")
            end
            return nil
        end })
    end
    return service
end

function Roblox.newRunService()
    local service = { rendering = true, Heartbeat = Signal.new("Heartbeat"), RenderStepped = Signal.new("RenderStepped") }
    function service:Set3dRenderingEnabled(enabled)
        service.rendering = enabled
    end
    return service
end

-- A minimal world: game (DataModel) with Workspace, Players.LocalPlayer.
function Roblox.newWorld()
    local game = Instance.new("DataModel")
    game.Name = "Game"
    local workspace = Instance.new("Workspace", game)
    workspace.Name = "Workspace"
    local services = {
        Workspace = workspace,
        TweenService = Roblox.newTweenService(),
        RunService = Roblox.newRunService(),
    }
    local gameMethods = {
        GetService = function(_, name)
            return assert(services[name], "service double not provided: " .. tostring(name))
        end,
    }
    internals[game].props.GetService = gameMethods.GetService
    return { game = game, workspace = workspace, services = services }
end

-- Globals a factory module needs from the engine, ready for harness/env.lua.
function Roblox.globals(world)
    return {
        game = world.game,
        workspace = world.workspace,
        Enum = Roblox.Enum,
        TweenInfo = Roblox.TweenInfo,
        UDim = Roblox.UDim,
        UDim2 = Roblox.UDim2,
        Vector2 = Roblox.Vector2,
        Color3 = Roblox.Color3,
        Instance = { new = Instance.new },
    }
end

return Roblox
