--[[
    ToT Hub for Idle Potato Game (place 122079988266644), started by the hub (Loader.lua)

    Games/IPG/MainScript.lua is one file made by Research/build.py from Games/IPG/src and the look for new
    versions (Games/BSS/src/Loading/VersionWatch.lua); edit those, not the finished file. The tabs are plain
    scripts: they share getgenv().Tato (src/lib.lua) and getgenv().Window. Running the script again replaces the
    running copy, and so does a new version on GitHub (Games/IPG/Version.lua).
]]

local globals = getgenv()
local MODULES = nil -- @@MODULES@@
local VERSION = MODULES["Configuration/Version"]()
local TABS = { "lib", "SellTab", "AutoTab", "RebirthTab", "MiscTab", "ShopTab", "BoostsTab", "SmartMacro", "MacroTab" } -- lib first
local WAIT_MOST = 600 -- s a new version waits for somebody who is typing

-- Per-user config files (everyone else gets "Tato Hub")
local Configs = {
    [4874964037] = "BJDHCMAINConfig",
    [1242588417] = "Durianlover9Config",
    [3076753381] = "aaaionj2Config",
    [4993924900] = "urmotherlah6Config",
}

-- context: from the hub, or { update = { From } } from the copy before this one, or nothing.
local function run(context)
    local update = type(context) == "table" and context.update or nil
    print("ToT Hub " .. VERSION)

    local player = game:GetService("Players").LocalPlayer
    local Rayfield, Window, antiAfkConnection
    local sounds = {}

    -- Stable uniqid: this game hub replaces only its own previous instance.
    local function cleanup()
        if antiAfkConnection then pcall(function() antiAfkConnection:Disconnect() end) end
        for _, sound in ipairs(sounds) do
            pcall(function() sound:Destroy() end)
        end
        local tato = globals.Tato
        for _, item in ipairs(tato and tato.kept or {}) do -- what the tabs made besides the window
            pcall(function()
                if typeof(item) == "RBXScriptConnection" then item:Disconnect() else item:Destroy() end
            end)
        end
        globals.Tato = nil -- its loops end themselves
        if Rayfield then pcall(function() Rayfield:Destroy() end) end
    end
    local isCurrent = globals.ToTNexusStartScript("idle-potato-game-main", cleanup)
    for _, place in ipairs({ game:GetService("CoreGui"), gethui and gethui() or nil }) do
        local old = place:FindFirstChild("Rayfield")
        if old then old:Destroy() end
    end

    -- Rayfield interface: reuse the source the loader already fetched when
    -- available (saves a full re-download of the library)
    do
        local cachedSrc = globals.TatoNexusRayfieldSrc
        if cachedSrc then
            local ok, lib = pcall(function() return loadstring(cachedSrc)() end)
            if ok and type(lib) == "table" then
                Rayfield = lib
            end
        end
        if not Rayfield then
            Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
        end
    end
    Window = Rayfield:CreateWindow({
        Name = "ToT Hub",
        Icon = "venetian-mask",
        LoadingTitle = "Idle Potato Game (T)",
        LoadingSubtitle = "by Totemoflol",
        ShowText = "ToT Hub", -- for mobile users to unhide Rayfield
        Theme = "Serenity",
        ToggleUIKeybind = "K",
        -- Discord prompt & KeySystem are disabled (Rayfield defaults)
        ConfigurationSaving = {
            Enabled = true,
            FolderName = "Tato Script",
            FileName = Configs[player.UserId] or "Tato Hub",
        },
    })
    globals.Window = Window

    -- Startup sounds {id, volume, looped}; the first one is not played for an update
    for index, s in ipairs({ { 5793681247, 1, false }, { 18967588612, 2, true } }) do
        if index > 1 or not update then
            local sound = Instance.new("Sound")
            sound.SoundId = "rbxassetid://" .. s[1]
            sound.Volume = s[2]
            sound.Looped = s[3]
            sound.Parent = workspace
            sounds[#sounds + 1] = sound
            sound:Play()
        end
    end

    -- Remote reference data (ids for smart buyer / potions), then the tabs
    pcall(function() globals.Gamedata = MODULES["gamedata"]() end)
    for _, name in ipairs(TABS) do
        -- pcall so a broken tab never kills the rest of the chain
        local ok, problem = pcall(MODULES[name])
        if not ok then
            warn("[ToT Hub] " .. name .. " error: " .. tostring(problem))
        end
    end

    -- Anti-AFK
    if getconnections then
        for _, c in pairs(getconnections(player.Idled)) do
            if c.Disable then c:Disable()
            elseif c.Disconnect then c:Disconnect() end
        end
    else
        antiAfkConnection = player.Idled:Connect(function()
            local vu = game:GetService("VirtualUser")
            vu:Button2Down(Vector2.new(), workspace.CurrentCamera.CFrame)
            task.wait(1)
            vu:Button2Up(Vector2.new(), workspace.CurrentCamera.CFrame)
        end)
    end

    if not isCurrent() then return end
    Rayfield:LoadConfiguration()

    -- Auto re-execute after teleport (via the universal loader), once however often the script is started here
    local queue = queue_on_teleport or queueteleport or (syn and syn.queue_on_teleport)
    if queue and not globals.ToTIdlePotatoQueued then
        globals.ToTIdlePotatoQueued = true
        queue('loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()')
    end

    -- New versions of this script (the toggles come back from the saved config, a run goes on where it was)
    local VersionWatch = MODULES["Loading/VersionWatch"]()
    local watch = VersionWatch.new({
        Number = VERSION,
        VersionFile = "Games/IPG/Version.lua",
        Build = "Games/IPG/MainScript.lua",
        BadKey = "ToTIdlePotatoBadVersion",
        Say = function(text) print("[ToT Hub] " .. text) end,
        Ready = function(waited)
            return waited >= WAIT_MOST or game:GetService("UserInputService"):GetFocusedTextBox() == nil
        end,
        Alive = isCurrent,
        Again = run,
    })
    task.spawn(function() watch:Run() end)
    if update and update.From ~= VERSION then
        print(("[ToT Hub] Updated from version %s to %s"):format(update.From, VERSION))
        pcall(function()
            Rayfield:Notify({ Title = "ToT Hub", Content = "Updated to version " .. VERSION, Duration = 6 })
        end)
    end
end

run(...)
