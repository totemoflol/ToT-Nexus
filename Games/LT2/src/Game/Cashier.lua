--[[
    Game/Cashier.lua
    Paying at a counter, the way the game's own chat does it (ReplicatedStorage.NPCDialog). Read and tried live 2026-12-25:

      PlayerChatted:InvokeServer({ Character, Name, ID, Dialog }, "Initiate")   with something of the player's on the counter: the choice "BuyPrompt",
                                                                               "Buy this Basic Hatchet for $12?"; else nil
      ... "ConfirmPurchase"     "Thanks": paid, the box is the player's (it moves to PlayerModels); "NoThanks": not enough money
      ... "EndChat"
    - EVERYTHING of the player's that lies on the counter is sold at once, also when it is stacked: "Buy these 5 items for $60?". The player may stand anywhere.
      A box counts while the game remembers that the player put it there (Owner, some 4 s).
    - The confirmation: too early gets nil (0.10 s after the question did, 0.18 worked, live). The line is found out here: a little faster after each sale,
      and from the first unanswered one on just above that. A box is noticed about 0.3 s after it was put down; asking earlier gets nil, or a
      question about fewer of them, and after an EndChat the next answer takes some 0.7 s.
    - NEVER without the ID: the server's script fails on it and the shops do not answer that player any more until they rejoin (it happened).
      The game tells the IDs itself (PromptChat) when the character comes near a cashier.

        Cashier.start()    Cashier.stop()
        Cashier.info(store) -> what the game told about its cashier, or nil: the character has to stand at the counter for a moment
        Cashier.turn(store, wanted) -> "sold" | "nothing" | "other", text | "money" | "again" | "broken"      wanted(text) -> it is ours
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GAP, GAP_LEAST, GAP_MAX = 0.22, 0.18, 1.2 -- s between a question and its confirmation
local FASTER, SLOWER = 0.02, 0.05
local ASK, ASK_MORE, ASK_MAX = 0.04, 0.04, 0.6 -- s before asking again; a little longer each time nothing comes

local Cashier = {}
-- cashier's model -> what the game told; kept over a restart of the script, never into another server (the numbers are that server's)
local globals = type(getgenv) == "function" and getgenv() or _G
if type(globals.ToTLumberCashiers) ~= "table" or globals.ToTLumberCashiers.server ~= game.JobId then
    globals.ToTLumberCashiers = { server = game.JobId, told = {} }
end
local told = globals.ToTLumberCashiers.told
local link = nil
local gap, least = GAP, GAP_LEAST
local lastWord = {} -- cashier -> when it was told something last: several can be paid at a time
local ask = ASK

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
    local left = (lastWord[info.ID] or -math.huge) + wait - os.clock()
    if left > 0 then
        task.wait(left)
    end
    local ok, answer = pcall(function()
        return remote("PlayerChatted"):InvokeServer(info, word)
    end)
    lastWord[info.ID] = os.clock()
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
    ask = ASK
    local text = answer:IsA("DialogChoice") and answer.ResponseDialog or ""
    if not wanted(text) then
        task.spawn(say, info, "EndChat", 0)
        return "other", text
    end
    ok, answer = say(info, "ConfirmPurchase", gap)
    task.spawn(say, info, "EndChat", 0) -- nobody waits for the answer to that; the next word reaches the server after it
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
