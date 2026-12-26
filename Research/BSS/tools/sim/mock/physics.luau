--[[
    mock/physics.luau
    Parts, rays and box casts against boxes that stand straight, tweens, the walking character, JSON
    and the executor's files.
]]

-- ============================ parts: CFrame <-> Position =============================
local function isPart(rec)
    return rec.cls.isa.BasePart
end
local function cfOf(rec)
    return rec.p.CFrame or CF(0, 0, 0)
end
G("Position", function(rec)
    if isPart(rec) then
        return true, cfOf(rec).Position
    end
end)
G("CurrentPhysicalProperties", function(rec)
    return true, rec.p.CustomPhysicalProperties or PhysicalProperties.new(0.7, 0.3, 0.5, 1, 1)
end)
G("AssemblyCenterOfMass", function(rec)
    return true, cfOf(rec).Position
end)
G("Orientation", function(rec)
    if isPart(rec) then
        local x, y, z = cfMethods.ToOrientation(cfOf(rec))
        return true, V3(math.deg(x), math.deg(y), math.deg(z))
    end
end)
G("Rotation", function(rec)
    if isPart(rec) then
        local x, y, z = cfMethods.ToOrientation(cfOf(rec))
        return true, V3(math.deg(x), math.deg(y), math.deg(z))
    end
end)
local function checkFinite(v, what)
    if v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z or mathabs(v.X) > 1e7 or mathabs(v.Y) > 1e7 or mathabs(v.Z) > 1e7 then
        table.insert(ERRORS, { t = NOW, err = "bad " .. what .. ": " .. tostring(v), tb = debug.traceback() })
        return false
    end
    return true
end
SETTERS.Position = function(rec, v)
    if isPart(rec) then
        if not checkFinite(v, "Position") then
            return true
        end
        local c = cfOf(rec)
        rec.p.CFrame = CFraw(v.X, v.Y, v.Z, table.unpack(c.r))
        firePropSignal(rec, "Position")
        firePropSignal(rec, "CFrame")
        return true
    end
end
SETTERS.CFrame = function(rec, v)
    if isPart(rec) then
        if not checkFinite(v, "CFrame") then
            return true
        end
        rec.p.CFrame = v
        firePropSignal(rec, "Position")
        firePropSignal(rec, "CFrame")
        return true
    end
end
G("WorldPosition", function(rec)
    if rec.cls.name == "Attachment" then
        local p = rec.par
        if p and isPart(p) then
            return true, cfOf(p) * (rec.p.CFrame or CF(0, 0, 0)).Position
        end
        return true, V3(0, 0, 0)
    end
end)
G("PrimaryPart", function(rec)
    if rec.p.PrimaryPart then
        return true, rec.p.PrimaryPart
    end
    return true, nil
end)
local function modelBounds(rec)
    local mn, mx
    for _, d in ipairs(descendantsOf(rec, {})) do
        if isPart(d) then
            local c, s = cfOf(d), P(d, "Size")
            local lo, hi =
                V3(c.X - s.X / 2, c.Y - s.Y / 2, c.Z - s.Z / 2), V3(c.X + s.X / 2, c.Y + s.Y / 2, c.Z + s.Z / 2)
            mn = mn and V3(mathmin(mn.X, lo.X), mathmin(mn.Y, lo.Y), mathmin(mn.Z, lo.Z)) or lo
            mx = mx and V3(mathmax(mx.X, hi.X), mathmax(mx.Y, hi.Y), mathmax(mx.Z, hi.Z)) or hi
        end
    end
    return mn or V3(0, 0, 0), mx or V3(0, 0, 0)
end
M("GetPivot", function(self)
    local rec = R(self, "GetPivot")
    if isPart(rec) then
        return cfOf(rec)
    end
    if rec.p.PrimaryPart then
        return rec.p.PrimaryPart.CFrame
    end
    local a, b = modelBounds(rec)
    local c = (a + b) / 2
    return CF(c.X, c.Y, c.Z)
end)
do -- the programs share 200 locals
local function square(frame) -- else the rounding doubles with every move
    local right = frame.XVector.Unit
    return CFrame.fromMatrix(frame.Position, right, (frame.YVector - right * frame.YVector:Dot(right)).Unit)
end
M("PivotTo", function(self, cf)
    local rec = R(self, "PivotTo")
    if isPart(rec) then
        self.CFrame = cf
        return
    end
    cf = square(cf)
    local move = cf * METHODS.GetPivot(self):Inverse()
    for _, x in ipairs(descendantsOf(rec, {})) do
        if isPart(x) then
            x.p.CFrame = square(move * cfOf(x))
        end
    end
    if rec.p.PrimaryPart then -- exactly, else the rounding of a model that is moved every frame doubles each time
        recOf(rec.p.PrimaryPart).p.CFrame = cf
    end
end)
end
M("GetExtentsSize", function(self)
    local a, b = modelBounds(R(self, "GetExtentsSize"))
    return b - a
end)
M("GetBoundingBox", function(self)
    local a, b = modelBounds(R(self, "GetBoundingBox"))
    local c = (a + b) / 2
    return CF(c.X, c.Y, c.Z), b - a
end)
M("GetConnectedParts", function(self) -- nothing is welded here
    return { self }
end)
M("GetJoints", function(self)
    local list = {}
    for _, object in ipairs(workspace:GetDescendants()) do
        if object:IsA("JointInstance") and (object.Part0 == self or object.Part1 == self) then
            table.insert(list, object)
        end
    end
    return list
end)
M("GetTouchingParts", function()
    return {}
end)
M("GetMass", function()
    return 10
end)
M("SetNetworkOwner", function() end)

-- ============================ raycasts (axis aligned boxes) =============================
local WORLD -- workspace record
local solidCache, solidStamp = nil, -1
local function solids()
    if solidCache and solidStamp == STAT.frames then
        return solidCache
    end
    solidCache, solidStamp = {}, STAT.frames
    for _, d in ipairs(descendantsOf(WORLD, {})) do
        if isPart(d) and d.cls.name ~= "Terrain" then
            table.insert(solidCache, d)
        end
    end
    return solidCache
end
local function passes(rec, params)
    if P(rec, "CanQuery") == false then
        return false
    end
    if not params then
        return true
    end
    local v = rawget(params, "_v")
    if v.RespectCanCollide and not P(rec, "CanCollide") then
        return false
    end
    local inside = false
    for _, f in ipairs(v.FilterDescendantsInstances) do
        local r, a = recOf(f), rec
        while a do
            if a == r then
                inside = true
                break
            end
            a = a.par
        end
        if inside then
            break
        end
    end
    if v.FilterType.Name == "Include" or v.FilterType.Name == "Whitelist" then
        return inside
    end
    return not inside
end
local function boxOf(rec, grow)
    local c, s = cfOf(rec), P(rec, "Size")
    local a = c.r
    local hx = (mathabs(a[1]) * s.X + mathabs(a[2]) * s.Y + mathabs(a[3]) * s.Z) / 2 + (grow and grow.X or 0)
    local hy = (mathabs(a[4]) * s.X + mathabs(a[5]) * s.Y + mathabs(a[6]) * s.Z) / 2 + (grow and grow.Y or 0)
    local hz = (mathabs(a[7]) * s.X + mathabs(a[8]) * s.Y + mathabs(a[9]) * s.Z) / 2 + (grow and grow.Z or 0)
    return c.X - hx, c.Y - hy, c.Z - hz, c.X + hx, c.Y + hy, c.Z + hz
end
local RRMT = valueType("RaycastResult", {}, {}, {})
local function cast(o, d, params, grow)
    local best, bestT, bestN
    for _, rec in ipairs(solids()) do
        if passes(rec, params) then
            local x1, y1, z1, x2, y2, z2 = boxOf(rec, grow)
            local t0, t1, axis, sign = -1e18, 1e18, 0, 0
            local inside = o.X > x1 and o.X < x2 and o.Y > y1 and o.Y < y2 and o.Z > z1 and o.Z < z2
            if not inside then
                local ok = true
                for ax = 1, 3 do
                    local p = ax == 1 and o.X or (ax == 2 and o.Y or o.Z)
                    local v = ax == 1 and d.X or (ax == 2 and d.Y or d.Z)
                    local lo = ax == 1 and x1 or (ax == 2 and y1 or z1)
                    local hi = ax == 1 and x2 or (ax == 2 and y2 or z2)
                    if mathabs(v) < 1e-12 then
                        if p <= lo or p >= hi then
                            ok = false
                            break
                        end
                    else
                        local a, b = (lo - p) / v, (hi - p) / v
                        local s = -1
                        if a > b then
                            a, b = b, a
                            s = 1
                        end
                        if a > t0 then
                            t0, axis, sign = a, ax, s
                        end
                        if b < t1 then
                            t1 = b
                        end
                    end
                end
                if ok and t0 <= t1 and t0 >= 0 and t0 <= 1 and (not bestT or t0 < bestT) then
                    best, bestT, bestN =
                        rec, t0, V3(axis == 1 and sign or 0, axis == 2 and sign or 0, axis == 3 and sign or 0)
                end
            end
        end
    end
    if not best then
        return nil
    end
    STAT.casts = (STAT.casts or 0) + 1
    return setmetatable(
        {
            Instance = best.i,
            Position = o + d * bestT,
            Normal = bestN,
            Distance = d.Magnitude * bestT,
            Material = Enum.Material.Grass,
        },
        RRMT
    )
end
M("Raycast", function(self, o, d, params)
    wantV3(o, "Raycast")
    wantV3(d, "Raycast")
    if d.Magnitude > 15000 then
        error("ray too long")
    end
    return cast(o, d, params)
end)
M("Blockcast", function(self, cf, size, d, params)
    if d.Magnitude > 1024 then
        error("Blockcast distance exceeds 1024")
    end
    if d.Magnitude < 1e-6 then
        return nil
    end
    return cast(cf.Position, d, params, size / 2)
end)
M("Spherecast", function(self, p, r, d, params)
    return cast(p, d, params, V3(r, r, r))
end)
local function boxQuery(cf, size, params)
    local out = {}
    -- a turned box: the box round it, and then its own three axes as well
    local x, y, z = cf.XVector * size.X / 2, cf.YVector * size.Y / 2, cf.ZVector * size.Z / 2
    local h = V3(mathabs(x.X) + mathabs(y.X) + mathabs(z.X), mathabs(x.Y) + mathabs(y.Y) + mathabs(z.Y), mathabs(x.Z) + mathabs(y.Z) + mathabs(z.Z))
    local mine = { { cf.XVector, size.X / 2 }, { cf.YVector, size.Y / 2 }, { cf.ZVector, size.Z / 2 } }
    local function apart(rec) -- a turned part counts as it lies, not as the box round it
        local at, whole = cfOf(rec), rec.i.Size
        local its = { { at.XVector, whole.X / 2 }, { at.YVector, whole.Y / 2 }, { at.ZVector, whole.Z / 2 } }
        local away = at.Position - cf.Position
        for _, axes in ipairs({ mine, its }) do
            for _, axis in ipairs(axes) do
                local reach = 0
                for _, box in ipairs({ mine, its }) do
                    for _, side in ipairs(box) do
                        reach += side[2] * mathabs(side[1]:Dot(axis[1]))
                    end
                end
                if mathabs(away:Dot(axis[1])) >= reach then
                    return true
                end
            end
        end
        return false
    end
    for _, rec in ipairs(solids()) do
        if passes(rec, params) then
            local x1, y1, z1, x2, y2, z2 = boxOf(rec)
            if
                x2 > cf.X - h.X
                and x1 < cf.X + h.X
                and y2 > cf.Y - h.Y
                and y1 < cf.Y + h.Y
                and z2 > cf.Z - h.Z
                and z1 < cf.Z + h.Z
                and not apart(rec)
            then
                table.insert(out, rec.i)
                local mx = params and rawget(params, "_v").MaxParts or 0
                if mx > 0 and #out >= mx then
                    break
                end
            end
        end
    end
    return out
end
M("GetPartBoundsInBox", function(self, cf, size, params)
    return boxQuery(cf, size, params)
end)
M("GetPartBoundsInRadius", function(self, p, r, params)
    return boxQuery(CF(p.X, p.Y, p.Z), V3(r * 2, r * 2, r * 2), params)
end)
M("GetPartsInPart", function(self, part, params)
    return boxQuery(part.CFrame, part.Size, params)
end)

-- ============================ tweens =============================
local function easeOut(style, x)
    if style == "Linear" then
        return x
    end
    local n = ({ Quad = 2, Cubic = 3, Quart = 4, Quint = 5 })[style]
    if n then
        return 1 - (1 - x) ^ n
    end
    if style == "Sine" then
        return math.sin(x * math.pi / 2)
    end
    if style == "Exponential" then
        return x >= 1 and 1 or 1 - 2 ^ (-10 * x)
    end
    if style == "Circular" then
        return mathsqrt(1 - (x - 1) ^ 2)
    end
    if style == "Back" then
        local c = 1.70158
        return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
    end
    if style == "Elastic" then
        return x == 0 and 0 or x >= 1 and 1 or 2 ^ (-10 * x) * math.sin((x * 10 - 0.75) * 2 * math.pi / 3) + 1
    end
    if style == "Bounce" then
        if x < 1 / 2.75 then
            return 7.5625 * x * x
        elseif x < 2 / 2.75 then
            x -= 1.5 / 2.75
            return 7.5625 * x * x + 0.75
        elseif x < 2.5 / 2.75 then
            x -= 2.25 / 2.75
            return 7.5625 * x * x + 0.9375
        end
        x -= 2.625 / 2.75
        return 7.5625 * x * x + 0.984375
    end
    return x
end
local function ease(info, x)
    local s, d = info.EasingStyle.Name, info.EasingDirection.Name
    if d == "Out" then
        return easeOut(s, x)
    elseif d == "In" then
        return 1 - easeOut(s, 1 - x)
    end
    if x < 0.5 then
        return (1 - easeOut(s, 1 - x * 2)) / 2
    end
    return 0.5 + easeOut(s, x * 2 - 1) / 2
end
local function lerpValue(a, b, t)
    if rawType(a) == "number" then
        return a + (b - a) * t
    end
    if rawType(a) == "boolean" then
        return t >= 1 and b or a
    end
    local ty = typeof(a)
    if ty == "UDim" then
        return UD(a.Scale + (b.Scale - a.Scale) * t, a.Offset + (b.Offset - a.Offset) * t)
    end
    if ty == "Rect" then
        return t >= 1 and b or a
    end
    return a:Lerp(b, t)
end
local TWEENABLE = {
    number = true,
    boolean = true,
    UDim2 = true,
    UDim = true,
    Color3 = true,
    Vector2 = true,
    Vector3 = true,
    CFrame = true,
    Rect = true,
}
local activeTweens = {}
local function tweenEnd(t, state)
    t.playing = false
    activeTweens[t] = nil
    for k in pairs(t.goal) do
        if t.target.tw and t.target.tw[k] == t then
            t.target.tw[k] = nil
        end
    end
    rawSetProp(t.rec, "PlaybackState", state)
    fireEvent(t.rec, "Completed", state)
end
M("Create", function(self, inst, info, goal)
    if typeof(info) ~= "TweenInfo" then
        error("TweenService:Create: TweenInfo expected, got " .. typeof(info), 2)
    end
    if not isInst(inst) then
        error("Unable to cast value to Object", 2)
    end
    local rec = recOf(inst)
    for k, v in pairs(goal) do
        local pd = rec.cls.props[k]
        if not pd then
            error(("TweenService:Create no property named '%s' for object '%s'"):format(tostring(k), rec.p.Name), 2)
        end
        local cur = inst[k]
        if not TWEENABLE[typeof(cur)] then
            error(
                ("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a '%s')"):format(
                    k,
                    typeof(cur)
                ),
                2
            )
        end
        if typeof(cur) ~= typeof(v) then
            error(
                ("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a '%s', but given type is '%s')"):format(
                    k,
                    typeof(cur),
                    typeof(v)
                ),
                2
            )
        end
    end
    local ti, trec = newInst("Tween")
    trec.p.PlaybackState = Enum.PlaybackState.Begin
    trec.t = { rec = trec, target = rec, info = info, goal = table.clone(goal), at = 0 }
    STAT.tweens += 1
    return ti
end)
M("Play", function(self)
    local rec = R(self, "Play")
    if not rec.t then
        rec.p.Playing = true
        return
    end
    local t = rec.t
    if t.playing then
        return
    end
    if t.paused then
        t.paused = false
    else
        t.at = -t.info.DelayTime
        t.loops = 0
        t.back = false
        t.from = {}
        for k in pairs(t.goal) do
            t.from[k] = t.target.i[k]
        end
    end
    t.target.tw = t.target.tw or {}
    for k in pairs(t.goal) do
        local other = t.target.tw[k]
        if other and other ~= t and other.playing then
            tweenEnd(other, Enum.PlaybackState.Cancelled)
        end
        t.target.tw[k] = t
    end
    t.playing = true
    activeTweens[t] = true
    rec.p.PlaybackState = Enum.PlaybackState.Playing
end)
M("Cancel", function(self)
    local t = R(self, "Cancel").t
    if t and (t.playing or t.paused) then
        t.paused = false
        tweenEnd(t, Enum.PlaybackState.Cancelled)
    end
end)
M("Pause", function(self)
    local t = R(self, "Pause").t
    if t and t.playing then
        t.playing = false
        t.paused = true
        activeTweens[t] = nil
        t.rec.p.PlaybackState = Enum.PlaybackState.Paused
    end
end)
M("Stop", function(self)
    R(self, "Stop")
end)
local function stepTweens(dt)
    local n = 0
    for t in pairs(table.clone(activeTweens)) do
        if t.playing then
            n += 1
            if t.gone or t.target.dead then
                t.playing = false
                activeTweens[t] = nil
            else
                t.at += dt
                if t.at >= 0 then
                    local x = t.info.Time > 0 and t.at / t.info.Time or 1
                    local done = false
                    while x >= 1 and not done do
                        if t.info.Reverses and not t.back then
                            t.back = true
                            t.at -= t.info.Time
                        elseif t.info.RepeatCount < 0 or t.loops < t.info.RepeatCount then
                            t.loops += 1
                            t.back = false
                            t.at -= t.info.Time
                        else
                            done = true
                        end
                        if t.info.Time <= 0 then
                            break
                        end
                        x = t.at / t.info.Time
                    end
                    if done then
                        x = 1
                    end
                    local e = ease(t.info, math.clamp(x, 0, 1))
                    if t.back then
                        e = done and 0 or ease(t.info, 1 - math.clamp(x, 0, 1))
                    end
                    for k, v in pairs(t.goal) do
                        if t.target.tw[k] == t then
                            local val = (done and not t.back) and v or lerpValue(t.from[k], v, e)
                            local setter = SETTERS[k]
                            if not (setter and setter(t.target, val)) then
                                rawSetProp(t.target, k, val)
                            end
                        end
                    end
                    if done then
                        tweenEnd(t, Enum.PlaybackState.Completed)
                    end
                end
            end
        end
    end
    STAT.activeTweens = n
end

-- ============================ character physics =============================
local GRAVITY = 196.2
local function floorBelow(pos, rec, reach)
    local params = RaycastParams.new()
    local list = { rec.i }
    params.FilterDescendantsInstances = list
    params.RespectCanCollide = true
    local hit = cast(pos, V3(0, -(reach or 500), 0), params)
    return hit and hit.Position.Y or nil, hit and hit.Instance
end
local CHARS = {}
local function setState(ch, name)
    if ch.state == name then
        return
    end
    local old = ch.state
    ch.state = name
    fireEvent(ch.hum, "StateChanged", Enum.HumanoidStateType[old or "Running"], Enum.HumanoidStateType[name])
end
local function stepCharacter(ch, dt)
    local root, hum = ch.root, ch.hum
    if root.dead or hum.dead then
        return
    end
    if P(hum, "Health") <= 0 then
        return
    end
    local c = cfOf(root)
    local pos = c.Position
    local vel = P(root, "AssemblyLinearVelocity")
    local align
    for _, d in ipairs(root.ch) do
        if d.cls.name == "AlignPosition" and P(d, "Enabled") then
            align = d
        end
    end
    local speed = P(hum, "WalkSpeed")
    local steering
    for _, d in ipairs(root.ch) do
        if d.cls.name == "BodyVelocity" then
            steering = d
        end
    end
    if align then
        local goal = P(align, "Position") or V3(0, 0, 0)
        local d = goal - pos
        local mx = P(align, "MaxVelocity") * dt
        local step = mathmin(d.Magnitude * mathmin(1, P(align, "Responsiveness") * dt * 0.5), mx)
        local new = d.Magnitude > 1e-6 and pos + d.Unit * step or pos
        root.p.AssemblyLinearVelocity = dt > 0 and (new - pos) / dt or V3(0, 0, 0)
        root.p.CFrame = c + (new - pos)
        ch.vy = 0
        return
    end
    ch.vy = ch.vy or 0
    if ch.wrote and vel ~= ch.wrote then -- a script set the velocity
        ch.vy = vel.Y
    end
    local hip = 3
    local floorY, floorPart = floorBelow(pos + V3(0, 0.5, 0), ch.model, 600)
    local grounded = floorY and pos.Y - floorY <= hip + 0.3 and ch.vy <= 0
    -- The run: towards the goal at full speed, until it is less than a stud away; the humanoid changes its velocity by
    -- 750 studs/s a second at most, so it brakes behind the goal and takes turns wide (both measured in the game), and by
    -- far less in the air (120 is a guess: a sprinkler landed 13 studs off after a jump at 70 studs a second).
    local move = V3(0, 0, 0)
    do
        local parts = 8 -- Roblox works in small steps, however long the frame is
        local part = dt / parts
        local x, z = pos.X, pos.Z
        local runX, runZ = ch.runX or 0, ch.runZ or 0
        if ch.wrote and (vel.X ~= ch.wrote.X or vel.Z ~= ch.wrote.Z) then -- something else moved it (a flight, a script)
            runX, runZ = 0, 0
        end
        for _ = 1, parts do
            local wantX, wantZ = 0, 0
            if ch.goal then
                local dx, dz = ch.goal.X - x, ch.goal.Z - z
                local d = math.sqrt(dx * dx + dz * dz)
                if d < 1 or NOW - ch.goalAt > 8 then
                    ch.goal = nil
                    fireEvent(hum, "MoveToFinished", d < 1)
                else
                    wantX, wantZ = dx / d * speed, dz / d * speed
                end
            end
            local changeX, changeZ = wantX - runX, wantZ - runZ
            local change, most = math.sqrt(changeX * changeX + changeZ * changeZ), (grounded and (SIM.runChange or 750) or (SIM.airChange or 120)) * part
            local share = change > most and most / change or 1
            runX, runZ = runX + changeX * share, runZ + changeZ * share
            x, z = x + runX * part, z + runZ * part
        end
        ch.runX, ch.runZ = runX, runZ
        if dt > 0 then
            move = V3((x - pos.X) / dt, 0, (z - pos.Z) / dt)
        end
    end
    if P(hum, "Jump") then
        hum.p.Jump = false
        if grounded then
            ch.vy = P(hum, "JumpPower")
            grounded = false
            setState(ch, "Jumping")
        end
    end
    if vel.Magnitude > 200 and ch.launched then -- cannon throw: ballistic with a little drag
        ch.vy = vel.Y
    end
    local nx, nz = pos.X + move.X * dt, pos.Z + move.Z * dt
    if move.Magnitude > 0 and not noclipAll then -- walls: stop when a solid box is in the way at knee height
        local params = RaycastParams.new()
        params.FilterDescendantsInstances = { ch.model.i }
        params.RespectCanCollide = true
        local hit = cast(pos + V3(0, -hip + 2.6, 0), V3(move.X * dt * 2, 0, move.Z * dt * 2), params, V3(0.8, 0.4, 0.8))
        if hit then
            nx, nz = pos.X, pos.Z
            move = V3(0, 0, 0)
            ch.runX, ch.runZ = 0, 0
        end
    end
    local ny = pos.Y
    if grounded and ch.vy <= 0 then
        ny = floorY + hip
        ch.vy = 0
        setState(ch, "Running")
        hum.p.FloorMaterial = Enum.Material.Grass
    else
        ch.vy -= GRAVITY * dt
        ny = pos.Y + ch.vy * dt
        hum.p.FloorMaterial = Enum.Material.Air
        if ch.vy < 0 then
            setState(ch, "Freefall")
        end
        if floorY and ny <= floorY + hip and ch.vy <= 0 then
            ny = floorY + hip
            ch.vy = 0
            setState(ch, "Landed")
        end
        if ny < -400 then
            ny = 50
            ch.vy = 0
        end
    end
    local r = c.r
    if move.Magnitude > 0.1 then
        local look = cfLookAt(V3(0, 0, 0), move)
        r = look.r
    end
    root.p.CFrame = CFraw(nx, ny, nz, table.unpack(r))
    root.p.AssemblyLinearVelocity = V3(move.X, ch.vy, move.Z)
    ch.wrote = root.p.AssemblyLinearVelocity
    hum.p.MoveDirection = move.Magnitude > 0.1 and move.Unit or V3(0, 0, 0)
    for _, m in ipairs(ch.model.ch) do
        if isPart(m) and m ~= root then
            m.p.CFrame = root.p.CFrame
        end
    end
end
local function charOf(hum)
    for _, ch in ipairs(CHARS) do
        if ch.hum == hum then
            return ch
        end
    end
end
M("MoveTo", function(self, p)
    local rec = R(self, "MoveTo")
    if rec.cls.name == "Humanoid" then
        wantV3(p, "MoveTo")
        checkFinite(p, "MoveTo")
        local ch = charOf(rec)
        if ch then
            ch.goal = p
            ch.goalAt = NOW
        end
        STAT.moveTo = (STAT.moveTo or 0) + 1
    end
end)
M("Move", function() end)
M("GetState", function(self)
    local ch = charOf(R(self, "GetState"))
    return Enum.HumanoidStateType[ch and ch.state or "Running"]
end)
M("Sit", function(self, human) -- the character goes along with the seat only in tests that move it
    local seat, rec = R(self, "Sit"), recOf(human)
    task.delay(0.1, function()
        if rec.p.SeatPart == nil and seat.p.Occupant == nil then
            rec.p.SeatPart, seat.p.Occupant = self, human
        end
    end)
end)
M("ChangeState", function(self, s)
    local human = R(self, "ChangeState")
    if s == Enum.HumanoidStateType.Jumping and human.p.SeatPart then
        recOf(human.p.SeatPart).p.Occupant = nil
        human.p.SeatPart = nil
    end
    local ch = charOf(human)
    if typeof(s) ~= "EnumItem" then
        error("ChangeState: EnumItem expected", 2)
    end
    if ch then
        setState(ch, s.Name)
    end
end)
do
    local shutStates = setmetatable({}, { __mode = "k" }) -- humanoid -> { [state's name] = true }
    M("SetStateEnabled", function(self, state, on)
        local rec = R(self, "SetStateEnabled")
        shutStates[rec] = shutStates[rec] or {}
        shutStates[rec][state.Name] = not on or nil
    end)
    M("EquipTool", function(self, tool)
        self:UnequipTools()
        tool.Parent = self.Parent
    end)
    M("UnequipTools", function(self)
        local bag = SIM.player:FindFirstChildOfClass("Backpack")
        for _, tool in ipairs(self.Parent:GetChildren()) do
            if tool:IsA("Tool") and bag then
                tool.Parent = bag
            end
        end
    end)
    M("GetStateEnabled", function(self, state)
        local rec = R(self, "GetStateEnabled")
        return not (shutStates[rec] and shutStates[rec][state.Name])
    end)
end
M("TakeDamage", function(self, n)
    local r = R(self, "TakeDamage")
    self.Health = mathmax(0, P(r, "Health") - n)
end)
M("LoadAnimation", function() -- a track that does nothing
    return { Play = function() end, Stop = function() end, AdjustSpeed = function() end, Destroy = function() end }
end)
M("GetPlayingAnimationTracks", function(self)
    return R(self, "GetPlayingAnimationTracks").tracks or {}
end)
SETTERS.Health = function(rec, v)
    if rec.cls.name == "Humanoid" then
        v = math.clamp(v, 0, P(rec, "MaxHealth"))
        local old = P(rec, "Health")
        if v ~= old then
            rec.p.Health = v
            firePropSignal(rec, "Health")
            fireEvent(rec, "HealthChanged", v)
            if v <= 0 then
                fireEvent(rec, "Died")
            end
        end
        return true
    end
end

-- ============================ JSON (HttpService) =============================
local function jsonString(s)
    return '"'
        .. s:gsub('[%c"\\]', function(c)
            if c == '"' then
                return '\\"'
            elseif c == "\\" then
                return "\\\\"
            elseif c == "\n" then
                return "\\n"
            elseif c == "\r" then
                return "\\r"
            elseif c == "\t" then
                return "\\t"
            end
            return ("\\u%04x"):format(string.byte(c))
        end)
        .. '"'
end
local function jsonEncode(v, depth)
    depth = depth or 0
    if depth > 100 then
        error("Can't convert to JSON", 0)
    end
    local t = rawType(v)
    if v == nil then
        return "null"
    elseif t == "boolean" then
        return tostring(v)
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            error("Can't convert to JSON", 0)
        end
        if v == mathfloor(v) and mathabs(v) < 1e15 then
            return ("%d"):format(v)
        end
        return ("%.17g"):format(v)
    elseif t == "string" then
        if not utf8.len(v) then
            error("Can't convert to JSON: invalid UTF-8", 0)
        end
        return jsonString(v)
    elseif t == "table" and getmetatable(v) == nil then
        if next(v) == nil then
            return "[]"
        end
        if #v > 0 then
            local o = {}
            for i, x in ipairs(v) do
                o[i] = jsonEncode(x, depth + 1)
            end
            return "[" .. table.concat(o, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do
            if rawType(k) ~= "string" then
                if rawType(k) == "number" then
                    table.insert(keys, k)
                else
                    error("Can't convert to JSON", 0)
                end
            else
                table.insert(keys, k)
            end
        end
        local o = {}
        for _, k in ipairs(keys) do
            table.insert(o, jsonString(tostring(k)) .. ":" .. jsonEncode(v[k], depth + 1))
        end
        return "{" .. table.concat(o, ",") .. "}"
    end
    return "null"
end
local function jsonDecode(s)
    local i = 1
    local value
    local function ws()
        i = string.find(s, "[^ \t\r\n]", i) or #s + 1
    end
    local function fail()
        error("Can't parse JSON", 0)
    end
    local function str()
        i += 1
        local out = {}
        while true do
            local a = string.find(s, '["\\]', i)
            if not a then
                fail()
            end
            table.insert(out, string.sub(s, i, a - 1))
            if string.sub(s, a, a) == '"' then
                i = a + 1
                return table.concat(out)
            end
            local c = string.sub(s, a + 1, a + 1)
            i = a + 2
            if c == "n" then
                table.insert(out, "\n")
            elseif c == "t" then
                table.insert(out, "\t")
            elseif c == "r" then
                table.insert(out, "\r")
            elseif c == "b" then
                table.insert(out, "\b")
            elseif c == "f" then
                table.insert(out, "\f")
            elseif c == "u" then
                table.insert(out, utf8.char(tonumber(string.sub(s, i, i + 3), 16) or 63))
                i += 4
            else
                table.insert(out, c)
            end
        end
    end
    function value()
        ws()
        local c = string.sub(s, i, i)
        if c == "{" then
            i += 1
            local o = {}
            ws()
            if string.sub(s, i, i) == "}" then
                i += 1
                return o
            end
            while true do
                ws()
                if string.sub(s, i, i) ~= '"' then
                    fail()
                end
                local k = str()
                ws()
                if string.sub(s, i, i) ~= ":" then
                    fail()
                end
                i += 1
                o[k] = value()
                ws()
                local d = string.sub(s, i, i)
                i += 1
                if d == "}" then
                    return o
                elseif d ~= "," then
                    fail()
                end
            end
        elseif c == "[" then
            i += 1
            local o = {}
            ws()
            if string.sub(s, i, i) == "]" then
                i += 1
                return o
            end
            local n = 0
            while true do
                n += 1
                o[n] = value()
                ws()
                local d = string.sub(s, i, i)
                i += 1
                if d == "]" then
                    return o
                elseif d ~= "," then
                    fail()
                end
            end
        elseif c == '"' then
            return str()
        elseif string.sub(s, i, i + 3) == "true" then
            i += 4
            return true
        elseif string.sub(s, i, i + 4) == "false" then
            i += 5
            return false
        elseif string.sub(s, i, i + 3) == "null" then
            i += 4
            return nil
        else
            local a, b = string.find(s, "^-?%d+%.?%d*[eE]?[+-]?%d*", i)
            if not a then
                fail()
            end
            i = b + 1
            return tonumber(string.sub(s, a, b)) or fail()
        end
    end
    local v = value()
    ws()
    if i <= #s then
        fail()
    end
    return v
end
M("JSONEncode", function(self, v)
    return jsonEncode(v)
end)
M("JSONDecode", function(self, s)
    if rawType(s) ~= "string" then
        error("Can't parse JSON", 2)
    end
    return jsonDecode(s)
end)
M("GenerateGUID", function(self, braces)
    return "00000000-0000-4000-8000-" .. ("%012d"):format(math.random(1, 999999999))
end)
M("UrlEncode", function(self, s)
    return (s:gsub("[^%w%-_%.~]", function(c)
        return ("%%%02X"):format(string.byte(c))
    end))
end)

-- ============================ file API =============================
FILESYS = FILESYS or {}
FOLDERS = FOLDERS or {}
FOLDERS[""] = true
local function norm(p)
    p = tostring(p):gsub("\\", "/"):gsub("^%./", ""):gsub("/+$", "")
    return p
end
STAT.fileWrites, STAT.fileReads = 0, 0
readfile = function(p)
    p = norm(p)
    STAT.fileReads += 1
    if FILESYS[p] == nil then
        error("readfile: file does not exist: " .. p, 2)
    end
    return FILESYS[p]
end
writefile = function(p, c)
    p = norm(p)
    if rawType(c) ~= "string" then
        error("invalid argument #2 to 'writefile' (string expected, got " .. typeof(c) .. ")", 2)
    end
    local dir = p:match("^(.*)/[^/]+$")
    if dir and not FOLDERS[dir] then
        error("writefile: folder does not exist: " .. dir, 2)
    end
    STAT.fileWrites += 1
    FILESYS[p] = c
end
isfile = function(p)
    return FILESYS[norm(p)] ~= nil
end
getcustomasset = function(p)
    if FILESYS[norm(p)] == nil then
        error("getcustomasset: file does not exist: " .. p, 2)
    end
    return "rbxasset://" .. norm(p)
end
isfolder = function(p)
    return FOLDERS[norm(p)] == true
end
makefolder = function(p)
    p = norm(p)
    local cur = ""
    for part in p:gmatch("[^/]+") do
        cur = cur == "" and part or cur .. "/" .. part
        FOLDERS[cur] = true
    end
end
listfiles = function(p)
    p = norm(p)
    if not FOLDERS[p] then
        error("listfiles: folder does not exist: " .. p, 2)
    end
    local out = {}
    for f in pairs(FILESYS) do
        local d = f:match("^(.*)/[^/]+$") or ""
        if d == p then
            table.insert(out, f)
        end
    end
    table.sort(out)
    return out
end
delfile = function(p)
    p = norm(p)
    if FILESYS[p] == nil then
        error("delfile: file does not exist", 2)
    end
    FILESYS[p] = nil
end
CLIPBOARD = nil
setclipboard = function(t)
    if rawType(t) ~= "string" then
        error("setclipboard: string expected")
    end
    CLIPBOARD = t
end
identifyexecutor = function()
    return "MockExec", "1.0"
end
QUEUED = {}
queue_on_teleport = function(s)
    table.insert(QUEUED, s)
end
local GENV = {}
getgenv = function()
    return GENV
end
