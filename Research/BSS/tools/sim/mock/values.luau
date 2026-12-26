--[[
    mock/values.luau
    Roblox's data types: Vector2, Vector3, CFrame, UDim, UDim2, Rect, Color3, the sequences, Enum,
    TweenInfo, RaycastParams, Random ... with their operators and their complaints.
    A piece of one long program, see run.py.
]]

local rawType, rawTypeof = type, typeof
local rawClock, rawTime = os.clock, os.time
local realprint = print
getfenv(1) -- turns the "safe env" off: overridden globals (type, typeof, os ...) are used everywhere
local TYPENAME = setmetatable({}, { __mode = "k" }) -- metatable -> roblox type name
local function f32(x)
    return (string.unpack("f", string.pack("f", x)))
end
local mathfloor, mathmax, mathmin, mathabs, mathsqrt = math.floor, math.max, math.min, math.abs, math.sqrt

function typeof(v)
    local mt = getmetatable(v)
    if mt ~= nil and rawType(mt) == "table" then
        local n = rawget(mt, "__rtype")
        if n then
            return n
        end
    end
    return rawTypeof(v)
end
function type(v)
    local mt = getmetatable(v)
    if mt ~= nil and rawType(mt) == "table" and rawget(mt, "__rtype") then
        return "userdata"
    end
    return rawType(v)
end
local function argcheck(fnname, i, v, want)
    if rawType(v) ~= want then
        error(("invalid argument #%d to '%s' (%s expected, got %s)"):format(i, fnname, want, typeof(v)), 3)
    end
end
local function valueType(name, props, methods, meta)
    local mt = meta or {}
    mt.__rtype = name
    mt.__index = function(self, k)
        local m = methods[k]
        if m then
            return m
        end
        local p = props[k]
        if p then
            return p(self)
        end
        error(("%s is not a valid member of %s"):format(tostring(k), name), 2)
    end
    mt.__newindex = function(_, k)
        error(("%s cannot be assigned to"):format(tostring(k)), 2)
    end
    return mt
end
local function num(v, what)
    if rawType(v) ~= "number" then
        if v == nil then
            return 0
        end
        error(("Unable to cast %s to float (%s)"):format(typeof(v), what or "?"), 3)
    end
    return v
end

-- Vector2 -----------------------------------------------------------------
local V2MT
local function V2(x, y)
    return setmetatable({ X = num(x, "Vector2.new"), Y = num(y, "Vector2.new") }, V2MT)
end
V2MT = valueType("Vector2", {
    Magnitude = function(s)
        return mathsqrt(s.X * s.X + s.Y * s.Y)
    end,
    Unit = function(s)
        local m = mathsqrt(s.X * s.X + s.Y * s.Y)
        return V2(s.X / m, s.Y / m)
    end,
    x = function(s)
        return s.X
    end,
    y = function(s)
        return s.Y
    end,
}, {
    Dot = function(a, b)
        return a.X * b.X + a.Y * b.Y
    end,
    Cross = function(a, b)
        return a.X * b.Y - a.Y * b.X
    end,
    Lerp = function(a, b, t)
        return V2(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t)
    end,
    Abs = function(a)
        return V2(mathabs(a.X), mathabs(a.Y))
    end,
    Max = function(a, b)
        return V2(mathmax(a.X, b.X), mathmax(a.Y, b.Y))
    end,
    Min = function(a, b)
        return V2(mathmin(a.X, b.X), mathmin(a.Y, b.Y))
    end,
}, {
    __add = function(a, b)
        return V2(a.X + b.X, a.Y + b.Y)
    end,
    __sub = function(a, b)
        return V2(a.X - b.X, a.Y - b.Y)
    end,
    __unm = function(a)
        return V2(-a.X, -a.Y)
    end,
    __mul = function(a, b)
        if rawType(a) == "number" then
            return V2(a * b.X, a * b.Y)
        elseif rawType(b) == "number" then
            return V2(a.X * b, a.Y * b)
        end
        return V2(a.X * b.X, a.Y * b.Y)
    end,
    __div = function(a, b)
        if rawType(b) == "number" then
            return V2(a.X / b, a.Y / b)
        elseif rawType(a) == "number" then
            return V2(a / b.X, a / b.Y)
        end
        return V2(a.X / b.X, a.Y / b.Y)
    end,
    __eq = function(a, b)
        return a.X == b.X and a.Y == b.Y
    end,
    __tostring = function(a)
        return ("%g, %g"):format(a.X, a.Y)
    end,
})
Vector2 = {
    new = function(x, y)
        return V2(x or 0, y or 0)
    end,
    zero = V2(0, 0),
    one = V2(1, 1),
    xAxis = V2(1, 0),
    yAxis = V2(0, 1),
}

-- Vector3 -----------------------------------------------------------------
local V3MT
local function V3(x, y, z)
    return setmetatable({ X = x, Y = y, Z = z }, V3MT)
end
local function wantV3(v, what)
    if getmetatable(v) ~= V3MT then
        error(("invalid argument #2 to '%s' (Vector3 expected, got %s)"):format(what, typeof(v)), 3)
    end
    return v
end
V3MT = valueType("Vector3", {
    Magnitude = function(s)
        return mathsqrt(s.X * s.X + s.Y * s.Y + s.Z * s.Z)
    end,
    Unit = function(s)
        local m = mathsqrt(s.X * s.X + s.Y * s.Y + s.Z * s.Z)
        return V3(s.X / m, s.Y / m, s.Z / m)
    end,
    x = function(s)
        return s.X
    end,
    y = function(s)
        return s.Y
    end,
    z = function(s)
        return s.Z
    end,
}, {
    Dot = function(a, b)
        wantV3(b, "Dot")
        return a.X * b.X + a.Y * b.Y + a.Z * b.Z
    end,
    Cross = function(a, b)
        return V3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
    end,
    Lerp = function(a, b, t)
        return V3(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t)
    end,
    FuzzyEq = function(a, b, e)
        return (a - b).Magnitude <= (e or 1e-5)
    end,
    Abs = function(a)
        return V3(mathabs(a.X), mathabs(a.Y), mathabs(a.Z))
    end,
    Max = function(a, b)
        return V3(mathmax(a.X, b.X), mathmax(a.Y, b.Y), mathmax(a.Z, b.Z))
    end,
    Min = function(a, b)
        return V3(mathmin(a.X, b.X), mathmin(a.Y, b.Y), mathmin(a.Z, b.Z))
    end,
}, {
    __add = function(a, b)
        wantV3(a, "add")
        wantV3(b, "add")
        return V3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
    end,
    __sub = function(a, b)
        wantV3(a, "sub")
        wantV3(b, "sub")
        return V3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
    end,
    __unm = function(a)
        return V3(-a.X, -a.Y, -a.Z)
    end,
    __mul = function(a, b)
        if rawType(a) == "number" then
            return V3(a * b.X, a * b.Y, a * b.Z)
        elseif rawType(b) == "number" then
            return V3(a.X * b, a.Y * b, a.Z * b)
        end
        wantV3(b, "mul")
        return V3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
    end,
    __div = function(a, b)
        if rawType(b) == "number" then
            return V3(a.X / b, a.Y / b, a.Z / b)
        elseif rawType(a) == "number" then
            return V3(a / b.X, a / b.Y, a / b.Z)
        end
        return V3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
    end,
    __eq = function(a, b)
        return a.X == b.X and a.Y == b.Y and a.Z == b.Z
    end,
    __tostring = function(a)
        return ("%g, %g, %g"):format(a.X, a.Y, a.Z)
    end,
})
Vector3 = {
    new = function(x, y, z)
        return V3(num(x, "Vector3.new"), num(y, "Vector3.new"), num(z, "Vector3.new"))
    end,
    zero = V3(0, 0, 0),
    one = V3(1, 1, 1),
    xAxis = V3(1, 0, 0),
    yAxis = V3(0, 1, 0),
    zAxis = V3(0, 0, 1),
}

-- CFrame: X,Y,Z + rows of the rotation matrix -------------------------------------
local CFMT
local function CFraw(x, y, z, a, b, c, d, e, f, g, h, i)
    return setmetatable({ X = x, Y = y, Z = z, r = { a, b, c, d, e, f, g, h, i } }, CFMT)
end
local function CF(x, y, z)
    return CFraw(x or 0, y or 0, z or 0, 1, 0, 0, 0, 1, 0, 0, 0, 1)
end
local function cfLookAt(at, to, up)
    local back = at - to
    if back.Magnitude < 1e-9 then
        return CF(at.X, at.Y, at.Z)
    end
    back = back.Unit
    up = up or V3(0, 1, 0)
    local right = up:Cross(back)
    if right.Magnitude < 1e-6 then
        right = V3(1, 0, 0)
    else
        right = right.Unit
    end
    local u = back:Cross(right)
    return CFraw(at.X, at.Y, at.Z, right.X, u.X, back.X, right.Y, u.Y, back.Y, right.Z, u.Z, back.Z)
end
local function cfMul(p, q)
    local a, b = p.r, q.r
    local r = {}
    for row = 0, 2 do
        for col = 1, 3 do
            r[row * 3 + col] = a[row * 3 + 1] * b[col] + a[row * 3 + 2] * b[3 + col] + a[row * 3 + 3] * b[6 + col]
        end
    end
    return CFraw(
        p.X + a[1] * q.X + a[2] * q.Y + a[3] * q.Z,
        p.Y + a[4] * q.X + a[5] * q.Y + a[6] * q.Z,
        p.Z + a[7] * q.X + a[8] * q.Y + a[9] * q.Z,
        table.unpack(r)
    )
end
local function rot(s, v)
    local a = s.r
    return V3(
        a[1] * v.X + a[2] * v.Y + a[3] * v.Z,
        a[4] * v.X + a[5] * v.Y + a[6] * v.Z,
        a[7] * v.X + a[8] * v.Y + a[9] * v.Z
    )
end
local function irot(s, v)
    local a = s.r
    return V3(
        a[1] * v.X + a[4] * v.Y + a[7] * v.Z,
        a[2] * v.X + a[5] * v.Y + a[8] * v.Z,
        a[3] * v.X + a[6] * v.Y + a[9] * v.Z
    )
end
local function cfEulerXYZ(rx, ry, rz)
    local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    local X = CFraw(0, 0, 0, 1, 0, 0, 0, cx, -sx, 0, sx, cx)
    local Y = CFraw(0, 0, 0, cy, 0, sy, 0, 1, 0, -sy, 0, cy)
    local Z = CFraw(0, 0, 0, cz, -sz, 0, sz, cz, 0, 0, 0, 1)
    return cfMul(cfMul(X, Y), Z)
end
local function cfEulerYXZ(rx, ry, rz)
    local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    local X = CFraw(0, 0, 0, 1, 0, 0, 0, cx, -sx, 0, sx, cx)
    local Y = CFraw(0, 0, 0, cy, 0, sy, 0, 1, 0, -sy, 0, cy)
    local Z = CFraw(0, 0, 0, cz, -sz, 0, sz, cz, 0, 0, 0, 1)
    return cfMul(cfMul(Y, X), Z)
end
local cfMethods = {
    Inverse = function(s)
        local a = s.r
        local p = irot(s, V3(-s.X, -s.Y, -s.Z))
        return CFraw(p.X, p.Y, p.Z, a[1], a[4], a[7], a[2], a[5], a[8], a[3], a[6], a[9])
    end,
    PointToWorldSpace = function(s, v)
        return rot(s, v) + V3(s.X, s.Y, s.Z)
    end,
    PointToObjectSpace = function(s, v)
        return irot(s, V3(v.X - s.X, v.Y - s.Y, v.Z - s.Z))
    end,
    VectorToWorldSpace = function(s, v)
        return rot(s, v)
    end,
    VectorToObjectSpace = function(s, v)
        return irot(s, v)
    end,
    ToWorldSpace = function(s, c)
        return cfMul(s, c)
    end,
    GetComponents = function(s)
        return s.X, s.Y, s.Z, table.unpack(s.r)
    end,
    ToOrientation = function(s)
        local a = s.r
        return math.asin(math.clamp(-a[6], -1, 1)), math.atan2(a[3], a[9]), math.atan2(a[4], a[5])
    end,
    ToEulerAnglesYXZ = function(s)
        local a = s.r
        return math.asin(math.clamp(-a[6], -1, 1)), math.atan2(a[3], a[9]), math.atan2(a[4], a[5])
    end,
    Lerp = function(s, o, t)
        local p = V3(s.X + (o.X - s.X) * t, s.Y + (o.Y - s.Y) * t, s.Z + (o.Z - s.Z) * t)
        local r = {}
        for i = 1, 9 do
            r[i] = s.r[i] + (o.r[i] - s.r[i]) * t
        end
        return CFraw(p.X, p.Y, p.Z, table.unpack(r))
    end,
}
cfMethods.ToObjectSpace = function(s, c)
    return cfMul(cfMethods.Inverse(s), c)
end
cfMethods.components = cfMethods.GetComponents
CFMT = valueType(
    "CFrame",
    {
        Position = function(s)
            return V3(s.X, s.Y, s.Z)
        end,
        p = function(s)
            return V3(s.X, s.Y, s.Z)
        end,
        Rotation = function(s)
            return CFraw(0, 0, 0, table.unpack(s.r))
        end,
        LookVector = function(s)
            return V3(-s.r[3], -s.r[6], -s.r[9])
        end,
        RightVector = function(s)
            return V3(s.r[1], s.r[4], s.r[7])
        end,
        UpVector = function(s)
            return V3(s.r[2], s.r[5], s.r[8])
        end,
        XVector = function(s)
            return V3(s.r[1], s.r[4], s.r[7])
        end,
        YVector = function(s)
            return V3(s.r[2], s.r[5], s.r[8])
        end,
        ZVector = function(s)
            return V3(s.r[3], s.r[6], s.r[9])
        end,
    },
    cfMethods,
    {
        __mul = function(a, b)
            if getmetatable(b) == V3MT then
                return cfMethods.PointToWorldSpace(a, b)
            end
            if getmetatable(b) ~= CFMT then
                error("invalid argument #2 (CFrame or Vector3 expected, got " .. typeof(b) .. ")", 2)
            end
            return cfMul(a, b)
        end,
        __add = function(a, b)
            wantV3(b, "CFrame+")
            return CFraw(a.X + b.X, a.Y + b.Y, a.Z + b.Z, table.unpack(a.r))
        end,
        __sub = function(a, b)
            wantV3(b, "CFrame-")
            return CFraw(a.X - b.X, a.Y - b.Y, a.Z - b.Z, table.unpack(a.r))
        end,
        __eq = function(a, b)
            if a.X ~= b.X or a.Y ~= b.Y or a.Z ~= b.Z then
                return false
            end
            for i = 1, 9 do
                if a.r[i] ~= b.r[i] then
                    return false
                end
            end
            return true
        end,
        __tostring = function(a)
            return ("%g, %g, %g, ..."):format(a.X, a.Y, a.Z)
        end,
    }
)
CFrame = {
    new = function(...)
        local n = select("#", ...)
        local a, b, c = ...
        if n == 0 then
            return CF(0, 0, 0)
        end
        if n == 1 then
            wantV3(a, "CFrame.new")
            return CF(a.X, a.Y, a.Z)
        end
        if n == 2 then
            wantV3(a, "CFrame.new")
            wantV3(b, "CFrame.new")
            return cfLookAt(a, b)
        end
        if n == 3 then
            return CF(num(a), num(b), num(c))
        end
        if n == 12 then
            return CFraw(...)
        end
        error("CFrame.new: unsupported arguments (" .. n .. ")", 2)
    end,
    lookAt = function(a, b, up)
        return cfLookAt(wantV3(a, "lookAt"), wantV3(b, "lookAt"), up)
    end,
    lookAlong = function(a, d, up)
        return cfLookAt(a, a + d, up)
    end,
    Angles = cfEulerXYZ,
    fromEulerAnglesXYZ = cfEulerXYZ,
    fromEulerAnglesYXZ = cfEulerYXZ,
    fromOrientation = cfEulerYXZ,
    fromMatrix = function(p, x, y, z)
        z = z or x:Cross(y)
        return CFraw(p.X, p.Y, p.Z, x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z)
    end,
    identity = CF(0, 0, 0),
}

-- UDim / UDim2 / Rect -------------------------------------------------------
local UDMT
local function UD(s, o)
    return setmetatable({ Scale = s, Offset = o }, UDMT)
end
UDMT = valueType("UDim", {}, {}, {
    __add = function(a, b)
        return UD(a.Scale + b.Scale, a.Offset + b.Offset)
    end,
    __sub = function(a, b)
        return UD(a.Scale - b.Scale, a.Offset - b.Offset)
    end,
    __eq = function(a, b)
        return a.Scale == b.Scale and a.Offset == b.Offset
    end,
    __tostring = function(a)
        return ("%g, %d"):format(a.Scale, a.Offset)
    end,
})
UDim = {
    new = function(s, o)
        return UD(num(s, "UDim.new"), num(o, "UDim.new"))
    end,
}
local U2MT
local function U2(a, b, c, d)
    return setmetatable({ X = UD(a, b), Y = UD(c, d) }, U2MT)
end
U2MT = valueType("UDim2", {
    Width = function(s)
        return s.X
    end,
    Height = function(s)
        return s.Y
    end,
}, {
    Lerp = function(a, b, t)
        return U2(
            a.X.Scale + (b.X.Scale - a.X.Scale) * t,
            a.X.Offset + (b.X.Offset - a.X.Offset) * t,
            a.Y.Scale + (b.Y.Scale - a.Y.Scale) * t,
            a.Y.Offset + (b.Y.Offset - a.Y.Offset) * t
        )
    end,
}, {
    __add = function(a, b)
        return U2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset)
    end,
    __sub = function(a, b)
        return U2(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset, a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset)
    end,
    __eq = function(a, b)
        return a.X == b.X and a.Y == b.Y
    end,
    __tostring = function(a)
        return ("{%g, %g}, {%g, %g}"):format(a.X.Scale, a.X.Offset, a.Y.Scale, a.Y.Offset)
    end,
})
UDim2 = {
    new = function(a, b, c, d)
        if a == nil then
            return U2(0, 0, 0, 0)
        end
        if getmetatable(a) == UDMT then
            return U2(a.Scale, a.Offset, b.Scale, b.Offset)
        end
        return U2(num(a, "UDim2.new"), num(b, "UDim2.new"), num(c, "UDim2.new"), num(d, "UDim2.new"))
    end,
    fromOffset = function(x, y)
        return U2(0, num(x, "fromOffset"), 0, num(y, "fromOffset"))
    end,
    fromScale = function(x, y)
        return U2(num(x, "fromScale"), 0, num(y, "fromScale"), 0)
    end,
}
local RECTMT
local function RECT(a, b, c, d)
    return setmetatable({ Min = V2(a, b), Max = V2(c, d) }, RECTMT)
end
RECTMT = valueType("Rect", {
    Width = function(s)
        return s.Max.X - s.Min.X
    end,
    Height = function(s)
        return s.Max.Y - s.Min.Y
    end,
}, {}, {
    __eq = function(a, b)
        return a.Min == b.Min and a.Max == b.Max
    end,
})
Rect = {
    new = function(a, b, c, d)
        if c == nil then
            return RECT(a.X, a.Y, b.X, b.Y)
        end
        return RECT(a, b, c, d)
    end,
}

-- Color3 ----------------------------------------------------------------------
local C3MT
local function C3(r, g, b)
    return setmetatable({ R = f32(r), G = f32(g), B = f32(b) }, C3MT)
end
local function RGB(r, g, b)
    return C3(r / 255, g / 255, b / 255)
end
C3MT = valueType("Color3", {
    r = function(s)
        return s.R
    end,
    g = function(s)
        return s.G
    end,
    b = function(s)
        return s.B
    end,
}, {
    Lerp = function(a, b, t)
        if getmetatable(b) ~= C3MT then
            error("Color3:Lerp expects a Color3, got " .. typeof(b), 2)
        end
        return C3(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
    end,
    ToHSV = function(s)
        local r, g, b = s.R, s.G, s.B
        local mx, mn = mathmax(r, g, b), mathmin(r, g, b)
        local d, h = mx - mn, 0
        if d > 0 then
            if mx == r then
                h = ((g - b) / d) % 6
            elseif mx == g then
                h = (b - r) / d + 2
            else
                h = (r - g) / d + 4
            end
        end
        return h / 6, mx > 0 and d / mx or 0, mx
    end,
    ToHex = function(s)
        return ("%02x%02x%02x"):format(
            mathfloor(s.R * 255 + 0.5),
            mathfloor(s.G * 255 + 0.5),
            mathfloor(s.B * 255 + 0.5)
        )
    end,
}, {
    __eq = function(a, b)
        return a.R == b.R and a.G == b.G and a.B == b.B
    end,
    __tostring = function(a)
        return ("%g, %g, %g"):format(a.R, a.G, a.B)
    end,
})
Color3 = {
    new = function(r, g, b)
        return C3(num(r, "Color3.new"), num(g, "Color3.new"), num(b, "Color3.new"))
    end,
    fromRGB = function(r, g, b)
        return RGB(num(r, "fromRGB"), num(g, "fromRGB"), num(b, "fromRGB"))
    end,
    fromHSV = function(h, s, v)
        local i = mathfloor(h * 6)
        local f = h * 6 - i
        local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
        i = i % 6
        if i == 0 then
            return C3(v, t, p)
        elseif i == 1 then
            return C3(q, v, p)
        elseif i == 2 then
            return C3(p, v, t)
        elseif i == 3 then
            return C3(p, q, v)
        elseif i == 4 then
            return C3(t, p, v)
        end
        return C3(v, p, q)
    end,
    fromHex = function(s)
        s = s:gsub("#", "")
        return RGB(tonumber(s:sub(1, 2), 16), tonumber(s:sub(3, 4), 16), tonumber(s:sub(5, 6), 16))
    end,
}
local BCMT = valueType("BrickColor", {}, {}, {
    __eq = function(a, b)
        return a.Name == b.Name
    end,
    __tostring = function(a)
        return a.Name
    end,
})
do
    local PAINTS = { ["Brick yellow"] = 5, ["Earth orange"] = 25, ["Dark grey"] = 27, ["Earth yellow"] = 108, Silver = 131, ["Dark grey metallic"] = 148, ["Sand green"] = 151, ["Sand red"] = 153,
        ["Dark red"] = 154, ["Medium stone grey"] = 194, ["Faded green"] = 210, ["Really black"] = 1003, ["Hot pink"] = 1032 }
    BrickColor = {
        new = function(n)
            local name, number = tostring(n), PAINTS[n] or 1
            for paint, value in pairs(PAINTS) do
                if value == n then
                    name, number = paint, value
                end
            end
            return setmetatable({ Name = name, Color = RGB(163, 162, 165), Number = number }, BCMT)
        end,
    }
end

-- sequences / ranges -------------------------------------------------------------
local NKMT = valueType("NumberSequenceKeypoint", {}, {}, {})
NumberSequenceKeypoint = {
    new = function(t, v, e)
        return setmetatable({ Time = num(t), Value = num(v), Envelope = e or 0 }, NKMT)
    end,
}
local NSMT = valueType("NumberSequence", {}, {}, {
    __eq = function(a, b)
        if #a.Keypoints ~= #b.Keypoints then
            return false
        end
        for i, k in ipairs(a.Keypoints) do
            local o = b.Keypoints[i]
            if k.Time ~= o.Time or k.Value ~= o.Value then
                return false
            end
        end
        return true
    end,
})
local function checkSeq(list, mt, what)
    if #list < 2 then
        error(what .. ": requires at least 2 keypoints", 3)
    end
    if #list > 20 then
        error(what .. ": table is too long", 3)
    end
    if list[1].Time ~= 0 then
        error(what .. ": must start at time=0.0", 3)
    end
    if mathabs(list[#list].Time - 1) > 1e-6 then
        error(what .. ": must end at time=1.0", 3)
    end
    for i, k in ipairs(list) do
        if getmetatable(k) ~= mt then
            error(what .. ": keypoint expected, got " .. typeof(k), 3)
        end
        if i > 1 and k.Time < list[i - 1].Time then
            error(what .. ": all keypoints must be ordered by time", 3)
        end
    end
end
NumberSequence = {
    new = function(a, b)
        if rawType(a) == "table" and getmetatable(a) == nil then
            checkSeq(a, NKMT, "NumberSequence.new()")
            return setmetatable({ Keypoints = table.clone(a) }, NSMT)
        end
        if rawType(a) ~= "number" then
            error("NumberSequence.new(): number expected, got " .. typeof(a), 2)
        end
        return setmetatable(
            { Keypoints = { NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b or a) } },
            NSMT
        )
    end,
}
local CKMT = valueType("ColorSequenceKeypoint", {}, {}, {})
ColorSequenceKeypoint = {
    new = function(t, c)
        if getmetatable(c) ~= C3MT then
            error("ColorSequenceKeypoint.new: Color3 expected, got " .. typeof(c), 2)
        end
        return setmetatable({ Time = num(t), Value = c }, CKMT)
    end,
}
local CSMT = valueType("ColorSequence", {}, {}, {
    __eq = function(a, b)
        if #a.Keypoints ~= #b.Keypoints then
            return false
        end
        for i, k in ipairs(a.Keypoints) do
            local o = b.Keypoints[i]
            if k.Time ~= o.Time or k.Value ~= o.Value then
                return false
            end
        end
        return true
    end,
})
ColorSequence = {
    new = function(a, b)
        if rawType(a) == "table" and getmetatable(a) == nil then
            checkSeq(a, CKMT, "ColorSequence.new()")
            return setmetatable({ Keypoints = table.clone(a) }, CSMT)
        end
        return setmetatable(
            { Keypoints = { ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, b or a) } },
            CSMT
        )
    end,
}
local NRMT = valueType("NumberRange", {}, {}, {})
local function NR(a, b)
    return setmetatable({ Min = a, Max = b or a }, NRMT)
end
NumberRange = { new = NR }
do -- the programs share 200 locals
    local PPMT = valueType("PhysicalProperties", {}, {}, {})
    PhysicalProperties = { new = function(density, friction, elasticity, frictionWeight, elasticityWeight)
        return setmetatable({ Density = density, Friction = friction or 0.3, Elasticity = elasticity or 0.5, FrictionWeight = frictionWeight or 1, ElasticityWeight = elasticityWeight or 1 }, PPMT)
    end }
end
local function NS(...)
    local a, l = { ... }, {}
    for i = 1, #a, 3 do
        table.insert(l, NumberSequenceKeypoint.new(a[i], a[i + 1], a[i + 2]))
    end
    return NumberSequence.new(l)
end
local function CS(...)
    local a, l = { ... }, {}
    for i = 1, #a, 5 do
        table.insert(l, ColorSequenceKeypoint.new(a[i], C3(a[i + 1], a[i + 2], a[i + 3])))
    end
    return ColorSequence.new(l)
end

-- Enum ------------------------------------------------------------------------------
local EIMT = valueType("EnumItem", {}, {
    IsA = function(s, n)
        return s.EnumType == n
    end,
}, {
    __tostring = function(s)
        return "Enum." .. s.EnumType_ .. "." .. s.Name
    end,
})
local ETMT = {}
ETMT.__rtype = "Enum"
ETMT.__tostring = function(s)
    return rawget(s, "_n")
end
ETMT.__index = function(s, k)
    if k == "GetEnumItems" then
        return function(self)
            return table.clone(rawget(self, "_l"))
        end
    end
    if k == "FromName" then
        return function(self, n)
            return rawget(self, "_i")[n]
        end
    end
    if k == "FromValue" then
        return function(self, v)
            for _, i in ipairs(rawget(self, "_l")) do
                if i.Value == v then
                    return i
                end
            end
        end
    end
    local item = rawget(s, "_i")[k]
    if item then
        return item
    end
    error(('%s is not a valid member of "Enum.%s"'):format(tostring(k), rawget(s, "_n")), 2)
end
local enumCache = {}
Enum = setmetatable({}, {
    __rtype = "Enums",
    __index = function(_, k)
        local e = enumCache[k]
        if e then
            return e
        end
        local d = ENUMDATA[k]
        if not d then
            error(('%s is not a valid member of "Enum"'):format(tostring(k)), 2)
        end
        e = setmetatable({ _n = k, _i = {}, _l = {} }, ETMT)
        for _, pair in ipairs(d) do
            local item = setmetatable({ Name = pair[1], Value = pair[2], EnumType_ = k, EnumType = e }, EIMT)
            rawget(e, "_i")[pair[1]] = item
            for n = 3, #pair do
                rawget(e, "_i")[pair[n]] = item
            end -- legacy names
            table.insert(rawget(e, "_l"), item)
        end
        enumCache[k] = e
        return e
    end,
})
local function EN(cat, name)
    return Enum[cat][name]
end

-- TweenInfo, params, Random ------------------------------------------------------------
local TIMT = valueType("TweenInfo", {}, {}, {})
TweenInfo = {
    new = function(t, style, dir, rep, rev, delay)
        if t ~= nil and rawType(t) ~= "number" then
            error("TweenInfo.new: number expected, got " .. typeof(t), 2)
        end
        if style ~= nil and (getmetatable(style) ~= EIMT or style.EnumType_ ~= "EasingStyle") then
            error("TweenInfo.new: EasingStyle expected, got " .. tostring(style), 2)
        end
        if dir ~= nil and (getmetatable(dir) ~= EIMT or dir.EnumType_ ~= "EasingDirection") then
            error("TweenInfo.new: EasingDirection expected, got " .. tostring(dir), 2)
        end
        return setmetatable(
            {
                Time = t or 1,
                EasingStyle = style or Enum.EasingStyle.Quad,
                EasingDirection = dir or Enum.EasingDirection.Out,
                RepeatCount = rep or 0,
                Reverses = rev == true,
                DelayTime = delay or 0,
            },
            TIMT
        )
    end,
}
local function params(name, defaults)
    local mt = { __rtype = name }
    mt.__index = function(s, k)
        if k == "AddToFilter" then
            return function(self, l)
                local f = rawget(self, "_v").FilterDescendantsInstances
                if typeof(l) == "Instance" then
                    l = { l }
                end
                for _, x in ipairs(l) do
                    table.insert(f, x)
                end
            end
        end
        local v = rawget(s, "_v")[k]
        if v == nil then
            error(k .. " is not a valid member of " .. name, 2)
        end
        return v
    end
    mt.__newindex = function(s, k, v)
        if rawget(s, "_v")[k] == nil then
            error(k .. " is not a valid member of " .. name, 2)
        end
        rawget(s, "_v")[k] = v
    end
    return {
        new = function()
            local v = {}
            for k, d in pairs(defaults()) do
                v[k] = d
            end
            return setmetatable({ _v = v }, mt)
        end,
    }
end
RaycastParams = params("RaycastParams", function()
    return {
        FilterDescendantsInstances = {},
        FilterType = Enum.RaycastFilterType.Exclude,
        IgnoreWater = false,
        CollisionGroup = "Default",
        RespectCanCollide = false,
        BruteForceAllSlow = false,
    }
end)
OverlapParams = params("OverlapParams", function()
    return {
        FilterDescendantsInstances = {},
        FilterType = Enum.RaycastFilterType.Exclude,
        MaxParts = 0,
        CollisionGroup = "Default",
        RespectCanCollide = false,
        BruteForceAllSlow = false,
    }
end)
local RNMT = valueType("Random", {}, {
    NextNumber = function(s, a, b)
        local x = math.random()
        if a then
            return a + (b - a) * x
        end
        return x
    end,
    NextInteger = function(s, a, b)
        return math.random(a, b)
    end,
    NextUnitVector = function()
        return V3(1, 0, 0)
    end,
}, {})
Random = {
    new = function()
        return setmetatable({}, RNMT)
    end,
}
DateTime = {
    now = function()
        return {
            UnixTimestamp = rawTime(),
            UnixTimestampMillis = rawTime() * 1000,
            ToIsoDate = function()
                return os.date("!%Y-%m-%dT%H:%M:%SZ")
            end,
        }
    end,
}
