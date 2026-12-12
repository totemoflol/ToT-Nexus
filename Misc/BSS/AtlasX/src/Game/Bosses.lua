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

    The time left is read from the label's ContentText, its Text, or a
    "Text" / "ContentText" attribute, whichever has it. A label with no
    time in it means the boss is up.
]]

local Bosses = {}

Bosses.READY = utf8.char(9989) -- ✅, as Atlas shows

Bosses.List = {
    { Name = "Commando Chick", Spawner = "Commando Chick", Attachment = "TimerAttachment" },
    { Name = "Coconut Crab", Spawner = "CoconutCrab", Attachment = "TimerAttachment" },
    { Name = "Tunnel Bear", Spawner = "TunnelBear", Attachment = "TimerAttachment" },
    { Name = "King Beetle", Spawner = "King Beetle Cave", Attachment = "Attachment" },
    { Name = "Stump Snail", Spawner = "StumpSnail", Attachment = "TimerAttachment" },
}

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
            return label:GetAttribute("Text")
        end,
        function()
            return label:GetAttribute("ContentText")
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

-- { { name, status }, ... } in Atlas's order.
function Bosses.timers()
    local lines = {}
    for _, boss in ipairs(Bosses.List) do
        table.insert(lines, { boss.Name, Bosses.status(boss) })
    end
    return lines
end

return Bosses
