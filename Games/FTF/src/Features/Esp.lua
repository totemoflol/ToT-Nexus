--[[
    Features/Esp.lua
    Shows computers, survivors, the beast, freeze pods and exits through walls: a Highlight on the object and a
    label above it (name, state, distance), optional tracers to the players. Everything is made in one folder of
    the executor's hidden GUI place and taken away when switched off or closed.

        Esp.start()  Esp.stop()  Esp.count() -> number of things shown

    Settings: esp.computers / hacked / survivors / beast / pods / exits, esp.labels, esp.distance, esp.fill (%),
    esp.range (studs, 0 = all), esp.tracers, esp.tracerfrom.
    Roblox draws at most 31 Highlights at once, so an empty freeze pod gets only its label.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Facility = require("Game/Facility")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local REFRESH = 0.1 -- s between updates of the labels and the list
local COLORS = {
    unhacked = Color3.fromRGB(255, 170, 40),
    hacked = Color3.fromRGB(70, 210, 110),
    survivor = Color3.fromRGB(60, 190, 255),
    frozen = Color3.fromRGB(140, 220, 255),
    down = Color3.fromRGB(255, 220, 60),
    beast = Color3.fromRGB(255, 50, 50),
    pod = Color3.fromRGB(170, 170, 190),
    exitOpen = Color3.fromRGB(80, 255, 120),
    exitClosed = Color3.fromRGB(230, 230, 230),
}

local Esp = {}
local folder = nil
local entries = {} -- key (Instance) -> { highlight, gui, label, part, adornee, color, text, tracer, line }
local tracerConnection = nil
local running = false

local function hasDrawing()
    return type(Drawing) == "table" and type(Drawing.new) == "function"
end

local function set(object, property, new)
    if object[property] ~= new then
        object[property] = new
    end
end

local function removeEntry(key)
    local entry = entries[key]
    if not entry then
        return
    end
    entries[key] = nil
    if entry.highlight then
        entry.highlight:Destroy()
    end
    entry.gui:Destroy()
    if entry.line then
        pcall(function()
            entry.line:Remove()
        end)
    end
end

local function clear()
    for key in pairs(entries) do
        removeEntry(key)
    end
end

local function makeEntry(key, want)
    local gui = Instance.new("BillboardGui")
    gui.Name = "Label"
    gui.AlwaysOnTop = true
    gui.LightInfluence = 0
    gui.Size = UDim2.fromOffset(200, 34)
    gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
    gui.Adornee = want.part
    gui.Parent = folder
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBold
    label.TextSize = 13
    label.TextStrokeTransparency = 0.35
    label.TextYAlignment = Enum.TextYAlignment.Bottom
    label.Parent = gui
    local entry = { gui = gui, label = label, part = want.part, adornee = want.adornee }
    entries[key] = entry
    return entry
end

local function apply(entry, want, fill)
    if want.highlight and not entry.highlight then
        local highlight = Instance.new("Highlight")
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.OutlineTransparency = 0
        highlight.Adornee = want.adornee
        highlight.Parent = folder
        entry.highlight = highlight
    elseif not want.highlight and entry.highlight then
        entry.highlight:Destroy()
        entry.highlight = nil
    end
    if entry.highlight then
        set(entry.highlight, "FillColor", want.color)
        set(entry.highlight, "OutlineColor", want.color)
        set(entry.highlight, "FillTransparency", fill)
    end
    set(entry.label, "TextColor3", want.color)
    set(entry.label, "Text", want.text)
    set(entry.gui, "Enabled", want.text ~= "")
    entry.color, entry.tracer = want.color, want.tracer
end

-- What a survivor is doing, from their stats.
local function survivorState(player)
    if Facility.stat(player, "Captured") == true then
        return "frozen", COLORS.frozen
    elseif Facility.stat(player, "Ragdoll") == true then
        return "down", COLORS.down
    elseif Facility.stat(player, "CurrentAnimation") == "Typing" then
        return "hacking", COLORS.survivor
    elseif Facility.stat(player, "IsCrawling") == true then
        return "crawling", COLORS.survivor
    end
    return nil, COLORS.survivor
end

local function describe(name, state, distance)
    local text = state and (name .. "  [" .. state .. "]") or name
    if Config.get("esp.distance") and distance then
        text = text .. "\n" .. math.floor(distance + 0.5) .. " studs"
    end
    return text
end

-- Every thing that should be shown now: key -> { adornee, part, color, text, highlight, tracer }.
local function gather(eye)
    local wanted = {}
    local range = Config.get("esp.range")
    local labels = Config.get("esp.labels")
    local function add(key, adornee, part, color, name, state, highlight, tracer)
        local distance = (part.Position - eye).Magnitude
        if range > 0 and distance > range then
            return
        end
        wanted[key] = {
            adornee = adornee,
            part = part,
            color = color,
            text = labels and describe(name, state, distance) or "",
            highlight = highlight,
            tracer = tracer,
        }
    end

    local me = Players.LocalPlayer
    local round = Facility.round()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= me and Facility.stat(player, "Escaped") ~= true then
            local root, character = Facility.root(player)
            if root and character then
                if Facility.isBeast(player) then
                    if Config.get("esp.beast") then
                        local power = round.power and round.power ~= "" and round.power or nil
                        local state = power and ("beast, " .. power .. (round.powerActive and " on" or "")) or "beast"
                        add(player, character, root, COLORS.beast, player.DisplayName, state, true, true)
                    end
                elseif Config.get("esp.survivors") then
                    local state, color = survivorState(player)
                    add(player, character, root, color, player.DisplayName, state, true, true)
                end
            end
        end
    end

    local map = Facility.map()
    if Config.get("esp.computers") then
        local computers = Facility.computers(map)
        local progress = Facility.computerProgress(computers)
        for _, computer in ipairs(computers) do
            if computer.state ~= "hacked" or Config.get("esp.hacked") then
                local color = computer.state == "unhacked" and COLORS.unhacked
                    or computer.state == "hacked" and COLORS.hacked
                    or computer.screen.Color
                -- hacked: "done"; else how far it is, "[15%]" (owner, 2026-12-25), once anybody has typed at it
                local done = progress[computer.model]
                local state = computer.state == "hacked" and "done" or computer.state == "other" and "?"
                    or (done and ("%d%%"):format(math.floor(done * 100))) or nil
                add(computer.model, computer.model, computer.screen, color, "Computer", state, true, false)
            end
        end
    end
    if Config.get("esp.pods") then
        for _, pod in ipairs(Facility.pods(map)) do
            if pod.occupied then
                add(pod.model, pod.model, pod.part, COLORS.frozen, "Pod", pod.frozen and pod.frozen.DisplayName or "occupied", true, false)
            else
                add(pod.model, pod.model, pod.part, COLORS.pod, "Pod", nil, false, false)
            end
        end
    end
    if Config.get("esp.exits") then
        for _, exit in ipairs(Facility.exits(map)) do
            add(exit.model, exit.model, exit.part, exit.open and COLORS.exitOpen or COLORS.exitClosed, "Exit",
                exit.open and "open" or nil, true, false)
        end
    end
    return wanted
end

local function refresh()
    local camera = workspace.CurrentCamera
    if not camera or not folder then
        return
    end
    local wanted = gather(camera.CFrame.Position)
    local fill = math.clamp(Config.get("esp.fill") / 100, 0, 1)
    for key, want in pairs(wanted) do
        local entry = entries[key]
        if entry and (entry.part ~= want.part or entry.adornee ~= want.adornee) then
            removeEntry(key) -- a new character or another part
            entry = nil
        end
        apply(entry or makeEntry(key, want), want, fill)
    end
    for key in pairs(entries) do
        if not wanted[key] then
            removeEntry(key)
        end
    end
end

local function drawTracers()
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    local size = camera.ViewportSize
    local from = Config.get("esp.tracerfrom") == "Centre" and Vector2.new(size.X / 2, size.Y / 2)
        or Vector2.new(size.X / 2, size.Y - 2)
    for _, entry in pairs(entries) do
        if entry.tracer then
            if not entry.line then
                local ok, line = pcall(Drawing.new, "Line")
                if ok then
                    line.Thickness = 1.5
                    line.Transparency = 1
                    entry.line = line
                end
            end
            local line = entry.line
            if line then
                local at, onScreen = camera:WorldToViewportPoint(entry.part.Position)
                if onScreen and at.Z > 0 then
                    line.From = from
                    line.To = Vector2.new(at.X, at.Y)
                    line.Color = entry.color or COLORS.survivor
                    line.Visible = true
                else
                    line.Visible = false
                end
            end
        elseif entry.line then
            entry.line.Visible = false
        end
    end
end

local function setTracers(on)
    if tracerConnection then
        tracerConnection:Disconnect()
        tracerConnection = nil
    end
    for _, entry in pairs(entries) do
        if entry.line then
            pcall(function()
                entry.line:Remove()
            end)
            entry.line = nil
        end
    end
    if on and running then
        if not hasDrawing() then
            Logger.warn("ESP: tracers need the executor's Drawing library, which is not there")
            return
        end
        tracerConnection = RunService.RenderStepped:Connect(drawTracers)
    end
end

function Esp.start()
    if running then
        return
    end
    running = true
    folder = Instance.new("Folder")
    folder.Name = "ToTFleeEsp"
    folder.Parent = Env.guiParent()
    TaskManager:Loop("esp", REFRESH, refresh)
    setTracers(Config.get("esp.tracers"))
end

function Esp.stop()
    running = false
    TaskManager:Cancel("esp")
    setTracers(false)
    clear()
    if folder then
        folder:Destroy()
        folder = nil
    end
end

function Esp.setTracers(on)
    setTracers(on)
end

function Esp.count()
    local count = 0
    for _ in pairs(entries) do
        count += 1
    end
    return count
end

-- Turned on while any of its kinds is.
local KINDS = { "esp.computers", "esp.survivors", "esp.beast", "esp.pods", "esp.exits" }
function Esp.wanted()
    for _, flag in ipairs(KINDS) do
        if Config.get(flag) then
            return true
        end
    end
    return false
end
Esp.KINDS = KINDS

return Esp
