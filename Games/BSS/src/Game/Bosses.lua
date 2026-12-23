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
    it means the boss is up. The game puts the boss name in front of some
    times ("Coconut Crab: 19:55:30", and with days "Coconut Crab: 1:06:35:54"); only the time is shown.
]]

local Bosses = {}

Bosses.READY = utf8.char(9989) -- ✅, as Atlas shows

-- Flag: the Combat switch that fights it; Field: where it spawns (else the
-- spawner's own position is used). Method: "Tween" (on an invisible platform) or "Walk".
-- Platform: where that platform is, for a boss without a field. Help: the switch for fighting
-- one another player started. Shell: the switch for standing aside (by Aside) while it hides.
Bosses.List = {
    { Name = "Commando Chick", Spawner = "Commando Chick", Attachment = "TimerAttachment", Flag = "combat.killcommando", Method = "combat.commandomethod",
        Help = "combat.commandohelp", Shell = "combat.commandoshell", Aside = Vector3.new(-75, 0, 0),
        Platform = { Position = Vector3.new(530, 68, 160), Size = Vector3.new(200, 1, 85) } },
    { Name = "Coconut Crab", Spawner = "CoconutCrab", Attachment = "TimerAttachment", Flag = "combat.killcrab", Field = "Coconut Field", Method = "combat.crabmethod", Territory = "CoconutTerritory" },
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

-- The time left in a label's text. The game writes it with or without the
-- boss name in front ("Coconut Crab: 19:55:30", "4:05"), so only the last
-- h:mm:ss / m:ss group is kept; under a minute it writes seconds ("19s").
-- Returns seconds, or nil when none is found.
local function secondsLeft(text)
    -- d:hh:mm:ss ("Coconut Crab: 1:06:35:54" = 1 day 6 h 35 m 54 s), h:mm:ss or m:ss: the longest
    -- clock at the end of the text, else the first one in it.
    local clock = string.match(text, "(%d+:%d%d:%d%d:%d%d)%s*$") or string.match(text, "(%d+:%d%d:%d%d)%s*$")
        or string.match(text, "(%d+:%d%d)%s*$") or string.match(text, "(%d+:%d%d:%d%d:%d%d)")
        or string.match(text, "(%d+:%d%d:%d%d)") or string.match(text, "(%d+:%d%d)")
    if not clock then
        return tonumber(string.match(text, "(%d+)s%s*$"))
    end
    local parts = {}
    for part in string.gmatch(clock, "%d+") do
        parts[#parts + 1] = tonumber(part)
    end
    -- the units from the right: seconds, minutes, hours, days
    local units = { 1, 60, 3600, 86400 }
    local seconds = 0
    for index = 1, #parts do
        seconds += parts[#parts - index + 1] * units[index]
    end
    return seconds
end
Bosses.secondsLeft = secondsLeft

-- "1h 05m 30s", "4m 05s", "12s".
function Bosses.formatSeconds(seconds)
    local days = math.floor(seconds / 86400)
    local hours = math.floor(seconds % 86400 / 3600)
    local minutes = math.floor(seconds % 3600 / 60)
    local secs = seconds % 60
    if days > 0 then
        return string.format("%dd %02dh %02dm %02ds", days, hours, minutes, secs)
    elseif hours > 0 then
        return string.format("%dh %02dm %02ds", hours, minutes, secs)
    elseif minutes > 0 then
        return string.format("%dm %02ds", minutes, secs)
    end
    return string.format("%ds", secs)
end

-- "4m 05s" (time left), Bosses.READY (up now) or "?" (spawner not loaded).
-- Second result: seconds left (0 when up), nil when unknown.
function Bosses.status(boss)
    local label, gui = timerLabel(boss)
    if not label then
        return "?", nil
    end
    local hidden = label.Visible == false or (gui and gui.Enabled == false)
    local seconds = not hidden and secondsLeft(readText(label)) or nil
    if not seconds or seconds <= 0 then
        return Bosses.READY, 0
    end
    return Bosses.formatSeconds(seconds), seconds
end

function Bosses.isUp(boss)
    return Bosses.status(boss) == Bosses.READY
end

-- Last time left read per boss, so a spawner that is not loaded right now
-- (far away) keeps counting down instead of showing "?".
local lastSeen = {} -- name -> { seconds, clock }

-- { { name, status, seconds }, ... } in Atlas's order. An estimate from an earlier
-- reading ends in "~"; "?" (seconds nil) means the timer has never been seen.
function Bosses.timers()
    local lines = {}
    for _, boss in ipairs(Bosses.List) do
        local status, seconds = Bosses.status(boss)
        if seconds then
            lastSeen[boss.Name] = { seconds = seconds, clock = os.clock() }
        else
            local seen = lastSeen[boss.Name]
            if seen then
                local left = math.floor(seen.seconds - (os.clock() - seen.clock))
                status = left > 0 and (Bosses.formatSeconds(left) .. " ~") or (Bosses.READY .. " ~")
                seconds = math.max(left, 0)
            end
        end
        table.insert(lines, { boss.Name, status, seconds })
    end
    return lines
end

return Bosses
