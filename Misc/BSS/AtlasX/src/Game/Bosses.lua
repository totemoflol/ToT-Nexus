--[[
    Game/Bosses.lua
    Boss respawn timers (Combat > Boss Timers, Atlas's "Commando Chick: ✅"
    lines). Each boss spawner in workspace.MonsterSpawners carries a
    TimerGui with a TimerLabel:

        MonsterSpawners["Commando Chick"].TimerAttachment.TimerGui.TimerLabel
        MonsterSpawners.CoconutCrab.TimerAttachment.TimerGui.TimerLabel
        MonsterSpawners.TunnelBear.TimerAttachment.TimerGui.TimerLabel
        MonsterSpawners["King Beetle Cave"].Attachment.TimerGui.TimerLabel
        MonsterSpawners.StumpSnail.TimerAttachment.TimerGui.TimerLabel

    The time left is the label's ContentText (listed under "Text" in the
    property view: the text with rich-text tags removed); Text and a
    "ContentText" / "Text" attribute are fallbacks. A label with no time in
    it means the boss is up.
]]

local Bosses = {}

Bosses.READY = utf8.char(9989) -- ✅, as Atlas shows

-- Flag: the Combat switch that fights it; Field: where it spawns (else the
-- spawner's own position is used).
Bosses.List = {
    { Name = "Commando Chick", Spawner = "Commando Chick", Attachment = "TimerAttachment", Flag = "combat.killcommando" },
    { Name = "Coconut Crab", Spawner = "CoconutCrab", Attachment = "TimerAttachment", Flag = "combat.killcrab", Field = "Coconut Field" },
    { Name = "Tunnel Bear", Spawner = "TunnelBear", Attachment = "TimerAttachment", Flag = "combat.killtunnelbear" },
    { Name = "King Beetle", Spawner = "King Beetle Cave", Attachment = "Attachment", Flag = "combat.killkingbeetle" },
    { Name = "Stump Snail", Spawner = "StumpSnail", Attachment = "TimerAttachment", Flag = "combat.snail", Field = "Stump Field" },
}

function Bosses.byName(name)
    for _, boss in ipairs(Bosses.List) do
        if boss.Name == name then
            return boss
        end
    end
    return nil
end

-- Where the boss spawner is (its part, or the pivot of a model), or nil.
function Bosses.spawnerPosition(boss)
    local spawners = workspace:FindFirstChild("MonsterSpawners")
    local spawner = spawners and spawners:FindFirstChild(boss.Spawner)
    if not spawner then
        return nil
    end
    if spawner:IsA("BasePart") then
        return spawner.Position
    end
    local ok, pivot = pcall(function()
        return spawner:GetPivot().Position
    end)
    return ok and pivot or nil
end

local function timerLabel(boss)
    local spawners = workspace:FindFirstChild("MonsterSpawners")
    local spawner = spawners and spawners:FindFirstChild(boss.Spawner)
    if not spawner then
        return nil
    end
    local attachment = spawner:FindFirstChild(boss.Attachment) or spawner:FindFirstChild("TimerAttachment") or spawner:FindFirstChild("Attachment")
    local gui = attachment and attachment:FindFirstChild("TimerGui")
    return gui and gui:FindFirstChild("TimerLabel"), gui
end

local function readText(label)
    for _, read in ipairs({
        function()
            return label.ContentText
        end,
        function()
            return label.Text
        end,
        function()
            return label:GetAttribute("ContentText")
        end,
        function()
            return label:GetAttribute("Text")
        end,
    }) do
        local ok, value = pcall(read)
        if ok and type(value) == "string" and value ~= "" then
            return value
        end
    end
    return ""
end

-- "12:34" (time left), Bosses.READY (up now) or "?" (spawner not loaded).
function Bosses.status(boss)
    local label, gui = timerLabel(boss)
    if not label then
        return "?"
    end
    local text = readText(label)
    local hidden = label.Visible == false or (gui and gui.Enabled == false)
    if hidden or not string.find(text, "%d") then
        return Bosses.READY
    end
    return (string.gsub(text, "^%s+", ""))
end

function Bosses.isUp(boss)
    return Bosses.status(boss) == Bosses.READY
end

-- { { name, status }, ... } in Atlas's order.
function Bosses.timers()
    local lines = {}
    for _, boss in ipairs(Bosses.List) do
        table.insert(lines, { boss.Name, Bosses.status(boss) })
    end
    return lines
end

return Bosses
