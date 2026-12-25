--[[
    Features/DiceCleaner.lua
    Delete Plain Dice (Gifts tab): the dice out of the dice gifts that are not golden, inside the opener's circle. There is no way back, so:
      - only what says so itself: Settings.State = {"hue":"Black","gold":false}, read again right before it goes. No State, or one that
        cannot be read: the die stays. Golden dice are never touched
      - only WAIT seconds after it came: the value may be written a moment after the die is there
      - own dice; with Friends' Gifts also those of players whose permissions allow Grab and Destroy (Game/Gifts.lua allowed)

    How (tested live 2026-12-25): the game has no delete button for loose items. The die is asked for like when dragging it (Game/Items.lua take),
    put far under the map and let go; the server takes away whatever falls out of the world.

        DiceCleaner.setEnabled(on)    DiceCleaner.stats = { deleted, golden }    DiceCleaner.OnGolden = function(name) end
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Items = require("Game/Items")
local TaskManager = require("Core/TaskManager")

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local WAIT = 2 -- s
local NEAR = 17 -- studs: the server hands items over up to about there
local AGAIN = 8 -- s before a die that is still there is tried again
local SETTLE = 0.1 -- s for the move to reach the server before the next die is asked for
local EVERY = 0.2

local DiceCleaner = { stats = { deleted = 0, golden = 0 }, OnGolden = nil }
local seen = setmetatable({}, { __mode = "k" }) -- die -> when it was first seen
local tried = setmetatable({}, { __mode = "k" }) -- die -> when it was thrown away last
local known = setmetatable({}, { __mode = "k" }) -- golden dice already counted

-- true: golden, false: plain, nil: not a die, or it does not say.
function DiceCleaner.golden(model)
    local name = model:FindFirstChild("ItemName")
    if not name or not tostring(name.Value):match("^D%d+$") then
        return nil
    end
    local state = model:FindFirstChild("State", true)
    if not state or not state:IsA("StringValue") then
        return nil
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, state.Value)
    if ok and type(data) == "table" and type(data.gold) == "boolean" then
        return data.gold
    end
    return nil
end

local function permitted(model)
    local grab, destroy = Gifts.allowed(model, "Grab"), Gifts.allowed(model, "Destroy")
    return grab and destroy
end

local function throwAway(model, part)
    tried[model] = os.clock()
    if not Items.loose(model) or not Items.take(model) or DiceCleaner.golden(model) ~= false then
        return
    end
    model:PivotTo(CFrame.new(part.Position.X, Workspace.FallenPartsDestroyHeight / 2, part.Position.Z))
    part.AssemblyLinearVelocity = Vector3.zero
    local gone
    gone = model.AncestryChanged:Connect(function(_, parent)
        if not parent then
            gone:Disconnect()
            DiceCleaner.stats.deleted += 1
        end
    end)
    task.delay(AGAIN - 0.5, function()
        gone:Disconnect()
    end)
    task.wait(SETTLE)
end

local function look(on)
    local folder = Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        local golden = model.Parent and DiceCleaner.golden(model)
        local part = golden ~= nil and Items.part(model)
        if part then
            local character = Players.LocalPlayer.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not root or not on() then
                return
            end
            local now = os.clock()
            seen[model] = seen[model] or now
            local flat = Gifts.flatDistance(root.Position, part.Position)
            local inside = flat and flat <= Config.get("opener.range")
            if golden and inside and not known[model] and permitted(model) then
                known[model] = true
                DiceCleaner.stats.golden += 1
                if DiceCleaner.OnGolden then
                    DiceCleaner.OnGolden(model.ItemName.Value)
                end
            elseif not golden and inside and (part.Position - root.Position).Magnitude <= NEAR and now - seen[model] >= WAIT
                and now - (tried[model] or -math.huge) >= AGAIN and permitted(model) then
                throwAway(model, part)
            end
        end
    end
end

function DiceCleaner.setEnabled(on)
    TaskManager:Cancel("dice.cleaner")
    if not on then
        return
    end
    TaskManager:Loop("dice.cleaner", EVERY, function()
        look(function()
            return Config.get("dice.deleteplain")
        end)
    end)
end

return DiceCleaner
