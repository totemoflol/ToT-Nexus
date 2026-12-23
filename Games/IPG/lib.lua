-- lib.lua | ToT Hub shared helpers (loaded before all tabs)
local Players = game:GetService("Players")

local Tato = {}
getgenv().Tato = Tato

Tato.Icon = 4483362458

-- Remotes folder, resolved lazily so loading this lib never blocks on
-- replication (first fire/invoke waits instead)
local Remotes = nil
local function getRemotes()
    if not Remotes then
        Remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
    end
    return Remotes
end

-- Wait for a nested instance chain (e.g. PlayerGui > GUI > Frame > Label)
function Tato.waitForPath(root, ...)
    local node = root
    for _, name in ipairs({ ... }) do
        node = node:WaitForChild(name)
    end
    return node
end

-- Parse game-formatted counters: "1,234" "1.5K" "2.3m" "5QA" "1.2B" -> number
local SUFFIXES = {
    K = 1e3, M = 1e6, B = 1e9, T = 1e12,
    QA = 1e15, QI = 1e18, SX = 1e21, SP = 1e24,
    OC = 1e27, NO = 1e30, DC = 1e33,
}

-- False once the script was started again: loops of the old copy end themselves
function Tato.current()
    return getgenv().Tato == Tato
end

-- The exact numbers from the server (Potatoes, GoldenPotatoes, Cash ...), kept up to
-- date by the game's own messages. The labels on screen only show rounded ones.
local stats, watching = nil, false
function Tato.stats()
    if not watching then
        watching = true
        task.spawn(function()
            local connection
            connection = getRemotes():WaitForChild("DataUpdated").OnClientEvent:Connect(function(message)
                if not Tato.current() then return connection:Disconnect() end
                if type(message) == "table" and message.Stats then stats = message.Stats end
            end)
            local ok, all = Tato.invoke("GetPlayerData")
            if ok and type(all) == "table" and not stats then stats = all.Stats end
        end)
    end
    return stats or {}
end

function Tato.parseCount(text)
    if type(text) ~= "string" then return 0 end
    local s = text:gsub(",", "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    s = s:upper()
    local num, suffix = s:match("^(%d+%.?%d*)%s*(%a*)$")
    if not num then return 0 end
    local value = tonumber(num) or 0
    if suffix ~= "" then
        value = value * (SUFFIXES[suffix] or 1)
    end
    return math.floor(value)
end

-- Fire a game remote by name
function Tato.fire(name, ...)
    getRemotes():WaitForChild(name):FireServer(...)
end

-- Invoke a RemoteFunction safely -> ok, result
function Tato.invoke(name, ...)
    local remote = getRemotes():WaitForChild(name, 5)
    if not remote then return false, "remote not found" end
    local args = { ... }
    local ok, result = pcall(function()
        return remote:InvokeServer(unpack(args))
    end)
    return ok, result
end

-- Pull a cost/price number out of a RemoteFunction response
function Tato.extractCost(v)
    if type(v) == "number" then return v end
    if type(v) == "table" then
        return v.cost or v.price or v.Cost or v.Price or (type(v[1]) == "number" and v[1])
    end
    return nil
end

-- Toggle registry: lets tabs flip each other's Rayfield toggles
Tato.toggles = {}

function Tato.registerToggle(name, element)
    Tato.toggles[name] = element
end

function Tato.setToggle(name, state)
    local el = Tato.toggles[name]
    if el then
        pcall(function() el:Set(state) end)
        return true
    end
    return false
end

-- Bind a toggle callback to a repeating loop.
-- fn(alive) must yield (task.wait) at least once per pass.
-- alive() returns false once toggled off, so long macros can bail mid-sequence.
-- Guarantees at most one running loop per toggle (rapid off/on safe).
function Tato.loop(fn)
    local on, gen = false, 0
    return function(state)
        on = state
        if not state then return end
        gen = gen + 1
        local myGen = gen
        task.spawn(function()
            local function alive() return on and gen == myGen and Tato.current() end
            while alive() do
                local ok, err = pcall(fn, alive)
                if not ok then
                    warn("[ToT Hub] loop error: " .. tostring(err))
                    task.wait(2) -- then try again
                end
            end
        end)
    end
end

local WHITELIST_URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/IPG/WhitelistedTaters.lua"

-- Premium check. SECURITY: uses the whitelist table cached by MainScript at
-- load (already fetched in parallel); falls back to a direct fetch only if
-- the cache is missing, so spoofing getgenv() has no effect either way.
function Tato.isWhitelisted()
    local cached = Tato.whitelist
    if type(cached) == "table" and type(cached.ids) == "table" then
        return cached.ids[Players.LocalPlayer.UserId] == true
    end

    local ok, wl = pcall(function()
        return loadstring(game:HttpGet(WHITELIST_URL))()
    end)
    if not ok or type(wl) ~= "table" or type(wl.ids) ~= "table" then
        return false
    end
    return wl.ids[Players.LocalPlayer.UserId] == true
end

-- Standard section header label
function Tato.header(tab, text)
    tab:CreateLabel(text, Tato.Icon, Color3.fromRGB(255, 255, 255), false)
end
