-- ==================================================================================
-- ToT Hub | Import Tool (whitelisted devs only)
-- Say "import" in chat within 3 minutes of loading to open the remote dumper.
-- Output is auto-copied to clipboard; also saveable as a text file.
-- ==================================================================================

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer

local WINDOW_SECONDS = nil -- nil = monitor forever

local ACCENT = Color3.fromRGB(124, 92, 255)
local ACCENT2 = Color3.fromRGB(64, 224, 255)
local TEXT = Color3.fromRGB(235, 238, 250)
local MUTED = Color3.fromRGB(148, 152, 176)
local CARD = Color3.fromRGB(16, 17, 26)
local PANEL = Color3.fromRGB(20, 21, 31)
local ITEM = Color3.fromRGB(25, 26, 38)
local RED = Color3.fromRGB(255, 92, 110)

-- SECURITY: fetch the global whitelist directly and check locally.
-- Spoofing getgenv() does nothing; only the repo file decides.
local GLOBAL_WHITELIST_URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader/Whitelist.lua"

local okWl, wl = pcall(function()
    return loadstring(game:HttpGet(GLOBAL_WHITELIST_URL))()
end)
if not okWl or type(wl) ~= "table" then return end

local allowed = (wl.ids and wl.ids[LocalPlayer.UserId] == true)
    or (wl.names and wl.names[string.lower(LocalPlayer.Name)] == true)
if not allowed then return end

-- ==================================================================================
-- UI
-- ==================================================================================
local gui = Instance.new("ScreenGui")
gui.Name = "ToTNexusImport"
gui.DisplayOrder = 1000001
gui.ResetOnSpawn = false
gui.Enabled = false
pcall(function()
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)

local card = Instance.new("CanvasGroup")
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.Position = UDim2.fromScale(0.5, 0.5)
card.Size = UDim2.fromOffset(520, 468)
card.BackgroundColor3 = CARD
card.GroupTransparency = 1
card.BorderSizePixel = 0
card.Parent = gui

Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
local stroke = Instance.new("UIStroke", card)
stroke.Color = Color3.fromRGB(58, 60, 92)
stroke.Transparency = 0.35

local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(20, 14)
title.Size = UDim2.new(1, -70, 0, 26)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBlack
title.TextSize = 20
title.TextColor3 = TEXT
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Import Tool"
title.Parent = card

local subtitle = Instance.new("TextLabel")
subtitle.Position = UDim2.fromOffset(20, 40)
subtitle.Size = UDim2.new(1, -70, 0, 14)
subtitle.BackgroundTransparency = 1
subtitle.Font = Enum.Font.Gotham
subtitle.TextSize = 12
subtitle.TextColor3 = MUTED
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Text = "Remote dumper"
subtitle.Parent = card

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -16, 0, 16)
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.BackgroundColor3 = ITEM
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.TextColor3 = MUTED
closeBtn.Text = "X"
closeBtn.Parent = card
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local outputFrame = Instance.new("ScrollingFrame")
outputFrame.Position = UDim2.fromOffset(20, 64)
outputFrame.Size = UDim2.new(1, -40, 0, 232)
outputFrame.BackgroundColor3 = PANEL
outputFrame.BorderSizePixel = 0
outputFrame.ScrollBarThickness = 4
outputFrame.ScrollBarImageColor3 = ACCENT
outputFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
outputFrame.CanvasSize = UDim2.new()
outputFrame.Parent = card
Instance.new("UICorner", outputFrame).CornerRadius = UDim.new(0, 8)

local outputPad = Instance.new("UIPadding", outputFrame)
outputPad.PaddingTop = UDim.new(0, 10)
outputPad.PaddingBottom = UDim.new(0, 10)
outputPad.PaddingLeft = UDim.new(0, 10)
outputPad.PaddingRight = UDim.new(0, 10)

local output = Instance.new("TextLabel")
output.Size = UDim2.new(1, 0, 0, 0)
output.AutomaticSize = Enum.AutomaticSize.Y
output.BackgroundTransparency = 1
output.Font = Enum.Font.Code
output.TextSize = 12
output.TextColor3 = TEXT
output.TextXAlignment = Enum.TextXAlignment.Left
output.TextYAlignment = Enum.TextYAlignment.Top
output.TextWrapped = true
output.Text = 'Press "Run Export"'
output.Parent = outputFrame

local function makeButton(text, x, w, bg, fg, y)
    local b = Instance.new("TextButton")
    b.Position = UDim2.fromOffset(x, y)
    b.Size = UDim2.fromOffset(w, 38)
    b.BackgroundColor3 = bg
    b.Font = Enum.Font.GothamBold
    b.TextSize = 14
    b.TextColor3 = fg
    b.Text = text
    b.Parent = card
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
    if bg ~= ACCENT and bg ~= ACCENT2 then
        local s = Instance.new("UIStroke", b)
        s.Color = Color3.fromRGB(58, 60, 92)
        s.Transparency = 0.4
    end
    b.AutoButtonColor = true
    return b
end

local status = Instance.new("TextLabel")
status.Position = UDim2.fromOffset(20, 436)
status.Size = UDim2.new(1, -40, 0, 16)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.TextColor3 = MUTED
status.TextXAlignment = Enum.TextXAlignment.Left
status.Text = ""
status.Parent = card

local function setStatus(msg, color)
    status.Text = msg
    status.TextColor3 = color or MUTED
end

-- ==================================================================================
-- Export (TND2 compact blob via Loader/Tools/codec.lua; plain text fallback)
-- Quick Export: ReplicatedStorage + workspace
-- Deep Export:  DEX-style scan of every service (game:GetChildren + GetService)
-- ==================================================================================
local CODEC_URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader/Tools/codec.lua"

local codecOk, codec = pcall(function()
    return loadstring(game:HttpGet(CODEC_URL))()
end)
if not codecOk then codec = nil end

local lastDump = nil
local view = "dump" -- which content the box is showing: "dump" | "spy"
local spyLog = {} -- captured remote calls (spy)

local function gameName()
    local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, game.PlaceId)
    if ok and info and info.Name then return info.Name end
    return "Place " .. game.PlaceId
end

-- Services that only hold client-side noise
local SKIP_SERVICES = {
    CoreGui = true,
    CorePackages = true,
    RobloxReplicatedStorage = true,
}

local function runExport(mode)
    local remotes = {}
    local seen = {}
    local events, funcs = 0, 0

    local function collect(root)
        pcall(function()
            for _, obj in ipairs(root:GetDescendants()) do
                if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                    local p = obj:GetFullName()
                    if not seen[p] then
                        seen[p] = true
                        remotes[#remotes + 1] = {
                            path = p,
                            name = obj.Name,
                            isFunction = obj:IsA("RemoteFunction"),
                        }
                        if obj:IsA("RemoteFunction") then
                            funcs = funcs + 1
                        else
                            events = events + 1
                        end
                    end
                end
            end
        end)
    end

    if mode == "deep" then
        -- DEX-style: scan every service in the DataModel.
        -- Skips the quick-scan roots (RS + workspace) so the deep dump only
        -- contains what the quick export DOESN'T already cover (compact, no overlap).
        local quickRoots = {
            [game:GetService("ReplicatedStorage")] = true,
            [workspace] = true,
        }

        local services, listed = {}, {}
        for _, s in ipairs(game:GetChildren()) do
            services[#services + 1] = s
            listed[s] = true
        end
        for _, name in ipairs({
            "ReplicatedStorage", "Workspace", "ReplicatedFirst", "Lighting",
            "Players", "StarterGui", "StarterPack", "StarterPlayer",
            "SoundService", "Chat", "TextChatService", "LocalizationService",
        }) do
            local ok, s = pcall(game.GetService, game, name)
            if ok and s and not listed[s] then
                listed[s] = true
                services[#services + 1] = s
            end
        end

        local scanned = 0
        for _, s in ipairs(services) do
            if not SKIP_SERVICES[s.Name] and not quickRoots[s] then
                setStatus("Deep scan: " .. s.Name .. "...", MUTED)
                collect(s)
                scanned = scanned + 1
                if scanned % 4 == 0 then
                    task.wait() -- let the UI breathe
                end
            end
        end
    else
        collect(game:GetService("ReplicatedStorage"))
        collect(workspace)
    end

    if codec then
        -- Compact TND2 blob (grouped + LZSS + base64) - decoded via Loader/Tools/decode.lua
        lastDump = codec.encodeDump(gameName(), game.PlaceId, game.GameId, remotes)
        output.Text = table.concat({
            gameName() .. "  [" .. (mode == "deep" and "deep" or "quick") .. "]",
            "Remotes: " .. #remotes .. "  (Events: " .. events .. ", Functions: " .. funcs .. ")",
            "Blob: " .. #lastDump .. " chars",
            "",
            lastDump:sub(1, 96) .. (#lastDump > 96 and "..." or ""),
        }, "\n")
    else
        -- Fallback: plain text dump
        local lines = {}
        for _, r in ipairs(remotes) do
            lines[#lines + 1] = r.path .. "  [" .. (r.isFunction and "RemoteFunction" or "RemoteEvent") .. "]"
        end
        table.sort(lines)
        lastDump = string.format(
            "# %s\nPlaceId: %d | UniverseId: %d | Dumped: %s\n\n## Remotes (%d)\n\n%s",
            gameName(), game.PlaceId, game.GameId, os.date("%Y-%m-%d %H:%M"), #remotes,
            table.concat(lines, "\n")
        )
        output.Text = lastDump
    end

    outputFrame.CanvasPosition = Vector2.new()
    view = "dump"

    if setclipboard then
        setclipboard(lastDump)
        setStatus("Blob ready (" .. #lastDump .. " chars) - copied to clipboard!", ACCENT2)
    else
        setStatus("Dump ready (" .. #lastDump .. " chars)", ACCENT2)
    end

    return lastDump
end

-- Row 1: exports
makeButton("Quick Export", 20, 230, ACCENT, TEXT, 306).MouseButton1Click:Connect(function()
    lastDump = runExport("quick")
end)

makeButton("Deep Export", 270, 230, ACCENT2, CARD, 306).MouseButton1Click:Connect(function()
    lastDump = runExport("deep")
end)

-- Row 2: clipboard / file (copies whatever is on screen: spy log or dump)
makeButton("Copy", 20, 225, ITEM, TEXT, 350).MouseButton1Click:Connect(function()
    if not setclipboard then
        setStatus("No clipboard support in this executor", MUTED)
        return
    end

    local content
    if view == "spy" then
        content = #spyLog > 0 and table.concat(spyLog, "\n") or nil
    else
        content = lastDump
    end

    if content then
        setclipboard(content)
        setStatus("Copied to clipboard", ACCENT2)
    else
        setStatus("Nothing to copy yet", MUTED)
    end
end)

makeButton("Save", 275, 225, ITEM, TEXT, 350).MouseButton1Click:Connect(function()
    if not writefile then
        setStatus("writefile unsupported here - use Copy", MUTED)
        return
    end

    if view == "spy" then
        if #spyLog == 0 then
            setStatus("Nothing to save yet", MUTED)
            return
        end
        writefile("ToT-Nexus-spylog.txt", table.concat(spyLog, "\n"))
        setStatus("Saved ToT-Nexus-spylog.txt to workspace folder", ACCENT2)
    else
        if not lastDump then
            setStatus("Run the export first", MUTED)
            return
        end
        local ext = codec and ".tnd" or ".txt"
        writefile("ToT-Nexus-dump" .. ext, lastDump)
        setStatus("Saved ToT-Nexus-dump" .. ext .. " to workspace folder", ACCENT2)
    end
end)

-- Drag handle: header strip (buttons above it still receive their clicks)
local UserInputService = game:GetService("UserInputService")

local dragBar = Instance.new("Frame")
dragBar.Size = UDim2.new(1, 0, 0, 58)
dragBar.BackgroundTransparency = 1
dragBar.Active = true
dragBar.ZIndex = 0 -- stay below buttons/labels so they keep their clicks
dragBar.Parent = card

do
    local dragging, dragStart, startPos
    dragBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = card.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            card.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- ==================================================================================
-- Remote spy (Cobalt-class: hookmetamethod __namecall + newcclosure)
-- Logs FireServer AND InvokeServer with fully serialized args.
-- ==================================================================================
local function fmtValue(v, depth)
    local t = type(v)
    if t == "string" then
        return '"' .. tostring(v) .. '"'
    elseif t == "number" or t == "boolean" then
        return tostring(v)
    elseif t == "nil" then
        return "nil"
    elseif t == "table" then
        if depth >= 3 then return "{...}" end
        local parts = {}
        for k, val in pairs(v) do
            local key = (type(k) == "string") and k or ("[" .. tostring(k) .. "]")
            local s = fmtValue(val, depth + 1)
            if #parts < 12 then
                parts[#parts + 1] = key .. "=" .. s
            else
                parts[#parts + 1] = "..."
                break
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    elseif t == "Instance" then
        return v.Name
    end
    return tostring(v)
end

local spying = false
local hookInstalled = false

-- Cached BEFORE hooking: never call game services inside a __namecall hook
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local function refreshSpyOutput()
    view = "spy"
    output.Text = #spyLog > 0 and table.concat(spyLog, "\n") or "-- spy ready: triggers will appear here --"
    outputFrame.CanvasPosition = Vector2.new(0, 1e6)
end

local function addSpyLine(line)
    spyLog[#spyLog + 1] = line
    if #spyLog > 300 then
        table.remove(spyLog, 1)
    end
    -- live refresh is driven by the poller below; defer is a best-effort extra
    if spying then
        task.defer(refreshSpyOutput)
    end
end

-- Live log poller: guarantees the box streams while spying,
-- no matter what is safe to call from inside the hook
task.spawn(function()
    while true do
        if spying then
            refreshSpyOutput()
        end
        task.wait(0.2)
    end
end)

local function installSpyHook()
    if hookInstalled then return true end
    if not hookmetamethod or not getnamecallmethod then
        return false
    end

    local cc = newcclosure or function(f) return f end

    local ok = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", cc(function(self, ...)
            local method = getnamecallmethod()

            -- Logging is fully pcall-guarded: if anything here errors,
            -- the remote call below still goes through untouched.
            if spying and (method == "FireServer" or method == "InvokeServer") then
                local n = select("#", ...)
                local args = { ... }

                pcall(function()
                    local parent = self.Parent
                    if parent and (parent.Name == "Remotes" or parent == ReplicatedStorage) then
                        local parts = {}
                        for i = 1, n do
                            parts[#parts + 1] = fmtValue(args[i], 1)
                        end
                        local tag = (method == "FireServer") and "Fire" or "Invoke"
                        addSpyLine("[" .. tag .. "] " .. self.Name .. "(" .. table.concat(parts, ", ") .. ")")
                    end
                end)
            end

            return old(self, ...)
        end))
    end)

    hookInstalled = ok
    return ok
end

local spyBtn = makeButton("Spy: OFF", 20, 300, ITEM, TEXT, 390)
local clearBtn = makeButton("Clear Log", 330, 170, ITEM, TEXT, 390)

spyBtn.MouseButton1Click:Connect(function()
    if not installSpyHook() then
        setStatus("hookmetamethod unsupported in this executor", RED)
        return
    end

    spying = not spying
    spyBtn.Text = spying and "Spy: ON" or "Spy: OFF"
    spyBtn.BackgroundColor3 = spying and ACCENT or ITEM

    if spying then
        refreshSpyOutput()
        setStatus("Spying - do actions in-game, they stream below", ACCENT2)
    else
        setStatus("Spy stopped (" .. #spyLog .. " lines captured)", MUTED)
    end
end)

clearBtn.MouseButton1Click:Connect(function()
    spyLog = {}
    refreshSpyOutput()
    setStatus("Log cleared", MUTED)
end)

closeBtn.MouseButton1Click:Connect(function()
    local out = TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
        { GroupTransparency = 1 })
    out:Play()
    out.Completed:Wait()
    gui:Destroy()
end)

-- ==================================================================================
-- Chat monitor (fires once when the local player says "import")
-- ==================================================================================
local conns = {}
local armed = false

local function stopMonitor()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    conns = {}
end

local function tryTrigger(message)
    if armed then return end
    local clean = string.lower(tostring(message)):gsub("^%s+", ""):gsub("%s+$", "")
    if clean ~= "import" then return end

    armed = true
    stopMonitor()
    print("[ToT Hub] Import tool opened")

    gui.Enabled = true
    TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { GroupTransparency = 0 }):Play()
end

pcall(function()
    table.insert(conns, LocalPlayer.Chatted:Connect(tryTrigger))
end)
pcall(function()
    table.insert(conns, TextChatService.MessageReceived:Connect(function(message)
        if message.TextSource and message.TextSource.UserId == LocalPlayer.UserId then
            tryTrigger(message.Text)
        end
    end))
end)

if WINDOW_SECONDS then
    task.delay(WINDOW_SECONDS, stopMonitor)
end
print("[ToT Hub] Import monitor armed" .. (WINDOW_SECONDS and (" for " .. WINDOW_SECONDS .. "s") or " (forever)") .. ' - say "import" in chat')
