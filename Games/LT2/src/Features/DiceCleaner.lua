--[[
    Features/DiceCleaner.lua
    Delete Plain Dice (Gifts tab): the dice out of the dice gifts that are not golden. There is no way back, so:
      - only what says so itself: Settings.State = {"hue":"Black","gold":false}, read again right before it goes. No State, or one that
        cannot be read: the die stays. Golden dice are never touched
      - only WAIT seconds after it was first seen: the value may be written a moment after the die is there
      - only in the opener's circle, and dice that came out of a box the opener opened (Opener.cameOut), wherever they are now. Dice that
        were lying somewhere else on the map stay
      - own dice; with Friends' Gifts also those of players whose permissions allow it (Game/Gifts.lua allowed)

    How: the game's own delete button (the window of an item: Interaction.DestroyStructure:FireServer(item); that it works for dice is the
    owner's word, not tried yet). A die that is still there ANSWER seconds later is dragged under the map and let go: the server takes away
    whatever falls out of the world (tested live 2026-12-25). For that the character has to be NEAR it. A die farther away that did not go from
    where the character stands: the character is put beside it, all plain dice round there are deleted, and it is put back (visit). Once the
    button is known to work only close by, that is done at once.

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
local CLOSE_ANSWER = 0.8 -- s for the button when the character stands there and waits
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
local reachOnly = false -- the button works, but only close by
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

-- In the circle, or brought out by the opener.
local function wanted(entry, part, root)
    if entry.fresh then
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

-- The character is NEAR it.
local function throwAway(model, entry, part)
    entry.throws += 1
    entry.thrown, entry.from = os.clock(), entry.from or part.Position.Y
    if Items.loose(model) and Items.take(model) and DiceCleaner.golden(model) == false then
        model:PivotTo(CFrame.new(part.Position.X, Workspace.FallenPartsDestroyHeight / 2, part.Position.Z))
        part.AssemblyLinearVelocity = Vector3.zero
        task.wait(SETTLE)
    end
end

local function press(model, entry, far)
    local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Interaction")
    local remote = folder and folder:FindFirstChild("DestroyStructure")
    if not remote then
        button = false
        return
    end
    entry.pressed, entry.missed, entry.far = os.clock(), false, far
    remote:FireServer(model)
    task.wait(SPACING)
end

-- A press close by that did nothing. Presses from afar say nothing about the button itself.
local function missed(entry)
    entry.missed = true
    if entry.far then
        return
    end
    doubts += 1
    if button == nil and doubts >= DOUBTS then
        button = false
        Logger.info("Delete Plain Dice: the delete button does nothing for dice, dropping them out of the map instead")
    end
end

-- A plain die that may go now, and its part.
local function ready(model, entry, root)
    local part = model.Parent and Items.part(model)
    if not part or entry.throws >= TRIES or os.clock() - entry.at < WAIT or os.clock() - (entry.thrown or -ANSWER) < ANSWER
        or (entry.from and part.Position.Y < entry.from - FALLING) -- on its way out already: never follow it down
        or DiceCleaner.golden(model) ~= false or not wanted(entry, part, root) or not permitted(model) then
        return nil
    end
    return part
end

-- Puts the character beside a die, deletes what is plain round there, and puts it back.
local function visit(target)
    local root = rootPart()
    local human = root and root.Parent:FindFirstChildOfClass("Humanoid")
    if not human or human.Health <= 0 or human.SeatPart then
        return -- later
    end
    local back, here, list = root.CFrame, target.Position, {}
    for model, entry in pairs(dice) do
        local part = ready(model, entry, root)
        if part and (part.Position - here).Magnitude <= NEAR - 5 then
            table.insert(list, { model = model, entry = entry, part = part, far = entry.pressed and entry.far })
        end
    end
    moving = true
    local ok, wrong = pcall(function()
        put(root, CFrame.new(here + Vector3.new(4, 3, 0)))
        task.wait(SETTLE)
        if button ~= false then
            for _, item in ipairs(list) do
                if DiceCleaner.golden(item.model) == false then
                    press(item.model, item.entry, false)
                end
            end
            local deadline, waiting = os.clock() + CLOSE_ANSWER, true
            while waiting and os.clock() < deadline do
                task.wait()
                waiting = false
                for _, item in ipairs(list) do
                    waiting = waiting or item.model.Parent ~= nil
                end
            end
        end
        local went, stayed = false, false
        for _, item in ipairs(list) do
            if not item.model.Parent then
                went = went or item.far == true
            elseif item.part.Parent and root.Parent and Config.get("dice.deleteplain") then
                stayed = true
                if button ~= false then
                    missed(item.entry)
                end
                throwAway(item.model, item.entry, item.part)
            end
        end
        if went and not stayed and not reachOnly then
            reachOnly = true
            Logger.info("Delete Plain Dice: the delete button only works close by, going to the dice")
        end
    end)
    if root.Parent then
        put(root, back)
        task.wait(SETTLE)
    end
    moving = false
    if not ok then
        error(wrong, 0)
    end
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
        if part and not entry.golden and DiceCleaner.golden(model) == true and wanted(entry, part, root) and permitted(model) then
            entry.golden = true
            DiceCleaner.stats.golden += 1
            if DiceCleaner.OnGolden then
                DiceCleaner.OnGolden(model.ItemName.Value)
            end
        end
        part = ready(model, entry, root)
        if part then
            local far = (part.Position - root.Position).Magnitude > NEAR
            if button ~= false and not entry.pressed and not (far and reachOnly) then
                press(model, entry, far)
            elseif entry.pressed and not entry.missed and os.clock() - entry.pressed < ANSWER then
                continue -- not answered yet
            else
                if entry.pressed and not entry.missed then
                    missed(entry)
                end
                if far then
                    visit(part)
                else
                    throwAway(model, entry, part)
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
    button, doubts, reachOnly = nil, 0, false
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
