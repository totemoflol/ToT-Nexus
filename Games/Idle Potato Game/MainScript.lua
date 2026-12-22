-- MainScript.lua | Tato Hub - Idle Potato Game entry point
print("Tato Hub V3.00")

local CoreGui = game:GetService("CoreGui")
local old = CoreGui:FindFirstChild("Rayfield")
if old then old:Destroy() end

local player = game:GetService("Players").LocalPlayer

-- Stable uniqid: this game hub replaces only its own previous instance.
local scriptObjects = {}
local antiAfkConnection
local function cleanupPrevious()
    if antiAfkConnection then pcall(function() antiAfkConnection:Disconnect() end) end
    for _, object in ipairs(scriptObjects) do
        if object and object.Parent then pcall(function() object:Destroy() end) end
    end
    local oldGui = game:GetService("CoreGui"):FindFirstChild("Rayfield")
    if oldGui then pcall(function() oldGui:Destroy() end) end
    local oldWindow = getgenv().Window
    if oldWindow and oldWindow.Destroy then pcall(function() oldWindow:Destroy() end) end
end
local isCurrent = getgenv().ToTNexusStartScript("idle-potato-game-main", cleanupPrevious)

-- Per-user config files (everyone else gets "Tato Hub")
local Configs = {
    [4874964037] = "BJDHCMAINConfig",
    [1242588417] = "Durianlover9Config",
    [3076753381] = "aaaionj2Config",
    [4993924900] = "urmotherlah6Config",
}

local BASE = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/Idle%20Potato%20Game"

-- Rayfield interface: reuse the source the loader already fetched when
-- available (saves a full re-download of the library)
local Rayfield
do
    local cachedSrc = getgenv().TatoNexusRayfieldSrc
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
local Window = Rayfield:CreateWindow({
    Name = "Potato Script V3",
    Icon = "venetian-mask",
    LoadingTitle = "Idle Potato Game (T)",
    LoadingSubtitle = "by Totemoflol",
    ShowText = "Tato", -- for mobile users to unhide Rayfield
    Theme = "Serenity",
    ToggleUIKeybind = "K",
    -- Discord prompt & KeySystem are disabled (Rayfield defaults)
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "Tato Script",
        FileName = Configs[player.UserId] or "Tato Hub",
    },
})

getgenv().Window = Window

-- Startup sounds {id, volume, looped}
for _, s in ipairs({ { 5793681247, 1, false }, { 18967588612, 2, true } }) do
    local sound = Instance.new("Sound")
    sound.SoundId = "rbxassetid://" .. s[1]
    sound.Volume = s[2]
    sound.Looped = s[3]
    sound.Parent = workspace
    scriptObjects[#scriptObjects + 1] = sound
    sound:Play()
end

-- Remote reference data (ids for smart buyer / potions)
-- All modules are prefetched in parallel (network), then executed in order
-- (execution order matters: lib first, whitelist before gated tabs).
do
    local Modules = {
        "lib", "WhitelistedTaters", "SellTab", "AutoTab",
        "RebirthTab", "MiscTab", "ShopTab", "BoostsTab", "MacroTab", "Premium",
    }

    local src = {}
    local function prefetch(key, url)
        task.spawn(function()
            local ok, body = pcall(game.HttpGet, game, url)
            src[key] = ok and body or false
        end)
    end

    prefetch("$gamedata", BASE .. "/gamedata.lua")
    for _, m in ipairs(Modules) do
        prefetch(m, BASE .. "/" .. m .. ".lua")
    end

    local function await(key)
        while src[key] == nil do task.wait() end
        return src[key]
    end

    pcall(function()
        local gd = await("$gamedata")
        if gd then
            getgenv().Gamedata = loadstring(gd)()
        end
    end)

    for _, m in ipairs(Modules) do
        local body = await(m)
        if body then
            -- pcall so a broken tab never kills the rest of the chain
            local ok, res = pcall(loadstring(body))
            if not ok then
                warn("[Tato Hub] " .. m .. " error: " .. tostring(res))
            elseif m == "WhitelistedTaters" and type(res) == "table" then
                -- cache for Tato.isWhitelisted (Premium loads with 0 network)
                getgenv().Tato.whitelist = res
            end
        else
            warn("[Tato Hub] failed to fetch " .. m)
        end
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

-- Auto re-execute after teleport (via the universal loader)
local queue = queue_on_teleport or queueteleport or (syn and syn.queue_on_teleport)
if queue then
    queue('loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Loader.lua"))()')
end
