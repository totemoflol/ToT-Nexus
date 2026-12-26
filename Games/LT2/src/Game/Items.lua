--[[
    Game/Items.lua
    The player's own items (workspace.PlayerModels.<item>: ItemName, Type, Owner -> Player, Main part) and moving them in one go.

        Items.count() -> total, { [kind] = how many }       kind: the item's Type, "Wood" for wood
        Items.mine(model)    Items.part(model)    Items.loose(model)
        Items.send(model, target) -> true, or false and why      target: a CFrame anywhere on the map
        Items.move(list, targetOf, continue, report) -> moved, failed
            targetOf(model, index) -> CFrame; report(done, total) after each; the character is put back afterwards

    How a send works (measured live 2026-12-25, about 165 ms an item): Interaction.ClientIsDragging:FireServer(item) gives this
    client the item for about 1.75 s, only within roughly 17 to 30 studs of the character by the server's own positions and only one item
    at a time. A PivotTo in that time stays, however far. So: stand by the item, ask for it, PivotTo, then WAIT: asking for the next
    one at once takes the last one back before its move has reached the server, and it jumps back.
    Only the player's own items, and never one that is joined to something else (on a truck): moving it would take the truck along.
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NEAR = 15 -- studs: from farther away the character goes to the item first
local GRANT = 0.4 -- s to get the item (30 to 65 ms were measured)
local BLIND = 0.12 -- s to wait for it when the executor cannot tell
local ASK_AGAIN = 0.15 -- s: one ask is nearly always enough; every 0.03 s was no faster and took the ping from 25 to 90 ms (live)
local SETTLE = 0.1 -- s after the PivotTo before anything else is asked for
local TRIES = 2
local LATE, LATE_PINGS = 0.25, 3 -- s, and so many pings more
local SLICE = 400 -- items looked at before a frame goes by

local Items = {}

function Items.folder()
    return workspace:FindFirstChild("PlayerModels")
end

function Items.mine(model)
    local owner = model:FindFirstChild("Owner")
    return owner ~= nil and owner:IsA("ObjectValue") and owner.Value == Players.LocalPlayer
end

function Items.part(model)
    local main = model:FindFirstChild("Main") or model:FindFirstChild("WoodSection")
    if main and main:IsA("BasePart") then
        return main
    end
    return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
end

function Items.kind(model)
    if model:FindFirstChild("WoodSection") then
        return "Wood"
    end
    local kind = model:FindFirstChild("Type")
    local name = kind and kind:IsA("ValueBase") and tostring(kind.Value) or ""
    return name ~= "" and name or "Other"
end

-- Call it from a loop: a server full of items is gone through over several frames.
function Items.count()
    local total, kinds = 0, {}
    local folder = Items.folder()
    for index, model in ipairs(folder and folder:GetChildren() or {}) do
        if index % SLICE == 0 then
            task.wait()
        end
        if model.Parent and Items.mine(model) then
            local kind = Items.kind(model)
            total += 1
            kinds[kind] = (kinds[kind] or 0) + 1
        end
    end
    return total, kinds
end

-- Not anchored and not joined to anything outside itself.
function Items.loose(model)
    local part = Items.part(model)
    if not part or part.Anchored or (part.AssemblyRootPart and not part.AssemblyRootPart:IsDescendantOf(model)) then
        return false
    end
    for _, other in ipairs(part:GetConnectedParts(true)) do
        if not other:IsDescendantOf(model) then
            return false
        end
    end
    return true
end

local function remote()
    local folder = ReplicatedStorage:FindFirstChild("Interaction")
    local found = folder and folder:FindFirstChild("ClientIsDragging")
    return found and found:IsA("RemoteEvent") and found or nil
end

local function body()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not (root and humanoid) or humanoid.Health <= 0 then
        return nil, "you have no character"
    elseif humanoid.SeatPart then
        return nil, "get out of the vehicle first" -- it would be taken along
    end
    return root
end

local function put(root, frame)
    root.CFrame = frame
    root.AssemblyLinearVelocity = Vector3.zero
end

-- True once this client may move the part.
local function granted(part)
    if type(isnetworkowner) ~= "function" then
        task.wait(BLIND)
        return part.Parent ~= nil
    end
    local deadline = os.clock() + GRANT
    repeat
        task.wait()
        if part.Parent and isnetworkowner(part) then
            return true
        end
    until os.clock() > deadline or not part.Parent
    return false
end

-- The character stays where it had to go: Items.move and Items.send put it back.
local function sendOne(model, target)
    local drag, part = remote(), Items.part(model)
    if not drag then
        return false, "the game's drag event is not there"
    elseif not (model.Parent and part) then
        return false, "the item is gone"
    elseif not Items.mine(model) then
        return false, "not your item"
    elseif not Items.loose(model) then
        return false, "it is attached to something"
    end
    for _ = 1, TRIES do
        local root, why = body()
        if not root then
            return false, why
        end
        if (root.Position - part.Position).Magnitude > NEAR then
            put(root, CFrame.new(part.Position + Vector3.new(4, 3, 0)))
            task.wait(SETTLE) -- the server has to know where the character is
        end
        drag:FireServer(model)
        if granted(part) then
            model:PivotTo(target)
            part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
            task.wait(SETTLE)
            return true
        end
        if not part.Parent then
            return false, "the item is gone"
        end
    end
    return false, "the game did not hand it over"
end

-- Asks for one item within reach (its owner may be somebody who allows it: the caller has looked). True: this client moves it now.
function Items.take(model)
    local drag, part = remote(), Items.part(model)
    if not (drag and part) then
        return false
    end
    drag:FireServer(model)
    return granted(part)
end

-- Like take, but asks again and again: right after a long jump the server does not know yet where the character is (3 asks, 0.43 s, live).
-- meanwhile() runs before every frame that is waited.
function Items.grab(model, seconds, meanwhile)
    local drag, part = remote(), Items.part(model)
    if not (drag and part) then
        return false
    elseif type(isnetworkowner) ~= "function" then
        task.wait(BLIND)
        drag:FireServer(model)
        return granted(part)
    end
    local deadline = os.clock() + seconds
    repeat
        drag:FireServer(model)
        local again = os.clock() + ASK_AGAIN
        repeat
            if meanwhile then
                meanwhile()
            end
            task.wait()
            if part.Parent and isnetworkowner(part) then
                return true
            end
        until os.clock() > again
    until os.clock() > deadline or not part.Parent
    return false
end

-- Asks for it without waiting for the answer. False when there is no way to tell whether it came.
function Items.ask(model)
    local drag = remote()
    if not drag or type(isnetworkowner) ~= "function" then
        return false
    end
    drag:FireServer(model)
    return true
end

-- s after a thing was let go until it is certain that it stayed: one whose move the server never got jumps back, later on a slow server (live: 0.3 s at 40 ms).
function Items.late()
    local slow = 0.05
    pcall(function()
        slow = math.max(slow, Players.LocalPlayer:GetNetworkPing())
    end)
    pcall(function() -- counts in how late the server gets to answering
        slow = math.max(slow, game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() / 1000)
    end)
    return LATE + math.min(slow, 0.5) * LATE_PINGS
end

-- Whether this client may still move it.
function Items.held(model)
    local part = Items.part(model)
    return part ~= nil and part.Parent ~= nil and type(isnetworkowner) == "function" and isnetworkowner(part) == true
end

-- Puts a held item so that its part has that CFrame, at rest.
function Items.place(model, frame)
    local part = Items.part(model)
    model:PivotTo(frame * part.CFrame:ToObjectSpace(model:GetPivot()))
    part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
end

local busy = false

function Items.move(list, targetOf, continue, report)
    local root, why = body()
    if busy or not root then
        return 0, #list, busy and "items are being moved already" or why
    end
    busy = true
    local home, moved, failed, problem = root.CFrame, 0, 0, nil
    local ok, wrong = pcall(function()
        for index, model in ipairs(list) do
            if continue and not continue() then
                break
            end
            local sent, reason = sendOne(model, targetOf(model, index))
            moved += sent and 1 or 0
            failed += sent and 0 or 1
            problem = reason or problem
            if report then
                report(index, #list)
            end
        end
    end)
    local now = body()
    if now and (now.Position - home.Position).Magnitude > 1 then
        put(now, home)
    end
    busy = false
    if not ok then
        error(wrong, 0)
    end
    return moved, failed, problem
end

function Items.send(model, target)
    local moved, _, why = Items.move({ model }, function()
        return target
    end)
    return moved == 1, why
end

return Items
