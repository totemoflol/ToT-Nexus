--[[
    Game/Cashier.lua
    Paying at a counter, the way the game's own chat does it (ReplicatedStorage.NPCDialog). Read and tried live 2026-12-25:

      PlayerChatted:InvokeServer({ Character, Name, ID, Dialog }, "Initiate")   with something of the player's on the counter: the choice "BuyPrompt",
                                                                               "Buy this Basic Hatchet for $12?"; else nil
      ... "ConfirmPurchase"     "Thanks": paid, the box is the player's (it moves to PlayerModels); "NoThanks": not enough money
      ... "EndChat"
    - ONE item each time, whichever the cashier sees first. The player may stand anywhere.
    - Too fast (0.15 s after the last word) gets nil; 0.35 s worked. Where the line is, is found out here: a little faster after each sale, and
      from the first unanswered confirmation on just above that.
    - NEVER without the ID: the server's script fails on it and the shops do not answer that player any more until they rejoin (it happened).
      The game tells the IDs itself (PromptChat) when the character comes near a cashier.

        Cashier.start()    Cashier.stop()
        Cashier.info(store) -> what the game told about its cashier, or nil: the character has to stand at the counter for a moment
        Cashier.turn(store, wanted) -> "sold" | "nothing" | "other", text | "money" | "again" | "broken"      wanted(text) -> it is ours
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GAP, GAP_LEAST, GAP_MAX = 0.35, 0.18, 1.2 -- s between a question and its confirmation
local FASTER, SLOWER = 0.03, 0.05
local ASK, ASK_MORE, ASK_MAX = 0.2, 0.1, 0.9 -- s before asking again: longer each time nothing comes, as asking too early starts the wait anew

local Cashier = {}
local told = {} -- cashier's model -> what the game told
local link = nil
local gap, least, lastWord = GAP, GAP_LEAST, -math.huge
local ask, askLeast = ASK, ASK

local function remote(name)
    local folder = ReplicatedStorage:FindFirstChild("NPCDialog")
    return folder and folder:FindFirstChild(name)
end

function Cashier.start()
    local prompt = remote("PromptChat")
    if link or not prompt then
        return
    end
    link = prompt.OnClientEvent:Connect(function(_, who)
        if type(who) == "table" and typeof(who.Character) == "Instance" and who.ID ~= nil then
            told[who.Character] = who
        end
    end)
end

function Cashier.stop()
    if link then
        link:Disconnect()
        link = nil
    end
end

function Cashier.info(store)
    for _, child in ipairs(store.model:GetChildren()) do
        if told[child] then
            return told[child]
        end
    end
    return nil
end

local function say(info, word, wait)
    local left = lastWord + wait - os.clock()
    if left > 0 then
        task.wait(left)
    end
    local ok, answer = pcall(function()
        return remote("PlayerChatted"):InvokeServer(info, word)
    end)
    lastWord = os.clock()
    return ok, answer
end

function Cashier.turn(store, wanted)
    local info = Cashier.info(store)
    if not info or info.ID == nil then
        return "nothing"
    end
    local ok, answer = say(info, "Initiate", ask)
    if not ok then
        return "broken"
    elseif typeof(answer) ~= "Instance" or answer.Name ~= "BuyPrompt" then
        ask = math.min(ask + ASK_MORE, ASK_MAX)
        return "nothing"
    end
    askLeast = ask > askLeast + ASK_MORE / 2 and askLeast + ASK_MORE / 2 or math.max(askLeast - ASK_MORE / 4, ASK) -- near what worked
    ask = askLeast
    local text = answer:IsA("DialogChoice") and answer.ResponseDialog or ""
    if not wanted(text) then
        say(info, "EndChat", 0)
        return "other", text
    end
    ok, answer = say(info, "ConfirmPurchase", gap)
    say(info, "EndChat", 0)
    local name = ok and typeof(answer) == "Instance" and answer.Name or nil
    if name == "Thanks" then
        gap = math.max(gap - FASTER, least)
        return "sold"
    elseif name == "NoThanks" then
        return "money"
    end
    least = math.min(gap + SLOWER, GAP_MAX)
    gap = least
    return ok and "again" or "broken"
end

return Cashier
