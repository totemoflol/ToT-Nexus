--[[
    Features/DiceCleaner.lua
    Delete Plain Dice (Gifts tab): the dice out of the dice gifts that are not golden. There is no way back, so:
      - only what says so itself: Settings.State = {"hue":"Black","gold":false}, read again right before it goes. No State, or one that
        cannot be read: the die stays. Golden dice are never touched
      - only WAIT seconds after it was first seen: the value may be written a moment after the die is there
      - only in the opener's circle; with Ignore Range also dice that came out of a box the opener opened (Opener.cameOut), so dice that
        were lying somewhere else on the map stay
      - own dice; with Friends' Gifts also those of players whose permissions allow it (Game/Gifts.lua allowed)

    How: the game's own delete button (the window of an item: Interaction.DestroyStructure:FireServer(item); that it works for dice is the
    owner's word, not tried yet). A die that is still there ANSWER seconds later is dragged under the map and let go: the server takes away
    whatever falls out of the world (tested live 2026-12-25). For that the character has to be NEAR it: it goes there and comes back.

        DiceCleaner.setEnabled(on)    DiceCleaner.stats = { deleted, golden }    DiceCleaner.OnGolden = function(name) end
        DiceCleaner.golden(model) -> true, false, or nil: not a die, or it does not say
        DiceCleaner.busyHere() -> plain dice within reach of the character are still to go (the opener waits with moving on)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Opener = require("Features/Opener")
local TaskManager = require("Core/TaskManager")

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local WAIT = 2 -- s
local NEAR = 17 -- studs: the server hands items over up to about there
local ANSWER = 3 -- s for the button to take effect, and for a thrown die to be gone
local TRIES = 3 -- throws of one die, then it is left alone
local DOUBTS = 3 -- buttons without effect, before any had one: the button is not used any more
local FALLING = 30 -- studs below where it was thrown from
local SPACING = 0.05 -- s between two buttons
local SETTLE = 0.1 -- s for a move to reach the server before anything else
local EVERY = 0.2
local LATE = { 0, 0.2, 0.6, 1.5 } -- s: looks at a new item whose name may not be there yet

local DiceCleaner = { stats = { deleted = 0, golden = 0 }, OnGolden = nil }
local dice = {} -- model -> { at, came, fresh, pressed, throws, thrown, golden }
local connections = nil
local button = nil -- nil: not known, true: the button deletes dice, false: it does not
local doubts = 0
local moving = false

local function isDie(model)
    local name = model:FindFirstChild("ItemName")
    return name ~= nil and tostring(name.Value):match("^D%d+$") ~= nil
end

function DiceCleaner.golden(model)
    local state = isDie(model) and model:FindFirstChild("State", true)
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

local function rootPart()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function add(model, fresh)
    if dice[model] or not model.Parent or not isDie(model) then
        return
    end
    local part = Items.part(model)
    if part then
        dice[model] = { at = os.clock(), came = fresh, fresh = false, throws = 0 }
    end
end

local function gone(model)
    local entry = dice[model]
    dice[model] = nil
    if entry and entry.pressed and not entry.thrown then
        if button == nil then
            Logger.info("Delete Plain Dice: the game's delete button works for dice")
        end
        button = true
    end
    if entry and (entry.pressed or entry.thrown) then
        DiceCleaner.stats.deleted += 1
    end
end

-- In the circle, or what the opener brought out with Ignore Range on.
local function wanted(entry, part, root)
    if entry.fresh and Config.get("opener.everywhere") then
        return true
    end
    local flat = Gifts.flatDistance(root.Position, part.Position)
    return flat ~= nil and flat <= Config.get("opener.range")
end

function DiceCleaner.busyHere()
    if moving then
        return true
    end
    local root = connections and rootPart()
    if not root then
        return false
    end
    for model, entry in pairs(dice) do
        local part = entry.throws < TRIES and model.Parent and Items.part(model)
        if part and (part.Position - root.Position).Magnitude <= NEAR and DiceCleaner.golden(model) == false and permitted(model) then
            return true
        end
    end
    return false
end

local function put(root, frame)
    root.CFrame = frame
    root.AssemblyLinearVelocity = Vector3.zero
end

local function throwAway(model, entry, part, root)
    if entry.from and part.Position.Y < entry.from - FALLING then
        return -- on its way out already: never follow it down
    end
    entry.throws += 1
    entry.thrown, entry.from = os.clock(), part.Position.Y
    if not Items.loose(model) then
        return
    end
    local back = nil
    if (part.Position - root.Position).Magnitude > NEAR then
        local human = root.Parent:FindFirstChildOfClass("Humanoid")
        if not human or human.Health <= 0 or human.SeatPart then
            entry.throws -= 1 -- not its fault: later
            return
        end
        moving, back = true, root.CFrame
        put(root, CFrame.new(part.Position + Vector3.new(4, 3, 0)))
        task.wait(SETTLE)
    end
    if Items.take(model) and DiceCleaner.golden(model) == false then
        model:PivotTo(CFrame.new(part.Position.X, Workspace.FallenPartsDestroyHeight / 2, part.Position.Z))
        part.AssemblyLinearVelocity = Vector3.zero
        task.wait(SETTLE)
    end
    if back and root.Parent then
        put(root, back)
    end
    moving = false
end

local function press(model, entry)
    local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Interaction")
    local remote = folder and folder:FindFirstChild("DestroyStructure")
    if not remote then
        button = false
        return
    end
    entry.pressed = os.clock()
    remote:FireServer(model)
    task.wait(SPACING)
end

local function look()
    for model, entry in pairs(table.clone(dice)) do
        local root, part = rootPart(), model.Parent and Items.part(model)
        if not Config.get("dice.deleteplain") or not root then
            return
        end
        if part and entry.came and not entry.fresh and os.clock() - entry.at < 3 then
            entry.fresh = Opener.cameOut(part.Position) -- the box may go a moment after the die came
        end
        local golden = part and DiceCleaner.golden(model)
        if part and golden ~= nil and wanted(entry, part, root) and permitted(model) then
            local now = os.clock()
            if golden then
                if not entry.golden then
                    entry.golden = true
                    DiceCleaner.stats.golden += 1
                    if DiceCleaner.OnGolden then
                        DiceCleaner.OnGolden(model.ItemName.Value)
                    end
                end
            elseif now - entry.at >= WAIT then
                if not entry.pressed and button ~= false then
                    if button or doubts < DOUBTS then
                        press(model, entry)
                    end
                elseif entry.pressed and not entry.missed and now - entry.pressed >= ANSWER then
                    entry.missed = true
                    doubts += 1
                    if button == nil and doubts >= DOUBTS then
                        button = false
                        Logger.info("Delete Plain Dice: the delete button does nothing for dice, dropping them out of the map instead")
                    end
                end
                if (entry.missed or button == false and not entry.pressed) and entry.throws < TRIES and now - (entry.thrown or 0) >= ANSWER then
                    throwAway(model, entry, part, root)
                end
            end
        end
    end
end

function DiceCleaner.setEnabled(on)
    TaskManager:Cancel("dice.cleaner")
    for _, connection in ipairs(connections or {}) do
        connection:Disconnect()
    end
    connections, moving = nil, false
    table.clear(dice)
    local folder = on and Items.folder()
    if not folder then
        return
    end
    button, doubts = nil, 0
    connections = {
        folder.ChildAdded:Connect(function(model)
            for _, delay in ipairs(LATE) do
                task.wait(delay)
                if not connections or dice[model] or not model.Parent then
                    return
                end
                add(model, true)
            end
        end),
        folder.ChildRemoved:Connect(gone),
    }
    for _, model in ipairs(folder:GetChildren()) do
        add(model, false)
    end
    TaskManager:Loop("dice.cleaner", EVERY, look)
end

return DiceCleaner
