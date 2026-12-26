--[[
    UI/Search.lua
    The search box. While something is typed, a list of every control with those words lies over the
    tabs: its name and the way to it ("Farming > Converting > Make Honey"). A press on one opens its
    tab, its folder and its mini windows, scrolls to it and marks it for a moment.

    Every word must be in the name or the way; when nothing has them, the descriptions are looked
    through. A mini window nobody opened yet is searched as well: its Build function is run once with a
    page that only writes the names down (UI/Panel).

    A control that is hidden on purpose (Section:SetShown) is left out.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Beta = require("Configuration/Beta")
local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Logger = require("Core/Logger")
local Style = require("UI/Style")
local Theme = require("UI/Theme")
local Util = require("Core/Util")

local Search = {}

local MOST = 40 -- results shown
local ROW, GAP = 28, 4
local ARROW = " " .. utf8.char(8250) .. " "

-- a control that was built
function Search.add(window, section, frame, text, tooltip)
    table.insert(window.Controls, {
        Frame = frame,
        Name = tostring(text or ""),
        Text = string.lower(tostring(text or "")),
        Tooltip = string.lower(tostring(tooltip or "")),
        Section = section.Root or section,
        Group = section.Root and section or nil, -- a branch (UI/Branch) inside the folder
    })
end

-- Hides or shows one control for good.
function Search.setShown(window, frame, shown)
    window.Hidden[frame] = not shown or nil
    if frame.Visible ~= shown then
        frame.Visible = shown
    end
end

-- Names in mini windows that are not built -------------------------------------------------

-- Answers everything: a builder may go on with what an Add function gave it.
local nothing = setmetatable({}, {
    __index = function(self)
        return self
    end,
    __call = function(self)
        return self
    end,
})

local function recorder(panel, path, list)
    local page = { Recording = true, Window = panel.Window, Tab = panel.From and panel.From.Tab }
    local function note(name, tooltip)
        if name and name ~= "" then
            table.insert(list, { Name = name, Text = string.lower(name), Tooltip = string.lower(tooltip or ""), Panel = panel, Path = path })
        end
    end
    setmetatable(page, {
        __index = function(_, method)
            if method == "Right" then
                return page
            elseif method == "AddRow" then
                return function()
                    return page
                end
            end
            return function(_, options)
                if type(options) ~= "table" or method == "AddLabel" then
                    return nothing
                end
                if options.Experimental then -- as UI/Section builds it: " (EXP)" in the test build, not at all in the normal one
                    options = Beta.control(options)
                    if not options then
                        return nothing
                    end
                end
                if method == "AddChips" then
                    for _, item in ipairs(options.Items) do
                        note(item.Text, item.Tooltip)
                    end
                elseif string.sub(method, 1, 3) == "Add" then
                    local choices = method == "AddChoice" and " " .. table.concat(options.Options, " ") or ""
                    note(options.Text or options.Placeholder, (options.Tooltip or "") .. choices)
                    if options.Settings then
                        local inside = table.clone(path)
                        table.insert(inside, options.Title or options.Text)
                        options.Settings(recorder(panel, inside, list))
                    end
                end
                return nothing
            end
        end,
    })
    return page
end

-- { Name, Text, Tooltip, Panel, Path }: Path starts at the tab and ends with the mini window it is in.
local function namesIn(panel)
    if not panel.Names then
        panel.Names = {}
        local ok, problem = pcall(panel.Options.Build, recorder(panel, panel:Path(), panel.Names))
        if not ok then
            Logger.warn(("Search: the names in %s could not be read (%s)"):format(panel.Title, tostring(problem)))
        end
    end
    return panel.Names
end

local function hidden(window, entry)
    if window.Hidden[entry.Frame] or entry.Group and window.Hidden[entry.Group.Frame] then
        return true
    end
    local section = entry.Section
    while section do
        if section.Frame and window.Hidden[section.Frame] or section.Panel and section.Panel.Options.Unlisted then
            return true
        end
        section = section.Panel and section.Panel.From
    end
    return false
end

-- Everything that can be found: { Name, Text, Tooltip, Path, Way (lower case), Entry or Panel }.
local function everything(window)
    local list = {}
    for _, entry in ipairs(window.Controls) do
        if entry.Text ~= "" and not hidden(window, entry) then
            table.insert(list, { Name = entry.Name, Text = entry.Text, Tooltip = entry.Tooltip, Path = entry.Section:Path(), Entry = entry })
        end
    end
    for _, panel in ipairs(table.clone(window.Panels)) do
        if not panel.Frame and not panel.Options.Unlisted then
            for _, name in ipairs(namesIn(panel)) do
                table.insert(list, name)
            end
        end
    end
    return list
end

-- The results for `query`, best first.
function Search.find(window, query)
    local words = {}
    for word in string.gmatch(string.lower(query), "%S+") do
        table.insert(words, word)
    end
    local found, seen = {}, {}
    local function look(rankOf)
        for order, item in ipairs(everything(window)) do
            local way = string.lower(table.concat(item.Path, " "))
            local rank = rankOf(item, way)
            local key = item.Text .. "\0" .. way
            if rank and not seen[key] then
                seen[key] = true
                item.Rank = rank * 10000 + order
                table.insert(found, item)
            end
        end
    end
    local function all(text)
        for _, word in ipairs(words) do
            if not string.find(text, word, 1, true) then
                return false
            end
        end
        return true
    end
    look(function(item, way)
        if all(item.Text) then
            return string.sub(item.Text, 1, #words[1]) == words[1] and 1 or 2
        end
        return all(item.Text .. " " .. way) and 3 or nil
    end)
    if #found == 0 then
        look(function(item)
            return all(item.Tooltip) and 4 or nil
        end)
    end
    table.sort(found, function(a, b)
        return a.Rank < b.Rank
    end)
    return found
end

-- Going there ------------------------------------------------------------------------------

local function mark(window, frame)
    local scale, main = window:PixelScale(), window.Main.AbsolutePosition
    local place, size = frame.AbsolutePosition, frame.AbsoluteSize
    local light = Create("Frame", {
        Name = "Found",
        BackgroundColor3 = "@Accent",
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset((place.X - main.X) / scale - 4, (place.Y - main.Y) / scale - 2),
        Size = UDim2.fromOffset(size.X / scale + 8, size.Y / scale + 4),
        ZIndex = 39,
        Parent = window.Main,
    }, { Create.corner("Corner") })
    Animate.tween(light, { BackgroundTransparency = 1 }, 1.6)
    task.delay(1.7, function()
        light:Destroy()
    end)
end

local function scrollTo(frame)
    local scroll = frame:FindFirstAncestorWhichIsA("ScrollingFrame")
    if not scroll then
        return
    end
    local above = frame.AbsolutePosition.Y - scroll.AbsolutePosition.Y
    if above < 0 or above + frame.AbsoluteSize.Y > scroll.AbsoluteSize.Y then
        scroll.CanvasPosition += Vector2.new(0, above - scroll.AbsoluteSize.Y * 0.3)
        task.wait()
    end
end

-- Opens the mini windows from the outside in; `panel` is the innermost.
local function openPanels(panel)
    local chain = {}
    while panel do
        table.insert(chain, 1, panel)
        panel = panel.From and panel.From.Panel
    end
    for _, item in ipairs(chain) do
        item:Open()
    end
end

-- Opens whatever leads to the result and returns the control's entry (nil: it is not there any more).
function Search.reveal(window, item)
    local entry = item.Entry
    local panel = entry and entry.Section.Panel or item.Panel
    local tab = entry and entry.Section.Tab or panel.From.Tab
    window:CloseOverlays()
    tab:Select(true)
    if panel then
        openPanels(panel)
    end
    if not entry then
        -- built just now; what lies deeper is opened by the names on the way
        local depth = #panel:Path()
        for index = depth + 1, #item.Path do
            local inner = nil
            for _, other in ipairs(window.Panels) do
                if other.From and other.From.Panel == panel and other.Title == item.Path[index] then
                    inner = other
                end
            end
            if not inner then
                return nil
            end
            inner:Open()
            panel = inner
        end
        for _, other in ipairs(window.Controls) do
            if other.Section.Panel == panel and other.Text == item.Text then
                entry = other
            end
        end
    elseif not panel then
        entry.Section:SetCollapsed(false)
    end
    if entry then
        task.wait() -- the new layout
        task.wait()
        scrollTo(entry.Frame)
        mark(window, entry.Frame)
    end
    return entry
end

-- The list ---------------------------------------------------------------------------------

function Search.build(window)
    local page = Create("Frame", {
        Name = "Results",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        Parent = window.Content,
    })
    local count = Create.text({
        Name = "Count",
        Text = "",
        TextSize = 12,
        TextColor3 = "@Hint",
        Position = UDim2.fromOffset(6, 2),
        Size = UDim2.new(1, -20, 0, 20),
        Parent = page,
    })
    local scroll = Create("ScrollingFrame", {
        Name = "List",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Position = UDim2.fromOffset(1, 26),
        Size = UDim2.new(1, -8, 1, -34),
        Parent = page,
    })
    window.Results = { Frame = page, Count = count, Scroll = scroll, Rows = {} }
end

local function makeRow(window, index)
    local button = Create("TextButton", {
        Name = "Result",
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, (index - 1) * (ROW + GAP)),
        Size = UDim2.new(1, -8, 0, ROW),
        Text = "",
        AutoButtonColor = false,
        Parent = window.Results.Scroll,
    }, { Create.corner("Corner") })
    Theme.glass(button, "Section")
    Style.surface(button, "Section", 0.93)
    Style.hoverFill(button, "Section", "Control")
    local row = { Button = button }
    row.Name = Create.text({ Name = "Label", TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(11, 0), Size = UDim2.new(0.5, -15, 1, 0), Parent = button })
    row.Way = Create.text({
        Name = "Way",
        TextSize = 12,
        TextColor3 = "@Hint",
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromScale(0.5, 0),
        Size = UDim2.new(0.5, -11, 1, 0),
        Parent = button,
    })
    button.MouseButton1Click:Connect(function()
        local item = row.Item
        window:ClearSearch()
        Search.reveal(window, item)
    end)
    return row
end

function Search.run(window, query)
    query = Util.trim(query or "")
    window.Query = query
    local results = window.Results
    local searching = query ~= ""
    results.Frame.Visible = searching
    if window.SelectedTab then
        window.SelectedTab.Frame.Visible = not searching
    end
    if not searching then
        return
    end
    window:CloseOverlays()
    local found = Search.find(window, query)
    results.Count.Text = #found == 0 and "Nothing is called that" or #found == 1 and "1 result" or #found > MOST and ("The first %d of %d results"):format(MOST, #found) or #found .. " results"
    for index = 1, math.max(math.min(#found, MOST), #results.Rows) do
        local item = index <= MOST and found[index] or nil
        local row = results.Rows[index]
        if item and not row then
            row = makeRow(window, index)
            results.Rows[index] = row
        end
        row.Button.Visible = item ~= nil
        row.Item = item
        if item then
            row.Name.Text = item.Name
            row.Way.Text = table.concat(item.Path, ARROW)
        end
    end
    results.Scroll.CanvasSize = UDim2.fromOffset(0, math.min(#found, MOST) * (ROW + GAP))
    results.Scroll.CanvasPosition = Vector2.zero
end

return Search
