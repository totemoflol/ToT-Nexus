--[[
    Game/Gifts.lua
    The Christmas gifts and the boxes they turn into, read live on 2026-12-24 (place 13822889, account BJDHC1) and from the
    game's own client scripts (PlayerGui.InteractionGUI.ObjectInteractionClient):

      workspace.PlayerModels.<item>   every item: ItemName, Type, Owner (ObjectValue -> Player), Main part
      2026CGift_White                 "Gift of Pearlescence", Type "Gift". No ButtonRemote_Main on 2026-12-24, there on 2026-12-25.
      2020CGift_Teal                  opens: it has a BindableEvent ButtonRemote_Main (ButtonPrompt "Open Gift"); the game sends
                                      Interaction.RemoteProxy:FireServer(<that BindableEvent>) for "Button interaction". The gift
                                      then becomes a model "Box" at the same spot (PurchasedBoxItemName "TealBall", Type "Loose Item").
      Box                             opened with Interaction.ClientInteracted:FireServer(box, "Open box"); out comes the item
                                      (a model with ItemName "TealBall").
    The game's own reach for both is 9 studs from the head (a Range value can change it); whether the server checks the distance
    is not known.

        Gifts.mine(model)          the model is the local player's
        Gifts.allowed(model, kind) it is, or (opener.shared) its owner is here and permits it (kind: "Interact", "Grab", "Destroy"): the game's
                                   own answer (Interaction.InteractionPermission:UserCanInteract), asked again every ASK_EVERY seconds.
                                   Never waits: false until the first answer is there
        Gifts.button(gift)         its ButtonRemote_* or nil
        Gifts.near(position, range, wanted) -> gifts, boxes (each list of { model, part, distance }), distance across the ground
        Gifts.inReach(head, model, part)   within the game's own reach: REACH studs (or the item's Range value) from the head to the
                                           nearest point of the part, as the game's interaction script measures it (to the mouse hit)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gifts = {}

Gifts.WHITE = "2026CGift_White"
Gifts.TEAL = "2020CGift_Teal" -- opened by hand on 2026-12-24: button, then box, then "TealBall"

-- The gift names each choice of `opener.gifts` opens; nil = every gift.
Gifts.CHOICES = {
    ["White Gifts"] = { [Gifts.WHITE] = true },
    ["Teal Gifts"] = { [Gifts.TEAL] = true },
    ["White And Teal"] = { [Gifts.WHITE] = true, [Gifts.TEAL] = true },
    ["Dice Gifts"] = { ["2026CGift_Dice"] = true },
    ["Green Gifts"] = { ["2026CGift_Green"] = true },
    ["All Gifts"] = false,
}
Gifts.CHOICE_ORDER = { "All Gifts", "Dice Gifts", "White Gifts", "Green Gifts", "Teal Gifts", "White And Teal" }

function Gifts.models()
    return workspace:FindFirstChild("PlayerModels")
end

function Gifts.mine(model)
    local owner = model:FindFirstChild("Owner")
    return owner ~= nil and owner:IsA("ObjectValue") and owner.Value == Players.LocalPlayer
end

local ASK_EVERY = 3
local answers = setmetatable({}, { __mode = "k" }) -- player -> { [kind] = { yes, at } }

local function ask(model, kind, answer)
    answer.at = os.clock()
    task.spawn(function()
        local module = ReplicatedStorage:FindFirstChild("Interaction")
        module = module and module:FindFirstChild("InteractionPermission")
        local ok, yes = Env.gameCall(function()
            return require(module):UserCanInteract(Players.LocalPlayer, model, kind)
        end)
        answer.yes = ok and yes == true
    end)
end

function Gifts.allowed(model, kind)
    kind = kind or "Interact"
    if Gifts.mine(model) then
        return true
    elseif not Config.get("opener.shared") then
        return false
    end
    local owner = model:FindFirstChild("Owner")
    owner = owner and owner:IsA("ObjectValue") and owner.Value
    if not owner or not owner:IsA("Player") or owner.Parent ~= Players then
        return false
    end
    local own = answers[owner] or {}
    answers[owner] = own
    local answer = own[kind]
    if not answer then
        answer = { yes = false, at = -math.huge }
        own[kind] = answer
    end
    if os.clock() - answer.at > ASK_EVERY then
        ask(model, kind, answer)
    end
    return answer.yes
end

function Gifts.isGift(model)
    local kind = model:FindFirstChild("Type")
    return kind ~= nil and kind:IsA("StringValue") and kind.Value == "Gift"
end

function Gifts.button(gift)
    for _, child in ipairs(gift:GetChildren()) do
        if child:IsA("BindableEvent") and child.Name:sub(1, 13) == "ButtonRemote_" then
            return child
        end
    end
    return nil
end

-- A box made from an item (the gift's contents): PurchasedBoxItemName and Type "Loose Item".
function Gifts.isLooseBox(model)
    local inside = model:FindFirstChild("PurchasedBoxItemName")
    local kind = model:FindFirstChild("Type")
    return inside ~= nil and kind ~= nil and kind:IsA("StringValue") and kind.Value == "Loose Item"
end

local function partOf(model)
    local main = model:FindFirstChild("Main")
    if main and main:IsA("BasePart") then
        return main
    end
    return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
end
Gifts.partOf = partOf

Gifts.HEIGHT = 12 -- studs above or below the character that still count (the domain is a circle on the ground)
Gifts.REACH = 9 -- studs: the game's own reach for interactions (ObjectInteractionClient), unless the item has a Range value

-- The game's own reach (its client script lets you interact within it; whether its server checks it too is not known).
function Gifts.inReach(head, model, part)
    local range = model:FindFirstChild("Range")
    local reach = range and tonumber(range.Value) or Gifts.REACH
    local half = part.Size / 2
    local inside = part.CFrame:PointToObjectSpace(head)
    local nearest = Vector3.new(
        math.clamp(inside.X, -half.X, half.X),
        math.clamp(inside.Y, -half.Y, half.Y),
        math.clamp(inside.Z, -half.Z, half.Z)
    )
    return (inside - nearest).Magnitude < reach
end

-- Distance across the ground, or nil when the spot is more than HEIGHT above or below.
function Gifts.flatDistance(from, to)
    if math.abs(to.Y - from.Y) > Gifts.HEIGHT then
        return nil
    end
    return Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
end

-- Own gifts (only `wanted` names, or all gifts when wanted is nil) and own loose boxes within `range` of the position, measured across
-- the ground (the domain is a circle round the character).
function Gifts.near(position, range, wanted)
    local gifts, boxes = {}, {}
    local folder = Gifts.models()
    if not folder then
        return gifts, boxes
    end
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") then
            local part = partOf(model)
            if part then
                local distance = Gifts.flatDistance(position, part.Position)
                if distance and distance <= range and Gifts.mine(model) then
                    if Gifts.isGift(model) then
                        local item = model:FindFirstChild("ItemName")
                        if not wanted or (item and wanted[item.Value]) then
                            table.insert(gifts, { model = model, part = part, distance = distance })
                        end
                    elseif Gifts.isLooseBox(model) then
                        table.insert(boxes, { model = model, part = part, distance = distance })
                    end
                end
            end
        end
    end
    table.sort(gifts, function(a, b)
        return a.distance < b.distance
    end)
    table.sort(boxes, function(a, b)
        return a.distance < b.distance
    end)
    return gifts, boxes
end

function Gifts.remote(name)
    local interaction = ReplicatedStorage:FindFirstChild("Interaction")
    local remote = interaction and interaction:FindFirstChild(name)
    return remote and remote:IsA("RemoteEvent") and remote or nil
end

return Gifts
