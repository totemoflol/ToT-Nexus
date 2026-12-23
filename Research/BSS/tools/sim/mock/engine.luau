--[[
    mock/engine.luau
    The engine: a task scheduler on a virtual clock, signals, instances, text widths and the layout
    of the GUI. Classes, members, types and defaults are Roblox's own (classes.luau), so an unknown
    property, a wrong type or a read-only one is an error here too.

    Set before the program runs (run.py --pre):
        FRAME           seconds per frame, 1 / 60 when left out
        VIEWX, VIEWY    the screen in px, 1280 x 720
        CPU_SCALE       how much of the real computing time counts on the virtual clock, 0
        SCRIPT_TIMEOUT  real seconds one thread may compute before it is stopped, 4
        ECHO            true prints everything that is logged
]]

local NOW = 100 -- virtual seconds (os.clock)
local EPOCH = 1782000000
local CPU_SCALE = CPU_SCALE or 0 -- how much of the real CPU time counts in os.clock (loading tests)
local sliceStart = rawClock()
local FRAME = FRAME or 1 / 60
local STAT = {
    created = 0,
    destroyed = 0,
    connections = 0,
    connected = 0,
    tweens = 0,
    frames = 0,
    threads = 0,
    propSets = 0,
    layouts = 0,
    cpu = 0,
}
local ERRORS = {}
local LOGS = {}
local waiting = {} -- { at, co, since }
local deferred = {}
local messageOut -- fired by print / warn / error once LogService exists

local function clock()
    if rawClock() - sliceStart > (SCRIPT_TIMEOUT or 4) then
        sliceStart = rawClock()
        error("Script timeout: exhausted allowed execution time", 0)
    end
    return NOW + (CPU_SCALE > 0 and (rawClock() - sliceStart) * CPU_SCALE or 0)
end
os = setmetatable({
    clock = clock,
    time = function(t)
        if t then
            return rawTime(t)
        end
        return mathfloor(EPOCH + NOW)
    end,
}, { __index = os })
tick = function()
    return EPOCH + clock()
end
time = function()
    return NOW - 100
end
elapsedTime = time

local function note(level, text)
    table.insert(LOGS, { t = NOW, level = level, text = text })
    if ECHO then
        realprint(("%8.2f %s %s"):format(NOW - 100, level, text))
    end
    if messageOut then
        messageOut(text, level)
    end
end
local function join(...)
    local t = table.pack(...)
    for i = 1, t.n do
        t[i] = tostring(t[i])
    end
    return table.concat(t, " ")
end
print = function(...)
    note("Output", join(...))
end
warn = function(...)
    note("Warning", join(...))
end
local function threadError(co, err)
    local tb = debug.traceback(co)
    table.insert(ERRORS, { t = NOW, err = tostring(err), tb = tb })
    note("Error", tostring(err) .. "\n" .. tb)
end
local function resume(co, ...)
    if coroutine.status(co) ~= "suspended" then
        return
    end
    local ok, err = coroutine.resume(co, ...)
    if not ok then
        threadError(co, err)
    end
end
task = {}
local function toThread(f)
    if rawType(f) == "thread" then
        return f
    end
    if rawType(f) ~= "function" then
        error("invalid argument #1 (function or thread expected, got " .. typeof(f) .. ")", 3)
    end
    STAT.threads += 1
    return coroutine.create(f)
end
function task.spawn(f, ...)
    local co = toThread(f)
    resume(co, ...)
    return co
end
function task.defer(f, ...)
    local co = toThread(f)
    table.insert(deferred, { co, table.pack(...) })
    return co
end
function task.delay(n, f, ...)
    local co = toThread(f)
    table.insert(waiting, { NOW + mathmax(n or 0, 0), co, NOW, table.pack(...) })
    return co
end
function task.wait(n)
    if n ~= nil and rawType(n) ~= "number" then
        error("invalid argument #1 to 'wait' (number expected, got " .. typeof(n) .. ")", 2)
    end
    local since = NOW
    table.insert(waiting, { NOW + mathmax(n or 0, 0), coroutine.running(), NOW })
    coroutine.yield()
    return NOW - since
end
function task.cancel(co)
    if rawType(co) ~= "thread" then
        error("invalid argument #1 to 'cancel' (thread expected, got " .. typeof(co) .. ")", 2)
    end
    local st = coroutine.status(co)
    if st == "running" or st == "normal" then
        error("cannot cancel thread", 2)
    end
    if st == "suspended" then
        coroutine.close(co)
    end
end
task.synchronize, task.desynchronize = function() end, function() end
wait = task.wait
spawn = function(f)
    return task.defer(f)
end
delay = task.delay
local function flushDeferred()
    local guard = 0
    while #deferred > 0 do
        guard += 1
        if guard > 100 then
            error("deferred loop")
        end
        local list = deferred
        deferred = {}
        for _, d in ipairs(list) do
            resume(d[1], table.unpack(d[2], 1, d[2].n))
        end
    end
end

-- ============================ signals =============================
local SMT, CMT = { __rtype = "RBXScriptSignal" }, { __rtype = "RBXScriptConnection" }
local function newSignal(name, owner)
    return setmetatable({ n = name, h = {}, o = owner }, SMT)
end
local function disconnect(c)
    if rawget(c, "Connected") then
        rawset(c, "Connected", false)
        STAT.connected -= 1
        local h = rawget(c, "s").h
        local i = table.find(h, c)
        if i then
            table.remove(h, i)
        end
    end
end
CMT.__index = function(_, k)
    if k == "Disconnect" or k == "disconnect" then
        return disconnect
    end
    error(tostring(k) .. " is not a valid member of RBXScriptConnection", 2)
end
CMT.__newindex = function(_, k)
    error(tostring(k) .. " cannot be assigned to", 2)
end
CMT.__tostring = function()
    return "Connection"
end
local function connect(s, fn, once)
    if rawType(fn) ~= "function" then
        error("Attempt to connect failed: Passed value is not a function", 3)
    end
    local c = setmetatable({ Connected = true, s = s, f = fn, once = once }, CMT)
    table.insert(s.h, c)
    STAT.connections += 1
    STAT.connected += 1
    return c
end
local smethods = {
    Connect = function(s, f)
        return connect(s, f)
    end,
    Once = function(s, f)
        return connect(s, f, true)
    end,
    ConnectParallel = function(s, f)
        return connect(s, f)
    end,
    Wait = function(s)
        local co = coroutine.running()
        connect(s, function(...)
            resume(co, ...)
        end, true)
        return coroutine.yield()
    end,
}
smethods.connect, smethods.wait = smethods.Connect, smethods.Wait
SMT.__index = function(_, k)
    local m = smethods[k]
    if m then
        return m
    end
    error(tostring(k) .. " is not a valid member of RBXScriptSignal", 2)
end
SMT.__tostring = function(s)
    return "Signal " .. s.n
end
local function fire(s, ...)
    local h = s.h
    if #h == 0 then
        return
    end
    for _, c in ipairs(table.clone(h)) do
        if rawget(c, "Connected") then
            if rawget(c, "once") then
                disconnect(c)
            end
            task.spawn(rawget(c, "f"), ...)
        end
    end
end

-- ============================ classes =============================
local CD = CLASSDATA(EN, V2, V3, UD, U2, C3, RGB, RECT, CF, NS, CS, NR)
local FLAT = {}
local function flat(name)
    local f = FLAT[name]
    if f then
        return f
    end
    local c = CD[name]
    if not c then
        error("mock: class " .. tostring(name) .. " is not in the class data", 3)
    end
    local up = CD[c.s] and flat(c.s)
    f = { name = name, props = {}, methods = {}, events = {}, isa = { [name] = true }, nc = c.nc }
    if up then
        for k, v in pairs(up.props) do
            f.props[k] = v
        end
        for k in pairs(up.methods) do
            f.methods[k] = true
        end
        for k in pairs(up.events) do
            f.events[k] = true
        end
        for k in pairs(up.isa) do
            f.isa[k] = true
        end
    end
    for k, v in pairs(c.p) do
        f.props[k] = v
    end
    for k in pairs(c.m) do
        f.methods[k] = true
    end
    for k in pairs(c.e) do
        f.events[k] = true
    end
    f.events.RemovedByMock = nil
    FLAT[name] = f
    return f
end

local REC = {}
local IMT = { __rtype = "Instance" }
local METHODS, GETTERS, SETTERS = {}, {}, {}
local LAYOUTDIRTY = true
local PROPCOUNT = {}
local nextId = 0
local function recOf(inst)
    return rawget(inst, REC)
end
local function isInst(v)
    return getmetatable(v) == IMT
end
local function fullName(rec)
    local parts = {}
    while rec do
        table.insert(parts, 1, rec.p.Name or rec.cls.name)
        rec = rec.par
        if rec and rec.cls.name == "DataModel" then
            break
        end
    end
    return table.concat(parts, ".")
end
local function newInst(class)
    local cls = flat(class)
    nextId += 1
    local rec = { cls = cls, p = {}, ch = {}, id = nextId }
    local inst = setmetatable({ [REC] = rec }, IMT)
    rec.i = inst
    rec.p.Name = class
    STAT.created += 1
    return inst, rec
end
Instance = {
    new = function(class, parent)
        if CD[class] and CD[class].nc then
            error(('Unable to create an Instance of type "%s"'):format(tostring(class)), 2)
        end
        local inst = newInst(class)
        if parent ~= nil then
            inst.Parent = parent
        end
        return inst
    end,
}
local function eventOf(rec, k)
    rec.sig = rec.sig or {}
    local s = rec.sig[k]
    if not s then
        s = newSignal(k, rec)
        rec.sig[k] = s
    end
    return s
end
local function fireEvent(rec, k, ...)
    local s = rec.sig and rec.sig[k]
    if s then
        fire(s, ...)
    end
end
local function firePropSignal(rec, k)
    local s = rec.psig and rec.psig[k]
    if s then
        fire(s)
    end
    local c = rec.sig and rec.sig.Changed
    if c then
        if rec.cls.isa.ValueBase then
            if k == "Value" then
                fire(c, rec.p.Value)
            end
        else
            fire(c, k)
        end
    end
end

local function convert(pd, k, v)
    local cat, name = pd[1], pd[2]
    if cat == "Primitive" then
        if name == "bool" then
            if rawType(v) == "boolean" then
                return v
            end
        elseif name == "string" then
            if rawType(v) == "string" then
                return v
            elseif rawType(v) == "number" then
                return tostring(v)
            end
        else
            if rawType(v) == "number" then
                if v ~= v then
                    table.insert(ERRORS, { t = NOW, err = "NaN written to " .. k, tb = debug.traceback() })
                end
                if name == "int" or name == "int64" then
                    return v >= 0 and mathfloor(v) or math.ceil(v)
                end
                return v
            elseif rawType(v) == "string" and tonumber(v) then
                return tonumber(v)
            end
        end
    elseif cat == "Enum" then
        if typeof(v) == "EnumItem" and v.EnumType_ == name then
            return v
        end
        if rawType(v) == "string" and ENUMDATA[name] then
            local item = rawget(Enum[name], "_i")[v]
            if item then
                return item
            end
        end
        if rawType(v) == "number" then
            local item = Enum[name]:FromValue(v)
            if item then
                return item
            end
        end
    elseif cat == "Class" then
        if v == nil or isInst(v) then
            return v
        end
    elseif cat == "Callback" then
        if v == nil or rawType(v) == "function" then
            return v
        end
    else
        local want = name
        if want == "ContentId" or want == "ProtectedString" or want == "BinaryString" then
            if rawType(v) == "string" then
                return v
            end
        elseif typeof(v) == want then
            if
                want == "UDim2"
                and (
                    v.X.Scale ~= v.X.Scale
                    or v.X.Offset ~= v.X.Offset
                    or v.Y.Scale ~= v.Y.Scale
                    or v.Y.Offset ~= v.Y.Offset
                )
            then
                table.insert(ERRORS, { t = NOW, err = "NaN written to " .. k, tb = debug.traceback() })
            end
            return v
        end
    end
    error(("Unable to assign property %s. %s expected, got %s"):format(k, name, typeof(v)), 3)
end

local LAYOUTPROPS = {}
for w in
    string.gmatch(
        "Size Position AnchorPoint AutomaticSize AutomaticCanvasSize CanvasSize Visible Text TextSize Font FontFace TextWrapped RichText LineHeight LayoutOrder Padding PaddingTop PaddingBottom PaddingLeft PaddingRight Scale FillDirection HorizontalAlignment VerticalAlignment SortOrder CellSize CellPadding FillDirectionMaxCells ViewportSize CanvasPosition TextScaled MaxTextSize MinTextSize AspectRatio MinSize MaxSize Wraps HorizontalFlex VerticalFlex ItemLineAlignment IgnoreGuiInset FlexMode PlaceholderText",
        "%S+"
    )
do
    LAYOUTPROPS[w] = true
end

local function descendantsOf(rec, out)
    for _, c in ipairs(rec.ch) do
        table.insert(out, c)
        descendantsOf(c, out)
    end
    return out
end
local function setParent(rec, parentInst)
    local new = parentInst and recOf(parentInst) or nil
    local old = rec.par
    if old == new then
        return
    end
    if rec.dead and new then
        error(
            ("The Parent property of %s is locked, current parent: NULL, new parent %s"):format(rec.p.Name, new.p.Name),
            3
        )
    end
    local up = new
    while up do
        if up == rec then
            error(
                ("Attempt to set parent of %s to %s would result in circular reference"):format(
                    fullName(rec),
                    fullName(new)
                ),
                3
            )
        end
        up = up.par
    end
    if old then
        local a = old
        while a do
            if a.sig and a.sig.DescendantRemoving then
                fireEvent(a, "DescendantRemoving", rec.i)
                for _, d in ipairs(descendantsOf(rec, {})) do
                    fireEvent(a, "DescendantRemoving", d.i)
                end
            end
            a = a.par
        end
        local i = table.find(old.ch, rec)
        if i then
            table.remove(old.ch, i)
        end
        old.byName = nil
        fireEvent(old, "ChildRemoved", rec.i)
    end
    rec.par = new
    LAYOUTDIRTY = true
    if new then
        table.insert(new.ch, rec)
        new.byName = nil
        fireEvent(new, "ChildAdded", rec.i)
        local a = new
        while a do
            if a.sig and a.sig.DescendantAdded then
                fireEvent(a, "DescendantAdded", rec.i)
                for _, d in ipairs(descendantsOf(rec, {})) do
                    fireEvent(a, "DescendantAdded", d.i)
                end
            end
            a = a.par
        end
    end
    fireEvent(rec, "AncestryChanged", rec.i, parentInst)
    if rec.psig and rec.psig.Parent then
        fire(rec.psig.Parent)
    end
end

local function findChild(rec, name)
    for _, c in ipairs(rec.ch) do
        if c.p.Name == name then
            return c
        end
    end
    return nil
end

IMT.__index = function(self, k)
    local rec = rawget(self, REC)
    local cls = rec.cls
    local pd = cls.props[k]
    if pd then
        if pd[4] ~= "" and string.find(pd[4], "x", 1, true) then
            error(("The current thread cannot access '%s' (lacking capability RobloxScript)"):format(k), 2)
        end
        local g = GETTERS[k]
        if g then
            local ok, v = g(rec)
            if ok then
                return v
            end
        end
        local v = rec.p[k]
        if v == nil then
            return pd[3]
        end
        return v
    end
    if cls.events[k] then
        return eventOf(rec, k)
    end
    if cls.methods[k] then
        local m = METHODS[k]
        if m then
            return m
        end
        error("mock: method " .. cls.name .. ":" .. k .. " is not implemented", 2)
    end
    if k == "ClassName" then
        return cls.name
    end
    if rec.extra and rec.extra[k] ~= nil then
        return rec.extra[k]
    end
    if rawType(k) == "string" then
        local c = findChild(rec, k)
        if c then
            return c.i
        end
    end
    error(('%s is not a valid member of %s "%s"'):format(tostring(k), cls.name, fullName(rec)), 2)
end
local function rawSetProp(rec, k, v) -- engine side write: no checks
    if rec.p[k] == v then
        return
    end
    rec.p[k] = v
    if LAYOUTPROPS[k] then
        LAYOUTDIRTY = true
    end
    firePropSignal(rec, k)
end
IMT.__newindex = function(self, k, v)
    local rec = rawget(self, REC)
    local pd = rec.cls.props[k]
    if not pd then
        error(('%s is not a valid member of %s "%s"'):format(tostring(k), rec.cls.name, fullName(rec)), 2)
    end
    if string.find(pd[4], "[rxw]") then
        if string.find(pd[4], "r", 1, true) then
            error(("Unable to assign property %s. Property is read only"):format(k), 2)
        end
        error(("The current thread cannot write '%s' (lacking capability)"):format(k), 2)
    end
    if k == "Parent" then
        if v ~= nil and not isInst(v) then
            error(("invalid argument #3 (Instance expected, got %s)"):format(typeof(v)), 2)
        end
        return setParent(rec, v)
    end
    v = convert(pd, k, v)
    STAT.propSets += 1
    if COUNTPROPS then
        PROPCOUNT[k] = (PROPCOUNT[k] or 0) + 1
    end
    local setter = SETTERS[k]
    if setter and setter(rec, v) then
        return
    end
    local old = rec.p[k]
    if old == nil then
        old = pd[3]
    end
    if old == v then
        rec.p[k] = v
        return
    end
    rec.p[k] = v
    if k == "Name" and rec.par then
        rec.par.byName = nil
    end
    if LAYOUTPROPS[k] then
        LAYOUTDIRTY = true
    end
    firePropSignal(rec, k)
end
IMT.__tostring = function(self)
    return rawget(self, REC).p.Name
end
IMT.__eq = function(a, b)
    return rawequal(a, b)
end

-- ============================ Instance methods =============================
local function destroyRec(rec)
    if rec.dead then
        return
    end
    fireEvent(rec, "Destroying")
    setParent(rec, nil)
    rec.dead = true
    STAT.destroyed += 1
    for _, c in ipairs(table.clone(rec.ch)) do
        destroyRec(c)
    end
    for _, t in ipairs({ rec.sig or {}, rec.psig or {}, rec.asig or {} }) do
        for _, s in pairs(t) do
            for _, c in ipairs(table.clone(s.h)) do
                disconnect(c)
            end
        end
    end
    if rec.tw then
        for _, t in pairs(rec.tw) do
            t.gone = true
        end
    end
end
local function M(names, fn)
    for n in string.gmatch(names, "%S+") do
        METHODS[n] = fn
    end
end
local function R(self, m)
    if not isInst(self) then
        error(("Expected ':' not '.' calling member function %s"):format(m), 3)
    end
    return rawget(self, REC)
end
M("Destroy destroy", function(self)
    destroyRec(R(self, "Destroy"))
end)
M("Remove remove", function(self)
    setParent(R(self, "Remove"), nil)
end)
M("ClearAllChildren", function(self)
    for _, c in ipairs(table.clone(R(self, "ClearAllChildren").ch)) do
        destroyRec(c)
    end
end)
M("IsA isA", function(self, c)
    argcheck("IsA", 1, c, "string")
    return R(self, "IsA").cls.isa[c] == true
end)
M("GetChildren children getChildren", function(self)
    local o = {}
    for i, c in ipairs(R(self, "GetChildren").ch) do
        o[i] = c.i
    end
    return o
end)
M("GetDescendants", function(self)
    local o = descendantsOf(R(self, "GetDescendants"), {})
    for i, c in ipairs(o) do
        o[i] = c.i
    end
    return o
end)
M("FindFirstChild findFirstChild", function(self, n, rec2)
    local rec = R(self, "FindFirstChild")
    if n == nil then
        error("Argument 1 missing or nil", 2)
    end
    n = tostring(n)
    local c = findChild(rec, n)
    if c then
        return c.i
    end
    if rec2 then
        for _, d in ipairs(descendantsOf(rec, {})) do
            if d.p.Name == n then
                return d.i
            end
        end
    end
    return nil
end)
M("FindFirstChildOfClass", function(self, n)
    for _, c in ipairs(R(self, "FindFirstChildOfClass").ch) do
        if c.cls.name == n then
            return c.i
        end
    end
    return nil
end)
M("FindFirstChildWhichIsA", function(self, n, deep)
    local rec = R(self, "FindFirstChildWhichIsA")
    for _, c in ipairs(rec.ch) do
        if c.cls.isa[n] then
            return c.i
        end
    end
    if deep then
        for _, c in ipairs(descendantsOf(rec, {})) do
            if c.cls.isa[n] then
                return c.i
            end
        end
    end
    return nil
end)
M("FindFirstAncestor", function(self, n)
    local r = R(self, "FindFirstAncestor").par
    while r do
        if r.p.Name == n then
            return r.i
        end
        r = r.par
    end
    return nil
end)
M("FindFirstAncestorOfClass FindFirstAncestorWhichIsA", function(self, n)
    local r = R(self, "FindFirstAncestorOfClass").par
    while r do
        if r.cls.isa[n] then
            return r.i
        end
        r = r.par
    end
    return nil
end)
M("IsDescendantOf isDescendantOf", function(self, o)
    local r = R(self, "IsDescendantOf").par
    local t = o and recOf(o)
    while r do
        if r == t then
            return true
        end
        r = r.par
    end
    return false
end)
M("IsAncestorOf", function(self, o)
    local t = R(self, "IsAncestorOf")
    local r = recOf(o).par
    while r do
        if r == t then
            return true
        end
        r = r.par
    end
    return false
end)
M("GetFullName", function(self)
    return fullName(R(self, "GetFullName"))
end)
M("WaitForChild", function(self, n, timeout)
    local rec = R(self, "WaitForChild")
    local start = NOW
    while true do
        local c = findChild(rec, tostring(n))
        if c then
            return c.i
        end
        if timeout and NOW - start >= timeout then
            return nil
        end
        if not timeout and NOW - start > 5 and not rec.warned then
            rec.warned = true
            note(
                "Warning",
                "Infinite yield possible on '" .. fullName(rec) .. ':WaitForChild("' .. tostring(n) .. "\")'"
            )
        end
        task.wait()
    end
end)
M("Clone clone", function(self)
    local function copy(rec)
        local inst, r = newInst(rec.cls.name)
        for k, v in pairs(rec.p) do
            r.p[k] = v
        end
        if rec.attr then
            r.attr = table.clone(rec.attr)
        end
        if rec.extra then
            r.extra = rec.extra
        end
        for _, c in ipairs(rec.ch) do
            local ci, cr = copy(c)
            cr.par = r
            table.insert(r.ch, cr)
        end
        return inst, r
    end
    return (copy(R(self, "Clone")))
end)
M("GetPropertyChangedSignal", function(self, k)
    local rec = R(self, "GetPropertyChangedSignal")
    if not rec.cls.props[k] then
        error(tostring(k) .. " is not a valid property name.", 2)
    end
    rec.psig = rec.psig or {}
    local s = rec.psig[k]
    if not s then
        s = newSignal("Changed:" .. k, rec)
        rec.psig[k] = s
    end
    return s
end)
M("SetAttribute", function(self, k, v)
    local rec = R(self, "SetAttribute")
    rec.attr = rec.attr or {}
    if rec.attr[k] == v then
        return
    end
    if rawType(v) == "table" and getmetatable(v) == nil then
        error("Attribute value type table is not supported", 2)
    end
    rec.attr[k] = v
    if rec.asig and rec.asig[k] then
        fire(rec.asig[k])
    end
    fireEvent(rec, "AttributeChanged", k)
end)
M("GetAttribute", function(self, k)
    local a = R(self, "GetAttribute").attr
    return a and a[k]
end)
M("GetAttributes", function(self)
    return table.clone(R(self, "GetAttributes").attr or {})
end)
M("GetAttributeChangedSignal", function(self, k)
    local rec = R(self, "GetAttributeChangedSignal")
    rec.asig = rec.asig or {}
    rec.asig[k] = rec.asig[k] or newSignal("attr", rec)
    return rec.asig[k]
end)
M("GetDebugId", function(self)
    return tostring(R(self, "GetDebugId").id)
end)
M("HasTag", function()
    return false
end)

-- ============================ text measuring and layout =============================
local FONTOF = {
    GothamMedium = "GothamMedium",
    Gotham = "GothamMedium",
    GothamBold = "GothamBold",
    GothamBlack = "GothamBlack",
    GothamSemibold = "GothamBold",
}
local FSCALE = {
    Ubuntu = 0.88,
    Code = 0.95,
    SourceSans = 0.8,
    SourceSansBold = 0.8,
    SourceSansSemibold = 0.8,
    BuilderSansBold = 0.86,
    BuilderSansExtraBold = 0.88,
    BuilderSansMedium = 0.86,
    BuilderSans = 0.86,
}
local function fontOf(item)
    return FONTS[FONTOF[item.Name] or "GothamMedium"], FSCALE[item.Name] or 1
end
local widthCache = {}
local function textWidth(text, font, size)
    local key = font.Name .. "|" .. size .. "|" .. text
    local w = widthCache[key]
    if w then
        return w
    end
    local f, fs = fontOf(font)
    local em = size / (f.asc + f.desc) * fs
    w = 0
    for _, code in utf8.codes(text) do
        w += (f.w[code] or 0.7)
    end
    w *= em
    widthCache[key] = w
    return w
end
local function plain(rec, text)
    if rec.p.RichText then
        return (text:gsub("<[^>]->", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
    end
    return text
end
local function P(rec, k)
    local v = rec.p[k]
    if v == nil then
        local pd = rec.cls.props[k]
        return pd and pd[3]
    end
    return v
end
local function wrapLines(text, font, size, width)
    local lines = {}
    for _, para in ipairs(string.split(text, "\n")) do
        local line = ""
        for word in string.gmatch(para, "%s*%S+") do
            local try = line .. word
            if line ~= "" and textWidth(try, font, size) > width + 0.01 then
                table.insert(lines, line)
                line = (word:gsub("^%s+", ""))
            else
                line = try
            end
            while textWidth(line, font, size) > width and #line > 1 and not string.find(line, "%s") do -- a word longer than the line breaks
                local cut = #line
                while cut > 1 and textWidth(string.sub(line, 1, cut), font, size) > width do
                    cut -= 1
                end
                table.insert(lines, string.sub(line, 1, cut))
                line = string.sub(line, cut + 1)
            end
        end
        table.insert(lines, line)
    end
    return lines
end
local function textBounds(rec, width)
    local text = plain(rec, P(rec, "Text"))
    if rec.cls.name == "TextBox" and text == "" then
        text = P(rec, "PlaceholderText")
    end
    if text == "" then
        return 0, 0, { "" }
    end
    local font, size = P(rec, "Font"), P(rec, "TextSize")
    local lines
    if P(rec, "TextWrapped") and width then
        lines = wrapLines(text, font, size, width)
    else
        lines = string.split(text, "\n")
    end
    local w = 0
    for _, l in ipairs(lines) do
        w = mathmax(w, textWidth(l, font, size))
    end
    return math.ceil(w), math.ceil(#lines * size * P(rec, "LineHeight")), lines
end

local layoutSelf
local function childOfClass(rec, n)
    for _, c in ipairs(rec.ch) do
        if c.cls.name == n then
            return c
        end
    end
    return nil
end
local function padOf(rec, w, h)
    local p = childOfClass(rec, "UIPadding")
    if not p then
        return 0, 0, 0, 0
    end
    local l, r, t, b = P(p, "PaddingLeft"), P(p, "PaddingRight"), P(p, "PaddingTop"), P(p, "PaddingBottom")
    return l.Scale * w + l.Offset, r.Scale * w + r.Offset, t.Scale * h + t.Offset, b.Scale * h + b.Offset
end
local function guiChildren(rec)
    local o = {}
    for _, c in ipairs(rec.ch) do
        if c.cls.isa.GuiObject and P(c, "Visible") then
            table.insert(o, c)
        end
    end
    return o
end
local function sorted(rec, layout)
    local list = guiChildren(rec)
    if P(layout, "SortOrder").Name == "LayoutOrder" then
        for i, c in ipairs(list) do
            c.ix = i
        end
        table.sort(list, function(a, b)
            local x, y = P(a, "LayoutOrder"), P(b, "LayoutOrder")
            if x ~= y then
                return x < y
            end
            return a.ix < b.ix
        end)
    else
        table.sort(list, function(a, b)
            if a.p.Name ~= b.p.Name then
                return a.p.Name < b.p.Name
            end
            return a.id < b.id
        end)
    end
    return list
end
local sizeOf
-- content size of `rec` given its own size (w, h): widest / tallest extents incl. padding
local function contentSize(rec, w, h)
    local pl, pr, pt, pb = padOf(rec, w, h)
    local iw, ih = mathmax(w - pl - pr, 0), mathmax(h - pt - pb, 0)
    local cw, ch = 0, 0
    if rec.cls.props.TextSize then
        local auto = P(rec, "AutomaticSize").Name
        local tw, th =
            textBounds(rec, auto ~= "X" and auto ~= "XY" and iw or (P(rec, "TextWrapped") and mathmax(iw, 1e9) or nil))
        cw, ch = tw, th
    end
    local list, grid = childOfClass(rec, "UIListLayout"), childOfClass(rec, "UIGridLayout")
    if list then
        local kids = sorted(rec, list)
        local vertical = P(list, "FillDirection").Name == "Vertical"
        local gapU = P(list, "Padding")
        local gap = gapU.Scale * (vertical and ih or iw) + gapU.Offset
        local main, cross = 0, 0
        for i, c in ipairs(kids) do
            local s = childOfClass(c, "UIScale")
            local u = s and P(s, "Scale") or 1
            local x, y = sizeOf(c, iw, ih)
            x, y = x * u, y * u
            if vertical then
                main += y
                cross = mathmax(cross, x)
            else
                main += x
                cross = mathmax(cross, y)
            end
            if i > 1 then
                main += gap
            end
        end
        if vertical then
            cw, ch = mathmax(cw, cross), mathmax(ch, main)
        else
            cw, ch = mathmax(cw, main), mathmax(ch, cross)
        end
    elseif grid then
        local kids = sorted(rec, grid)
        local cs, cp = P(grid, "CellSize"), P(grid, "CellPadding")
        local x, y = cs.X.Scale * iw + cs.X.Offset, cs.Y.Scale * ih + cs.Y.Offset
        local gx, gy = cp.X.Scale * iw + cp.X.Offset, cp.Y.Scale * ih + cp.Y.Offset
        local per = mathmax(1, mathfloor((iw + gx) / (x + gx) + 1e-6))
        local maxCells = P(grid, "FillDirectionMaxCells")
        if maxCells > 0 then
            per = mathmin(per, maxCells)
        end
        local rows = math.ceil(#kids / per)
        cw, ch = mathmax(cw, mathmin(#kids, per) * (x + gx) - gx), mathmax(ch, rows * (y + gy) - gy)
    else
        for _, c in ipairs(guiChildren(rec)) do
            local x, y = sizeOf(c, iw, ih)
            local pos, an = P(c, "Position"), P(c, "AnchorPoint")
            cw = mathmax(cw, pos.X.Scale * iw + pos.X.Offset + x * (1 - an.X))
            ch = mathmax(ch, pos.Y.Scale * ih + pos.Y.Offset + y * (1 - an.Y))
        end
    end
    return cw + pl + pr, ch + pt + pb
end
function sizeOf(rec, pw, ph)
    local s = P(rec, "Size")
    local w, h = s.X.Scale * pw + s.X.Offset, s.Y.Scale * ph + s.Y.Offset
    local auto = P(rec, "AutomaticSize").Name
    if auto ~= "None" then
        local cw, ch = contentSize(rec, w, h)
        if auto == "X" or auto == "XY" then
            w = mathmax(w, cw)
        end
        if auto == "Y" or auto == "XY" then
            if auto == "XY" then
                local _
                _, ch = contentSize(rec, w, h)
            end
            h = mathmax(h, ch)
        end
    end
    local con = childOfClass(rec, "UISizeConstraint")
    if con then
        local mn, mx = P(con, "MinSize"), P(con, "MaxSize")
        w = mathmax(w, mn.X)
        h = mathmax(h, mn.Y)
        if mx then
            w = mathmin(w, mx.X)
            h = mathmin(h, mx.Y)
        end
    end
    local ar = childOfClass(rec, "UIAspectRatioConstraint")
    if ar then
        local a = P(ar, "AspectRatio")
        if w / h > a then
            w = h * a
        else
            h = w / a
        end
    end
    return w, h
end
local pendingSize = {}
local function setAbs(rec, x, y, w, h)
    if rec.ax ~= x or rec.ay ~= y then
        if rec.psig and rec.psig.AbsolutePosition then
            pendingSize[rec] = (pendingSize[rec] or 0) + 1
            rec.movedP = true
        end
        rec.ax, rec.ay = x, y
    end
    if rec.aw ~= w or rec.ah ~= h then
        if rec.psig and rec.psig.AbsoluteSize then
            pendingSize[rec] = (pendingSize[rec] or 0) + 1
            rec.movedS = true
        end
        rec.aw, rec.ah = w, h
    end
end
local placeChildren
local function place(rec, w, h, x, y, S) -- unscaled size, absolute position, cumulative scale incl. own
    setAbs(rec, x, y, w * S, h * S)
    rec.S, rec.w, rec.h = S, w, h
    placeChildren(rec, w, h, x, y, S)
end
local function ownScale(rec)
    local s = childOfClass(rec, "UIScale")
    return s and P(s, "Scale") or 1
end
function placeChildren(rec, w, h, x, y, S)
    if #rec.ch == 0 then
        return
    end
    local pl, pr, pt, pb = padOf(rec, w, h)
    local iw, ih = mathmax(w - pl - pr, 0), mathmax(h - pt - pb, 0)
    local ox, oy = x + pl * S, y + pt * S
    if rec.cls.isa.ScrollingFrame then
        local cs = P(rec, "CanvasSize")
        local cw, ch = cs.X.Scale * w + cs.X.Offset, cs.Y.Scale * h + cs.Y.Offset
        local auto = P(rec, "AutomaticCanvasSize").Name
        if auto ~= "None" then
            local mw, mh = contentSize(rec, w, h)
            if auto == "X" or auto == "XY" then
                cw = mathmax(cw, mw)
            end
            if auto == "Y" or auto == "XY" then
                ch = mathmax(ch, mh)
            end
        end
        rec.canvasW, rec.canvasH = mathmax(cw, w) * S, mathmax(ch, h) * S
        rec.contentH = ch * S
        local cp = P(rec, "CanvasPosition")
        local mx, my = mathmax(0, rec.canvasW - w * S), mathmax(0, rec.canvasH - h * S)
        local px, py = math.clamp(cp.X, 0, mx), math.clamp(cp.Y, 0, my)
        if px ~= cp.X or py ~= cp.Y then
            rec.p.CanvasPosition = V2(px, py)
        end
        ox -= px
        oy -= py
        iw = mathmax(iw, cw - pl - pr)
        ih = mathmax(ih, ch - pt - pb)
    end
    local list, grid = childOfClass(rec, "UIListLayout"), childOfClass(rec, "UIGridLayout")
    if list then
        local kids = sorted(rec, list)
        local vertical = P(list, "FillDirection").Name == "Vertical"
        local gapU = P(list, "Padding")
        local gap = gapU.Scale * (vertical and ih or iw) + gapU.Offset
        local sizes, total, cross = {}, 0, 0
        for i, c in ipairs(kids) do
            local cw, ch = sizeOf(c, iw, ih)
            local u = ownScale(c)
            sizes[i] = { cw, ch, u }
            total += (vertical and ch or cw) * u + (i > 1 and gap or 0)
            cross = mathmax(cross, (vertical and cw or ch) * u)
        end
        list.cx, list.cy = (vertical and cross or total) * S, (vertical and total or cross) * S
        local ha, va = P(list, "HorizontalAlignment").Name, P(list, "VerticalAlignment").Name
        local fx = ha == "Center" and 0.5 or (ha == "Right" and 1 or 0)
        local fy = va == "Center" and 0.5 or (va == "Bottom" and 1 or 0)
        local at = vertical and (ih - total) * fy or (iw - total) * fx
        for i, c in ipairs(kids) do
            local cw, ch, u = sizes[i][1], sizes[i][2], sizes[i][3]
            local dx, dy
            if vertical then
                dx, dy = (iw - cw * u) * fx, at
                at += ch * u + gap
            else
                dx, dy = at, (ih - ch * u) * fy
                at += cw * u + gap
            end
            place(c, cw, ch, ox + dx * S, oy + dy * S, S * u)
        end
        for _, c in ipairs(rec.ch) do
            if c.cls.isa.GuiObject and not P(c, "Visible") then
                local cw, ch = sizeOf(c, iw, ih)
                c.S = S
                c.aw, c.ah, c.w, c.h = cw * S, ch * S, cw, ch
            end
        end
    elseif grid then
        local kids = sorted(rec, grid)
        local cs, cp = P(grid, "CellSize"), P(grid, "CellPadding")
        local cw, ch = cs.X.Scale * iw + cs.X.Offset, cs.Y.Scale * ih + cs.Y.Offset
        local gx, gy = cp.X.Scale * iw + cp.X.Offset, cp.Y.Scale * ih + cp.Y.Offset
        local per = mathmax(1, mathfloor((iw + gx) / (cw + gx) + 1e-6))
        local maxCells = P(grid, "FillDirectionMaxCells")
        if maxCells > 0 then
            per = mathmin(per, maxCells)
        end
        local rows = math.ceil(#kids / per)
        grid.cx, grid.cy = (mathmin(#kids, per) * (cw + gx) - gx) * S, (rows * (ch + gy) - gy) * S
        local ha = P(grid, "HorizontalAlignment").Name
        local used = mathmin(#kids, per) * (cw + gx) - gx
        local sx = ha == "Center" and (iw - used) / 2 or (ha == "Right" and iw - used or 0)
        for i, c in ipairs(kids) do
            local col, row = (i - 1) % per, mathfloor((i - 1) / per)
            place(c, cw, ch, ox + (sx + col * (cw + gx)) * S, oy + row * (ch + gy) * S, S * ownScale(c))
        end
    else
        for _, c in ipairs(rec.ch) do
            if c.cls.isa.GuiObject then
                local cw, ch = sizeOf(c, iw, ih)
                local u = ownScale(c)
                local pos, an = P(c, "Position"), P(c, "AnchorPoint")
                local cx = ox + (pos.X.Scale * iw + pos.X.Offset - an.X * cw * u) * S
                local cy = oy + (pos.Y.Scale * ih + pos.Y.Offset - an.Y * ch * u) * S
                place(c, cw, ch, cx, cy, S * u)
            end
        end
    end
end
local VIEW = V2(VIEWX or 1280, VIEWY or 720)
local screenGuis = {}
local inLayout = false
local GUIROOTS = {}
local function layoutAll()
    if not LAYOUTDIRTY or inLayout then
        return
    end
    inLayout = true
    LAYOUTDIRTY = false
    STAT.layouts += 1
    for _, root in ipairs(GUIROOTS) do
        for _, g in ipairs(root.ch) do
            if g.cls.isa.LayerCollector and P(g, "Enabled") then
                -- absolute positions count from below the top bar (36 px), as in the engine
                local full = P(g, "IgnoreGuiInset")
                setAbs(g, 0, full and -36 or 0, VIEW.X, full and VIEW.Y or VIEW.Y - 36)
                placeChildren(g, VIEW.X, full and VIEW.Y or VIEW.Y - 36, 0, full and -36 or 0, 1)
            end
        end
    end
    inLayout = false
end
local function fireLayoutSignals()
    local guard = 0
    while next(pendingSize) and guard < 10 do
        guard += 1
        local list = pendingSize
        pendingSize = {}
        for rec in pairs(list) do
            if rec.movedP then
                rec.movedP = nil
                if rec.psig and rec.psig.AbsolutePosition then
                    fire(rec.psig.AbsolutePosition)
                end
            end
            if rec.movedS then
                rec.movedS = nil
                if rec.psig and rec.psig.AbsoluteSize then
                    fire(rec.psig.AbsoluteSize)
                end
            end
        end
        layoutAll()
    end
end
local function G(names, fn)
    for n in string.gmatch(names, "%S+") do
        GETTERS[n] = fn
    end
end
G("AbsolutePosition", function(rec)
    if rec.cls.isa.GuiBase2d then
        layoutAll()
        return true, V2(rec.ax or 0, rec.ay or 0)
    end
end)
G("AbsoluteSize", function(rec)
    if rec.cls.isa.GuiBase2d then
        layoutAll()
        return true, V2(rec.aw or 0, rec.ah or 0)
    end
end)
G("AbsoluteRotation", function(rec)
    local a, r = 0, rec
    while r and r.cls.isa.GuiObject do
        a += P(r, "Rotation")
        r = r.par
    end
    return true, a
end)
G("AbsoluteCanvasSize", function(rec)
    layoutAll()
    return true, V2(rec.canvasW or rec.aw or 0, rec.canvasH or rec.ah or 0)
end)
G("AbsoluteWindowSize", function(rec)
    layoutAll()
    return true, V2(rec.aw or 0, rec.ah or 0)
end)
G("AbsoluteContentSize", function(rec)
    layoutAll()
    return true, V2(rec.cx or 0, rec.cy or 0)
end)
G("TextBounds", function(rec)
    layoutAll()
    local w, h = textBounds(rec, rec.w or 1e9)
    local S = rec.S or 1
    return true, V2(w * S, h * S)
end)
G("ContentText", function(rec)
    return true, plain(rec, P(rec, "Text"))
end)
G("TextFits", function(rec)
    layoutAll()
    local w, h = textBounds(rec, rec.w or 1e9)
    return true, w <= (rec.w or 0) + 0.5 and h <= (rec.h or 0) + 0.5
end)
G("Parent", function(rec)
    return true, rec.par and rec.par.i or nil
end)
G("ClassName", function(rec)
    return true, rec.cls.name
end)
