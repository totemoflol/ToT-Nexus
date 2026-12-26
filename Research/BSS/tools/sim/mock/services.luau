--[[
    mock/services.luau
    The services, the executor's functions, input and the frame loop. SIM is what the tests use:

        SIM.run(seconds)  SIM.step()  SIM.runUntil(test, limit)      let time pass
        SIM.press(gui, touch)  SIM.key("K")  SIM.drag(x, y, x2, y2, steps, touch)
        SIM.sent.<RemoteName>                                        how often it was fired
        LOGS, ERRORS, STAT, NOW                                      what happened so far

    TOUCH = true makes the device a phone without a keyboard.
]]

SIM = { sent = {}, http = {}, asked = {}, invoke = {}, fired = {}, teleports = {}, cores = {}, slow = {}, layoutEvery = 1 }
do
    local gameInst, gameRec = newInst("DataModel")
    gameRec.p.Name = "Game"
    game, Game = gameInst, gameInst
    local services = {}
    local function service(name)
        local s = services[name]
        if s then
            return s
        end
        if not CD[name] then
            error(("'%s' is not a valid Service name"):format(tostring(name)), 3)
        end
        local inst, rec = newInst(name)
        rec.par = gameRec
        table.insert(gameRec.ch, rec)
        services[name] = inst
        return inst
    end
    SIM.service = service
    M("GetService getService FindService service", function(_, n)
        return service(n)
    end)
    M("IsLoaded", function()
        return SIM.notLoaded ~= true
    end)
    M("BindToClose", function() end)
    local function httpGet(_, url)
        STAT.http = (STAT.http or 0) + 1
        SIM.asked[url] = (SIM.asked[url] or 0) + 1
        if SIM.httpDelay ~= 0 then
            task.wait(SIM.httpDelay or 0.05)
        end
        if SIM.offline then
            error("HttpError: ConnectFail", 0)
        end
        local body = SIM.http[url]
        if body == nil and SIM.httpHandler then
            body = SIM.httpHandler(url)
        end
        if body == nil then
            error("HTTP 404 (Not Found) " .. url, 0)
        end
        return body
    end
    gameRec.extra = { HttpGet = httpGet }
    M("HttpGetAsync HttpGet", httpGet)

    -- workspace ---------------------------------------------------------------
    workspace = service("Workspace")
    Workspace = workspace
    WORLD = recOf(workspace)
    G("Workspace", function()
        return true, workspace
    end)
    local cam, camRec = newInst("Camera")
    camRec.p.ViewportSize = VIEW
    cam.Parent = workspace
    WORLD.p.CurrentCamera = cam
    SIM.camera = camRec
    local terrain = newInst("Terrain")
    terrain.Parent = workspace
    G("Terrain", function()
        return true, terrain
    end)
    M("GetServerTimeNow", function()
        return EPOCH + NOW
    end)
    -- a real perspective once a test says SIM.lens = true; without it everything is in the middle, as the older tests expect.
    -- Screen...: from below the 36 px at the top, as presses are told; Viewport...: from the very top
    local function lens()
        return camRec.p.CFrame, math.tan(math.rad(P(camRec, "FieldOfView") / 2)), VIEW.X / VIEW.Y
    end
    local function rayAt(x, y)
        if not SIM.lens then
            return { Origin = V3(0, 0, 0), Direction = V3(0, 0, -1) }
        end
        local frame, tan, aspect = lens()
        return { Origin = frame.Position, Direction = (frame.LookVector + frame.RightVector * ((x / VIEW.X * 2 - 1) * tan * aspect) + frame.UpVector * ((1 - y / VIEW.Y * 2) * tan)).Unit }
    end
    local function seenAt(p, inset)
        if not SIM.lens then
            return V3(VIEW.X / 2, VIEW.Y / 2, 10), true
        end
        local frame, tan, aspect = lens()
        local at = frame:PointToObjectSpace(p)
        local far = math.max(math.abs(at.Z), 1e-6)
        local x, y = (at.X / far / tan / aspect + 1) / 2 * VIEW.X, (1 - at.Y / far / tan) / 2 * VIEW.Y
        return V3(x, y - inset, -at.Z), at.Z < 0 and x >= 0 and x <= VIEW.X and y >= 0 and y <= VIEW.Y
    end
    M("ViewportPointToRay", function(_, x, y)
        return rayAt(x, y)
    end)
    M("ScreenPointToRay", function(_, x, y)
        return rayAt(x, y + 36)
    end)
    M("WorldToViewportPoint", function(_, p)
        return seenAt(p, 0)
    end)
    M("WorldToScreenPoint", function(_, p)
        return seenAt(p, 36)
    end)

    -- players -------------------------------------------------------------------
    local players = service("Players")
    local lp, lpRec = newInst("Player")
    lpRec.p.Name, lpRec.p.DisplayName, lpRec.p.UserId = SIM_NAME or "TestPlayer", SIM_DISPLAY or "Tester", SIM_ID or 111
    lp.Parent = players
    recOf(players).p.LocalPlayer = lp
    SIM.player, SIM.playerRec = lp, lpRec
    M("GetPlayers getPlayers", function(self)
        local o = {}
        for _, c in ipairs(R(self, "GetPlayers").ch) do
            if c.cls.name == "Player" then
                table.insert(o, c.i)
            end
        end
        return o
    end)
    M("GetPlayerFromCharacter", function(_, m)
        for _, player in ipairs(service("Players"):GetPlayers()) do
            if player.Character == m then
                return player
            end
        end
        return nil
    end)
    M("IsInGroup", function()
        return SIM.inGroup == true
    end)
    M("Kick", function(_, m)
        SIM.kicked = m
    end)
    local mouse, mouseRec = newInst("PlayerMouse")
    mouseRec.p.Icon = ""
    M("GetMouse", function()
        return mouse
    end)
    SIM.mouseRec = mouseRec
    local pgui = newInst("PlayerGui")
    pgui.Parent = lp
    SIM.playerGui = pgui
    table.insert(GUIROOTS, recOf(pgui))
    table.insert(GUIROOTS, recOf(service("CoreGui")))
    gethui = function()
        return service("CoreGui")
    end
    cloneref = function(x)
        return x
    end

    function SIM.newCharacter(pos)
        local old = lpRec.p.Character
        if old then
            fireEvent(lpRec, "CharacterRemoving", old)
            for i = #CHARS, 1, -1 do
                if CHARS[i].model == recOf(old) then
                    table.remove(CHARS, i)
                end
            end
            destroyRec(recOf(old))
        end
        local model, mrec = newInst("Model")
        mrec.p.Name = lpRec.p.Name
        local function part(name, size)
            local p, r = newInst("Part")
            r.p.Name, r.p.Size = name, size
            r.p.CFrame = CF(pos.X, pos.Y, pos.Z)
            p.Parent = model
            return p, r
        end
        local root, rootRec = part("HumanoidRootPart", V3(2, 2, 1))
        rootRec.p.CanCollide = false
        rootRec.p.Transparency = 1
        local at = newInst("Attachment")
        recOf(at).p.Name = "RootAttachment"
        at.Parent = root
        part("Torso", V3(2, 2, 1))
        part("Head", V3(1, 1, 1))
        part("Left Leg", V3(1, 2, 1))
        part("Right Leg", V3(1, 2, 1))
        local hum, humRec = newInst("Humanoid")
        humRec.p.WalkSpeed, humRec.p.JumpPower = SIM.walkSpeed or 33.35, SIM.jumpPower or 77
        hum.Parent = model
        mrec.p.PrimaryPart = root
        model.Parent = workspace
        local ch = { model = mrec, root = rootRec, hum = humRec, state = "Running", vy = 0 }
        table.insert(CHARS, ch)
        SIM.ch = ch
        lpRec.p.Character = model
        firePropSignal(lpRec, "Character")
        fireEvent(lpRec, "CharacterAdded", model)
        return model
    end

    -- run service ----------------------------------------------------------------
    local run = service("RunService")
    local runRec = recOf(run)
    M("IsClient IsRunning", function()
        return true
    end)
    M("IsStudio IsServer IsEdit", function()
        return false
    end)
    M("Set3dRenderingEnabled", function(_, v)
        SIM.render3d = v
    end)
    local bound = {}
    M("BindToRenderStep", function(_, n, p, f)
        bound[n] = f
    end)
    M("UnbindFromRenderStep", function(_, n)
        bound[n] = nil
    end)

    -- tween, debris, content, text, teleport, core gui -------------------------------
    service("TweenService")
    service("HttpService")
    M("GetValue", function(self, ...)
        local rec = R(self, "GetValue")
        if rec.cls.name == "TweenService" then
            local x, s, d = ...
            return ease({ EasingStyle = s, EasingDirection = d }, x)
        end
        return rec.value and rec.value() or 0
    end)
    M("AddItem", function(_, inst, t)
        task.delay(t or 10, function()
            if isInst(inst) then
                destroyRec(recOf(inst))
            end
        end)
    end)
    M("PreloadAsync", function(_, list)
        task.wait(0.05)
    end)
    M("GetTextSize", function(_, text, size, font, frame)
        local w = 0
        local lines = wrapLines(text, font, size, frame.X)
        for _, l in ipairs(lines) do
            w = mathmax(w, textWidth(l, font, size))
        end
        return V2(w, #lines * size)
    end)
    M("Teleport TeleportToPlaceInstance TeleportAsync", function(_, place, who)
        table.insert(SIM.teleports, { place = place, t = NOW })
    end)
    M("SetCore", function(_, k, v)
        table.insert(SIM.cores, { k, v })
    end)
    M("GetCore", function()
        return true
    end)
    local coreOn = {}
    M("SetCoreGuiEnabled", function(_, t, v)
        coreOn[t.Name] = v
    end)
    M("GetCoreGuiEnabled", function(_, t)
        return coreOn[t.Name] ~= false
    end)

    -- gui service, log service, stats, network -----------------------------------------
    M("GetGuiInset", function()
        return V2(0, 36), V2(0, 0)
    end)
    M("GetErrorMessage", function()
        return SIM.errorMessage or ""
    end)
    M("GetErrorCode", function()
        return SIM.errorCode or Enum.ConnectionError.OK
    end)
    M("IsTenFootInterface", function()
        return false
    end)
    local logRec = recOf(service("LogService"))
    local MT = {
        Output = Enum.MessageType.MessageOutput,
        Warning = Enum.MessageType.MessageWarning,
        Error = Enum.MessageType.MessageError,
    }
    messageOut = function(text, level)
        fireEvent(logRec, "MessageOut", text, MT[level] or Enum.MessageType.MessageInfo)
    end
    M("GetLogHistory", function()
        local o = {}
        for i, l in ipairs(LOGS) do
            o[i] =
                { message = l.text, messageType = MT[l.level] or Enum.MessageType.MessageInfo, timestamp = EPOCH + l.t }
        end
        return o
    end)
    local function folder(name, parent)
        local f, r = newInst("Folder")
        r.p.Name = name
        f.Parent = parent
        return f, r
    end
    local network = folder("Network", service("Stats"))
    local serverStats = folder("ServerStatsItem", network)
    local ping, pingRec = newInst("StatsItem")
    pingRec.p.Name = "Data Ping"
    pingRec.value = function()
        return 60
    end
    ping.Parent = serverStats
    M("GetValueString", function(self)
        return tostring(METHODS.GetValue(self))
    end)
    M("GetTotalMemoryUsageMb", function()
        return 1500
    end)
    local replicator = newInst("ClientReplicator")
    replicator.Parent = service("NetworkClient")
    function SIM.disconnectServer(message, code)
        SIM.errorMessage, SIM.errorCode = message, code or Enum.ConnectionError.DisconnectLuaKick
        destroyRec(recOf(replicator))
        fireEvent(recOf(service("GuiService")), "ErrorMessageChanged", message)
    end

    -- settings() ---------------------------------------------------------------------
    local rendering = { QualityLevel = Enum.QualityLevel.Automatic, MeshPartDetailLevel = 0 }
    settings = function()
        return { Rendering = rendering }
    end
    SIM.rendering = rendering

    -- remotes ------------------------------------------------------------------------
    M("FireServer", function(self, ...)
        local rec = R(self, "FireServer")
        SIM.sent[rec.p.Name] = (SIM.sent[rec.p.Name] or 0) + 1
        if SIM.logRemotes then
            note("Output", "FIRE " .. rec.p.Name .. " " .. join(...))
        end
        local h = SIM.invoke[rec.p.Name]
        if h then
            h(...)
        end
    end)
    M("InvokeServer", function(self, ...)
        local rec = R(self, "InvokeServer")
        SIM.sent[rec.p.Name] = (SIM.sent[rec.p.Name] or 0) + 1
        if SIM.logRemotes then
            note("Output", "INVOKE " .. rec.p.Name .. " " .. join(...))
        end
        if SIM.errorCode then
            task.wait(1e9)
        end
        task.wait(0.06)
        local h = SIM.invoke[rec.p.Name]
        if h then
            return h(...)
        end
        return nil
    end)

    -- tags ---------------------------------------------------------------------------
    local tagged = {} -- tag -> instances in the order they got it
    M("AddTag", function(_, inst, tag)
        tagged[tag] = tagged[tag] or {}
        table.insert(tagged[tag], inst)
    end)
    M("GetTagged", function(_, tag)
        local out = {}
        for _, inst in ipairs(tagged[tag] or {}) do
            if inst:IsDescendantOf(game) then
                table.insert(out, inst)
            end
        end
        return out
    end)

    -- modules ------------------------------------------------------------------------
    function SIM.module(parent, name, value)
        local m, r = newInst("ModuleScript")
        r.p.Name = name
        r.module = value
        m.Parent = parent
        return m, r
    end
    require = function(m)
        if not isInst(m) then
            error("Attempted to call require with invalid argument(s).", 2)
        end
        local r = recOf(m)
        if r.cls.name ~= "ModuleScript" then
            error("Attempted to call require with invalid argument(s).", 2)
        end
        STAT.gameRequires = (STAT.gameRequires or 0) + 1
        if rawType(r.module) == "function" and not r.loaded then
            r.module = r.module()
            r.loaded = true
        end
        if r.module == nil then
            error("Module code did not return exactly one value", 2)
        end
        return r.module
    end

    -- executor extras -----------------------------------------------------------------
    HOOKS = {}
    ORIGINALS = {} -- hookable function -> its implementation
    function SIM.hookable(impl)
        local f
        f = function(...)
            local h = HOOKS[f]
            if h then
                return h(...)
            end
            return impl(...)
        end
        ORIGINALS[f] = impl
        return f
    end
    hookfunction = function(target, hook)
        if not ORIGINALS[target] then
            error("hookfunction: not a hookable mock function", 2)
        end
        local old = HOOKS[target] or ORIGINALS[target]
        HOOKS[target] = hook
        return old
    end
    newcclosure = function(f)
        return f
    end
    IDENTITY = setmetatable({}, { __mode = "k" }) -- thread -> its rights, 8 like on Delta
    getthreadidentity = function()
        return IDENTITY[coroutine.running()] or 8
    end
    setthreadidentity = function(level)
        IDENTITY[coroutine.running()] = level
    end
    UPVALUES = {}
    debug = setmetatable({
        getupvalue = function(f, i)
            return UPVALUES[f] and UPVALUES[f][i]
        end,
    }, { __index = debug })
    setfpscap = function(limit)
        SIM.fpsCap = limit
    end
    getfpscap = function()
        return SIM.fpsCap or 60
    end
    firesignal = function(s, ...)
        if typeof(s) ~= "RBXScriptSignal" then
            error("firesignal: signal expected", 2)
        end
        fire(s, ...)
    end

    -- ========================== input ==========================
    local uis = service("UserInputService")
    local uisRec = recOf(uis)
    SIM.uis = uisRec
    if TOUCH then
        uisRec.p.TouchEnabled = true
        uisRec.p.KeyboardEnabled = false
        uisRec.p.MouseEnabled = false
    end
    SIM.mouse = { x = VIEW.X / 2, y = VIEW.Y / 2 - 36 }
    M("GetMouseLocation", function()
        return V2(SIM.mouse.x, SIM.mouse.y + 36)
    end)
    M("IsKeyDown", function()
        return false
    end)
    M("IsMouseButtonPressed", function()
        return SIM.pressed ~= nil
    end)
    M("GetFocusedTextBox", function()
        return SIM.focused and SIM.focused.i
    end)
    M("GetLastInputType", function()
        return TOUCH and Enum.UserInputType.Touch or Enum.UserInputType.MouseMovement
    end)

    local function intersect(a, x, y, w, h)
        local x1, y1 = mathmax(a[1], x), mathmax(a[2], y)
        local x2, y2 = mathmin(a[1] + a[3], x + w), mathmin(a[2] + a[4], y + h)
        return { x1, y1, mathmax(0, x2 - x1), mathmax(0, y2 - y1) }
    end
    local function paint(rec, clip, out)
        local kids = {}
        for i, c in ipairs(rec.ch) do
            if c.cls.isa.GuiObject and P(c, "Visible") and c.ax then
                c.ix = i
                table.insert(kids, c)
            end
        end
        table.sort(kids, function(a, b)
            local x, y = P(a, "ZIndex"), P(b, "ZIndex")
            if x ~= y then
                return x < y
            end
            return a.ix < b.ix
        end)
        for _, c in ipairs(kids) do
            table.insert(out, { c, clip })
            local cl = clip
            if P(c, "ClipsDescendants") or c.cls.isa.ScrollingFrame then
                cl = intersect(clip, c.ax, c.ay, c.aw, c.ah)
            end
            paint(c, cl, out)
        end
        return out
    end
    function SIM.painted()
        layoutAll()
        local guis = {}
        for _, root in ipairs(GUIROOTS) do
            for i, g in ipairs(root.ch) do
                if g.cls.isa.ScreenGui and P(g, "Enabled") then -- a SurfaceGui hangs in the world
                    table.insert(guis, g)
                end
            end
        end
        table.sort(guis, function(a, b)
            local x, y = P(a, "DisplayOrder"), P(b, "DisplayOrder")
            if x ~= y then
                return x < y
            end
            return a.id < b.id
        end)
        local out = {}
        for _, g in ipairs(guis) do
            paint(g, { 0, -36, VIEW.X, VIEW.Y }, out)
        end
        return out
    end
    local function under(x, y) -- topmost first
        local list, out = SIM.painted(), {}
        for i = #list, 1, -1 do
            local rec, clip = list[i][1], list[i][2]
            if
                x >= rec.ax
                and x < rec.ax + rec.aw
                and y >= rec.ay
                and y < rec.ay + rec.ah
                and x >= clip[1]
                and x < clip[1] + clip[3]
                and y >= clip[2]
                and y < clip[2] + clip[4]
            then
                table.insert(out, rec)
            end
        end
        return out
    end
    SIM.under = under
    local function sinks(rec)
        return rec.cls.isa.GuiButton or rec.cls.name == "TextBox" or P(rec, "Active")
    end
    local function newInput(kind, x, y, state)
        local i, r = newInst("InputObject")
        r.p.UserInputType, r.p.UserInputState, r.p.Position =
            Enum.UserInputType[kind], Enum.UserInputState[state], V3(x, y, 0)
        return i, r
    end
    local function reached(list) -- the objects an input gets to: down to the first that sinks it
        local out, sunk = {}, false
        for _, rec in ipairs(list) do
            table.insert(out, rec)
            if sinks(rec) then
                sunk = true
                break
            end
        end
        return out, sunk
    end
    local hover = {}
    local function updateHover(x, y)
        local list = under(x, y)
        local now = {}
        for _, rec in ipairs(list) do
            now[rec] = true
        end
        for rec in pairs(hover) do
            if not now[rec] then
                hover[rec] = nil
                if not rec.dead then
                    fireEvent(rec, "MouseLeave", x, y)
                    if P(rec, "Visible") then
                        local i, r = newInput("MouseMovement", x, y, "End")
                        fireEvent(rec, "InputEnded", i)
                    end
                end
            end
        end
        for rec in pairs(now) do
            if not hover[rec] then
                hover[rec] = true
                fireEvent(rec, "MouseEnter", x, y)
                local i = newInput("MouseMovement", x, y, "Begin")
                fireEvent(rec, "InputBegan", i)
            end
        end
        return list
    end
    local function scrollable(rec)
        while rec do
            if rec.cls.isa.ScrollingFrame and P(rec, "ScrollingEnabled") and (rec.canvasH or 0) > rec.ah + 0.5 then
                return rec
            end
            rec = rec.par
        end
    end
    local function scrollBy(rec, dy)
        local cp = P(rec, "CanvasPosition")
        local new = V2(cp.X, math.clamp(cp.Y + dy, 0, mathmax(0, rec.canvasH - rec.ah)))
        if new ~= cp then
            rec.p.CanvasPosition = new
            LAYOUTDIRTY = true
            firePropSignal(rec, "CanvasPosition")
        end
    end
    function SIM.move(x, y)
        SIM.mouse.x, SIM.mouse.y = x, y
        if SIM.pressed and SIM.pressed.touch then
            local pr = SIM.pressed
            local dy = y - pr.ly
            pr.lx, pr.ly = x, y
            pr.rec.p.Position = V3(x, y, 0)
            pr.rec.p.UserInputState = Enum.UserInputState.Change
            if not pr.scroll and not pr.noScroll and (mathabs(x - pr.x) > 8 or mathabs(y - pr.y) > 8) then
                local s = pr.top and scrollable(pr.top)
                if s and mathabs(y - pr.y) >= mathabs(x - pr.x) then
                    pr.scroll = s
                else
                    pr.noScroll = true
                end
            end
            if pr.scroll then
                scrollBy(pr.scroll, -dy)
            end
            for _, rec in ipairs(pr.list) do
                if not rec.dead then
                    fireEvent(rec, "InputChanged", pr.input)
                end
            end
            fireEvent(uisRec, "InputChanged", pr.input, pr.sunk)
            firePropSignal(pr.rec, "Position")
            return
        end
        local list = updateHover(x, y)
        local input = newInput("MouseMovement", x, y, "Change")
        for _, rec in ipairs((reached(list))) do
            fireEvent(rec, "InputChanged", input)
        end
        fireEvent(uisRec, "InputChanged", input, false)
    end
    function SIM.down(x, y, touch)
        if not touch then
            SIM.move(x, y)
        end
        SIM.mouse.x, SIM.mouse.y = x, y
        local list, sunk = reached(under(x, y))
        local input, rec = newInput(touch and "Touch" or "MouseButton1", x, y, "Begin")
        local top = list[#list]
        SIM.pressed = {
            input = input,
            rec = rec,
            list = list,
            sunk = sunk,
            x = x,
            y = y,
            lx = x,
            ly = y,
            touch = touch,
            top = list[1],
            button = sunk and top.cls.isa.GuiButton and top or nil,
        }
        if SIM.focused and not (sunk and top == SIM.focused) then
            SIM.unfocus(false)
        end
        for _, r in ipairs(list) do
            fireEvent(r, "InputBegan", input)
        end
        fireEvent(uisRec, "InputBegan", input, sunk)
        if SIM.pressed.button and P(SIM.pressed.button, "Interactable") then
            fireEvent(SIM.pressed.button, "MouseButton1Down", x, y)
        end
        if sunk and top.cls.name == "TextBox" and P(top, "TextEditable") then
            SIM.focus(top)
        end
        return top
    end
    function SIM.up()
        local pr = SIM.pressed
        if not pr then
            return
        end
        SIM.pressed = nil
        local x, y = SIM.mouse.x, SIM.mouse.y
        pr.rec.p.UserInputState = Enum.UserInputState.End
        pr.rec.p.Position = V3(x, y, 0)
        local list = reached(under(x, y))
        local over = {}
        for _, r in ipairs(list) do
            over[r] = true
        end
        for _, r in ipairs(list) do
            fireEvent(r, "InputEnded", pr.input)
        end
        firePropSignal(pr.rec, "UserInputState")
        fireEvent(uisRec, "InputEnded", pr.input, pr.sunk)
        local b = pr.button
        if b and not b.dead and over[b] and not pr.scroll and P(b, "Interactable") then
            fireEvent(b, "MouseButton1Up", x, y)
            fireEvent(b, "MouseButton1Click")
            fireEvent(b, "Activated", pr.input, 1)
        end
        return b
    end
    function SIM.centre(inst)
        layoutAll()
        local r = isInst(inst) and recOf(inst) or inst
        return r.ax + r.aw / 2, r.ay + r.ah / 2
    end
    function SIM.click(x, y, touch)
        local top = SIM.down(x, y, touch)
        SIM.step()
        SIM.up()
        SIM.step()
        return top
    end
    -- clicks an instance the way a person would (fails when something covers it or it is clipped away)
    function SIM.press(inst, touch)
        local x, y = SIM.centre(inst)
        local top = SIM.click(x, y, touch)
        return top == recOf(inst), top
    end
    function SIM.drag(x1, y1, x2, y2, steps, touch)
        SIM.down(x1, y1, touch)
        SIM.step()
        for i = 1, steps or 10 do
            local t = i / (steps or 10)
            SIM.move(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
            SIM.step()
        end
        SIM.up()
        SIM.step()
    end
    function SIM.wheel(x, y, dir)
        SIM.move(x, y)
        local list = under(x, y)
        local s = list[1] and scrollable(list[1])
        if s then
            scrollBy(s, -dir * 60)
        end
        local input = newInput("MouseWheel", x, y, "Change")
        recOf(input).p.Position = V3(x, y, dir)
        fireEvent(uisRec, "InputChanged", input, s ~= nil)
    end
    function SIM.focus(rec)
        if SIM.focused == rec then
            return
        end
        if SIM.focused then
            SIM.unfocus(false)
        end
        SIM.focused = rec
        if P(rec, "ClearTextOnFocus") then
            rawSetProp(rec, "Text", "")
        end
        fireEvent(rec, "Focused")
        fireEvent(uisRec, "TextBoxFocused", rec.i)
    end
    function SIM.unfocus(enter)
        local rec = SIM.focused
        if not rec then
            return
        end
        SIM.focused = nil
        fireEvent(rec, "FocusLost", enter == true, enter and SIM.keyInput("Return", "Begin") or nil)
        fireEvent(uisRec, "TextBoxFocusReleased", rec.i)
    end
    M("CaptureFocus", function(self)
        SIM.focus(R(self, "CaptureFocus"))
    end)
    M("ReleaseFocus", function(self, e)
        if SIM.focused == R(self, "ReleaseFocus") then
            SIM.unfocus(e)
        end
    end)
    M("IsFocused", function(self)
        return SIM.focused == R(self, "IsFocused")
    end)
    function SIM.type(text, enter) -- one character at a time into the focused box
        local rec = SIM.focused
        if not rec then
            error("no focused TextBox")
        end
        for _, code in utf8.codes(text) do
            rawSetProp(rec, "Text", (rec.p.Text or "") .. utf8.char(code))
            SIM.step()
        end
        if enter ~= nil then
            SIM.unfocus(enter)
        end
    end
    function SIM.keyInput(key, state)
        local i, r = newInput("Keyboard", 0, 0, state)
        r.p.KeyCode = Enum.KeyCode[key]
        return i
    end
    function SIM.key(key)
        local processed = SIM.focused ~= nil
        fireEvent(uisRec, "InputBegan", SIM.keyInput(key, "Begin"), processed)
        if SIM.onKey then
            SIM.onKey(key, true)
        end
        SIM.step()
        fireEvent(uisRec, "InputEnded", SIM.keyInput(key, "End"), processed)
    end
    M("SendKeyEvent", function(_, down, key)
        if typeof(key) ~= "EnumItem" then
            error("SendKeyEvent: KeyCode expected", 2)
        end
        STAT.keys = (STAT.keys or 0) + 1
        fireEvent(
            uisRec,
            down and "InputBegan" or "InputEnded",
            SIM.keyInput(key.Name, down and "Begin" or "End"),
            SIM.focused ~= nil
        )
        if SIM.onKey then
            SIM.onKey(key.Name, down)
        end
    end)
    M("SendMouseButtonEvent", function(_, x, y, button, down)
        STAT.mouseEvents = (STAT.mouseEvents or 0) + 1
        if SIM.onMouse then
            SIM.onMouse(x, y, button, down)
        end
    end)
    M(
        "CaptureController ClickButton1 ClickButton2 Button1Down Button1Up Button2Down Button2Up MoveMouse TypeKey SetKeyDown SetKeyUp",
        function()
            STAT.virtualUser = (STAT.virtualUser or 0) + 1
        end
    )

    -- ========================== frame loop ==========================
    -- one frame: tweens, RenderStepped, due threads, Stepped, physics, Heartbeat, deferred, layout
    function SIM.step(dt)
        dt = dt or FRAME
        NOW += dt
        STAT.frames += 1
        sliceStart = rawClock()
        local t0 = rawClock()
        stepTweens(dt)
        local t1 = rawClock()
        SIM.tweenCpu = (SIM.tweenCpu or 0) + t1 - t0
        fireEvent(runRec, "PreRender", dt)
        fireEvent(runRec, "RenderStepped", dt)
        for _, f in pairs(table.clone(bound)) do
            task.spawn(f, dt)
        end
        local due, keep = {}, {}
        for _, w in ipairs(waiting) do
            if w[1] <= NOW + 1e-9 then
                table.insert(due, w)
            else
                table.insert(keep, w)
            end
        end
        waiting = keep
        for _, w in ipairs(due) do
            if SIM.profile then
                local a = rawClock()
                resume(w[2], if w[4] then table.unpack(w[4], 1, w[4].n) else NOW - w[3])
                SIM.profile(w[2], rawClock() - a)
            elseif w[4] then
                resume(w[2], table.unpack(w[4], 1, w[4].n))
            else
                resume(w[2], NOW - w[3])
            end
        end
        fireEvent(runRec, "Stepped", NOW - 100, dt)
        fireEvent(runRec, "PreSimulation", dt)
        local t2 = rawClock()
        for _, ch in ipairs(table.clone(CHARS)) do
            stepCharacter(ch, math.min(dt, 1 / 15)) -- as Roblox does it: measured at 5 and 8 frames a second
        end
        if SIM.world then
            SIM.world(dt)
        end
        local t3 = rawClock()
        fireEvent(runRec, "PostSimulation", dt)
        fireEvent(runRec, "Heartbeat", dt)
        flushDeferred()
        local t4 = rawClock()
        local cpu = (t2 - t1) + (t4 - t3)
        STAT.cpu += cpu
        SIM.frameCpu = cpu
        if cpu > (SIM.worst or 0) then
            SIM.worst = cpu
            SIM.worstAt = NOW
        end
        if SIM.layoutEvery > 0 and STAT.frames % SIM.layoutEvery == 0 then
            layoutAll()
            fireLayoutSignals()
        end
        SIM.engineCpu = (SIM.engineCpu or 0) + rawClock() - t4 + (t3 - t2) + (t1 - t0)
    end
    function SIM.run(seconds, dt)
        local untilTime = NOW + seconds
        while NOW < untilTime - 1e-9 do
            SIM.step(dt)
        end
    end
    function SIM.runUntil(pred, limit, dt)
        local untilTime = NOW + (limit or 60)
        while NOW < untilTime do
            SIM.step(dt)
            local v = pred()
            if v then
                return v
            end
        end
        return nil
    end
    function SIM.now()
        return NOW - 100
    end
    function SIM.threads()
        local n = 0
        for _, w in ipairs(waiting) do
            if coroutine.status(w[2]) == "suspended" then
                n += 1
            end
        end
        return n
    end

    -- helpers for tests ---------------------------------------------------------------
    SIM.stat, SIM.errors, SIM.logs, SIM.propcount = STAT, ERRORS, LOGS, PROPCOUNT
    SIM.rec, SIM.P, SIM.print, SIM.rawclock, SIM.json = recOf, P, realprint, rawClock, jsonEncode
    SIM.descendants = function(inst)
        return descendantsOf(isInst(inst) and recOf(inst) or inst, {})
    end
    SIM.set = rawSetProp
    SIM.fire = fireEvent
    SIM.newInst = newInst
    SIM.destroy = destroyRec
    SIM.setState = setState
    SIM.view = function(w, h)
        VIEW = V2(w, h)
        LAYOUTDIRTY = true
        rawSetProp(camRec, "ViewportSize", VIEW)
    end
    SIM.activeTweens = function()
        local n = 0
        for t in pairs(activeTweens) do
            if t.playing and not t.gone then
                n += 1
            end
        end
        return n
    end
    SIM.cf, SIM.v3 = CF, V3
end
